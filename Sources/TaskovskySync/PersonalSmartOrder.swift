import Foundation

/// A smart route has no targetId. Its viewSort identity must never depend
/// on the project selected before opening it.
public enum PersonalSmartRoute: Hashable, Codable, Sendable {
    case tasks(PersonalSmartView)
    case closed(ClosedTaskView)

    public var name: String {
        switch self {
        case .tasks(let route): route.rawValue
        case .closed(let route): route.rawValue
        }
    }

    public static let routes = PersonalSmartView.allCases.map(Self.tasks)
        + [Self.closed(.completed), .closed(.abandoned), .closed(.trash)]

    func key(_ profile: ProfileID) throws -> RecordKey {
        try RecordKey(profile: profile, scope: .personal, kind: "viewSort", id: digest(name + "/"))
    }
}

public struct PersonalSmartOrder: Sendable {
    public enum Sort: String, CaseIterable, Sendable {
        case standard = "default", manual, title, due, priority, tag, project
    }
    public enum Issue: Error, Equatable { case tooManyRows }

    public let route: PersonalSmartRoute
    public let sort: Sort
    public let descending: Bool
    public let supportsLists: Bool
    let generation: String
    let key: RecordKey
    let original: AccountRecord?

    init?(_ route: PersonalSmartRoute, in owner: AccountWorkspace) {
        guard owner.state.schema == 3, let key = try? route.key(owner.profile) else { return nil }
        if route == .tasks(.assigned), !owner.supportsTeamFilters || !owner.supportsSmartRanks { return nil }
        self.key = key
        self.route = route
        generation = owner.state.generation
        supportsLists = owner.supportsListPresentation
        let image = owner.state.records[key]
        original = image
        if let fields = image?.payload, fields != .null {
            // Non-flat presentations need their own grouping and fold rules.
            guard fields["view"] == .string(route.name), fields["targetId"] == .null,
                  fields["groupBy"] == .string("none"), let code = fields["orderBy"]?.string,
                  let selected = Sort(rawValue: code), selected != .project || supportsLists else { return nil }
            sort = selected
        } else { sort = .standard }
        descending = image?.payload["direction"] == .string("descending")
    }

    func ordered(_ rows: [PersonalLists.Row], projects: [String: AccountRecord], tags: [String: String]) -> [PersonalLists.Row] {
        Self.ordered(rows, projects: projects, tags: tags, sort: sort, original: original, today: route == .tasks(.today))
    }

    static func ordered(_ rows: [PersonalLists.Row], projects: [String: AccountRecord], tags: [String: String],
                        sort: Sort, original: AccountRecord?, today: Bool = false) -> [PersonalLists.Row] {
        guard sort != .standard else { return rows }
        let descending = original?.payload["direction"] == .string("descending")
        let manual = original?.payload["manualOrder"]?.array?.compactMap(\.string) ?? []
        let ranks = Dictionary(manual.enumerated().map { ($1, Int64($0)) }, uniquingKeysWith: min)
        func text(_ item: AccountRecord) -> String? {
            switch sort {
            case .project: return item.projectID.flatMap { projects[$0]?.payload["name"]?.string } ?? ""
            case .tag:
                guard item.key.scope == .personal else { return nil }
                return item.payload["tagIds"]?.array?.compactMap { $0.string.flatMap { tags[$0] } }
                    .min { $0.utf16.lexicographicallyPrecedes($1.utf16) }
            case .title: return item.title
            default: return nil
            }
        }
        func number(_ item: AccountRecord) -> Int64? {
            switch sort {
            case .manual: return ranks[item.key.searchID] ?? item.rank
            case .priority: return item.payload["priority"]?.integer
            case .due:
                guard let fields = item.payload["schedule"], let mode = fields["mode"]?.string,
                      let value = fields["due"]?.string ?? fields["start"]?.string else { return nil }
                let zone = fields["timeZone"]?.string.flatMap(TimeZone.init(identifier:)) ?? .current
                return Int64(AccountClock(zone: zone).wallSeconds(value, mode: mode))
            default: return nil
            }
        }
        let decorated = rows.map { row in
            (row: row, value: number(row.record), name: sort == .project && row.joinedList != nil ? row.joinedList : text(row.record))
        }
        return decorated.sorted { a, b in
            if sort == .manual, (ranks[a.row.id] == nil) != (ranks[b.row.id] == nil) {
                return ranks[a.row.id] != nil
            }
            if (a.name == nil) != (b.name == nil) { return b.name == nil }
            if let left = a.name, let right = b.name, !left.utf8.elementsEqual(right.utf8) {
                return left.utf16.lexicographicallyPrecedes(right.utf16) != descending
            }
            if (a.value == nil) != (b.value == nil) { return b.value == nil }
            if let left = a.value, let right = b.value, left != right { return (left < right) != descending }
            if today, sort == .due, let left = a.row.record.rank,
               let right = b.row.record.rank, left != right { return left < right }
            return a.row.id.utf16.lexicographicallyPrecedes(b.row.id.utf16)
        }.map(\.row)
    }

    public struct Draft: Sendable {
        public let order: PersonalSmartOrder
        public var sort: Sort { didSet { if sort == .standard { descending = false } } }
        public var descending: Bool
        public private(set) var rows: [PersonalLists.Row]
        private var moved = false
        private var cleared = false

        public init(_ order: PersonalSmartOrder, rows: [PersonalLists.Row]) {
            self.order = order
            self.rows = rows
            sort = order.sort
            descending = order.descending
        }

        public mutating func move(_ id: String, up: Bool) {
            guard let from = rows.firstIndex(where: { $0.id == id }) else { return }
            let to = up ? from - 1 : from + 1
            guard rows.indices.contains(to) else { return }
            rows.swapAt(from, to)
            moved = true
            sort = .manual
            descending = false
        }

        public mutating func reset() {
            sort = .standard
            moved = false
            cleared = true
        }

        func change(in state: ReplicaSnapshot) throws -> WireValue? {
            let current = state.records[order.key]
            guard state.schema == 3, !state.paused, state.generation == order.generation,
                  current?.version == order.original?.version,
                  try current?.payload.encoded() == order.original?.payload.encoded(),
                  sort != .project || order.supportsLists else { throw ReplicaError.staleRecord }
            var fields = current?.payload.object ?? [
                "view": .string(order.route.name), "targetId": .null, "groupBy": .string("none"), "manualOrder": .array([])
            ]
            if cleared { fields["manualOrder"] = .array([]) }
            if moved {
                let ids = rows.map(\.id)
                let visible = Set(ids)
                guard visible.count == ids.count else { throw ReplicaError.staleRecord }
                let source = order.route == .tasks(.assigned) ? state.assignedRows(order.key.profile).map(\.record) : state.planningRecords
                let active = Dictionary(uniqueKeysWithValues: source.map { ($0.key, $0) })
                for row in rows {
                    let record = row.record
                    guard record.key.profile == order.key.profile,
                          let latest = active[record.key], latest.version == record.version,
                          try latest.payload.encoded() == record.payload.encoded() else { throw ReplicaError.staleRecord }
                }
                let old = fields["manualOrder"]?.array?.compactMap(\.string) ?? []
                // Keep hidden IDs in their slots. Replace only visible slots
                // and append visible tasks that had no saved position.
                var remaining = ids[...]
                var combined = old.map { visible.contains($0) ? remaining.removeFirst() : $0 }
                combined.append(contentsOf: remaining)
                guard combined.count <= 1024 else { throw Issue.tooManyRows }
                fields["manualOrder"] = .array(combined.map(WireValue.string))
            }
            fields["orderBy"] = .string(sort.rawValue)
            fields["direction"] = .string(sort != .standard && descending ? "descending" : "ascending")
            if current?.payload.object == nil && sort == .standard && !moved { return nil }
            let result = WireValue.object(fields)
            return result == current?.payload ? nil : result
        }
    }
}
