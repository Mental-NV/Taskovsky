import Foundation

/// A task picker works with civil components in the saved schedule's zone.
/// Preserve the original wire instant when a repeated wall time is unchanged.
public struct PersonalTaskDate: Sendable {
    public enum Issue: Error, Equatable { case outsideRange, invalidRange }
    public typealias Position = AccountClock.Position
    public private(set) var start: Position?
    public private(set) var due: Position?
    public private(set) var allDay: Bool
    public private(set) var zone: String?
    public private(set) var editingEnd: Bool
    public private(set) var duration: Bool
    public let note: Bool
    private let owner: RecordKey
    private let initialDay: AccountDay
    private let original: WireValue
    private var prior: WireValue
    private var hiddenZone: String?
    private let originalReminders: WireValue?
    private let defaults: WireValue?
    var reminders: [WireValue]
    public let canSnooze: Bool

    public var current: Position {
        // An undated draft starts at today. Due-only tasks keep their anchor.
        if let due, editingEnd || start == nil { return due }
        return start ?? Position(day: initialDay, second: 0)
    }
    public var reminderCount: Int { reminders.count }
    public var offsets: [Int] {
        let anchor = WireValue.string(start == nil ? "due" : "start")
        return reminders.filter { $0["anchor"] == anchor }.compactMap { $0["offsetMinutes"]?.integer.map(Int.init) }
    }

    public init(_ task: AccountRecord, in workspace: AccountWorkspace, today: AccountDay) throws {
        guard task.schema == 3, workspace.canEditTitle(task),
              workspace.state.records[task.key]?.payload == task.payload else { throw ReplicaError.staleRecord }
        try self.init(task, today: today, defaults: workspace.preferencePayload("captureDefaults")?["value"])
    }

    public init(occurrence: PersonalOccurrenceSkip, in workspace: AccountWorkspace, today: AccountDay) throws {
        guard occurrence.session == workspace.session else { throw ReplicaError.staleRequest }
        _ = try occurrence.validate(workspace.state)
        try self.init(occurrence.task, today: today, defaults: workspace.preferencePayload("captureDefaults")?["value"])
    }

    init(shifting task: AccountRecord) throws {
        guard let day = task.scheduleForEditing?.start.day else { throw ReplicaError.staleRecord }
        try self.init(task, today: day, defaults: nil)
    }

    private init(_ task: AccountRecord, today: AccountDay, defaults: WireValue?) throws {
        owner = task.key
        canSnooze = !task.isClosed
        initialDay = today
        originalReminders = task.payload["reminders"]
        note = task.payload["itemType"] == .string("note")
        self.defaults = defaults
        reminders = task.payload["reminders"]?.array ?? []
        original = task.payload["schedule"] ?? .null
        prior = original
        zone = original["timeZone"]?.string
        let clock = AccountClock(zone: zone.flatMap(TimeZone.init(identifier:)) ?? .gmt)
        if original == .null {
            start = Position(day: today, second: 0)
            due = nil
            allDay = true
        } else {
            guard let timing = task.schedule(clock: clock) else { throw WireError.malformed }
            start = timing.dueOnly ? nil : timing.start
            due = timing.due
            allDay = timing.allDay
        }
        duration = !note && start != nil && due != nil && start != due
        editingEnd = start == nil
    }

    init(event key: RecordKey, source: WireValue?, day: AccountDay) throws {
        guard key.kind == "event", key.scope == .personal else { throw ReplicaError.staleRecord }
        owner = key
        note = false
        defaults = nil
        canSnooze = true
        initialDay = day
        originalReminders = source?["reminders"]
        reminders = originalReminders?.array ?? []
        original = source?["schedule"] ?? .null
        prior = original
        zone = original["timeZone"]?.string
        if let saved = AccountSchedule(original, clock: AccountClock(zone: zone.flatMap(TimeZone.init(identifier:)) ?? .gmt)) {
            start = saved.dueOnly ? nil : saved.start
            due = saved.due
            allDay = saved.allDay
        } else {
            guard source == nil else { throw PersonalCalendarEvent.Issue.missingDate }
            start = Position(day: day, second: 0)
            due = nil
            allDay = true
        }
        editingEnd = start == nil
        duration = start != nil && due != nil
    }

    /// The event form edits both endpoints independently. A reversed range
    /// stays in the form so the user can correct it before saving.
    public mutating func setEventEndpoint(end: Bool, day: AccountDay?, second: Int) throws {
        guard owner.kind == "event", (0..<86400).contains(second) else { throw Issue.invalidRange }
        let endpoint = day.map { Position(day: $0, second: allDay ? 0 : second) }
        if end { due = endpoint } else { start = endpoint }
        editingEnd = start == nil
        duration = start != nil && due != nil
    }

    func applyEvent(_ key: RecordKey, source: WireValue?, fields: inout [String: WireValue]) throws {
        guard key == owner, owner.kind == "event", original == (source?["schedule"] ?? .null),
              originalReminders == source?["reminders"] else { throw ReplicaError.staleRecord }
        guard start != nil || due != nil else { throw PersonalCalendarEvent.Issue.missingDate }
        let schedule = try schedule()
        fields["schedule"] = schedule
        fields["reminders"] = .array(reminders.map { PersonalTaskReminder.prune($0, schedule: schedule, open: true) })
    }


    public mutating func selectEnd(_ end: Bool) {
        if duration { editingEnd = end }
    }

    public mutating func singleDay() {
        guard duration else { return }
        duration = false
        editingEnd = false
        due = nil
        reminders.removeAll { $0["anchor"] == .string("due") }
    }

    private static func adding(_ seconds: Int, to value: Position) throws -> Position {
        let total = value.second + seconds
        let remainder = (total % 86400 + 86400) % 86400
        guard let day = value.day.adding(days: (total - remainder) / 86400) else { throw Issue.outsideRange }
        return Position(day: day, second: remainder)
    }

    public mutating func beginDuration(now: Position) throws {
        guard !note, !duration else { return }
        var first = current
        if allDay {
            var next = (now.second / 1800 + 1) * 1800
            if next == 86400 && first.day != now.day { next = 0 }
            if next == 86400 && first.day.adding(days: 1) == nil { next -= 1800 }
            first = try Self.adding(next, to: first)
        }
        let minutes = Int(defaults?["durationMinutes"]?.integer ?? 60)
        let end = try Self.adding(minutes * 60, to: first)
        if allDay {
            reminders.removeAll()
            if let offset = defaults?["timedReminder"]?.integer {
                reminders.append(Self.reminder(offset, anchor: "start"))
            }
        }
        allDay = false
        start = first
        due = end
        duration = true
        editingEnd = false
    }

    private mutating func set(_ value: Position) {
        if editingEnd {
            due = value
            if duration, let first = start, value < first { start = value }
        } else {
            start = value
            if duration, let last = due, value > last { due = value }
        }
    }

    public mutating func pick(_ day: AccountDay) {
        set(Position(day: day, second: current.second))
        if !duration && !editingEnd { due = nil }
    }

    /// Quick dates move the whole range. Calendar cells edit one endpoint.
    public mutating func move(to day: AccountDay) throws {
        guard let first = start else {
            due = Position(day: day, second: current.second)
            return
        }
        if let last = due {
            guard let end = day.adding(days: first.day.days(until: last.day)) else { throw Issue.outsideRange }
            due = Position(day: end, second: last.second)
        }
        start = Position(day: day, second: first.second)
    }

    public mutating func setTime(minute: Int) throws {
        guard (0..<1440).contains(minute) else { throw Issue.invalidRange }
        try setTime(second: minute * 60)
    }

    public mutating func setTime(second: Int) throws {
        guard (0..<86400).contains(second) else { throw Issue.invalidRange }
        allDay = false
        set(Position(day: current.day, second: second))
    }

    public mutating func clearTime() {
        guard !allDay else { return }
        allDay = true
        zone = nil
        hiddenZone = nil
        start = start.map { Position(day: $0.day, second: 0) }
        due = due.map { Position(day: $0.day, second: 0) }
        reminders.removeAll()
    }

    private static func reminder(_ offset: Int64, anchor: String) -> WireValue {
        .object(["id": .string(UUID().uuidString.lowercased()), "anchor": .string(anchor), "offsetMinutes": .integer(offset)])
    }

    public mutating func removeReminders() { reminders.removeAll() }

    public mutating func toggleReminder(_ offset: Int) {
        guard !allDay, [0, -5, -15, -30, -60].contains(offset) else { return }
        let anchor = start == nil ? "due" : "start"
        if let index = reminders.firstIndex(where: { $0["anchor"] == .string(anchor) && $0["offsetMinutes"] == .integer(Int64(offset)) }) {
            reminders.remove(at: index)
        } else if reminders.count < 16 {
            reminders.append(Self.reminder(Int64(offset), anchor: anchor))
        }
    }

    public enum Mode: String, Sendable { case allDay, floating, instant }
    public var mode: Mode { allDay ? .allDay : zone == nil ? .floating : .instant }

    public mutating func setMode(_ mode: Mode, device: TimeZone) {
        guard mode != self.mode else { return }
        if self.mode == .floating {
            zone = hiddenZone
            hiddenZone = nil
        }
        if mode == .allDay {
            start = start.map { Position(day: $0.day, second: 0) }
            due = due.map { Position(day: $0.day, second: 0) }
        } else if mode == .floating {
            hiddenZone = zone
            zone = nil
        } else if zone == nil {
            zone = device.identifier
        }
        allDay = mode == .allDay
    }

    /// The advanced editor holds the wall components fixed when choosing a zone.
    public mutating func selectZone(_ id: String?) throws {
        guard mode != .floating, id != nil || allDay else { throw Issue.invalidRange }
        if let id, TimeZone(identifier: id) == nil { throw Issue.invalidRange }
        zone = id
    }

    public static func offset(at position: Position, in zone: TimeZone) -> Int? {
        let clock = AccountClock(zone: zone)
        guard let utc = clock.resolve(position.day, second: position.second) else { return nil }
        return zone.secondsFromGMT(for: utc)
    }

    public struct Endpoint: Sendable {
        public let due: Bool
        public let position: Position
        public let offset: Int?
    }

    /// Base the preview on the actual serialized instants. At a repeated hour
    /// either endpoint can retain a later occurrence from a previous save.
    public func preview() throws -> [Endpoint] {
        let wire = try schedule()
        let clock = AccountClock(zone: zone.flatMap(TimeZone.init(identifier:)) ?? .gmt)
        return ["start", "due"].compactMap { key in
            guard let stamp = wire[key]?.string else { return nil }
            let wall = clock.position(stamp, mode: mode.rawValue)
            let offset = mode == .instant ? wall.total - AccountClock(zone: .gmt).position(stamp, mode: "instant").total : nil
            return Endpoint(due: key == "due", position: wall, offset: offset)
        }
    }

    public func adjusted(by change: PersonalTaskAdjustment) throws -> Self {
        var next = self
        // Match the endpoints of the proposed schedule before doing arithmetic.
        // A date just edited into a clock gap can already have moved forward.
        try next.normalize()
        let seconds = try change.minutes(allDay: allDay) * 60
        switch change.kind {
        case .shift:
            next.start = try next.start.map { try Self.adding(seconds, to: $0) }
            next.due = try next.due.map { try Self.adding(seconds, to: $0) }
            next.prior = .null
        case .duration:
            guard !note else { throw Issue.invalidRange }
            let distance = allDay ? seconds - 86400 : seconds
            if let first = next.start {
                next.due = try Self.adding(distance, to: first)
            } else if let last = next.due {
                next.start = try Self.adding(-distance, to: last)
            }
            next.duration = true
            next.editingEnd = false
        }
        try next.normalize()
        return next
    }

    private mutating func normalize() throws {
        prior = try schedule()
        guard mode == .instant, let zone, let tz = TimeZone(identifier: zone) else { return }
        let clock = AccountClock(zone: tz)
        start = prior["start"]?.string.map { clock.position($0, mode: "instant") }
        due = prior["due"]?.string.map { clock.position($0, mode: "instant") }
    }

    /// CalendarTask.Reschedule uses device wall dates for gestures, even
    /// when a task retains a different time zone for its date editor.
    mutating func place(_ task: AccountRecord, at target: AccountArrange.Target,
                        resize: Bool, device: TimeZone) throws {
        let clock = AccountClock(zone: device)
        guard let old = task.schedule(clock: clock) else { throw Issue.invalidRange }
        let dateLane: Bool, keepTime: Bool
        let destination: Position
        switch target {
        case .tray: throw Issue.invalidRange
        case .allDay(let day), .calendarDay(let day):
            destination = Position(day: day, second: 0)
            dateLane = true
            keepTime = target == .calendarDay(day)
        case .timed(let day, let minute):
            guard minute >= 0, minute <= (resize ? 1440 : 1425), minute.isMultiple(of: 15) else {
                throw Issue.invalidRange
            }
            destination = try Self.adding(minute * 60, to: Position(day: day, second: 0))
            dateLane = false
            keepTime = false
        }
        let dateOnly = dateLane && (!keepTime || old.allDay)
        var first = destination
        var end: Position?
        var dueOnly = old.dueOnly
        if resize {
            dueOnly = false
            first = old.start
            let last = keepTime && !old.allDay
                ? Position(day: destination.day, second: (old.due ?? old.start).second) : destination
            if dateLane {
                end = max(last, first)
            } else {
                let minimum = (try? Self.adding(900, to: first)) ??
                    Position(day: AccountDay(ordinal: AccountDay.last), second: 86399)
                end = max(last, minimum)
            }
        } else {
            if keepTime && !old.allDay {
                first = Position(day: destination.day, second: old.start.second)
            }
            if dueOnly {
                end = first
            } else if let last = old.due {
                var span = dateOnly ? old.start.day.days(until: last.day) * 86400 : last.total - old.start.total
                if !dateOnly && old.allDay && span == 0 { span = 1800 }
                end = try Self.adding(span, to: first)
            }
        }
        allDay = dateOnly
        if !allDay && original["mode"] != .string("floating") && zone == nil { zone = device.identifier }
        start = dueOnly ? nil : first
        due = end
        editingEnd = dueOnly
        duration = !note && start != nil && end != nil && start != end
        reminders.removeAll { $0["anchor"] == .string("start") ? dueOnly : end == nil }
        // Format once at the target, then rehydrate in the editor's zone.
        // Keep the resolved instants when the stored zone has a repeated hour.
        prior = try schedule(using: clock)
        let savedClock = AccountClock(zone: zone.flatMap(TimeZone.init(identifier:)) ?? .gmt)
        guard let saved = AccountSchedule(prior, clock: savedClock) else { throw Issue.invalidRange }
        start = saved.dueOnly ? nil : saved.start
        due = saved.due
    }

    func schedule(using display: AccountClock? = nil) throws -> WireValue {
        let mode = self.mode.rawValue
        let clock = display ?? AccountClock(zone: zone.flatMap(TimeZone.init(identifier:)) ?? .gmt)
        func endpoint(_ key: String, _ value: Position?) throws -> WireValue {
            guard let value else { return .null }
            if display == nil, prior["mode"] == .string(mode), zone == prior["timeZone"]?.string,
               let saved = prior[key]?.string, clock.position(saved, mode: mode) == value { return .string(saved) }
            if allDay { return .string(value.day.value) }
            if mode == "instant" {
                guard let instant = clock.resolve(value.day, second: value.second) else { throw Issue.outsideRange }
                return .string(stamp(AccountClock(zone: .gmt).local(instant)) + "Z")
            }
            return .string(stamp(value))
        }
        func stamp(_ value: Position) -> String {
            let t = value.second
            return value.day.value + String(format: "T%02d:%02d:%02d", t / 3600, t / 60 % 60, t % 60)
        }
        let first = try endpoint("start", start)
        let end = try endpoint("due", due)
        if let a = first.string, let b = end.string, a > b { throw Issue.invalidRange }
        return .object(["mode": .string(mode), "timeZone": zone.map(WireValue.string) ?? .null,
                        "start": first, "due": end])
    }

    // Matrix rescheduling uses the calendar day lane. It keeps anchored
    // reminders as supplied and never installs capture defaults.
    static func rescheduleForMatrix(_ task: AccountRecord, on day: AccountDay?, device: TimeZone,
                                    fields: inout [String: WireValue]) throws {
        guard let day else {
            fields["schedule"] = .null
            fields["reminders"] = .array([])
            return
        }
        var date = try Self(task, today: day, defaults: nil)
        if date.original != .null { try date.place(task, at: .calendarDay(day), resize: false, device: device) }
        fields["schedule"] = try date.schedule()
        fields["reminders"] = .array(date.reminders.filter { $0["anchor"] != .string("due") || date.due != nil })
    }

    func apply(to task: AccountRecord, fields: inout [String: WireValue]) throws {
        guard owner == task.key, original == task.payload["schedule"], originalReminders == task.payload["reminders"] else {
            throw ReplicaError.staleRecord
        }
        let schedule = try schedule()
        fields["schedule"] = schedule
        fields["reminders"] = .array(reminders.map { PersonalTaskReminder.prune($0, schedule: schedule, open: canSnooze) })
        guard try Contract.load(3).acceptsPayload("task", .object(fields)) else { throw Issue.invalidRange }
    }
}

extension AccountRecord {
    public var scheduleForEditing: AccountSchedule? {
        let zone = payload["schedule"]?["timeZone"]?.string.flatMap(TimeZone.init(identifier:)) ?? .gmt
        return schedule(clock: AccountClock(zone: zone))
    }
    public var isNote: Bool { key.kind == "task" && payload["itemType"] == .string("note") }
}
