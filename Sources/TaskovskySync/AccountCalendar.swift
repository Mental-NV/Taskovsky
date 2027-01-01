import Foundation

/// Gregorian dates on the wire are civil days, including dates that never
/// occurred in a particular device zone. The ordinal starts on 0001-01-01.
public struct AccountDay: Hashable, Comparable, Sendable {
    let ordinal: Int
    private static let monthStarts = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
    private static func first(_ year: Int) -> Int {
        let n = year - 1
        return n * 365 + n / 4 - n / 100 + n / 400
    }
    private static func first(_ year: Int, _ month: Int) -> Int {
        let leap = month > 2 && first(year + 1) - first(year) == 366
        return first(year) + monthStarts[month - 1] + (leap ? 1 : 0)
    }
    static let last = first(10000) - 1
    fileprivate static let unixEpoch = first(1970)
    init(ordinal: Int) { self.ordinal = ordinal }

    public init?(_ value: String) {
        guard value.utf8.count == 10, let contract = try? Contract.load(3),
              contract.accepts("Date", .string(value)) else { return nil }
        self.init(validDate: value)
    }

    fileprivate init(validDate text: String) {
        let parts = text.prefix(10).split(separator: "-")
        ordinal = Self.first(Int(parts[0])!, Int(parts[1])!) + Int(parts[2])! - 1
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.ordinal < rhs.ordinal }
    public func days(until end: Self) -> Int { end.ordinal - ordinal }
    public func adding(days: Int) -> AccountDay? {
        guard days >= -ordinal, days <= Self.last - ordinal else { return nil }
        return AccountDay(ordinal: ordinal + days)
    }

    /// Sunday = 0, matching the account preference and System.DayOfWeek.
    public var weekday: Int { (ordinal + 1) % 7 }
    public var components: (year: Int, month: Int, day: Int) {
        var lower = 1, upper = 10000
        while lower + 1 < upper {
            let mid = (lower + upper) / 2
            if Self.first(mid) <= ordinal { lower = mid } else { upper = mid }
        }
        let month = (1...12).last { Self.first(lower, $0) <= ordinal }!
        return (lower, month, ordinal - Self.first(lower, month) + 1)
    }

    public var utcMidnight: Date { Date(timeIntervalSince1970: Double(ordinal - Self.unixEpoch) * 86400) }

    public func moving(months: Int) -> Self {
        let (year, month, day) = components
        let index = (year - 1) * 12 + month - 1
        guard months >= -index else { return Self(ordinal: 0) }
        guard months < 9999 * 12 - index else { return Self(ordinal: Self.last) }
        let target = index + months
        let y = target / 12 + 1, m = target % 12 + 1
        let limit = m == 12 ? Self.first(y + 1) : Self.first(y, m + 1)
        return Self(ordinal: min(Self.first(y, m) + day, limit) - 1)
    }

    var nextMonth: Self { moving(months: 1) }

    public var value: String {
        let (y, m, d) = components
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
}

/// A display position, not a new instant. Floating values must keep even a
/// skipped wall hour. Only UTC instants take the offset at that instant.
public struct AccountClock: Sendable {
    public let zone: TimeZone
    public init(zone: TimeZone) { self.zone = zone }
    public struct Position: Hashable, Comparable, Sendable {
        public let day: AccountDay
        public let second: Int
        var total: Int { day.ordinal * 86400 + second }
        public func seconds(until end: Self) -> Int { end.total - total }
        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.total < rhs.total }
    }

    public func local(_ instant: Date) -> Position {
        let raw = instant.timeIntervalSince1970
        guard raw >= -Double(AccountDay.unixEpoch + 1) * 86400 else {
            return Position(day: AccountDay(ordinal: 0), second: 0)
        }
        guard raw < Double(AccountDay.last - AccountDay.unixEpoch + 2) * 86400 else {
            return Position(day: AccountDay(ordinal: AccountDay.last), second: 86399)
        }
        let seconds = Int(raw.rounded(.down))
        let shifted = seconds + AccountDay.unixEpoch * 86400 + zone.secondsFromGMT(for: instant)
        return display(shifted)
    }

    func display(_ wallSeconds: Int) -> Position {
        let clipped = min(max(0, wallSeconds), (AccountDay.last + 1) * 86400 - 1)
        return Position(day: AccountDay(ordinal: clipped / 86400), second: clipped % 86400)
    }

    // AccountRecord has already validated each endpoint against its schema.
    func position(_ text: String, mode: String) -> Position {
        display(wallSeconds(text, mode: mode))
    }

    // ScheduleWallTime.Ticks compares the actual wall offset even if the
    // displayed date must be clipped at the beginning or end of the calendar.
    func wallSeconds(_ text: String, mode: String) -> Int {
        let day = AccountDay(validDate: text)
        if mode == "allDay" { return day.ordinal * 86400 }
        let time = text.dropFirst(11).prefix(8).split(separator: ":")
        let second = Int(time[0])! * 3600 + Int(time[1])! * 60 + Int(time[2])!
        let raw = day.ordinal * 86400 + second
        guard mode == "instant" else { return raw }
        let utc = raw - AccountDay.unixEpoch * 86400
        return raw + zone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(utc)))
    }
}

extension AccountRecord {
    public func schedule(clock: AccountClock) -> AccountSchedule? {
        guard let fields = payload["schedule"] else { return nil }
        return AccountSchedule(fields, clock: clock)
    }
}

public struct AccountSchedule: Sendable {
    let startSeconds: Int
    public let start: AccountClock.Position
    public let due: AccountClock.Position?
    public let dueOnly: Bool
    public let allDay: Bool

    init(start: AccountClock.Position, due: AccountClock.Position? = nil, allDay: Bool) {
        self.start = start
        self.due = due
        self.allDay = allDay
        startSeconds = start.total
        dueOnly = false
    }

    init?(_ fields: WireValue, clock: AccountClock) {
        guard let mode = fields["mode"]?.string,
              let first = fields["start"]?.string ?? fields["due"]?.string else { return nil }
        startSeconds = clock.wallSeconds(first, mode: mode)
        start = clock.display(startSeconds)
        due = fields["due"]?.string.map { clock.position($0, mode: mode) }
        dueOnly = fields["start"]?.string == nil
        allDay = mode == "allDay"
    }

    public var listDate: AccountClock.Position { due ?? start }

    public func listCaption(today: AccountDay, russian: Bool) -> String {
        let date = listDate.day
        if allDay && (date == today || date == today.adding(days: 1)) {
            return date.captureCaption(today: today, russian: russian)
        }
        if date == today {
            let time = DateFormatter()
            time.locale = Locale(identifier: russian ? "ru_RU" : "en_US")
            time.timeZone = .gmt
            time.timeStyle = .short
            return time.string(from: date.utcMidnight.addingTimeInterval(Double(listDate.second)))
        }
        if date.components.year != today.components.year {
            return date.caption(russian: russian, format: russian ? "dd.MM.yyyy" : "M/d/yyyy")
        }
        return date.caption(russian: russian, format: russian ? "d MMM" : "MMM d")
    }

    public var lastDay: AccountDay {
        guard let due else { return start.day }
        if !allDay && due.second == 0 && start < due { return due.day.adding(days: -1) ?? start.day }
        return due.day
    }

    public var inAllDayLane: Bool {
        allDay || (due?.total ?? start.total) - start.total > 86400
    }
}

extension AccountDay {
    public var monthStart: Self { adding(days: 1 - components.day) ?? self }
    public var monthEnd: Self {
        guard components.year != 9999 || components.month != 12 else { return Self(ordinal: Self.last) }
        return monthStart.moving(months: 1).adding(days: -1) ?? self
    }

    public func weekStart(_ firstWeekday: Int) -> Self {
        let first = (1...7).contains(firstWeekday) ? firstWeekday - 1 : 0
        return adding(days: -((weekday - first + 7) % 7)) ?? Self(ordinal: 0)
    }

    static func monthBounds(_ index: Int) -> (start: Self, length: Int)? {
        guard (0..<(9999 * 12)).contains(index) else { return nil }
        let year = index / 12 + 1, month = index % 12 + 1
        let start = first(year, month)
        let end = month == 12 ? first(year + 1) : first(year, month + 1)
        return (Self(ordinal: start), end - start)
    }

    func shifted(months: Int) -> Self? {
        let p = components
        let target = (p.year - 1) * 12 + p.month - 1 + months
        guard (0..<(9999 * 12)).contains(target) else { return nil }
        return moving(months: months)
    }
}

/// Date ranges and navigation strides for the account Calendar.
public struct AccountTimeline: Equatable, Sendable {
    public enum Mode: String, Sendable { case day, week, multiDay, month, multiWeek, year, agenda }

    public let mode: Mode
    public let days: Int
    public let weeks: Int

    public init(_ mode: Mode = .week, days: Int = 3, weeks: Int = 2) {
        self.mode = mode
        self.days = min(14, max(1, days))
        self.weeks = min(6, max(2, weeks))
    }

    public func selecting(_ mode: Mode) -> Self { Self(mode, days: days, weeks: weeks) }

    /// The inclusive window for ordinary grid entries and future dates.
    /// Agenda includes all stored entries and bounds only the previews.
    public func dates(at date: AccountDay, firstWeekday: Int) -> [AccountDay] {
        let start: AccountDay
        let end: AccountDay
        switch mode {
        case .month:
            start = date.monthStart.weekStart(firstWeekday)
            end = date.monthEnd.weekStart(firstWeekday).adding(days: 6) ?? AccountDay(ordinal: AccountDay.last)
        case .year:
            start = date.monthStart.moving(months: 1 - date.components.month)
            end = start.moving(months: 11).monthEnd
        case .agenda:
            start = (date.adding(days: -10) ?? AccountDay(ordinal: 0)).monthStart
            end = (date.adding(days: 10) ?? AccountDay(ordinal: AccountDay.last)).monthEnd
        case .week, .multiWeek, .day, .multiDay:
            start = mode == .week || mode == .multiWeek ? date.weekStart(firstWeekday) : date
            end = start.adding(days: stride - 1) ?? AccountDay(ordinal: AccountDay.last)
        }
        return (start.ordinal...end.ordinal).map(AccountDay.init(ordinal:))
    }

    private var stride: Int {
        switch mode {
        case .week: 7
        case .multiDay: days
        case .multiWeek: weeks * 7
        case .day, .agenda, .month, .year: 1
        }
    }

    private func page(_ date: AccountDay, by direction: Int) -> AccountDay? {
        switch mode {
        case .year: date.shifted(months: direction * 12)
        case .month: date.shifted(months: direction)
        default: date.adding(days: direction * stride)
        }
    }
    public func previous(_ date: AccountDay) -> AccountDay? { page(date, by: -1) }
    public func next(_ date: AccountDay) -> AccountDay? { page(date, by: 1) }
}

/// Keep the default Week entry point for callers that only show a timeline.
public typealias AccountWeek = AccountCalendarPage

public struct AccountCalendarPage: Sendable {
    /// Only a Calendar entry may reference a future date. Never
    /// include it in planning records, alarm rules or the outbox.
    public struct Preview: Sendable {
        public let series: RecordKey
        public let index: Int
        public let rule: PersonalTaskRepeat
        let original: WireValue
    }

    public struct Entry: Identifiable, Sendable {
        public let record: AccountRecord
        public let schedule: AccountSchedule
        public fileprivate(set) var color: String?
        public fileprivate(set) var preview: Preview? = nil
        public var id: RecordKey { record.key }
    }

    public struct Span: Identifiable, Sendable {
        public let entry: Entry
        public let columns: ClosedRange<Int>
        public let row: Int
        public var id: RecordKey { entry.id }
    }

    public let days: [AccountDay]
    public let entries: [Entry]
    public let spans: [Span]
    public let timed: [AccountDay: [Entry]]
    public let display: AccountCalendarDisplay
    public let hasRecurringEvents: Bool
    public let hasHiddenEvents: Bool

    public init(_ workspace: AccountWorkspace, containing date: AccountDay, clock: AccountClock,
                showFuture: Bool = false, timeline: AccountTimeline = .init(),
                hidden: Set<String> = [], includeCourses: Bool = true, showCountdowns: Bool = true,
                activity: AccountCalendarActivity = .init(), display: AccountCalendarDisplay = .init(),
                now: Date = Date()) {
        let records = workspace.state.planningRecords.filter {
            $0.key.profile == workspace.profile && $0.key.scope == .personal && !$0.deleted
        }
        func preference(_ id: String) -> WireValue? {
            records.first { $0.key.kind == "preference" && $0.key.id == id }?.payload["value"]
        }
        let range = timeline.dates(at: date, firstWeekday: workspace.firstWeekday)
        let start = range.first ?? date, end = range.last ?? start
        self.display = display
        // Keep complete weeks for month row boundaries and the mini calendar.
        let days = timeline.mode == .week ? range.filter { display.includes(weekday: $0.weekday, in: .week) } : range
        self.days = days
        let projects = Set(records.compactMap { record in
            record.key.kind == "project" && record.payload["archived"] == .bool(false) &&
                !hidden.contains(record.key.id) ? record.key.id : nil
        })
        let courses = includeCourses && preference("timetableDisplay")?["calendar"] != .bool(false)
        var entries = [Entry]()
        var recurring = false, hiddenEvents = false
        for record in records {
            let payload = record.payload
            switch record.key.kind {
            case "task":
                guard payload["lifecycle"] == .string("active"), activity.completed || payload["status"] == .string("open"),
                      display.subtasks || payload["parentId"]?.string == nil,
                      let project = record.projectID, projects.contains(project) else { continue }
                if display.checklist, let checklist = PersonalChecklist(record) {
                    for step in checklist.entries where activity.completed || !step.completed {
                        guard let schedule = step.schedule(clock: clock),
                              timeline.mode == .agenda || (schedule.start.day <= end && schedule.lastDay >= start)
                        else { continue }
                        entries.append(Entry(record: record.onCalendarStep(step), schedule: schedule))
                    }
                }
            case "series":
                guard showFuture, workspace.state.schema == 3, let project = payload["projectId"]?.string,
                      projects.contains(project), let rule = PersonalTaskRepeat(payload),
                      var template = payload["template"]?.object else { continue }
                for (index, value) in rule.project(payload, first: start, last: end, clock: clock) {
                    template["schedule"] = value
                    guard let task = try? PersonalTaskRepeat.occurrenceTask(record.key, index, payload: .object(template)),
                          workspace.state.records[task.key] == nil,
                          let schedule = AccountSchedule(value, clock: clock), schedule.lastDay >= start else { continue }
                    entries.append(Entry(record: task, schedule: schedule, preview: Preview(
                        series: record.key, index: index, rule: rule, original: record.payload)))
                }
                continue
            case "countdown":
                guard workspace.state.schema == 3, showCountdowns, let countdown = AccountCountdown(record) else { continue }
                for day in countdown.dates(from: start, through: end) {
                    entries.append(Entry(record: record.onCalendarDay(day),
                                         schedule: .init(start: .init(day: day, second: 0), allDay: true)))
                }
                continue
            case "event":
                let details = payload["details"]
                guard details?["archived"] != .bool(true),
                      courses || details?["course"]?.object == nil else { continue }
                if details?["rule"]?.object != nil || details?["segments"]?.array?.isEmpty == false ||
                    details?["exceptions"]?.array?.isEmpty == false {
                    recurring = true
                    if workspace.state.schema == 3, let series = try? PersonalEventSeries(payload) {
                        entries += series.entries(record, first: start, last: end, clock: clock)
                    } else { hiddenEvents = true }
                    continue
                }
            default: continue
            }
            guard let schedule = record.schedule(clock: clock),
                  timeline.mode == .agenda || (schedule.start.day <= end && schedule.lastDay >= start) else { continue }
            entries.append(Entry(record: record, schedule: schedule))
        }
        if workspace.state.schema == 3 {
            entries += activity.entries(records, first: start, last: end, now: now, firstWeekday: workspace.firstWeekday,
                                        viewer: clock)
        }
        if !display.weekends && (timeline.mode == .week || timeline.mode == .month || timeline.mode == .multiWeek) {
            entries.removeAll { entry in
                let first = max(start, entry.schedule.start.day)
                let last = min(end, entry.schedule.lastDay)
                guard first <= last else { return true }
                return !(first.ordinal...last.ordinal).contains {
                    display.includes(weekday: AccountDay(ordinal: $0).weekday, in: timeline.mode)
                }
            }
        }
        var lists = [String: String](), tags = [String: String]()
        for row in records {
            if row.key.kind == "project" { lists[row.key.id] = row.payload["color"]?.string }
            if row.key.kind == "tag" { tags[row.key.id] = row.payload["color"]?.string }
        }
        for i in entries.indices {
            entries[i].color = display.color(for: entries[i].record, lists: lists, tags: tags)
        }
        hasRecurringEvents = recurring
        hasHiddenEvents = hiddenEvents
        entries.sort { a, b in
            if a.schedule.start != b.schedule.start { return a.schedule.start < b.schedule.start }
            if a.schedule.lastDay != b.schedule.lastDay { return a.schedule.lastDay > b.schedule.lastDay }
            if a.id.kind != b.id.kind { return a.id.kind < b.id.kind }
            return a.record.calendarID.utf8.lexicographicallyPrecedes(b.record.calendarID.utf8)
        }
        self.entries = entries
        switch timeline.mode {
        case .month, .multiWeek, .year, .agenda:
            spans = []
            timed = [:]
            return
        case .day, .multiDay, .week: break
        }
        var occupiedThrough = [Int]()
        var spans = [Span](), timed = [AccountDay: [Entry]]()
        for entry in entries {
            let schedule = entry.schedule
            guard let from = days.firstIndex(where: { $0 >= schedule.start.day }),
                  let through = days.lastIndex(where: { $0 <= schedule.lastDay }), from <= through else { continue }
            if schedule.inAllDayLane {
                let row = occupiedThrough.firstIndex { $0 < from } ?? occupiedThrough.count
                if row == occupiedThrough.count { occupiedThrough.append(through) }
                else { occupiedThrough[row] = through }
                spans.append(Span(entry: entry, columns: from...through, row: row))
            } else {
                for i in from...through { timed[days[i], default: []].append(entry) }
            }
        }
        self.spans = spans
        self.timed = timed
    }
}

extension AccountClock {
    /// Resolve a civil time using the earlier interval at a fold and the
    /// pre-transition offset at a gap. Work on the proleptic wire calendar.
    func resolve(_ day: AccountDay, second: Int) -> Date? {
        guard (0..<86400).contains(second) else { return nil }
        let wall = (day.ordinal - AccountDay.unixEpoch) * 86400 + second
        func instant(_ seconds: Int) -> Date { Date(timeIntervalSince1970: Double(seconds)) }
        let before = zone.secondsFromGMT(for: instant(wall - 86400))
        let after = zone.secondsFromGMT(for: instant(wall + 86400))
        let first = wall - before
        let last = wall - after
        let utc: Int
        if zone.secondsFromGMT(for: instant(first)) == before { utc = first }
        else if zone.secondsFromGMT(for: instant(last)) == after { utc = last }
        else { utc = first }
        guard utc >= -AccountDay.unixEpoch * 86400,
              utc < (AccountDay.last + 1 - AccountDay.unixEpoch) * 86400 else { return nil }
        return instant(utc)
    }
}
