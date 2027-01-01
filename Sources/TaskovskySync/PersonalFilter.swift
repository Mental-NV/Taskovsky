import Foundation

/// A Normal filter joins different fields with AND. Within a field, two
/// or more choices form an ordered OR group. Keep the user's selection order.
public struct PersonalFilterRule: Equatable, Sendable {
    public enum Field: String, CaseIterable, Sendable {
        case lists, tags, dates, priority, assignee, keyword, type, status
    }

    public enum Choice: Hashable, Sendable {
        case folder(String), project(String), tag(String), tagged(Bool)
        case period(String), span(String, String), relative(Int?, Int?), due(String?)
        case priority(Int64), assignee(String), type(String), status(String)

        public var field: Field {
            switch self {
            case .folder, .project: .lists
            case .tag, .tagged: .tags
            case .period, .span, .relative, .due: .dates
            case .priority: .priority
            case .assignee: .assignee
            case .type: .type
            case .status: .status
            }
        }

        var wire: WireValue {
            func entry(_ key: String, _ text: String) -> WireValue { .object([key: .string(text)]) }
            func offset(_ number: Int?) -> WireValue { number.map { .integer(Int64($0)) } ?? .null }
            switch self {
            case .folder(let id): return entry("folderId", id)
            case .project(let id):
                return id.hasPrefix("shared/") ? entry("sharedListId", String(id.dropFirst(7))) : entry("projectId", id)
            case .tag(let id): return entry("tagId", id)
            case .tagged(let value): return entry("tagState", value ? "tagged" : "untagged")
            case .period(let value): return entry("datePreset", value)
            case .span(let first, let last): return .object(["span": .object(["from": .string(first), "to": .string(last)])])
            case .relative(let first, let last): return .object(["relativeSpan": .object(["from": offset(first), "to": offset(last)])])
            case .due(let value): return .object(["due": value.map(WireValue.string) ?? .null])
            case .priority(let value): return .object(["priority": .integer(value)])
            case .assignee(let person): return entry("assignee", person)
            case .type(let value): return entry("itemType", value)
            case .status(let value): return entry("status", value)
            }
        }

        init?(_ clause: WireValue) {
            guard let pair = clause.object?.first, clause.object?.count == 1 else { return nil }
            let value = pair.value
            switch pair.key {
            case "due": self = .due(value.string)
            case "relativeSpan": self = .relative(value["from"]?.integer.map(Int.init), value["to"]?.integer.map(Int.init))
            case "span":
                guard let from = value["from"]?.string, let to = value["to"]?.string else { return nil }
                self = .span(from, to)
            case "priority":
                guard let number = value.integer else { return nil }
                self = .priority(number)
            default:
                guard let text = value.string else { return nil }
                switch pair.key {
                case "folderId": self = .folder(text)
                case "projectId": self = .project(text)
                case "sharedListId": self = .project("shared/" + text)
                case "tagId": self = .tag(text)
                case "tagState": self = .tagged(text == "tagged")
                case "datePreset": self = .period(text)
                case "assignee": self = .assignee(text)
                case "itemType": self = .type(text)
                case "status": self = .status(text)
                default: return nil
                }
            }
            guard wire == clause else { return nil }
        }
    }

    private var expression: AdvancedFilter.Expression?
    public var advanced: AdvancedFilter? {
        didSet { expression = advanced?.expression }
    }
    public var words: String
    private var values = [Field: [Choice]]()
    private var legacyDates = false
    public subscript(field: Field) -> [Choice] {
        get { values[field] ?? [] }
        set {
            precondition(newValue.allSatisfy { $0.field == field })
            values[field] = newValue.isEmpty ? nil : newValue
        }
    }

    public init(words: String = "", filters: AccountSearch.Filters = .init()) {
        self.words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = filters.project { self[.lists] = [.project(id)] }
        if let tag = filters.tag { self[.tags] = [.tag(tag)] }
        if let period = filters.period {
            self[.dates] = [period == .custom ? .span(filters.from, filters.through) : .period(period.rawValue)]
        }
        if let priority = filters.priority { self[.priority] = [.priority(priority.rawValue)] }
        if let person = filters.assignee { self[.assignee] = [.assignee(person)] }
        if let type = filters.type { self[.type] = [.type(type.rawValue)] }
        if let status = filters.status { self[.status] = [.status(status.rawValue)] }
    }

    private var keyword: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var empty: Bool { advanced == nil && keyword.isEmpty && values.isEmpty }
    fileprivate var choices: [Choice] {
        advanced?.cards.compactMap { $0 }.flatMap(\.choices) ?? values.values.flatMap { $0 }
    }
    public func makeCards() -> AdvancedFilter {
        advanced ?? AdvancedFilter(terms: clauses.compactMap(AdvancedFilter.Expression.init))
    }
    var usesTeam: Bool {
        choices.contains {
            if case .project(let id) = $0 { return id.hasPrefix("shared/") }
            return $0.field == .assignee
        }
    }
    public var exceedsLimit: Bool {
        if let advanced { return advanced.issue == .limit }
        return values.values.reduce(keyword.isEmpty ? 0 : 1) { $0 + $1.count + ($1.count > 1 ? 1 : 0) } > 32
    }
    public var invalidDates: Bool {
        choices.contains {
            switch $0 {
            case .span(let first, let last):
                guard let a = AccountDay(first), let b = AccountDay(last) else { return true }
                return a > b
            case .relative(let a, let b): return (a ?? -30) < -30 || (b ?? 30) > 30 || (a ?? -30) > (b ?? 30)
            default: return false
            }
        }
    }

    var clauses: [WireValue] {
        if let advanced { return advanced.query?.terms.map(\.wire) ?? [] }
        return Field.allCases.compactMap { field in
            if field == .keyword { return keyword.isEmpty ? nil : .object(["keyword": .string(keyword)]) }
            let group = self[field].map(\.wire)
            return group.count > 1 ? .object(["any": .array(group)]) : group.first
        }
    }

    init?(_ payload: WireValue) {
        guard let raw = payload["match"]?.string, let op = AdvancedFilter.Logic(rawValue: raw),
              let clauses = payload["conditions"]?.array, !clauses.isEmpty || payload["editorMode"] == .string("normal") else { return nil }
        let normal = op == .all ? Self(normal: clauses) : nil
        self = normal ?? Self()
        if normal == nil || payload["editorMode"] == .string("advanced") {
            let terms = clauses.compactMap(AdvancedFilter.Expression.init)
            guard terms.count == clauses.count else { return nil }
            advanced = AdvancedFilter(terms: terms, match: op)
            expression = advanced?.expression
            guard expression != nil, !invalidDates else { return nil }
        }
        legacyDates = payload["editorMode"] == nil
    }

    private init?(normal clauses: [WireValue]) {
        self.init()
        for clause in clauses {
            if let words = clause["keyword"]?.string {
                guard self.words.isEmpty, clause.object?.count == 1, !words.isEmpty else { return nil }
                self.words = words
                continue
            }
            let group = clause["any"]?.array ?? [clause]
            let decoded = group.compactMap(Choice.init)
            guard clause.object?.count == 1, let field = decoded.first?.field, self[field].isEmpty,
                  decoded.count == group.count, decoded.allSatisfy({ $0.field == field }) else { return nil }
            self[field] = decoded
        }
        guard !invalidDates, !exceedsLimit else { return nil }
    }

    func matches(_ hit: AccountSearch.Hit, text: String, folder: String?, recurring: Bool, clock: AccountClock,
                 today: AccountDay, firstWeekday: Int) -> Bool {
        let row = hit.record, payload = row.payload
        let schedule = expression == nil && self[.dates].isEmpty ? nil : row.schedule(clock: clock)
        func test(_ value: Choice) -> Bool {
            switch value {
            case .project(let id): return id == hit.project
            case .folder(let id): return id == folder
            case .tag(let id): return payload["tagIds"]?.array?.contains(.string(id)) == true
            case .tagged(let yes): return (payload["tagIds"]?.array?.isEmpty == false) == yes
            case .type(let type): return (payload["itemType"]?.string ?? "task") == type
            case .priority(let priority): return payload["priority"]?.integer == priority
            case .status(let status): return payload["status"]?.string == status
            case .assignee(let person):
                var filter = AccountSearch.Filters()
                filter.assignee = person
                return filter.matches(hit, range: nil, clock: clock)
            case .due(let date):
                let zone = payload["schedule"]?["timeZone"]?.string.flatMap(TimeZone.init(identifier:)) ?? clock.zone
                return row.schedule(clock: AccountClock(zone: zone))?.due?.day.value == date
            case .period("undated"): return payload["schedule"] == .null
            case .period("recurring"): return recurring
            default: break
            }
            guard let schedule else { return false }
            let start = schedule.start.day
            let end = legacyDates ? schedule.listDate.day : schedule.lastDay
            switch value {
            case .relative(let from, let to):
                return (from.map { today.days(until: end) >= $0 } ?? true) && (to.map { today.days(until: start) <= $0 } ?? true)
            case .span(let from, let to): return start.value <= to && end.value >= from
            case .period("overdue"): return end < today
            case .period("later"): return today.days(until: end) >= 2
            case .period("nextMonth"):
                guard today.components.year != 9999 || today.components.month != 12 else { return false }
                guard let first = today.adding(days: 1 - today.components.day)?.nextMonth else { return false }
                return end >= first && (start < first || start.components.month == first.components.month && start.components.year == first.components.year)
            case .period(let name):
                var filter = AccountSearch.Filters()
                filter.period = AccountSearch.Filters.Period(rawValue: name)
                guard let range = filter.range(today: today, firstWeekday: firstWeekday) else { return false }
                return start <= range.upperBound && end >= range.lowerBound
            default: return false
            }
        }
        if advanced != nil {
            guard let expression else { return false }
            return expression.matches(choice: test) { AccountSearch.matchRank(text, words: $0) != nil }
        }
        return values.values.allSatisfy { $0.contains(where: test) }
            && (keyword.isEmpty || AccountSearch.matchRank(text, words: keyword) != nil)
    }
}

public struct PersonalSavedFilter: Identifiable, Sendable {
    public var id: String { key.id }
    public let key: RecordKey
    public let name: String
    public let rule: PersonalFilterRule?
    fileprivate let source: AccountRecord

    public static func all(in workspace: AccountWorkspace) -> [Self] {
        guard workspace.state.schema == 3 else { return [] }
        return workspace.state.records.values.filter {
            $0.key.profile == workspace.profile && $0.key.scope == .personal && $0.key.kind == "savedFilter" && !$0.deleted
        }.sorted(by: PersonalTag.precedes).compactMap { record in
            guard let name = record.payload["name"]?.string else { return nil }
            return Self(key: record.key, name: name, rule: PersonalFilterRule(record.payload), source: record)
        }
    }
}

/// Delete the definition that was presented for confirmation. A changed
/// rule needs a new confirmation even when the display name is unchanged.
public struct PersonalFilterRemoval: Sendable {
    public let item: PersonalSavedFilter
    public let session: UUID
    let generation: String

    public init?(_ item: PersonalSavedFilter, in owner: AccountWorkspace) {
        self.item = item
        session = owner.session
        generation = owner.state.generation
        guard isCurrent(in: owner) else { return nil }
    }

    public func isCurrent(in owner: AccountWorkspace) -> Bool {
        session == owner.session && item.key.profile == owner.profile && owner.supportsFilterEditor
            && current(in: owner.state) != nil
    }

    func current(in state: ReplicaSnapshot) -> AccountRecord? {
        guard state.schema == 3, !state.paused, generation == state.generation,
              item.key.scope == .personal, item.key.kind == "savedFilter",
              let row = state.records[item.key], !row.deleted,
              (try? row.payload.encoded() == item.source.payload.encoded()) == true else { return nil }
        return row
    }
}

public struct PersonalFilterDraft: Sendable {
    public enum Issue: Error, Equatable { case empty, prefix, invalid, duplicate, reference }
    public let key: RecordKey
    public let original: AccountRecord?
    public let session: UUID
    let generation: String
    public var name: String
    public var icon = ""
    public var rule: PersonalFilterRule
    private let names: [String]

    public init?(_ owner: AccountWorkspace, seed: PersonalFilterRule = .init(), editing: PersonalSavedFilter? = nil) {
        if let editing {
            guard editing.key.profile == owner.profile, let record = owner.state.records[editing.key], !record.deleted,
                  let old = PersonalFilterRule(record.payload) else { return nil }
            original = record
            rule = old
        } else {
            original = nil
            rule = seed
        }
        guard owner.supportsFilterEditor, owner.state.schema == 3, !owner.state.paused,
              !rule.usesTeam || owner.supportsTeamFilters, !rule.invalidDates, !rule.exceedsLimit,
              let key = try? RecordKey(profile: owner.profile, scope: .personal, kind: "savedFilter",
                                       id: UUID().uuidString.lowercased()) else { return nil }
        self.key = editing?.key ?? key
        generation = owner.state.generation
        session = owner.session
        names = PersonalSavedFilter.all(in: owner).filter { $0.key != editing?.key }.map(\.name)
        name = original?.payload["name"]?.string ?? seed.words
        if let first = name.first, ListIconCatalog.shared?.icon(String(first)) != nil {
            icon = String(name.removeFirst())
        }
    }

    public var fullName: String { icon + name.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var issue: Issue? { check(names) }

    private func check(_ existing: [String]) -> Issue? {
        if rule.invalidDates || rule.exceedsLimit || rule.advanced?.issue != nil { return .invalid }
        let value = fullName
        if original?.payload["name"]?.string?.utf8.elementsEqual(value.utf8) == true { return nil }
        if value.isEmpty { return .empty }
        if value.unicodeScalars.first == "#" { return .prefix }
        guard value.utf16.count <= 64, value.rangeOfCharacter(from: CharacterSet(charactersIn: "\\/\":*?><|")) == nil,
              icon.isEmpty || ListIconCatalog.shared?.icon(icon) != nil else { return .invalid }
        return existing.contains(where: { $0.utf8.elementsEqual(value.utf8) }) ? .duplicate : nil
    }

    func change(in state: ReplicaSnapshot) throws -> WireValue {
        guard state.schema == 3, !state.paused, generation == state.generation, original != nil || state.records[key] == nil else {
            throw ReplicaError.staleRecord
        }
        let live = state.records.values.filter { !$0.deleted && $0.key.profile == key.profile && $0.key.scope == .personal }
        if let issue = check(live.filter { $0.key.kind == "savedFilter" && $0.key != key }.compactMap { $0.payload["name"]?.string }) {
            throw issue
        }
        let kept = Set(original.flatMap { PersonalFilterRule($0.payload) }?.choices ?? [])
        for value in rule.choices where !kept.contains(value) {
            let exists: Bool
            switch value {
            case .project(let id) where id.hasPrefix("shared/"):
                exists = state.sharedReviews.contains { $0.project == id }
            case .project(let id): exists = live.contains { $0.key.kind == "project" && $0.key.id == id }
            case .folder(let id): exists = live.contains { $0.key.kind == "listGroup" && $0.key.id == id }
            case .tag(let id): exists = live.contains { $0.key.kind == "tag" && $0.key.id == id }
            case .assignee(let id) where UUID(uuidString: id) != nil:
                exists = state.sharedReviews.contains { $0.members[id] != nil }
            default: continue
            }
            guard exists else { throw Issue.reference }
        }
        return try proposedPayload()
    }

    func proposedPayload() throws -> WireValue {
        if let issue { throw issue }
        let payload = WireValue.object([
            "name": .string(fullName), "sortOrder": original?.payload["sortOrder"] ?? .string("0"),
            "editorMode": .string(rule.advanced == nil ? "normal" : "advanced"),
            "match": .string(rule.advanced?.query?.match.rawValue ?? "all"), "conditions": .array(rule.clauses)
        ])
        guard try Contract.load(3).acceptsPayload("savedFilter", payload) else { throw Issue.invalid }
        return payload
    }
}
