import Foundation

public enum ListCopyPolicy: Int, Sendable, CaseIterable {
    case incomplete, keep, reset
}

/// Build one copy from one effective snapshot. No view filtering, generated
/// occurrences or current selection participate in the stored hierarchy.
struct PersonalListCopy {
    struct Creation {
        let key: RecordKey
        let payload: WireValue
        var seriesSource: String?
    }

    let project: RecordKey
    private(set) var updates = [(AccountRecord, WireValue)]()
    private(set) var creations = [Creation]()

    static func name(_ original: String, excluding names: [String]) -> String {
        let occupied = Set(names.map { Data($0.utf8) })
        var number = 1
        while true {
            let suffix = number == 1 ? " Copy" : " Copy \(number)"
            var units = Array(original.utf16.prefix(256 - suffix.utf16.count))
            if let last = units.last, (0xd800...0xdbff).contains(last) { units.removeLast() }
            while let last = units.last, let scalar = UnicodeScalar(last), scalar.properties.isWhitespace { units.removeLast() }
            let candidate = String(decoding: units, as: UTF16.self) + suffix
            if !occupied.contains(Data(candidate.utf8)) { return candidate }
            number += 1
        }
    }

    init(_ original: AccountRecord, policy: ListCopyPolicy, snapshot: ReplicaSnapshot) throws {
        guard original.key.kind == "project", PersonalListMove.allows(original),
              let current = snapshot.records[original.key],
              try current.payload.encoded() == original.payload.encoded(),
              var list = current.payload.object, let base = list["name"]?.string else { throw ReplicaError.staleRecord }
        let rows = snapshot.records.values.filter { !$0.deleted && $0.key.scope == .personal }
        let lists = rows.filter { $0.key.kind == "project" }
        let peers = lists.filter {
            PersonalListMove.allows($0) && $0.payload["pinned"] == list["pinned"] && $0.payload["groupId"] == list["groupId"]
        }.sorted { ($0.rank ?? 0, $0.key.id) < ($1.rank ?? 0, $1.key.id) }
        guard let index = peers.firstIndex(where: { $0.key == original.key }) else { throw ReplicaError.staleRecord }
        func fresh(_ kind: String, id: String = UUID().uuidString.lowercased()) throws -> RecordKey {
            try RecordKey(profile: original.key.profile, scope: .personal, kind: kind, id: id)
        }
        let destination = try fresh("project")
        project = destination
        list["name"] = .string(Self.name(base, excluding: lists.compactMap { $0.payload["name"]?.string }))
        list["sortOrder"] = .string(String(PersonalListMove.placement(in: peers, at: index + 1, updating: &updates)))
        creations.append(Creation(key: destination, payload: .object(list)))

        let members = rows.filter { $0.projectID == current.key.id }
        var columns = [String: String]()
        for row in members where row.key.kind == "column" {
            let key = try fresh("column")
            columns[row.key.id] = key.id
            var fields = try Self.fields(row.payload)
            fields["projectId"] = .string(destination.id)
            creations.append(Creation(key: key, payload: .object(fields)))
        }

        let tasks = members.filter { $0.key.kind == "task" && $0.payload["lifecycle"] == .string("active") }
        let tree = try Self.parentFirst(tasks).filter { policy != .incomplete || $0.payload["status"] == .string("open") }
        let parents = Dictionary(uniqueKeysWithValues: tasks.compactMap { task in
            task.payload["parentId"]?.string.map { (task.key.id, $0) }
        })
        let keys = try Dictionary(uniqueKeysWithValues: tree.map { ($0.key.id, try fresh("task")) })
        let direct = rows.filter { $0.key.kind == "attachment" && $0.payload["commentId"] == .null }
        let attachments = Dictionary(grouping: direct) { $0.payload["taskId"]?.string }
        var files = [Creation]()
        func prepare(_ payload: WireValue, source: String, key: RecordKey) throws -> WireValue {
            var fields = try Self.fields(payload)
            fields["projectId"] = .string(destination.id)
            var parent = fields["parentId"]?.string
            while let id = parent, keys[id] == nil { parent = parents[id] }
            fields["parentId"] = parent.flatMap { keys[$0] }.map { .string($0.id) } ?? .null
            fields["columnId"] = fields["columnId"]?.string.flatMap { columns[$0] }.map(WireValue.string) ?? .null
            for field in ["reminders", "checklist"] {
                guard let entries = fields[field]?.array else { throw ReplicaError.staleRecord }
                fields[field] = .array(try entries.map { entry in
                    var item = try Self.fields(entry)
                    item["id"] = .string(UUID().uuidString.lowercased())
                    if field == "reminders" { item["snooze"] = nil }
                    else if policy == .reset { item["completed"] = .bool(false) }
                    return .object(item)
                })
            }
            if policy == .reset, fields["status"] != .string("open") {
                fields["status"] = .string("open")
                fields["completedAt"] = .null
                fields["progress"] = .integer(0)
            }
            for file in attachments[source] ?? [] where (file.payload["ownerKind"]?.string ?? "task") == key.kind {
                let copy = try fresh("attachment")
                var metadata = try Self.fields(file.payload)
                metadata["taskId"] = .string(key.id)
                files.append(Creation(key: copy, payload: .object(metadata)))
                // Entity IDs can also be words. Change only the explicit
                // attachment destination, leaving unrelated text intact.
                if let text = fields["content"]?.string {
                    fields["content"] = .string(text.replacingOccurrences(of: "](attachment:\(file.key.id))",
                        with: "](attachment:\(copy.id))", options: .literal))
                }
            }
            return .object(fields)
        }
        var copies = [String: WireValue]()
        for task in tree {
            guard let key = keys[task.key.id] else { throw ReplicaError.staleRecord }
            let copy = try prepare(task.payload, source: task.key.id, key: key)
            copies[task.key.id] = copy
            if copy["status"] != .string("open") {
                var open = try Self.fields(copy)
                open["status"] = .string("open")
                open["completedAt"] = .null
                creations.append(Creation(key: key, payload: .object(open)))
            }
            creations.append(Creation(key: key, payload: copy))
        }
        for series in members where series.key.kind == "series" && series.payload["finished"] == .bool(false)
            && series.payload["template"]?["lifecycle"] == .string("active") {
            let key = try fresh("series")
            var fields = try Self.fields(series.payload)
            fields["projectId"] = .string(destination.id)
            guard let template = fields["template"] else { throw ReplicaError.staleRecord }
            if let id = fields["linkedTaskId"]?.string {
                guard let copied = copies[id], let head = keys[id], let schedule = template["schedule"] else {
                    throw ReplicaError.staleRecord
                }
                var replacement = try Self.fields(copied)
                replacement["schedule"] = schedule
                fields["linkedTaskId"] = .string(head.id)
                fields["template"] = .object(replacement)
            } else {
                fields["template"] = try prepare(template, source: series.key.id, key: key)
            }
            creations.append(Creation(key: key, payload: .object(fields), seriesSource: series.key.id))
        }
        if let view = rows.first(where: { $0.key.kind == "viewSort" && $0.payload["view"] == .string("project")
            && $0.payload["targetId"] == .string(original.key.id) }) {
            var fields = try Self.fields(view.payload)
            fields["targetId"] = .string(destination.id)
            fields["manualOrder"] = .array((fields["manualOrder"]?.array ?? []).compactMap {
                $0.string.flatMap { keys[$0] }.map { .string($0.id) }
            })
            let key = try fresh("viewSort", id: digest("project/" + destination.id))
            creations.append(Creation(key: key, payload: .object(fields)))
        }
        creations.append(contentsOf: files)
    }

    private static func fields(_ value: WireValue) throws -> [String: WireValue] {
        guard let fields = value.object else { throw ReplicaError.staleRecord }
        return fields
    }

    private static func parentFirst(_ tasks: [AccountRecord]) throws -> [AccountRecord] {
        let ids = Set(tasks.map(\.key.id))
        func rank(_ row: AccountRecord) -> Int64 { row.payload["siblingOrder"]?.string.flatMap(Int64.init) ?? row.rank ?? 0 }
        let ordered = tasks.sorted { (rank($0), $0.key.id) < (rank($1), $1.key.id) }
        let children = Dictionary(grouping: ordered) { row -> String? in
            guard let id = row.payload["parentId"]?.string, ids.contains(id) else { return nil }
            return id
        }
        var pending = Array((children[nil] ?? []).reversed())
        var result = [AccountRecord]()
        while let row = pending.popLast() {
            result.append(row)
            if let nested = children[row.key.id] { pending.append(contentsOf: nested.reversed()) }
        }
        guard result.count == tasks.count else { throw ReplicaError.staleRecord }
        return result
    }
}

/// The copied file stays in the same account. Its server bytes must
/// already exist and match the original length before metadata is sent.
struct CopiedFile: Hashable, Sendable {
    let digest: String
    let length: Int64
    var path: String { "/v3/me/files/" + digest + "/progress" }

    init(_ payload: WireValue) throws {
        guard let digest = payload["sha256"]?.string, let length = payload["byteLength"]?.integer else {
            throw ReplicaError.incompatibleDatabase
        }
        self.digest = digest
        self.length = length
    }

    func ready(_ data: Data) throws -> Bool {
        let response = try WireValue.parse(data)
        let count = max(1, (length + 262_143) / 262_144)
        guard response.object?.count == 3, case let .bool(ready)? = response["ready"],
              let chunks = response["chunks"]?.array, chunks.count <= count,
              response["byteLength"] == .integer(length) || (!ready && response["byteLength"] == .null)
        else { throw ServerError.invalidResponse }
        return ready
    }
}
