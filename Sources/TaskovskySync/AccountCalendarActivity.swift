import Foundation

/// Core HabitTracking uses the habit's civil calendar, including for
/// check-in IDs. The viewer's time zone only changes reminder placement.
struct AccountHabit: Sendable {
    let source: AccountRecord
    let clock: AccountClock
    let start: AccountDay
    let end: AccountDay
    let firstWeekday: Int
    let history: [AccountDay: AccountRecord]
    let weekdays: Set<Int>
    let interval: Int
    var details: WireValue? { source.payload["details"] }
    var unit: String { details?["unit"]?.string ?? "count" }

    init?(_ source: AccountRecord, history: [AccountRecord], firstWeekday: Int) {
        guard source.key.kind == "habit", source.key.scope == .personal, !source.deleted,
              source.payload["details"]?["archived"] != .bool(true),
              let name = source.payload["timeZone"]?.string, let zone = TimeZone(identifier: name) else { return nil }
        self.source = source
        self.firstWeekday = firstWeekday
        clock = AccountClock(zone: zone)
        let fields = source.payload["details"]
        start = fields?["startDate"]?.string.flatMap(AccountDay.init) ?? AccountDay(ordinal: 0)
        end = fields?["endDate"]?.string.flatMap(AccountDay.init) ?? AccountDay(ordinal: AccountDay.last)
        weekdays = Set(source.payload["weekdays"]?.array?.compactMap { $0.integer.map(Int.init) } ?? [])
        interval = Int(fields?["intervalDays"]?.integer ?? 1)
        var entries = [AccountDay: AccountRecord]()
        for row in history where row.key.kind == "checkIn" && !row.deleted && row.key.scope == .personal &&
            row.key.profile == source.key.profile && row.payload["habitId"]?.string == source.key.id {
            guard let day = row.payload["date"]?.string.flatMap(AccountDay.init) else { continue }
            entries[day] = row
        }
        self.history = entries
    }

    static func skipped(_ row: AccountRecord) -> Bool { row.payload["details"]?["state"] == .string("skipped") }
    static func complete(_ row: AccountRecord) -> Bool {
        !skipped(row) && amount(row.payload["value"]) >= amount(row.payload["goal"])
    }

    static func amount(_ value: WireValue?) -> Decimal {
        if let whole = value?.integer { return Decimal(whole) }
        return Decimal(string: value?.string ?? "", locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }

    private func priorCompletion(_ day: AccountDay) -> AccountDay? {
        history.compactMap { date, entry in date >= start && date < day && Self.complete(entry) ? date : nil }.max()
    }

    private func withinSchedule(_ day: AccountDay) -> Bool {
        day >= start && day <= end && weekdays.contains((day.weekday + 6) % 7 + 1)
    }

    func scheduled(_ day: AccountDay, today: AccountDay) -> Bool {
        guard withinSchedule(day) else { return false }
        guard interval > 1 else { return true }
        let elapsed = (priorCompletion(day) ?? start).days(until: day)
        return elapsed == 0 || (day == today ? elapsed >= interval : elapsed % interval == 0)
    }

    func due(_ today: AccountDay) -> Bool {
        guard withinSchedule(today) else { return false }
        if let row = history[today], Self.complete(row) || Self.skipped(row) { return false }
        if interval > 1 { return priorCompletion(today).map { $0.days(until: today) >= interval } ?? true }
        guard details?["frequency"] == .string("weeklyCount") else { return true }
        let start = today.weekStart(firstWeekday)
        let count = history.filter { $0.key.weekStart(firstWeekday) == start && Self.complete($0.value) }.count
        return count < Int(details?["timesPerWeek"]?.integer ?? 1)
    }

    func calendarEntries(from first: AccountDay, through last: AccountDay, now: Date,
                         viewer: AccountClock, completed: Bool) -> [AccountCalendarPage.Entry] {
        let local = clock.local(now), today = local.day
        var dates = [(AccountDay, Bool)]()
        if due(today) { dates.append((today, false)) }
        if completed {
            for (day, row) in history where day <= today && (day == today || (day >= first && day <= last)) &&
                (Self.complete(row) || Self.skipped(row)) {
                dates.append((day, true))
            }
        }
        let times = details?["reminders"]?.array?.compactMap { field -> Int? in
            guard let text = field.string, let hour = Int(text.prefix(2)), let minute = Int(text.suffix(2)) else { return nil }
            return hour * 60 + minute
        }.sorted() ?? []
        return dates.compactMap { day, done in
            var visible = AccountClock.Position(day: day, second: 0)
            let minute = day == today ? times.first(where: { $0 >= local.second / 60 }) ?? times.last : nil
            if let minute, let instant = clock.resolve(day, second: minute * 60) { visible = viewer.local(instant) }
            guard visible.day >= first && visible.day <= last else { return nil }
            let row = source.onCalendarDay(day, done: done, checkIn: history[day]?.payload)
            return .init(record: row, schedule: .init(start: visible, allDay: minute == nil))
        }
    }
}

public struct AccountCalendarActivity: Codable, Equatable, Sendable {
    public var habits: Bool
    public var completed: Bool
    public var focus: Bool

    public init(habits: Bool = true, completed: Bool = false, focus: Bool = false) {
        self.habits = habits
        self.completed = completed
        self.focus = focus
    }
}

public struct AccountFocusRecord: Sendable {
    public let name: String
    public let start: String
    public let end: String
    public let seconds: Int64
    public let note: String?

    public init?(_ record: AccountRecord) {
        guard record.key.kind == "focusRecord", record.key.scope == .personal, let name = record.title,
              let start = record.payload["startedAt"]?.string, let end = record.payload["endedAt"]?.string,
              let seconds = record.payload["elapsedSeconds"]?.integer else { return nil }
        self.name = name
        self.start = start
        self.end = end
        self.seconds = seconds
        note = record.payload["note"]?.string
    }
}

extension AccountCalendarActivity {
    func entries(_ records: [AccountRecord], first: AccountDay, last: AccountDay, now: Date,
                 firstWeekday: Int, viewer: AccountClock) -> [AccountCalendarPage.Entry] {
        var entries = [AccountCalendarPage.Entry]()
        if habits {
            let history = Dictionary(grouping: records.filter { $0.key.kind == "checkIn" },
                                     by: { $0.payload["habitId"]?.string ?? "" })
            for row in records where row.key.kind == "habit" {
                guard let habit = AccountHabit(row, history: history[row.key.id] ?? [], firstWeekday: firstWeekday) else { continue }
                entries += habit.calendarEntries(from: first, through: last, now: now, viewer: viewer, completed: completed)
            }
        }
        if focus {
            for row in records where row.key.kind == "focusRecord" {
                guard let record = AccountFocusRecord(row) else { continue }
                let start = viewer.position(record.start, mode: "instant")
                let end = viewer.position(record.end, mode: "instant")
                guard start.day <= last && end.day >= first else { continue }
                entries.append(.init(record: row.onCalendarDay(start.day),
                                     schedule: .init(start: start, due: end, allDay: false)))
            }
        }
        return entries
    }
}

extension AccountWorkspace {
    public func hasCurrentActivity(_ row: AccountRecord) -> Bool {
        guard row.key.profile == profile, row.key.scope == .personal, state.schema == 3,
              row.activityDay != nil, row.key.kind == "habit" || row.key.kind == "focusRecord",
              let current = state.records[row.key], !current.deleted else { return false }
        return current.version == row.version && current.payload == row.payload
    }

    public func visibleActivity(_ row: AccountRecord, on day: AccountDay, timeline: AccountTimeline,
                                layers: AccountCalendarActivity, clock: AccountClock, now: Date) -> Bool {
        guard hasCurrentActivity(row), let current = state.records[row.key] else { return false }
        let days = timeline.dates(at: day, firstWeekday: firstWeekday)
        var records = [current]
        if row.key.kind == "habit" {
            records += state.records.values.filter {
                $0.key.kind == "checkIn" && !$0.deleted && $0.payload["habitId"]?.string == row.key.id
            }
        }
        let entries = layers.entries(records, first: days.first ?? day, last: days.last ?? day,
                                     now: now, firstWeekday: firstWeekday, viewer: clock)
        return entries.contains {
            $0.record.calendarID == row.calendarID && $0.record.activityDay == row.activityDay &&
            $0.record.activityCheckIn == row.activityCheckIn && $0.record.activityDone == row.activityDone
        }
    }
}
