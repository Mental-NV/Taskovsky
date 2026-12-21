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
    private let originalReminders: WireValue?
    private let defaults: WireValue?
    private var reminders: [WireValue]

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
        owner = task.key
        initialDay = today
        originalReminders = task.payload["reminders"]
        note = task.payload["itemType"] == .string("note")
        defaults = workspace.preferencePayload("captureDefaults")?["value"]
        reminders = task.payload["reminders"]?.array ?? []
        original = task.payload["schedule"] ?? .null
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
        guard total >= 0, let day = value.day.adding(days: total / 86400) else { throw Issue.outsideRange }
        return Position(day: day, second: total % 86400)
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
        allDay = false
        set(Position(day: current.day, second: minute * 60))
    }

    public mutating func clearTime() {
        guard !allDay else { return }
        allDay = true
        zone = nil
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
        } else {
            reminders.append(Self.reminder(Int64(offset), anchor: anchor))
        }
    }

    func apply(to task: AccountRecord, fields: inout [String: WireValue]) throws {
        guard owner == task.key, original == task.payload["schedule"], originalReminders == task.payload["reminders"] else {
            throw ReplicaError.staleRecord
        }
        let mode = allDay ? "allDay" : zone == nil ? "floating" : "instant"
        let clock = AccountClock(zone: zone.flatMap(TimeZone.init(identifier:)) ?? .gmt)
        func endpoint(_ key: String, _ value: Position?) throws -> WireValue {
            guard let value else { return .null }
            if original["mode"] == .string(mode), zone == original["timeZone"]?.string,
               let prior = original[key]?.string, clock.position(prior, mode: mode) == value { return .string(prior) }
            if allDay { return .string(value.day.value) }
            if mode == "instant" {
                guard let instant = clock.resolve(value.day, second: value.second) else { throw Issue.outsideRange }
                return .string(ISO8601DateFormatter().string(from: instant))
            }
            let t = value.second
            return .string(value.day.value + String(format: "T%02d:%02d:%02d", t / 3600, t / 60 % 60, t % 60))
        }
        let first = try endpoint("start", start)
        let end = try endpoint("due", due)
        if let a = first.string, let b = end.string, a > b { throw Issue.invalidRange }
        let schedule = WireValue.object(["mode": .string(mode), "timeZone": zone.map(WireValue.string) ?? .null,
                                         "start": first, "due": end])
        fields["schedule"] = schedule
        let rules = WireValue.array(reminders)
        fields["reminders"] = schedule == original ? rules : rules.withoutSnoozes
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
