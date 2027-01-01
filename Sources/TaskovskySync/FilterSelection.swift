import Foundation

/// Ordered choices for in-scope accounts. Labels for system rows belong to
/// the caller, since the same selection logic is independent of locale.
public struct FilterChoices: Sendable, Equatable {
    public typealias Choice = PersonalFilterRule.Choice
    public struct Row: Sendable, Equatable {
        public let choice: Choice
        public let name: String?
        public let parent: Choice?

        init(_ choice: Choice, name: String? = nil, parent: Choice? = nil) {
            self.choice = choice
            self.name = name
            self.parent = parent
        }
    }
    public let lists: [Row]
    public let tags: [Row]
    public let people: [Row]

    public init(_ owner: AccountWorkspace) {
        let live = owner.state.records.values.filter {
            $0.key.profile == owner.profile && $0.key.scope == .personal && !$0.deleted && $0.payload["archived"] != .bool(true)
        }
        func items(_ kind: String) -> [AccountRecord] { live.filter { $0.key.kind == kind }.sorted(by: PersonalTag.precedes) }
        let folders = items("listGroup")
        let ids = Set(folders.map(\.key.id))
        var rows = items("project").map { item -> (Int64, String, Row) in
            let group = item.payload["groupId"]?.string.flatMap { ids.contains($0) ? Choice.folder($0) : nil }
            return (item.rank ?? 0, item.key.id, Row(.project(item.key.id), name: item.isInbox ? nil : item.payload["name"]?.string, parent: group))
        }
        var members = [String: String]()
        if owner.supportsTeamFilters, !owner.state.paused {
            for list in owner.state.sharedReviews {
                let parent = list.folder.flatMap { ids.contains($0) ? Choice.folder($0) : nil }
                rows.append((list.rank, list.project, Row(.project(list.project), name: list.name, parent: parent)))
                members.merge(list.members) { first, _ in first }
            }
        }
        rows.sort { $0.0 == $1.0 ? $0.1.utf16.lexicographicallyPrecedes($1.1.utf16) : $0.0 < $1.0 }
        let grouped = Dictionary(grouping: rows.map(\.2), by: \.parent)
        var ordered = grouped[nil] ?? []
        for folder in folders {
            let parent = Choice.folder(folder.key.id)
            ordered.append(Row(parent, name: folder.payload["name"]?.string))
            ordered += grouped[parent] ?? []
        }
        lists = ordered
        tags = items("tag").map { Row(.tag($0.key.id), name: $0.payload["name"]?.string) }
        people = members.map { AccountSearch.Option(id: $0.key, name: $0.value) }
            .sorted(by: AccountSearch.Option.precedes).map { Row(.assignee($0.id), name: $0.name) }
    }

    public func state(of value: Choice, in chosen: [Choice]) -> State {
        if chosen.contains(value) { return .checked }
        if let parent = lists.first(where: { $0.choice == value })?.parent, chosen.contains(parent) { return .checked }
        if case .folder = value, lists.contains(where: { $0.parent == value && chosen.contains($0.choice) }) { return .mixed }
        return .off
    }

    public enum State { case checked, mixed, off }

    public func toggle(_ value: Choice, in chosen: inout [Choice], normal: Bool = true) {
        if let parent = lists.first(where: { $0.choice == value })?.parent, chosen.contains(parent) {
            chosen.removeAll { $0 == parent || $0 == value }
            for row in lists where row.parent == parent && row.choice != value && !chosen.contains(row.choice) {
                chosen.append(row.choice)
            }
        } else if chosen.contains(value) {
            chosen.removeAll { $0 == value }
        } else {
            if case .folder = value {
                let children = Set(lists.filter { $0.parent == value }.map(\.choice))
                chosen.removeAll { children.contains($0) }
            }
            chosen.append(value)
            if normal, value.field == .priority && chosen.count == 4 || value.field == .type && chosen.count == 2 {
                chosen.removeAll()
            }
        }
    }
}
