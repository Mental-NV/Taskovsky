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

    public enum Group: String, Codable, Sendable, CaseIterable {
        case ungrouped, priority, tag, section
    }

    public enum Heading: Hashable, Sendable {
        case ungrouped
        case priority(CapturePriority)
        case tag(String?)
        case section(id: String?, name: String?)
    }

    public struct Block: Identifiable, Sendable {
        public let row: PersonalLists.Row
        public let entry: PersonalChecklist.Entry?
        public let id: String
        public let start: Int
        public let length: Int
        public let schedule: AccountSchedule
        fileprivate let displayZone: TimeZone
        public let tagColor: String?
        public var title: String { entry?.title ?? row.record.title ?? "" }
        public var done: Bool { entry?.completed ?? row.record.isClosed }
    }

    public struct Section: Identifiable, Sendable {
        public let id: Heading
        public fileprivate(set) var blocks: [Block] = []
        fileprivate var loose: [PersonalLists.Row] = []
    }

    public struct Page: Sendable {
        public let days: [AccountDay]
        public let sections: [Section]
        public var scheduled: [Block] { sections.flatMap(\.blocks) }
        public var unscheduled: [PersonalLists.Row] { sections.flatMap(\.loose) }
        public var rows: [PersonalLists.Row] {
            // Several checklist bars can point to one task, even if the task's
            // own schedule is outside this page. Detail selects the owner once.
            var seen = Set<RecordKey>()
            return (unscheduled + scheduled.map(\.row)).filter { seen.insert($0.record.key).inserted }
        }
    }

    /// Hold the two visible images from pointer down. Confirmation may advance
    /// versions while the pointer is held, but a different payload cancels it.
    public struct Placement: Sendable {
        public let task: AccountRecord
        public let project: AccountRecord
        public let session: UUID
        public let generation: String

        public let schedule: AccountSchedule?
        public let resizing: Bool
        private let draft: PersonalTaskDate?
        private let displayZone: TimeZone

        public init?(_ task: AccountRecord, in owner: AccountWorkspace) {
            guard task.payload["schedule"] == .null, task.payload["reminders"] == .array([]) else { return nil }
            self.init(task, in: owner, block: nil, resizing: false)
        }

        public init?(_ block: Block, in owner: AccountWorkspace, resizing: Bool) {
            guard block.entry == nil else { return nil }
            self.init(block.row.record, in: owner, block: block, resizing: resizing)
        }

        private init?(_ task: AccountRecord, in owner: AccountWorkspace, block: Block?, resizing: Bool) {
            guard owner.state.schema == 3, task.schema == 3, owner.canEditTitle(task),
                  let current = owner.state.records[task.key], current.payload == task.payload,
                  let id = task.projectID,
                  let key = try? RecordKey(profile: owner.profile, scope: .personal, kind: "project", id: id),
                  let project = owner.state.records[key], project.payload["layout"] == .string("timeline")
            else { return nil }
            if let block {
                guard let value = try? PersonalTaskDate(task, in: owner, today: block.schedule.start.day) else { return nil }
                draft = value
            } else {
                draft = nil
            }
            schedule = block?.schedule
            displayZone = block?.displayZone ?? .gmt
            self.resizing = resizing
            self.task = task
            self.project = project
            session = owner.session
            generation = owner.state.generation
        }

        /// Preserve the grabbed day of a span even when its beginning is offscreen.
        /// The end gesture changes only the due day and cannot precede the start.
        public func range(at pointer: AccountDay, grip: Int) -> ClosedRange<AccountDay> {
            guard let schedule else { return pointer...pointer }
            let start = schedule.start.day
            if resizing { return start...max(start, pointer) }
            let offset = min(max(0, grip), max(0, start.days(until: schedule.lastDay)))
            let first = pointer.adding(days: -offset) ?? AccountDay(ordinal: 0)
            let last = first.adding(days: max(0, start.days(until: schedule.lastDay))) ?? AccountDay(ordinal: AccountDay.last)
            return first...last
        }

        func apply(_ day: AccountDay, to fields: inout [String: WireValue]) throws {
            if var draft {
                try draft.place(task, at: .calendarDay(day), resize: resizing, device: displayZone)
                try draft.apply(to: task, fields: &fields)
            } else {
                fields["schedule"] = .object([
                    "mode": .string("allDay"), "start": .string(day.value), "due": .null, "timeZone": .null
                ])
            }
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
        let check: PersonalChecklist.Entry?
        let id: String
        let tag: AccountRecord?

        func heading(_ group: Group, byColumn: [String: Heading]) -> Heading {
            switch group {
            case .ungrouped: .ungrouped
            case .priority: .priority(row.record.priority ?? .none)
            case .tag: .tag(tag?.payload["name"]?.string)
            case .section:
                row.record.payload["columnId"]?.string.flatMap { byColumn[$0] } ?? .section(id: nil, name: nil)
            }
        }
    }

    public let today: AccountDay
    public let color: String
    private let displayZone: TimeZone
    private let entries: [Entry]
    public let sectionOrder: PersonalListOrder

    init(_ project: AccountRecord, tasks: [AccountRecord], tags: [String: String], tagRecords: [String: AccountRecord],
         sectionOrder: PersonalListOrder, clock: AccountClock, today: AccountDay) {
        self.today = today
        displayZone = clock.zone
        color = project.payload["color"]?.string ?? "#4772FA"
        self.sectionOrder = sectionOrder
        var source = [Entry]()
        for task in tasks {
            let row = PersonalLists.Row.flat(task, tags: tags)
            let tag = task.personalTagIDs.lazy.compactMap { tagRecords[$0] }.first
            source.append(Entry(row: row, schedule: task.schedule(clock: clock), check: nil, id: row.id, tag: tag))
            for check in PersonalChecklist(task)?.entries ?? [] {
                guard let date = check.schedule(clock: clock) else { continue }
                let id = "checklist:" + row.id + ":" + check.id
                source.append(Entry(row: row, schedule: date, check: check, id: id, tag: tag))
            }
        }
        entries = source.sorted { a, b in
            if let x = a.schedule, let y = b.schedule {
                if x.startSeconds != y.startSeconds { return x.startSeconds < y.startSeconds }
            } else if (a.schedule == nil) != (b.schedule == nil) { return a.schedule == nil }
            let x = a.row.record.rank ?? 0, y = b.row.record.rank ?? 0
            if x != y { return x < y }
            return a.id.utf16.lexicographicallyPrecedes(b.id.utf16)
        }
    }

    public func page(_ view: Viewport, includingCompleted: Bool, group: Group = .ungrouped,
                     checklist: Bool = false) -> Page {
        let anchor = view.anchor ?? today
        let days = (0..<(view.scale.page * 2)).compactMap { anchor.adding(days: $0) }
        var sections = [Heading: Section]()
        var ordered: [Heading] = []
        var byColumn = [String: Heading]()
        if group == .section {
            ordered = [.section(id: nil, name: nil)]
            for column in sectionOrder.columns {
                let heading = Heading.section(id: column.key.id, name: column.payload["name"]?.string)
                ordered.append(heading)
                byColumn[column.key.id] = heading
            }
        }
        for entry in entries {
            if let check = entry.check, !checklist || (!includingCompleted && check.completed) { continue }
            guard includingCompleted || !entry.row.record.isClosed else { continue }
            let heading = entry.heading(group, byColumn: byColumn)
            guard let schedule = entry.schedule else {
                sections[heading, default: Section(id: heading)].loose.append(entry.row)
                continue
            }
            let first = max(0, anchor.days(until: schedule.start.day))
            let last = min(days.count - 1, anchor.days(until: schedule.lastDay))
            guard first <= last else { continue }
            let block = Block(row: entry.row, entry: entry.check, id: entry.id, start: first, length: last - first + 1,
                              schedule: schedule, displayZone: displayZone, tagColor: entry.tag?.payload["color"]?.string)
            sections[heading, default: Section(id: heading)].blocks.append(block)
        }
        switch group {
        case .ungrouped: ordered = [.ungrouped]
        case .section: break
        case .priority:
            // Shell.Timeline orders invariant priority names alphabetically.
            ordered = [CapturePriority.high, .low, .medium, .none].map(Heading.priority).filter { sections[$0] != nil }
        case .tag:
            ordered = sections.keys.sorted { a, b in
                guard case .tag(let lhs) = a, case .tag(let rhs) = b else { return false }
                let comparison = (lhs ?? "No tag").localizedCaseInsensitiveCompare(rhs ?? "No tag")
                if comparison == .orderedSame { return (lhs ?? "") < (rhs ?? "") }
                return comparison == .orderedAscending
            }
        }
        return Page(days: days, sections: ordered.map { sections[$0] ?? Section(id: $0) })
    }
}
