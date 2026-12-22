import Foundation

/// The basic scheduled forms of the v3 series contract. The count includes
/// the first occurrence. A weekly rule repeats on the anchor's weekday.
public struct PersonalTaskRepeat: Sendable, Equatable {
    public enum Frequency: String, Sendable { case daily, weekly }
    public enum Issue: Error, Equatable { case interval, count, ending, unsupported, missingStart }
    public let frequency: Frequency
    public let interval: Int
    public let count: Int?
    public let until: AccountDay?
    private let pattern: WireValue?
    private var strideDays: Int { interval * (frequency == .weekly ? 7 : 1) }

    public init(_ frequency: Frequency, interval: Int, count: Int?, until: AccountDay? = nil,
                anchorZone: String? = nil, firstWeekday: Int = 2,
                weeklyDay: Int? = nil) throws {
        guard (1...365).contains(interval) else { throw Issue.interval }
        guard count.map({ (1...10000).contains($0) }) ?? true else { throw Issue.count }
        self.frequency = frequency
        self.interval = interval
        self.count = count
        self.until = until
        if let until {
            let anchorZone = anchorZone ?? TimeZone.current.identifier
            guard count == nil, (1...7).contains(firstWeekday), TimeZone(identifier: anchorZone) != nil,
                  weeklyDay.map({ frequency == .weekly && (1...7).contains($0) }) ?? true else { throw Issue.ending }
            pattern = .object([
                "anchor": .string("scheduled"), "anchorZone": .string(anchorZone),
                "weekStart": .integer(Int64((firstWeekday + 5) % 7 + 1)),
                "weekdays": .array(weeklyDay.map { [.integer(Int64($0))] } ?? []),
                "monthDays": .array([]), "months": .array([]), "ordinal": .null,
                "workday": .string("none"), "skipWeekends": .bool(false), "until": .string(until.value)
            ])
        } else {
            guard weeklyDay == nil else { throw Issue.ending }
            pattern = nil
        }
    }

    public func changingCadence(_ frequency: Frequency, interval: Int) throws -> Self {
        if self.frequency == frequency && self.interval == interval { return self }
        let week = Int(pattern?["weekStart"]?.integer ?? 1)
        return try Self(frequency, interval: interval, count: count, until: until,
                        anchorZone: pattern?["anchorZone"]?.string, firstWeekday: week % 7 + 1)
    }

    /// The picker previews subsequent nominal days. The selected date already counts as occurrence one.
    public func previewDates(start: AccountDay, first: AccountDay, last: AccountDay) -> Set<AccountDay> {
        guard first <= last, start < last, until.map({ $0 >= start }) ?? true else { return [] }
        let lower = max(1, (start.days(until: first) + strideDays - 1) / strideDays)
        let upper = min((count ?? AccountDay.last + 1) - 1,
                        start.days(until: min(last, until ?? last)) / strideDays)
        guard lower <= upper else { return [] }
        return Set((lower...upper).compactMap { start.adding(days: $0 * strideDays) })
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
        // Only a scheduled interval on the original weekday has a constant civil stride.
        // Leave completion anchors and more complex patterns to the full rule evaluator.
        guard let zone = options["anchorZone"]?.string, let week = options["weekStart"]?.integer,
              (1...7).contains(week), series["mode"] != .string("instant") || series["timeZone"] == .string(zone),
              let limit = options["until"]?.string.flatMap(AccountDay.init),
              let origin = series["originStart"]?.string, let first = AccountDay(String(origin.prefix(10))),
              limit >= first, let index = series["nextIndex"]?.integer, case .bool(let finished)? = series["finished"],
              let rule = try? Self(frequency, interval: Int(every), count: count, until: limit, anchorZone: zone,
                                   firstWeekday: Int(week % 7) + 1,
                                   weeklyDay: options["weekdays"]?.array?.isEmpty == false ? (first.weekday + 6) % 7 + 1 : nil),
              rule.pattern == options else { return nil }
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
              let origin = series["originStart"]?.string, let day = AccountDay(String(origin.prefix(10))),
              let next = day.adding(days: (index - anchor) * strideDays), let until, next <= until else { return nil }
        return next.value + origin.dropFirst(10)
    }

    static func id(_ account: UUID, _ series: String, _ index: Int) -> String {
        // Entity IDs only contain ASCII letters, digits, underscores and hyphens.
        "occ_" + digest("[\"\(account.uuidString.lowercased())\",\"\(series)\",\"\(index)\"]")
    }

    private static func wall(_ day: AccountDay, _ second: Int) -> String {
        day.value + String(format: "T%02d:%02d:%02d", second / 3600, second / 60 % 60, second % 60)
    }

    func create(_ input: WireValue) throws -> WireValue {
        let contract = try Contract.load(3)
        guard contract.acceptsPayload("task", input), var task = input.object,
              input["itemType"] == .string("task"), input["lifecycle"] == .string("active"),
              input["status"] == .string("open"), let project = task["projectId"] else { throw Issue.unsupported }
        guard let original = task["schedule"], let start = original["start"]?.string,
              let mode = original["mode"]?.string, let zone = original["timeZone"] else { throw Issue.missingStart }
        let clock = AccountClock(zone: zone.string.flatMap(TimeZone.init(identifier:)) ?? .gmt)
        let anchor = clock.position(start, mode: mode)
        let allDay = mode == "allDay"
        let origin = allDay ? anchor.day.value : Self.wall(anchor.day, anchor.second)
        let span: WireValue = original["due"]?.string.map {
            let end = clock.position($0, mode: mode)
            return .integer(Int64((end.total - anchor.total) / (allDay ? 86400 : 1)))
        } ?? .null
        task["reminders"] = .array((task["reminders"]?.array ?? []).map { rule in
            var fields = rule.object ?? [:]
            fields.removeValue(forKey: "snooze")
            return .object(fields)
        })
        var fields: [String: WireValue] = [
            "projectId": project, "template": .object(task), "mode": .string(mode), "timeZone": zone,
            "originStart": .string(origin), "span": span, "frequency": .string(frequency.rawValue),
            "interval": .integer(Int64(interval)), "count": count.map { .integer(Int64($0)) } ?? .null,
            "nextIndex": .integer(0), "finished": .bool(false)
        ]
        if var options = pattern?.object {
            guard let until, until >= anchor.day else { throw Issue.ending }
            if mode == "instant" { options["anchorZone"] = zone }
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
        let anchor = Int(series["anchorIndex"]?.integer ?? 0)
        guard index >= anchor, index < limit(series), let rule = Self(series),
              let mode = series["mode"]?.string, let zone = series["timeZone"],
              let origin = series["originStart"]?.string, origin.utf8.count == (mode == "allDay" ? 10 : 19)
        else { return nil }
        let clock = zone.string.flatMap(TimeZone.init(identifier:)).map(AccountClock.init(zone:))
        if mode == "instant" && clock == nil || mode == "floating" && zone != .null { return nil }
        let civil = AccountClock(zone: .gmt).position(origin, mode: mode == "allDay" ? mode : "floating")
        let days = (index - anchor) * rule.strideDays
        guard let day = civil.day.adding(days: days), rule.until.map({ day <= $0 }) ?? true else { return nil }
        if rule.until != nil, index != anchor, index < Int(series["nextIndex"]?.integer ?? 0) { return nil }
        func stamp(_ offset: Int) -> String? {
            if mode == "allDay" { return day.adding(days: offset)?.value }
            let total = civil.second + offset
            guard let date = day.adding(days: total / 86400) else { return nil }
            let second = total % 86400
            if mode == "floating" { return wall(date, second) }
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
        guard first <= last, series["finished"] == .bool(false),
              series["template"]?["lifecycle"] == .string("active"),
              let current = series["nextIndex"]?.integer, Self(series) != nil else { return [] }
        let excluded = Set(series["excludedIndexes"]?.array?.compactMap(\.integer) ?? [])
        let stop = limit(series)
        var low = Int(current) + 1, high = stop
        while low < high {
            let mid = low + (high - low) / 2
            if let value = schedule(series, index: mid), let dates = AccountSchedule(value, clock: clock),
               (dates.due ?? dates.start).day < first { low = mid + 1 }
            else { high = mid }
        }
        var result: [(Int, WireValue)] = []
        while low < stop {
            guard let value = schedule(series, index: low), let dates = AccountSchedule(value, clock: clock),
                  dates.start.day <= last else { break }
            if !excluded.contains(Int64(low)) { result.append((low, value)) }
            low += 1
        }
        return result
    }

    static func advance(_ series: WireValue) throws -> WireValue {
        guard var fields = series.object, series["finished"] == .bool(false),
              let index = series["nextIndex"]?.integer, schedule(series, index: Int(index)) != nil
        else { throw Issue.unsupported }
        var excluded = Set(series["excludedIndexes"]?.array?.compactMap(\.integer) ?? [])
        var next = index + 1
        var finished = schedule(series, index: Int(next)) == nil
        while !finished && excluded.remove(next) != nil {
            next += 1
            finished = schedule(series, index: Int(next)) == nil
        }
        fields["nextIndex"] = .integer(next)
        fields["finished"] = .bool(finished)
        if series["pattern"] != nil {
            if finished { fields["cursorStart"] = .null }
            else {
                guard let cursor = Self(series)?.cursor(series, index: Int(next)) else { throw Issue.unsupported }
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
              var task = series["template"]?.object, let schedule = schedule(series, index: Int(key)) else { return nil }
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
