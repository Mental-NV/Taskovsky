import Foundation

public enum PersonalSmartView: String, Codable, Hashable, CaseIterable, Sendable {
    case all, today, tomorrow, week, assigned

    func includes(_ start: Int?, on today: AccountDay) -> Bool {
        guard let start else { return self == .all }
        let offset = start - today.ordinal * 86400
        switch self {
        case .tomorrow: return (86400..<(2 * 86400)).contains(offset)
        case .today: return offset < 86400
        case .week: return offset < 7 * 86400
        case .all: return true
        case .assigned: return false
        }
    }

    /// The inline editor inherits a civil day before the account's default date.
    public func captureDay(_ draft: CaptureDraft, today: AccountDay) -> AccountDay? {
        guard draft.day == nil, !draft.ignoresDefaultDay, self != .all, self != .assigned else { return draft.day }
        return self == .tomorrow ? today.adding(days: 1) ?? today : today
    }
}

/// Shell.SmartLists orders personal tasks by their first endpoint in the
/// device zone. An ongoing span belongs with dated tasks even if it began yesterday.
public struct PersonalSmartLists: Sendable {
    private struct Entry: Sendable {
        let row: PersonalLists.Row
        let start: Int?
        let overdueLast: Bool
    }

    public let today: AccountDay
    public let zone: TimeZone
    public let supportsAssignments: Bool
    private let assigned: [PersonalLists.Row]
    private let entries: [Entry]
    private let counts: [PersonalSmartView: Int]
    private let noteCounts: [PersonalSmartView: Int]

    init(active: [AccountRecord], lists: [PersonalLists.ListEntry], tags: [String: String],
         clock: AccountClock, today: AccountDay, owner: AccountWorkspace? = nil, overdueLast: Bool) {
        self.today = today
        zone = clock.zone
        let eligible = Set(lists.filter { !$0.archived && $0.showInSmartLists }.map(\.id))
        var counts = [PersonalSmartView: Int]()
        var notes = [PersonalSmartView: Int]()
        var items = [Entry]()
        for task in active where !task.isAbandoned && task.projectID.map(eligible.contains) == true {
            let schedule = task.schedule(clock: clock)
            let start = schedule?.startSeconds
            if !task.isCompleted {
                for view in PersonalSmartView.allCases where view.includes(start, on: today) {
                    counts[view, default: 0] += 1
                    if task.isNote { notes[view, default: 0] += 1 }
                }
            }
            let delayed = overdueLast && !task.isCompleted && schedule.map { $0.start.day < today && $0.lastDay < today } == true
            items.append(Entry(row: .flat(task, tags: tags), start: start, overdueLast: delayed))
        }
        supportsAssignments = owner?.supportsTeamFilters == true && owner?.state.paused == false
        if let owner, supportsAssignments {
            assigned = owner.state.assignedRows(owner.profile)
            counts[.assigned] = assigned.count { !$0.record.isClosed }
            notes[.assigned] = assigned.count { !$0.record.isClosed && $0.isNote }
        } else {
            assigned = []
        }
        self.counts = counts
        noteCounts = notes
        entries = items.sorted { a, b in
            if let left = a.start, let right = b.start, left != right { return left < right }
            if (a.start == nil) != (b.start == nil) { return b.start == nil }
            let left = a.row.record.rank ?? 0, right = b.row.record.rank ?? 0
            return left == right ? a.row.id.utf16.lexicographicallyPrecedes(b.row.id.utf16) : left < right
        }
    }

    public func count(_ view: PersonalSmartView, includingNotes: Bool = true) -> Int {
        (counts[view] ?? 0) - (includingNotes ? 0 : noteCounts[view] ?? 0)
    }

    public func rows(_ view: PersonalSmartView, includingCompleted: Bool) -> [PersonalLists.Row] {
        if view == .assigned { return includingCompleted ? assigned : assigned.filter { !$0.record.isClosed } }
        var visible = [PersonalLists.Row](), delayed = [PersonalLists.Row]()
        for item in entries where (includingCompleted || !item.row.record.isCompleted) && view.includes(item.start, on: today) {
            if item.overdueLast && (view == .today || view == .week) { delayed.append(item.row) }
            else { visible.append(item.row) }
        }
        return visible + delayed
    }
}
