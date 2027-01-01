import Foundation

/// Calendar visibility is local to the profile. A hidden task list affects
/// the day markers, grid and Arrange, but never changes the event collection.
public struct AccountCalendarLists: Sendable {
    public struct Row: Identifiable, Sendable {
        public let id: String
        public let name: String
        public let inbox: Bool
    }

    public enum State: Equatable, Sendable { case all, mixed, none }
    public let rows: [Row]
    public let hidden: Set<String>
    public let state: State

    public init(_ owner: AccountWorkspace, hidden: Set<String>) {
        self.hidden = hidden
        rows = owner.state.records.values.compactMap { record -> Row? in
            guard record.key.scope == .personal, record.key.profile == owner.profile,
                  record.key.kind == "project", !record.deleted, record.payload["archived"] == .bool(false),
                  let name = record.payload["name"]?.string else { return nil }
            return Row(id: record.key.id, name: name, inbox: record.key.id == owner.inbox)
        }.sorted { a, b in
            if a.inbox != b.inbox { return a.inbox }
            let order = a.name.localizedCaseInsensitiveCompare(b.name)
            return order == .orderedSame ? a.id.utf16.lexicographicallyPrecedes(b.id.utf16) : order == .orderedAscending
        }
        let count = rows.filter { !hidden.contains($0.id) }.count
        state = count == 0 ? .none : count == rows.count ? .all : .mixed
    }

    public func toggling(_ id: String?) -> Set<String> {
        var next = hidden
        if let id {
            guard rows.contains(where: { $0.id == id }) else { return next }
            if !next.insert(id).inserted { next.remove(id) }
        } else if state == .all {
            next.formUnion(rows.map(\.id))
        } else {
            next.subtract(rows.map(\.id))
        }
        return next
    }
}

public struct AccountMiniCalendar: Sendable {
    public let days: [AccountDay]
    public let scheduled: Set<AccountDay>

    public init(_ workspace: AccountWorkspace, at pivot: AccountDay, clock: AccountClock,
                showFuture: Bool, hidden: Set<String>, showCountdowns: Bool = true,
                showCompleted: Bool = false, display: AccountCalendarDisplay = .init()) {
        var mini = display
        mini.weekends = true
        let grid = AccountCalendarPage(workspace, containing: pivot.monthStart, clock: clock,
                                       showFuture: showFuture, timeline: .init(.multiWeek, weeks: 6),
                                       hidden: hidden, includeCourses: false, showCountdowns: showCountdowns,
                                       activity: .init(habits: false, completed: showCompleted), display: mini)
        days = grid.days
        var filled = Set<AccountDay>()
        if let first = days.first, let last = days.last {
            // RefreshMarkers excludes completed tasks and checked steps even
            // when the main Calendar displays them.
            for entry in grid.entries where !entry.record.calendarDone {
                let start = max(first, entry.schedule.start.day), end = min(last, entry.schedule.lastDay)
                guard start <= end else { continue }
                for index in first.days(until: start)...first.days(until: end) { filled.insert(days[index]) }
            }
        }
        scheduled = filled
    }
}
