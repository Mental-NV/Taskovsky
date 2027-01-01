import Foundation

/// Supported v3 task series. The original start always counts as the first occurrence.
public struct PersonalTaskRepeat: Sendable, Equatable {
    public enum Frequency: String, Sendable { case daily, weekly, monthly, yearly, custom }
    public enum Workday: String, Sendable { case first, last }
    public enum Issue: Error, Equatable { case interval, count, ending, selection, unsupported, missingStart }
    public let frequency: Frequency
    public let interval: Int
    public let count: Int?
    public let until: AccountDay?
    let pattern: WireValue?
    public let workday: Workday?
    public let selection: Selection?

    public enum Anchor: String, Sendable { case scheduled, completion }
    public let anchor: Anchor
    public let skipWeekends: Bool
    public let weeklyDays: [Int]
    public var anchorZone: String? { pattern?["anchorZone"]?.string }
    public var weekStart: Int? { pattern?["weekStart"]?.integer.map { Int($0 % 7) + 1 } }

    public init(_ frequency: Frequency, interval: Int, count: Int?, until: AccountDay? = nil,
                anchorZone: String? = nil, firstWeekday: Int = 2,
                weeklyDay: Int? = nil, workday: Workday? = nil, selection: Selection? = nil,
                anchor: Anchor = .scheduled, skipWeekends: Bool = false, weeklyDays: [Int] = []) throws {
        let weekdays = weeklyDay.map { [$0] } ?? weeklyDays
        guard weeklyDay == nil || weeklyDays.isEmpty,
              weekdays.isEmpty || frequency == .weekly && anchor == .scheduled,
              weekdays.allSatisfy({ (1...7).contains($0) }), Set(weekdays).count == weekdays.count,
              frequency != .custom || !skipWeekends,
              workday == nil || !skipWeekends && selection == nil && frequency == .monthly else { throw Issue.selection }
        if anchor == .completion {
            guard frequency != .custom, workday == nil, selection == nil else { throw Issue.selection }
        } else if selection == nil, workday == nil, frequency != .daily, frequency != .weekly {
            throw Issue.unsupported
        }
        guard (1...365).contains(interval) else { throw Issue.interval }
        guard count.map({ (1...10000).contains($0) }) ?? true else { throw Issue.count }
        self.frequency = frequency
        self.interval = interval
        self.count = count
        self.until = until
        self.workday = workday
        self.selection = selection
        self.anchor = anchor
        self.skipWeekends = skipWeekends
        self.weeklyDays = weekdays
        // The separate Ending command keeps an existing pattern even when clearing Until.
        if until != nil || workday != nil || selection != nil || anchor == .completion ||
            skipWeekends || !weekdays.isEmpty || anchorZone != nil {
            let zone = anchorZone ?? TimeZone.current.identifier
            guard until == nil || count == nil, (1...7).contains(firstWeekday),
                  TimeZone(identifier: zone) != nil else { throw Issue.ending }
            var fields: [String: WireValue] = [
                "anchor": .string(anchor.rawValue), "anchorZone": .string(zone),
                "weekStart": .integer(Int64((firstWeekday + 5) % 7 + 1)),
                "weekdays": .array(weekdays.map { .integer(Int64($0)) }),
                "monthDays": .array([]), "months": .array([]), "ordinal": .null,
                "workday": .string(workday?.rawValue ?? "none"), "skipWeekends": .bool(skipWeekends),
                "until": until.map { .string($0.value) } ?? .null
            ]
            try selection?.write(to: &fields, frequency: frequency, interval: interval)
            pattern = .object(fields)
        } else {
            pattern = nil
        }
    }

    /// RepeatDialog.OnApply omits the pattern for a simple scheduled cadence.
    /// Editing only the ending uses changingEnding instead and retains every selector.
    public static func editorRule(_ frequency: Frequency, start: AccountDay, interval: Int, count: Int?,
                                  until: AccountDay?, prior: Self?, firstWeekday: Int,
                                  workday: Workday?, selection: Selection?, anchor: Anchor,
                                  skipWeekends: Bool, weeklyDays: [Int]) throws -> Self {
        let basic = (frequency == .daily || frequency == .weekly) && anchor == .scheduled && until == nil &&
            !skipWeekends && (weeklyDays.isEmpty || frequency == .weekly && weeklyDays == [(start.weekday + 6) % 7 + 1])
        return try Self(frequency, interval: interval, count: count, until: until,
                        anchorZone: basic ? nil : prior?.anchorZone, firstWeekday: firstWeekday,
                        workday: workday, selection: selection, anchor: anchor, skipWeekends: skipWeekends,
                        weeklyDays: basic ? [] : weeklyDays)
    }

    public func changingCadence(_ frequency: Frequency, interval: Int, workday: Workday? = nil,
                                selection: Selection? = nil, firstWeekday: Int = 2) throws -> Self {
        let selected = selection ?? (frequency == self.frequency && workday == nil ? self.selection : nil)
        let choice = frequency == .monthly && selected == nil ? workday ?? self.workday : nil
        if self.frequency == frequency && self.interval == interval && choice == self.workday && selected == self.selection {
            return self
        }
        let first = weekStart ?? firstWeekday
        return try Self(frequency, interval: interval, count: count, until: until,
                        anchorZone: anchorZone, firstWeekday: first, workday: choice, selection: selected,
                        anchor: frequency == .custom ? .scheduled : anchor,
                        skipWeekends: skipWeekends && frequency != .custom && choice == nil,
                        weeklyDays: frequency == .weekly ? weeklyDays : [])
    }

    public func changingEnding(count: Int?, until: AccountDay?, firstWeekday: Int) throws -> Self {
        if self.count == count && self.until == until { return self }
        let first = weekStart ?? firstWeekday
        return try Self(frequency, interval: interval, count: count, until: until,
                        anchorZone: anchorZone, firstWeekday: first, workday: workday, selection: selection,
                        anchor: anchor, skipWeekends: skipWeekends, weeklyDays: weeklyDays)
    }

    // CalendarRecurrence.ExpandMonthlyWorkdays examines the origin month too.
    // Skip a candidate equal to the original start, and keep the interval anchored
    // there even when exclusions remove one or more subsequent dates.
    private func nominal(start: AccountDay, offset: Int) -> AccountDay? {
        guard offset >= 0, offset < (count ?? AccountDay.last + 1) else { return nil }
        let result: AccountDay?
        if offset == 0 {
            result = start
        } else if let selection {
            result = selection.date(after: start, interval: interval, offset: offset, skipWeekends: skipWeekends)
        } else if let workday {
            func boundary(_ month: AccountDay) -> AccountDay? {
                let date = workday == .first ? month.monthStart : month.monthEnd
                switch date.weekday {
                case 6: return date.adding(days: workday == .first ? 2 : -1)
                case 0: return date.adding(days: workday == .first ? 1 : -2)
                default: return date
                }
            }
            guard let initial = boundary(start) else { return nil }
            let period = initial > start ? offset - 1 : offset
            result = start.shifted(months: period * interval).flatMap(boundary)
        } else {
            result = intervalDate(after: start, offset: offset)
        }
        guard let result, until.map({ result <= $0 }) ?? true else { return nil }
        return result
    }

    /// Preview subsequent dates only. Seek to the visible range even when a
    /// draft's first occurrence is years earlier than the picker month.
    public func previewDates(start: AccountDay, first: AccountDay, last: AccountDay) -> Set<AccountDay> {
        guard anchor == .scheduled, first <= last, start < last, startIssue(start) == nil else { return [] }
        var low = 1, high = min(count ?? AccountDay.last + 1, start.days(until: last) + 1)
        while low < high {
            let mid = low + (high - low) / 2
            if let day = nominal(start: start, offset: mid), day < first { low = mid + 1 }
            else { high = mid }
        }
        var days = Set<AccountDay>()
        while let day = nominal(start: start, offset: low), day <= last {
            days.insert(day)
            low += 1
        }
        return days
    }

    init?(_ series: WireValue) {
        guard let name = series["frequency"]?.string, let frequency = Frequency(rawValue: name),
              let every = series["interval"]?.integer else { return nil }
        let count = series["count"]?.integer.map(Int.init)
        guard let options = series["pattern"] else {
            guard series["cursorStart"] == nil,
                  let basic = try? Self(frequency, interval: Int(every), count: count) else { return nil }
            self = basic
            return
        }
        // Require an exact supported shape. Never render an unknown rule as a simpler cadence.
        let limit = options["until"]?.string.flatMap(AccountDay.init)
        let workday = options["workday"]?.string.flatMap(Workday.init(rawValue:))
        guard let name = options["anchor"]?.string, let anchor = Anchor(rawValue: name),
              case .bool(let skip)? = options["skipWeekends"],
              let zone = options["anchorZone"]?.string, let week = options["weekStart"]?.integer,
              (1...7).contains(week), series["mode"] != .string("instant") || series["timeZone"] == .string(zone),
              let origin = series["originStart"]?.string, let first = AccountDay(String(origin.prefix(10))),
              limit.map({ $0 >= first }) ?? true, let index = series["nextIndex"]?.integer, case .bool(let finished)? = series["finished"],
              let rule = try? Self(frequency, interval: Int(every), count: count, until: limit, anchorZone: zone,
                                   firstWeekday: Int(week % 7) + 1,
                                   workday: workday, selection: Selection.read(options), anchor: anchor, skipWeekends: skip,
                                   weeklyDays: frequency == .weekly ? options["weekdays"]?.array?.compactMap { $0.integer.map(Int.init) } ?? [] : []),
              rule.startIssue(first) == nil, rule.pattern == options else { return nil }
        if finished {
            guard series["cursorStart"] == .null else { return nil }
        } else {
            guard let cursor = rule.cursor(series, index: Int(index)),
                  series["cursorStart"] == .string(cursor) else { return nil }
        }
        self = rule
    }

    private func cursor(_ series: WireValue, index: Int) -> String? {
        let anchor = Int(series["anchorIndex"]?.integer ?? 0)
        guard (0...AccountDay.last).contains(anchor), (anchor...AccountDay.last).contains(index),
              let origin = series["originStart"]?.string, let day = AccountDay(String(origin.prefix(10))) else { return nil }
        if self.anchor == .completion && index != anchor {
            guard series["nextIndex"]?.integer == Int64(index), index < Self.limit(series),
                  let cursor = series["cursorStart"]?.string, let date = AccountDay(String(cursor.prefix(10))),
                  until.map({ date <= $0 }) ?? true else { return nil }
            return date.value + origin.dropFirst(10)
        }
        guard let next = nominal(start: day, offset: index - anchor) else { return nil }
        return next.value + origin.dropFirst(10)
    }

    static func id(_ account: UUID, _ series: String, _ index: Int) -> String {
        // Entity IDs only contain ASCII letters, digits, underscores and hyphens.
        "occ_" + digest("[\"\(account.uuidString.lowercased())\",\"\(series)\",\"\(index)\"]")
    }

    static func wall(_ day: AccountDay, _ second: Int) -> String {
        day.value + String(format: "T%02d:%02d:%02d", second / 3600, second / 60 % 60, second % 60)
    }

    /// The civil clock is shared by event parts and tasks. It carries no
    /// task template, project, completion state or persistence identity.
    static func recurrenceClock(_ original: WireValue) throws -> [String: WireValue] {
        guard let start = original["start"]?.string,
              let mode = original["mode"]?.string, let zone = original["timeZone"] else { throw Issue.missingStart }
        let clock = AccountClock(zone: zone.string.flatMap(TimeZone.init(identifier:)) ?? .gmt)
        let anchor = clock.position(start, mode: mode)
        let allDay = mode == "allDay"
        let origin = allDay ? anchor.day.value : Self.wall(anchor.day, anchor.second)
        let span: WireValue = original["due"]?.string.map {
            let end = clock.position($0, mode: mode)
            return .integer(Int64((end.total - anchor.total) / (allDay ? 86400 : 1)))
        } ?? .null
        return ["mode": .string(mode), "timeZone": zone, "originStart": .string(origin), "span": span,
                "nextIndex": .integer(0), "finished": .bool(false)]
    }

    var ruleFields: [String: WireValue] {
        var rule: [String: WireValue] = [
            "frequency": .string(frequency.rawValue), "interval": .integer(Int64(interval)),
            "count": count.map { .integer(Int64($0)) } ?? .null
        ]
        rule["pattern"] = pattern
        return rule
    }

    func create(_ input: WireValue) throws -> WireValue {
        let contract = try Contract.load(3)
        guard contract.acceptsPayload("task", input), var task = input.object,
              input["itemType"] == .string("task"), input["lifecycle"] == .string("active"),
              input["status"] == .string("open"), let project = task["projectId"] else { throw Issue.unsupported }
        guard let original = task["schedule"] else { throw Issue.missingStart }
        var fields = try Self.recurrenceClock(original)
        fields.merge(ruleFields) { _, new in new }
        task["reminders"] = .array((task["reminders"]?.array ?? []).map { rule in
            var fields = rule.object ?? [:]
            fields.removeValue(forKey: "snooze")
            return .object(fields)
        })
        fields["projectId"] = project
        fields["template"] = .object(task)
        if var options = pattern?.object {
            guard let origin = fields["originStart"]?.string, let day = AccountDay(String(origin.prefix(10))) else {
                throw Issue.missingStart
            }
            if let issue = startIssue(day) { throw issue }
            if fields["mode"] == .string("instant") { options["anchorZone"] = fields["timeZone"] }
            fields["pattern"] = .object(options)
            fields["cursorStart"] = .string(origin)
        }
        let value = WireValue.object(fields)
        guard contract.acceptsPayload("series", value), Self.schedule(value, index: 0) == original
        else { throw Issue.unsupported }
        return value
    }

    private static func limit(_ series: WireValue) -> Int {
        let anchor = Int(series["anchorIndex"]?.integer ?? 0)
        let end = AccountDay.last + 1
        return min(end, anchor + Int(series["count"]?.integer ?? Int64(end)),
                   Int(series["endBeforeIndex"]?.integer ?? Int64(end)))
    }

    /// Keep a nominal origin even when a gap pushes the resolved start
    /// into a different hour. An earlier occurrence never becomes the anchor.
    static func schedule(_ series: WireValue, index: Int) -> WireValue? {
        Self(series)?.scheduleValue(series, index: index)
    }

    private func scheduleValue(_ series: WireValue, index: Int) -> WireValue? {
        let anchor = Int(series["anchorIndex"]?.integer ?? 0)
        guard index >= anchor, index < Self.limit(series),
              let mode = series["mode"]?.string, let zone = series["timeZone"],
              let origin = series["originStart"]?.string, origin.utf8.count == (mode == "allDay" ? 10 : 19)
        else { return nil }
        let clock = zone.string.flatMap(TimeZone.init(identifier:)).map(AccountClock.init(zone:))
        if mode == "instant" && clock == nil || mode == "floating" && zone != .null { return nil }
        let civil = AccountClock(zone: .gmt).position(origin, mode: mode == "allDay" ? mode : "floating")
        let day: AccountDay
        if self.anchor == .completion && index != anchor {
            guard let current = cursor(series, index: index), let date = AccountDay(String(current.prefix(10))) else { return nil }
            day = date
        } else {
            guard let date = nominal(start: civil.day, offset: index - anchor) else { return nil }
            day = date
        }
        if pattern != nil, index != anchor, index < Int(series["nextIndex"]?.integer ?? 0) { return nil }
        func stamp(_ offset: Int) -> String? {
            if mode == "allDay" { return day.adding(days: offset)?.value }
            let total = civil.second + offset
            guard let date = day.adding(days: total / 86400) else { return nil }
            let second = total % 86400
            if mode == "floating" { return Self.wall(date, second) }
            guard let instant = clock?.resolve(date, second: second) else { return nil }
            return try? PersonalTaskReminder.stamp(instant)
        }
        guard let start = stamp(0) else { return nil }
        var due: WireValue = .null
        if let span = series["span"]?.integer {
            guard let value = stamp(Int(span)) else { return nil }
            due = .string(max(start, value))
        }
        return .object(["mode": .string(mode), "timeZone": zone, "start": .string(start), "due": due])
    }

    /// Match Core FutureSchedules. Seek on the end date to include
    /// overlapping multi-day items without walking years of past dates.
    static func futureSchedules(_ series: WireValue, first: AccountDay, last: AccountDay,
                                clock: AccountClock) -> [(index: Int, schedule: WireValue)] {
        Self(series)?.project(series, first: first, last: last, clock: clock) ?? []
    }

    /// Parse the selection just once per series, even for a thousand custom
    /// dates. A civil rule contributes at most one nominal date per day.
    func project(_ series: WireValue, first: AccountDay, last: AccountDay,
                 clock: AccountClock) -> [(index: Int, schedule: WireValue)] {
        guard series["template"]?["lifecycle"] == .string("active") else { return [] }
        return futureDates(series, first: first, last: last, clock: clock)
    }

    func futureDates(_ series: WireValue, first: AccountDay, last: AccountDay,
                     clock: AccountClock) -> [(index: Int, schedule: WireValue)] {
        guard anchor == .scheduled, first <= last, series["finished"] == .bool(false),
              let current = series["nextIndex"]?.integer else { return [] }
        let excluded = Set(series["excludedIndexes"]?.array?.compactMap(\.integer) ?? [])
        var stop = Self.limit(series)
        if let cursor = series["cursorStart"]?.string, let day = AccountDay(String(cursor.prefix(10))),
           series["mode"] != .string("instant") {
            stop = min(stop, Int(current) + day.days(until: last) + 1)
        }
        var low = Int(current) + 1, high = stop
        while low < high {
            let mid = low + (high - low) / 2
            if let value = scheduleValue(series, index: mid), let dates = AccountSchedule(value, clock: clock),
               (dates.due ?? dates.start).day < first { low = mid + 1 }
            else { high = mid }
        }
        var result: [(Int, WireValue)] = []
        while low < stop {
            guard let value = scheduleValue(series, index: low), let dates = AccountSchedule(value, clock: clock),
                  dates.start.day <= last else { break }
            if !excluded.contains(Int64(low)) { result.append((low, value)) }
            low += 1
        }
        return result
    }

    static func advance(_ series: WireValue, resolvedAt: Date? = nil) throws -> WireValue {
        guard var fields = series.object, series["finished"] == .bool(false),
              let index = series["nextIndex"]?.integer, let rule = Self(series),
              rule.scheduleValue(series, index: Int(index)) != nil
        else { throw Issue.unsupported }
        var excluded = Set(series["excludedIndexes"]?.array?.compactMap(\.integer) ?? [])
        var next = index + 1
        if rule.anchor == .completion {
            guard let resolvedAt, let zone = rule.anchorZone.flatMap(TimeZone.init(identifier:)),
                  let origin = series["originStart"]?.string else { throw Issue.unsupported }
            // Completion patterns have no hypothetical future. Resolve the next
            // civil day only now, using the same instant sent with the command.
            let day = AccountClock(zone: zone).local(resolvedAt).day
            if let date = rule.nominal(start: day, offset: 1) {
                fields["cursorStart"] = .string(date.value + origin.dropFirst(10))
            } else {
                fields["cursorStart"] = .null
            }
        }
        func hasNext() -> Bool {
            fields["nextIndex"] = .integer(next)
            let source = rule.anchor == .completion ? WireValue.object(fields) : series
            return rule.scheduleValue(source, index: Int(next)) != nil
        }
        var finished = !hasNext()
        while !finished && excluded.remove(next) != nil {
            next += 1
            finished = !hasNext()
        }
        fields["nextIndex"] = .integer(next)
        fields["finished"] = .bool(finished)
        if series["pattern"] != nil {
            if finished { fields["cursorStart"] = .null }
            else {
                guard let cursor = rule.cursor(.object(fields), index: Int(next)) else { throw Issue.unsupported }
                fields["cursorStart"] = .string(cursor)
            }
        }
        fields["excludedIndexes"] = finished || excluded.isEmpty ? nil : .array(excluded.sorted().map(WireValue.integer))
        if finished { fields.removeValue(forKey: "linkedTaskId") }
        return .object(fields)
    }
}

/// A generated head is virtual until resolved. A linked one keeps the
/// original task identifier, even on its terminal completion.
public struct PersonalTaskOccurrence: Sendable, Equatable {
    public let series: RecordKey
    public let index: Int
    public let rule: PersonalTaskRepeat
    public let remaining: Int?
    let original: WireValue
    public var linked: Bool { original["linkedTaskId"] != nil }
    public var number: Int { index + 1 }
}

extension PersonalTaskRepeat {
    static func head(of record: AccountRecord, linked: AccountRecord? = nil) -> AccountRecord? {
        let series = record.payload
        guard record.key.kind == "series", record.key.scope == .personal, record.schema == 3,
              series["finished"] == .bool(false), series["linkedTaskId"]?.string == linked?.key.id,
              let rule = Self(series), let key = series["nextIndex"]?.integer,
              var task = series["template"]?.object, let schedule = rule.scheduleValue(series, index: Int(key)) else { return nil }
        task["schedule"] = schedule
        let index = Int(key)
        var head: AccountRecord
        if let linked {
            guard linked.key.profile == record.key.profile, linked.key.kind == "task", linked.key.scope == .personal,
                  linked.payload == .object(task) else { return nil }
            head = linked
        } else {
            guard let item = try? occurrenceTask(record.key, index, payload: .object(task)) else { return nil }
            head = item
        }
        let end = limit(series)
        let excluded = series["excludedIndexes"]?.array?.filter { ($0.integer ?? .max) < end }.count ?? 0
        let remaining = rule.count == nil && series["endBeforeIndex"] == nil ? nil : end - index - excluded
        head.occurrence = PersonalTaskOccurrence(series: record.key, index: index, rule: rule,
                                                remaining: remaining, original: series)
        return head
    }

    static func occurrenceTask(_ key: RecordKey, _ index: Int, payload: WireValue) throws -> AccountRecord {
        try AccountRecord(image: .object([
            "kind": .string("task"), "entityId": .string(id(key.profile.account, key.id, index)),
            "version": .string("1"), "schemaVersion": .integer(3), "deleted": .bool(false), "payload": payload
        ]), profile: key.profile, contract: Contract.load(3))
    }
}

extension ReplicaSnapshot {
    var planningRecords: [AccountRecord] {
        guard schema == 3 else { return Array(records.values) }
        var result = records
        for record in records.values where record.key.kind == "series" && record.key.scope == .personal {
            let linked = record.payload["linkedTaskId"]?.string.flatMap { id in
                try? RecordKey(profile: record.key.profile, scope: .personal, kind: "task", id: id)
            }.flatMap { records[$0] }
            guard let task = PersonalTaskRepeat.head(of: record, linked: linked),
                  linked != nil || records[task.key] == nil else { continue }
            result[task.key] = task
        }
        return Array(result.values)
    }
}
