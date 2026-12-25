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
    public let group: PersonalListOrder.Group
    public var showsSections: Bool { group != .none }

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
            guard fields["view"] == .string(route.name), fields["targetId"] == .null,
                  let grouping = fields["groupBy"]?.string.flatMap(PersonalListOrder.Group.init),
                  Self.groups(for: route).contains(grouping), let code = fields["orderBy"]?.string,
                  let selected = Sort(rawValue: code), selected != .project || supportsLists else { return nil }
            sort = selected
            group = grouping
        } else {
            sort = .standard
            group = .none
        }
        descending = image?.payload["direction"] == .string("descending")
    }

    static func groups(for route: PersonalSmartRoute) -> [PersonalListOrder.Group] {
        guard case .tasks(let view) = route, view != .assigned else { return [.none] }
        return [.none, .priority, .due]
    }

    public func headings(_ rows: [PersonalLists.Row]) -> [PersonalListOrder.Heading] {
        guard group != .none else { return [] }
        let grouped = Dictionary(grouping: rows) { group.fieldSection(of: $0.record) }
        return grouped.compactMap { key, rows in
            key.map { PersonalListOrder.Heading(id: $0, name: "", rows: rows) }
        }.sorted { ($0.id.fieldSortKey ?? "") < ($1.id.fieldSortKey ?? "") }
    }

    func ordered(_ rows: [PersonalLists.Row], projects: [String: AccountRecord], tags: [String: String]) -> [PersonalLists.Row] {
        let sorted = Self.ordered(rows, projects: projects, tags: tags, sort: sort, original: original, today: route == .tasks(.today))
        return group == .none ? sorted : headings(sorted).flatMap(\.rows)
    }

    static func ordered(_ rows: [PersonalLists.Row], projects: [String: AccountRecord], tags: [String: String],
                        sort: Sort, original: AccountRecord?, today: Bool = false) -> [PersonalLists.Row] {
        guard sort != .standard else { return rows }
        let project = original?.payload["view"] == .string("project")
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
            case .manual: return ranks[item.key.searchID] ?? (project ? item.siblingRank : item.rank)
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
            if project, sort == .title, a.row.record.siblingRank != b.row.record.siblingRank {
                return a.row.record.siblingRank < b.row.record.siblingRank
            }
            if today, sort == .due, let left = a.row.record.rank,
               let right = b.row.record.rank, left != right { return left < right }
            return a.row.id.utf16.lexicographicallyPrecedes(b.row.id.utf16)
        }.map(\.row)
    }
}
