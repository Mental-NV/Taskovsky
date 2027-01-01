import Foundation

/// Personal project Timeline uses two pages of civil dates. It is independent
/// of the Calendar destination, List sort order and completion page size.
public struct PersonalProjectTimeline: Sendable {
    public enum Scale: String, CaseIterable, Codable, Sendable {
        case days, weeks, months, years

        public var page: Int {
            switch self { case .days: 14; case .weeks: 42; case .months: 90; case .years: 365 }
        }
    }

    public struct Viewport: Equatable, Codable, Sendable {
        private let date: String
        public let scale: Scale
        public var anchor: AccountDay? { AccountDay(date) }

        public init(_ day: AccountDay, scale: Scale = .days) {
            date = day.value
            self.scale = scale
        }
    }

    public struct Block: Identifiable, Sendable {
        public let row: PersonalLists.Row
        public var id: String { row.id }
        public let start: Int
        public let length: Int
    }

    public struct Page: Sendable {
        public let days: [AccountDay]
        public let scheduled: [Block]
        public let unscheduled: [PersonalLists.Row]
        public var rows: [PersonalLists.Row] { unscheduled + scheduled.map(\.row) }
    }

    /// Hold the two visible images from pointer down. Confirmation may advance
    /// versions while the pointer is held, but a different payload cancels it.
    public struct Placement: Sendable {
        public let task: AccountRecord
        public let project: AccountRecord
        public let session: UUID
        public let generation: String

        public init?(_ task: AccountRecord, in owner: AccountWorkspace) {
            guard owner.state.schema == 3, task.schema == 3, owner.canEditTitle(task),
                  task.payload["schedule"] == .null, task.payload["reminders"] == .array([]),
                  let current = owner.state.records[task.key], current.payload == task.payload,
                  let id = task.projectID,
                  let key = try? RecordKey(profile: owner.profile, scope: .personal, kind: "project", id: id),
                  let project = owner.state.records[key], project.payload["layout"] == .string("timeline")
            else { return nil }
            self.task = task
            self.project = project
            session = owner.session
            generation = owner.state.generation
        }

        public func isCurrent(in owner: AccountWorkspace) -> Bool {
            session == owner.session && generation == owner.state.generation && owner.canEditTitle(task)
                && owner.state.records[task.key]?.payload == task.payload
                && owner.state.records[project.key]?.payload == project.payload
        }
    }

    private struct Entry: Sendable {
        let row: PersonalLists.Row
        let schedule: AccountSchedule?
    }

    public let today: AccountDay
    public let color: String
    private let entries: [Entry]

    init(_ project: AccountRecord, tasks: [AccountRecord], tags: [String: String], clock: AccountClock, today: AccountDay) {
        self.today = today
        color = project.payload["color"]?.string ?? "#4772FA"
        entries = tasks.map { Entry(row: .flat($0, tags: tags), schedule: $0.schedule(clock: clock)) }.sorted { a, b in
            if let x = a.schedule, let y = b.schedule {
                if x.startSeconds != y.startSeconds { return x.startSeconds < y.startSeconds }
            } else if (a.schedule == nil) != (b.schedule == nil) { return a.schedule == nil }
            let x = a.row.record.rank ?? 0, y = b.row.record.rank ?? 0
            if x != y { return x < y }
            return a.row.id.utf16.lexicographicallyPrecedes(b.row.id.utf16)
        }
    }

    public func page(_ view: Viewport, includingCompleted: Bool) -> Page {
        let anchor = view.anchor ?? today
        let days = (0..<(view.scale.page * 2)).compactMap { anchor.adding(days: $0) }
        var loose = [PersonalLists.Row](), scheduled = [Block]()
        for entry in entries where includingCompleted || !entry.row.record.isClosed {
            guard let schedule = entry.schedule else { loose.append(entry.row); continue }
            let first = max(0, anchor.days(until: schedule.start.day))
            let last = min(days.count - 1, anchor.days(until: schedule.lastDay))
            guard first <= last else { continue }
            scheduled.append(Block(row: entry.row, start: first, length: last - first + 1))
        }
        return Page(days: days, scheduled: scheduled, unscheduled: loose)
    }
}
