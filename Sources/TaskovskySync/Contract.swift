import Foundation

/// Effective personal workspace contracts. Mirror client/Core/Wire.cs's
/// WorkspaceSchemas overlay without changing the previous version.
struct Contract: Sendable {
    private var definitions: [String: WireValue]
    let version: Int64

    private static let catalog = Result<[Contract], Error> {
        let base = try WireValue.parse(Data(PinnedContract.v1.utf8))
        guard let fields = base.object else { throw WireError.malformed }
        let first = Contract(definitions: fields, version: 1)
        let second = try first.applying(PinnedContract.v2)
        return [first, second, try second.applying(PinnedContract.v3)]
    }

    static func load(_ version: Int64) throws -> Contract {
        guard (1...3).contains(version) else { throw WireError.unsupported("schemaVersion") }
        return try catalog.get()[Int(version - 1)]
    }

    private func applying(_ source: String) throws -> Contract {
        let delta = try WireValue.parse(Data(source.utf8))
        guard let extras = delta["definitions"]?.object, let families = delta["payloads"]?.object,
              var kinds = definitions["Kind"]?["enum"]?.array else { throw WireError.malformed }
        var next = definitions.merging(extras) { _, new in new }
        for (kind, family) in families {
            if !kinds.contains(.string(kind)) { kinds.append(.string(kind)) }
            let name = Self.payloadName(kind)
            var shape = next[name]?.object ?? ["type": .string("object"), "additionalProperties": .bool(false)]
            var fields = shape["properties"]?.object ?? [:]
            var required = shape["required"]?.array ?? []
            for (key, field) in family["fields"]?.object ?? [:] {
                fields[key] = field
                if !required.contains(.string(key)) { required.append(.string(key)) }
            }
            for (key, field) in family["optionalFields"]?.object ?? [:] { fields[key] = field }
            shape["properties"] = .object(fields)
            shape["required"] = .array(required)
            next[name] = .object(shape)
        }
        next["Kind"] = .object(["enum": .array(kinds)])
        if version == 1 {
            var errors = definitions["MutationErrorCode"]?["enum"]?.array ?? []
            errors.append(.string("too_many_members"))
            next["MutationErrorCode"] = .object(["enum": .array(errors)])
            guard var group = next["ChangeGroup"]?.object, var fields = group["properties"]?.object,
                  var items = fields["entities"]?.object else { throw WireError.malformed }
            items["maxItems"] = .integer(64)
            fields["entities"] = .object(items)
            group["properties"] = .object(fields)
            next["ChangeGroup"] = .object(group)
        }
        return Contract(definitions: next, version: version + 1)
    }

    /// Sync.Sections.cs returns this documented rejection, but the pinned
    /// MutationErrorCode enum omits it. Extend only the response to a frozen
    /// section command. Keep validating the entire page, including its errors.
    func validateResponse(_ page: WireValue, sectionCommand: (String) throws -> Bool) throws {
        let changed = WireValue.string("section_changed")
        let receipts = page["results"]?.array?.filter { $0["error"]?["code"] == changed } ?? []
        guard version == 3, !receipts.isEmpty else { return try validate("SyncResponse", page) }
        for receipt in receipts {
            guard receipt["status"] == .string("rejected"), let id = receipt["mutationId"]?.string,
                  try sectionCommand(id) else { throw WireError.unsupported("SyncResponse") }
        }
        var copy = self
        var codes = definitions["MutationErrorCode"]?["enum"]?.array ?? []
        codes.append(changed)
        copy.definitions["MutationErrorCode"] = .object(["enum": .array(codes)])
        try copy.validate("SyncResponse", page)
    }

    static func payloadName(_ kind: String) -> String {
        switch kind {
        case "task": return "Task"
        case "project": return "Project"
        default: return kind
        }
    }

    func validate(_ name: String, _ value: WireValue) throws {
        guard accepts(name, value) else { throw WireError.unsupported(name) }
    }

    func accepts(_ name: String, _ value: WireValue) -> Bool {
        switch name {
        case "Entity", "LiveEntity", "Tombstone":
            guard value.object?.count == 6, value["schemaVersion"] == .integer(version),
                  let kind = value["kind"]?.string, accepts("Kind", .string(kind)),
                  let id = value["entityId"], accepts("EntityId", id),
                  let revision = value["version"], accepts("Version", revision),
                  let payload = value["payload"] else { return false }
            if value["deleted"] == .bool(true) { return name != "LiveEntity" && payload == .null }
            return name != "Tombstone" && value["deleted"] == .bool(false) && acceptsPayload(kind, payload)
        default: break
        }
        guard let schema = definitions[name], matches(schema, value) else { return false }
        switch name {
        case "Sequence", "Version", "SortOrder":
            guard let text = value.string, let n = Int64(text) else { return false }
            return String(n) == text
        case "Date", "Wall", "Instant":
            guard let text = value.string else { return false }
            return Self.validDate(text)
        case "DatedChecklistItem":
            guard let schedule = value["schedule"] else { return true }
            return schedule["start"]?.string != nil && schedule["due"] == .null
        case "Schedule":
            guard let start = value["start"]?.string, let due = value["due"]?.string else { return true }
            return start <= due
        case "Zone":
            guard let zone = value.string else { return false }
            return TimeZone(identifier: zone) != nil
        case "Email":
            guard let email = value.string else { return false }
            return Self.validEmail(email)
        case "RelativeDayRange":
            return (value["from"]?.integer ?? -30) <= (value["to"]?.integer ?? 30)
        case "FilterClause" where version == 3:
            if let span = value["span"], let from = span["from"]?.string, let to = span["to"]?.string { return from <= to }
            if let word = value["keyword"]?.string { return !word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return true
        case "matrixSettings" where version == 3:
            let quadrants = value["quadrants"]?.array ?? []
            guard Set(quadrants.compactMap { $0["level"]?.integer }).count == 4 else { return false }
            for quadrant in quadrants {
                let orders = quadrant["presentation"]?["orders"]?.array ?? []
                let pairs = orders.map { [$0["groupBy"]?.string, $0["orderBy"]?.string] }
                if Set(pairs).count != orders.count { return false }
            }
            return true
        case "savedFilter" where version == 3:
            let normal = value["editorMode"] == .string("normal")
            guard let clauses = value["conditions"]?.array, !normal || value["match"] == .string("all") else { return false }
            if clauses.isEmpty { return normal }
            var count = 0
            func valid(_ clause: WireValue, depth: Int) -> Bool {
                count += 1
                guard depth <= 6, count <= 32 else { return false }
                if value["editorMode"] == nil, clause["folderId"] != nil || clause["tagState"] != nil || clause["relativeSpan"] != nil ||
                    ["nextMonth", "overdue", "later", "recurring"].contains(clause["datePreset"]?.string ?? "") { return false }
                if let child = clause["not"] { return valid(child, depth: depth + 1) }
                let group = (clause["all"] ?? clause["any"])?.array ?? []
                return group.allSatisfy { valid($0, depth: depth + 1) }
            }
            return clauses.allSatisfy { valid($0, depth: 1) }
        case "Task", "taskTemplate", "event", "EventFields":
            for field in ["checklist", "reminders"] {
                let children = value[field]?.array ?? []
                if Set(children.compactMap { $0["id"]?.string }).count != children.count { return false }
            }
            for reminder in value["reminders"]?.array ?? [] {
                guard let anchor = reminder["anchor"]?.string, value["schedule"]?[anchor]?.string != nil else { return false }
            }
            if value["itemType"] == .string("note") && name == "Task" {
                return value["status"] == .string("open") && value["priority"] == .integer(0)
                    && value["progress"] == .integer(0) && value["checklist"] == .array([])
                    && value["schedule"]?["due"]?.string == nil && value["checklistMode"] == nil
            }
            return true
        default: return true
        }
    }

    func acceptsPayload(_ kind: String, _ value: WireValue) -> Bool {
        accepts("Kind", .string(kind)) && accepts(Self.payloadName(kind), value)
            && (try? value.encoded().count).map { $0 <= 65_536 } == true
    }

    // Patterns in the contract establish the ASCII separators and field widths.
    // Foundation Calendar has a historical cutover. The wire is proleptic Gregorian.
    private static func validDate(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        guard [10, 19, 20].contains(bytes.count) else { return false }
        func number(_ range: Range<Int>) -> Int {
            bytes[range].reduce(0) { $0 * 10 + Int($1) - 48 }
        }
        let year = number(0..<4), month = number(5..<7), day = number(8..<10)
        guard year > 0, (1...12).contains(month) else { return false }
        let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard (1...days[month - 1]).contains(day) else { return false }
        return bytes.count == 10 || (number(11..<13) < 24 && number(14..<16) < 60 && number(17..<19) < 60)
    }

    private static func validEmail(_ email: String) -> Bool {
        let parts = email.split(separator: "@")
        guard parts.count == 2, parts[0].count <= 64,
              !parts[0].split(separator: ".", omittingEmptySubsequences: false).contains("") else { return false }
        let labels = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        return labels.count >= 2 && labels.allSatisfy {
            (1...63).contains($0.count) && $0.first != "-" && $0.last != "-"
        }
    }

    /// Only the JSON Schema keywords used by the pinned definitions.
    private func matches(_ schema: WireValue, _ value: WireValue) -> Bool {
        if let ref = schema["$ref"]?.string?.split(separator: "/").last {
            return accepts(String(ref), value)
        }
        if let constant = schema["const"], value != constant { return false }
        if let choices = schema["enum"]?.array, !choices.contains(value) { return false }
        if let any = schema["anyOf"]?.array, !any.contains(where: { matches($0, value) }) { return false }
        if let one = schema["oneOf"]?.array, one.filter({ matches($0, value) }).count != 1 { return false }
        if let condition = schema["if"], let branch = schema[matches(condition, value) ? "then" : "else"],
           !matches(branch, value) { return false }

        switch schema["type"]?.string {
        case "null": return value == .null
        case "boolean": if case .bool = value { return true }; return false
        case "integer":
            guard let n = value.integer else { return false }
            return n >= schema["minimum"]?.integer ?? .min && n <= schema["maximum"]?.integer ?? .max
        case "string":
            guard let text = value.string, !text.utf8.contains(0) else { return false }
            let count = Int64(text.unicodeScalars.count)
            guard count >= schema["minLength"]?.integer ?? 0, count <= schema["maxLength"]?.integer ?? .max else { return false }
            if var pattern = schema["pattern"]?.string {
                if pattern.hasSuffix("$") { pattern = String(pattern.dropLast()) + "\\z" }
                return text.range(of: pattern, options: .regularExpression) != nil
            }
            return true
        case "array":
            guard let list = value.array, Int64(list.count) >= schema["minItems"]?.integer ?? 0,
                  Int64(list.count) <= schema["maxItems"]?.integer ?? .max else { return false }
            if schema["uniqueItems"] == .bool(true) {
                var seen = Set<Data>()
                for item in list {
                    guard let data = try? item.encoded(), seen.insert(data).inserted else { return false }
                }
            }
            guard let item = schema["items"] else { return true }
            return list.allSatisfy { matches(item, $0) }
        case "object": guard value.object != nil else { return false }
        case nil: break
        default: return false
        }
        if let object = value.object {
            for key in schema["required"]?.array ?? [] {
                guard let name = key.string, object[name] != nil else { return false }
            }
            for (name, field) in object {
                if let rule = schema["properties"]?[name] {
                    if !matches(rule, field) { return false }
                } else if schema["additionalProperties"] == .bool(false) { return false }
            }
        }
        return true
    }
}
