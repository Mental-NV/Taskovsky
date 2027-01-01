import Foundation

/// One quadrant edit begins with a particular rule set. Keep its level even
/// when the card is not at that level's default position in the grid.
public struct PersonalMatrixEdit: Sendable {
    public enum Issue: Error, Equatable, Sendable { case empty, invalid, reference, options }
    public enum Day: String, CaseIterable, Sendable {
        case undated, overdue, recurring, today, tomorrow, thisWeek, nextWeek, thisMonth, nextMonth, later

        var basic: Bool {
            switch self {
            case .overdue, .today, .tomorrow, .later, .undated: true
            default: false
            }
        }
    }

    public struct Span: Equatable, Sendable {
        public var from, to: Int?
        public init(from: Int? = 0, to: Int? = 7) {
            self.from = from
            self.to = to
        }

        public mutating func start(_ value: Int?) {
            from = value
            if let value, let to, to < value { self.to = value }
        }

        var payload: WireValue {
            .object(["from": from.map { .integer(Int64($0)) } ?? .null,
                     "to": to.map { .integer(Int64($0)) } ?? .null])
        }
    }

    public let rules: PersonalMatrixRules
    public let level: Int
    public let defaultName: String
    public var name, emoji: String
    public var priorities: [Int64]
    public var dates: [Day]
    public var projects, folders, tags, types: [String]
    public var tagged, untagged: Bool
    public var span: Span?

    public init?(rules: PersonalMatrixRules, level: Int, defaultName: String) {
        guard rules.schema >= 2, (1...4).contains(level),
              let rule = rules.quadrants.first(where: { $0["level"] == .integer(Int64(level)) }),
              let stored = rule["name"]?.string, let emoji = rule["emoji"]?.string else { return nil }
        self.rules = rules
        self.level = level
        self.defaultName = defaultName
        name = stored.isEmpty ? defaultName : stored
        self.emoji = emoji
        priorities = rule["priority"]?.array?.compactMap(\.integer) ?? []
        let scope = rule["scope"]
        func strings(_ key: String) -> [String] { scope?[key]?.array?.compactMap(\.string) ?? [] }
        projects = strings("projectIds")
        folders = strings("folderIds")
        tags = strings("tagIds")
        types = strings("types")
        tagged = scope?["tagged"] == .bool(true)
        untagged = scope?["untagged"] == .bool(true)
        dates = ((rule["dates"]?.array?.compactMap(\.string) ?? []) + strings("datePresets")).compactMap(Day.init)
        if let range = scope?["dateSpan"] {
            span = Span(from: range["from"]?.integer.map(Int.init), to: range["to"]?.integer.map(Int.init))
        }
    }

    public var availableDates: [Day] { Day.allCases.filter { $0.basic || rules.filtersEnabled } }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var nameIssue: Issue? {
        let combined = emoji + trimmed
        if combined.isEmpty { return .empty }
        let forbidden = CharacterSet(charactersIn: "\\/\":*?<>|")
        return combined.utf16.count > 64 || combined.rangeOfCharacter(from: forbidden) != nil ? .invalid : nil
    }

    private var hasScope: Bool {
        !projects.isEmpty || !folders.isEmpty || !tags.isEmpty || !types.isEmpty || tagged || untagged ||
            dates.contains(where: { !$0.basic }) || span != nil
    }

    private var defaults: [Int64] { [PersonalMatrixRules.priorities[level - 1]] }

    public var canRestore: Bool {
        !(emoji + trimmed).utf8.elementsEqual(defaultName.utf8) || priorities != defaults || !dates.isEmpty || hasScope
    }

    public mutating func restore() {
        name = defaultName
        emoji = ""
        priorities = defaults
        dates = []
        projects = []
        folders = []
        tags = []
        types = []
        tagged = false
        untagged = false
        span = nil
    }

    public mutating func togglePriority(_ value: Int64?) {
        Self.toggle(value, in: &priorities, options: PersonalMatrixRules.priorities)
    }

    public mutating func toggleType(_ value: String?) {
        guard rules.filtersEnabled else { return }
        Self.toggle(value, in: &types, options: ["task", "note"])
    }

    private static func toggle<T: Equatable>(_ value: T?, in values: inout [T], options: [T]) {
        guard let value else { values = []; return }
        guard options.contains(value) else { return }
        if let index = values.firstIndex(of: value) { values.remove(at: index) }
        else if values.count + 1 == options.count { values = [] }
        else { values.append(value) }
    }

    func replacing(in current: PersonalMatrixRules) throws -> WireValue {
        guard current.session == rules.session, current.generation == rules.generation, current.key == rules.key,
              current.schema == rules.schema, current.filtersEnabled == rules.filtersEnabled,
              try current.original?.encoded() == rules.original?.encoded() else { throw ReplicaError.staleRequest }
        if let nameIssue { throw nameIssue }
        var cards = current.quadrants
        guard let index = cards.firstIndex(where: { $0["level"] == .integer(Int64(level)) }),
              var rule = cards[index].object else { throw ReplicaError.staleRecord }
        func array(_ values: [String]) -> WireValue { .array(values.map(WireValue.string)) }
        rule["name"] = .string(trimmed.utf8.elementsEqual(defaultName.utf8) ? "" : trimmed)
        rule["emoji"] = .string(emoji)
        rule["priority"] = .array(priorities.map(WireValue.integer))
        rule["dates"] = array(dates.filter(\.basic).map(\.rawValue))
        if hasScope || rule["scope"] != nil {
            guard current.filtersEnabled else { throw Issue.options }
            var scope: [String: WireValue] = [
                "projectIds": array(projects), "folderIds": array(folders), "tagIds": array(tags),
                "types": array(types), "tagged": .bool(tagged), "untagged": .bool(untagged)
            ]
            let presets = dates.filter { !$0.basic }
            if !presets.isEmpty { scope["datePresets"] = array(presets.map(\.rawValue)) }
            scope["dateSpan"] = span?.payload
            rule["scope"] = .object(scope)
        }
        cards[index] = .object(rule)
        return .array(cards)
    }
}

extension PersonalMatrixRules {
    /// Core and the service reject newly missing links. A historical missing
    /// link can still be left untouched or removed by its owner.
    func checkReferences(_ replacement: WireValue, in snapshot: ReplicaSnapshot) throws {
        func references(_ cards: [WireValue]) throws -> Set<RecordKey> {
            var keys = Set<RecordKey>()
            for card in cards {
                guard let scope = card["scope"] else { continue }
                for (field, kind) in [("projectIds", "project"), ("folderIds", "listGroup"), ("tagIds", "tag")] {
                    for id in scope[field]?.array?.compactMap(\.string) ?? [] {
                        keys.insert(try RecordKey(profile: key.profile, scope: .personal, kind: kind, id: id))
                    }
                }
            }
            return keys
        }
        let added = try references(replacement["quadrants"]?.array ?? []).subtracting(references(quadrants))
        guard added.allSatisfy({ snapshot.records[$0]?.deleted == false }) else { throw PersonalMatrixEdit.Issue.reference }
    }
}

/// Order choices like MatrixWorkspace, including missing references from
/// this quadrant. A folder check never changes an explicit list check.
public struct PersonalMatrixChoices: Sendable {
    public enum Field: String, Sendable, CaseIterable { case lists, tags, dates }
    public enum Kind: String, Sendable { case project, folder, tag, tags, date }
    public struct Choice: Sendable, Identifiable {
        public let kind: Kind
        public let key: String
        public let record: AccountRecord?
        public var name: String? { record?.payload["name"]?.string }
        public let folder: String?
        public var id: String { kind.rawValue + "-" + key }
        init(_ kind: Kind, _ key: String, _ record: AccountRecord? = nil, folder: String? = nil) {
            self.kind = kind
            self.key = key
            self.record = record
            self.folder = folder
        }
    }
    public let lists, tags: [Choice]

    public init(_ owner: AccountWorkspace, draft: PersonalMatrixEdit) {
        let records = owner.state.records.values.filter { !$0.deleted && $0.key.scope == .personal }
        func rows(_ kind: String) -> [AccountRecord] {
            records.filter { $0.key.kind == kind }.sorted(by: PersonalTag.precedes)
        }
        func options(_ records: [AccountRecord], _ kind: Kind, _ selected: [String]) -> [Choice] {
            let live = Set(records.map(\.key.id))
            return records.map { Choice(kind, $0.key.id, $0) } +
                selected.filter { !live.contains($0) }.map { Choice(kind, $0) }
        }
        let folders = options(rows("listGroup"), .folder, draft.folders)
        let grouped = Set(folders.map(\.key))
        let projects = rows("project").filter { $0.payload["archived"] != .bool(true) }
        let ids = Set(projects.map(\.key.id))
        let children = Dictionary(grouping: projects) { $0.payload["groupId"]?.string ?? "" }
        var result = projects.filter { !grouped.contains($0.payload["groupId"]?.string ?? "") }
            .map { Choice(.project, $0.key.id, $0) }
        for folder in folders {
            result.append(folder)
            for row in children[folder.key] ?? [] {
                result.append(Choice(.project, row.key.id, row, folder: folder.key))
            }
        }
        lists = result + draft.projects.filter { !ids.contains($0) }.map { Choice(.project, $0) }
        tags = options(rows("tag"), .tag, draft.tags)
    }

    public struct Selection: Sendable {
        public let field: Field
        public let choices: [Choice]
        public private(set) var selected: Set<String>
        public var duration: Bool
        public var offsets: PersonalMatrixEdit.Span
        public var all: Bool { selected.isEmpty && !duration }

        public init(_ field: Field, draft: PersonalMatrixEdit, options: PersonalMatrixChoices) {
            self.field = field
            switch field {
            case .lists: choices = options.lists
            case .tags: choices = [Choice(.tags, "tagged"), Choice(.tags, "untagged")] + options.tags
            case .dates: choices = draft.availableDates.map { Choice(.date, $0.rawValue) }
            }
            duration = field == .dates && draft.span != nil
            offsets = draft.span ?? .init()
            selected = Set(choices.filter { item in
                switch item.kind {
                case .project: draft.projects.contains(item.key)
                case .folder: draft.folders.contains(item.key)
                case .tag: draft.tags.contains(item.key)
                case .tags: item.key == "tagged" ? draft.tagged : draft.untagged
                case .date: draft.dates.contains { $0.rawValue == item.key }
                }
            }.map(\.id))
        }

        public mutating func clear() {
            selected.removeAll()
            duration = false
        }

        public mutating func set(_ item: Choice, _ enabled: Bool) {
            if enabled { selected.insert(item.id) } else { selected.remove(item.id) }
        }

        public func apply(to draft: inout PersonalMatrixEdit) {
            func keys(_ kind: Kind) -> [String] {
                choices.filter { $0.kind == kind && selected.contains($0.id) }.map(\.key)
            }
            switch field {
            case .lists where draft.rules.filtersEnabled:
                draft.projects = keys(.project)
                draft.folders = keys(.folder)
            case .tags where draft.rules.filtersEnabled:
                draft.tags = keys(.tag)
                draft.tagged = keys(.tags).contains("tagged")
                draft.untagged = keys(.tags).contains("untagged")
            case .dates:
                draft.dates = keys(.date).compactMap(PersonalMatrixEdit.Day.init)
                draft.span = duration && draft.rules.filtersEnabled ? offsets : nil
            default: break
            }
        }
    }
}
