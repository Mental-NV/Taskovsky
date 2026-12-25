import Foundation

/// Default personal smart views. Project pagination and hierarchy do not
/// apply to these results, even if a board was open before navigation.
public enum ClosedTaskView: String, Codable, Hashable, Sendable {
    case completed, abandoned, trash
}

public struct PersonalTaskHistory: Sendable {
    public struct Section: Identifiable, Sendable {
        public let day: AccountDay?
        public var id: String { day?.value ?? "unknown" }
        public let rows: [PersonalLists.Row]
    }

    public let sidebar: [ClosedTaskView]
    public let sections: [Section]
    public let abandoned: [PersonalLists.Row]
    public let trash: [PersonalLists.Row]
    private let total: Int

    public func count(_ view: ClosedTaskView, includingNotes: Bool = true) -> Int {
        if !includingNotes {
            return switch view {
            case .completed: sections.reduce(0) { $0 + $1.rows.count { !$0.isNote } }
            case .abandoned: abandoned.count { !$0.isNote }
            case .trash: trash.count { !$0.isNote }
            }
        }
        return switch view {
        case .completed: total
        case .abandoned: abandoned.count
        case .trash: trash.count
        }
    }

    public func rows(_ view: ClosedTaskView, folded: Set<String>) -> [PersonalLists.Row] {
        switch view {
        case .completed: sections.flatMap { folded.contains($0.id) ? [] : $0.rows }
        case .abandoned: abandoned
        case .trash: trash
        }
    }

    init(activeClosed: [AccountRecord], trashed: [AccountRecord], lists: [PersonalLists.ListEntry], tags: [String: String], clock: AccountClock) {
        let eligible = Set(lists.filter { !$0.archived && $0.showInSmartLists }.map(\.id))
        let items = activeClosed.filter { $0.projectID.map(eligible.contains) == true }
        func row(_ record: AccountRecord) -> PersonalLists.Row {
            .flat(record, tags: tags)
        }
        abandoned = PersonalBoard.ordered(items.filter(\.isAbandoned), by: "sortOrder").map(row)
        trash = PersonalBoard.ordered(trashed, by: "sortOrder").map(row)
        sidebar = abandoned.isEmpty ? [.completed, .trash] : [.completed, .abandoned, .trash]
        let completed = items.filter(\.isCompleted).sorted(by: Self.newestFirst)
        total = completed.count
        var days = [AccountDay?]()
        var grouped = [AccountDay?: [PersonalLists.Row]]()
        for task in completed {
            let day = task.completionTime(in: clock)?.day
            if grouped[day] == nil { days.append(day) }
            grouped[day, default: []].append(row(task))
        }
        sections = days.map { Section(day: $0, rows: grouped[$0] ?? []) }
    }

    static func newestFirst(_ left: AccountRecord, _ right: AccountRecord) -> Bool {
        let l = left.payload["completedAt"]?.string ?? ""
        let r = right.payload["completedAt"]?.string ?? ""
        return l == r ? left.key.id.utf16.lexicographicallyPrecedes(right.key.id.utf16) : l > r
    }
}
