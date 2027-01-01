import Foundation

/// The Normal editor stores each category once, in SavedFilterDraft.Fields order.
/// Unsupported predicates must never become an empty match-all query.
public struct PersonalFilterRule: Equatable, Sendable {
    public var words: String
    public var filters: AccountSearch.Filters

    public init(words: String = "", filters: AccountSearch.Filters = .init()) {
        self.words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        self.filters = filters.applied
    }

    private var keyword: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var empty: Bool { keyword.isEmpty && filters.isEmpty }
    var usesTeam: Bool { filters.project?.hasPrefix("shared/") == true || filters.assignee != nil }

    var clauses: [WireValue] {
        var result = [WireValue]()
        func add(_ key: String, _ value: String?) {
            if let value { result.append(.object([key: .string(value)])) }
        }
        if let id = filters.project, id.hasPrefix("shared/") {
            add("sharedListId", String(id.dropFirst(7)))
        } else { add("projectId", filters.project) }
        add("tagId", filters.tag)
        if filters.period == .custom {
            result.append(.object(["span": .object(["from": .string(filters.from), "to": .string(filters.through)])]))
        } else { add("datePreset", filters.period?.rawValue) }
        if let priority = filters.priority { result.append(.object(["priority": .integer(priority.rawValue)])) }
        add("assignee", filters.assignee)
        if !keyword.isEmpty { add("keyword", keyword) }
        add("itemType", filters.type?.rawValue)
        add("status", filters.status?.rawValue)
        return result
    }

    init?(_ payload: WireValue) {
        guard payload["match"] == .string("all"), payload["editorMode"] != .string("advanced"),
              let clauses = payload["conditions"]?.array, !clauses.isEmpty || payload["editorMode"] == .string("normal") else { return nil }
        var fields = AccountSearch.Filters()
        var keyword = ""
        for clause in clauses {
            guard let pair = clause.object?.first, clause.object?.count == 1 else { return nil }
            let text = pair.value.string
            switch pair.key {
            case "projectId": fields.project = text
            case "sharedListId": fields.project = text.map { "shared/" + $0 }
            case "tagId": fields.tag = text
            case "span":
                fields.period = .custom
                fields.from = pair.value["from"]?.string ?? ""
                fields.through = pair.value["to"]?.string ?? ""
            case "datePreset": fields.period = text.flatMap(AccountSearch.Filters.Period.init(rawValue:))
            case "priority": fields.priority = pair.value.integer.flatMap(CapturePriority.init(rawValue:))
            case "assignee": fields.assignee = text
            case "keyword": keyword = text ?? ""
            case "itemType": fields.type = text.flatMap(AccountSearch.Filters.Item.init(rawValue:))
            case "status": fields.status = text.flatMap(AccountSearch.Filters.Status.init(rawValue:))
            default: return nil
            }
        }
        self.init(words: keyword, filters: fields)
        guard fields.issue == nil, self.clauses.count == clauses.count else { return nil }
    }
}

public struct PersonalSavedFilter: Identifiable, Sendable {
    public var id: String { key.id }
    public let key: RecordKey
    public let name: String
    public let rule: PersonalFilterRule?

    public static func all(in workspace: AccountWorkspace) -> [Self] {
        guard workspace.state.schema == 3 else { return [] }
        return workspace.state.records.values.filter {
            $0.key.profile == workspace.profile && $0.key.scope == .personal && $0.key.kind == "savedFilter" && !$0.deleted
        }.sorted(by: PersonalTag.precedes).compactMap { record in
            guard let name = record.payload["name"]?.string else { return nil }
            return Self(key: record.key, name: name, rule: PersonalFilterRule(record.payload))
        }
    }
}

public struct PersonalFilterDraft: Sendable {
    public enum Issue: Error, Equatable { case empty, prefix, invalid, duplicate, reference }
    public let key: RecordKey
    public let session: UUID
    let generation: String
    public var name: String
    public var icon = ""
    public var rule: PersonalFilterRule
    private let names: [String]

    public init?(_ owner: AccountWorkspace, seed: PersonalFilterRule = .init()) {
        guard owner.supportsFilterEditor, owner.state.schema == 3, !owner.state.paused,
              !seed.usesTeam || owner.supportsTeamFilters, seed.filters.issue == nil,
              let key = try? RecordKey(profile: owner.profile, scope: .personal, kind: "savedFilter",
                                       id: UUID().uuidString.lowercased()) else { return nil }
        self.key = key
        generation = owner.state.generation
        session = owner.session
        names = PersonalSavedFilter.all(in: owner).map(\.name)
        rule = seed
        name = seed.words
        if let first = name.first, ListIconCatalog.shared?.icon(String(first)) != nil {
            icon = String(name.removeFirst())
        }
    }

    public var fullName: String { icon + name.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var issue: Issue? { check(names) }

    private func check(_ existing: [String]) -> Issue? {
        let value = fullName
        if value.isEmpty { return .empty }
        if value.unicodeScalars.first == "#" { return .prefix }
        guard value.utf16.count <= 64, value.rangeOfCharacter(from: CharacterSet(charactersIn: "\\/\":*?><|")) == nil,
              icon.isEmpty || ListIconCatalog.shared?.icon(icon) != nil,
              rule.filters.issue == nil else { return .invalid }
        return existing.contains(where: { $0.utf8.elementsEqual(value.utf8) }) ? .duplicate : nil
    }

    func change(in state: ReplicaSnapshot) throws -> WireValue {
        guard state.schema == 3, !state.paused, generation == state.generation, state.records[key] == nil else {
            throw ReplicaError.staleRecord
        }
        let live = state.records.values.filter { !$0.deleted && $0.key.profile == key.profile && $0.key.scope == .personal }
        if let issue = check(live.filter { $0.key.kind == "savedFilter" }.compactMap { $0.payload["name"]?.string }) {
            throw issue
        }
        if let id = rule.filters.project {
            let exists = id.hasPrefix("shared/") ? state.sharedReviews.contains { $0.project == id }
                : live.contains { $0.key.kind == "project" && $0.key.id == id }
            guard exists else { throw Issue.reference }
        }
        if let tag = rule.filters.tag, !live.contains(where: { $0.key.kind == "tag" && $0.key.id == tag }) { throw Issue.reference }
        if let person = rule.filters.assignee, UUID(uuidString: person) != nil,
           !state.sharedReviews.contains(where: { $0.members[person] != nil }) { throw Issue.reference }
        let payload = WireValue.object(["name": .string(fullName), "sortOrder": .string("0"), "editorMode": .string("normal"),
                                        "match": .string("all"), "conditions": .array(rule.clauses)])
        guard try Contract.load(3).acceptsPayload("savedFilter", payload) else { throw Issue.invalid }
        return payload
    }
}
