import Foundation

/// A private countdown repeats in its own civil calendar. Its Calendar bars
/// are always all-day, even when the detail counts down to a UTC instant.
public struct AccountCountdown: Sendable {
    public struct Display: Equatable, Sendable {
        public let target: AccountDay
        public let days: Int
        public let age: Int?
        public let remaining: TimeInterval?
    }

    public let name: String
    public let type: String
    public let remark: String
    public let timeZone: String
    public let ignoreYear: Bool
    private let clock: AccountClock
    private let anchor: AccountClock.Position
    private let instant: Date?
    private let frequency: String
    private let interval: Int
    private let holiday: String?
    private let up: Bool
    private let dayOne: Bool
    private let showAge: Bool

    init?(_ record: AccountRecord) {
        guard record.schema == 3, record.key.kind == "countdown", record.key.scope == .personal,
              !record.deleted else { return nil }
        let value = record.payload, details = value["details"]
        guard details?["archived"] != .bool(true), let name = value["name"]?.string,
              let text = value["target"]?.string, let identifier = value["timeZone"]?.string,
              let zone = TimeZone(identifier: identifier) else { return nil }
        let clock = AccountClock(zone: zone)
        self.clock = clock
        timeZone = identifier
        if value["mode"] == .string("instant") {
            let utc = PersonalTaskReminder.instant(text)
            instant = utc
            anchor = clock.local(utc)
        } else {
            guard let day = AccountDay(text) else { return nil }
            instant = nil
            anchor = .init(day: day, second: 0)
        }
        self.name = name
        type = details?["type"]?.string ?? "countdown"
        remark = details?["remark"]?.string ?? ""
        frequency = details?["frequency"]?.string ?? "none"
        interval = Int(details?["interval"]?.integer ?? 1)
        holiday = details?["holidayRule"]?.string
        up = details?["direction"] == .string("up")
        ignoreYear = details?["ignoreYear"] == .bool(true)
        dayOne = details?["dayOne"] == .bool(true)
        showAge = details?["showAge"] == .bool(true)
    }

    public func display(at now: Date) -> Display {
        let today = clock.local(now).day
        let target = up ? anchor.day : next(onOrAfter: today) ?? anchor.day
        var days = today.days(until: target)
        if days <= 0, !ignoreYear, dayOne, frequency == "none" || up { days -= 1 }
        let age = showAge && type == "birthday" && !up && !ignoreYear && frequency == "yearly" && interval == 1
            ? target.components.year - anchor.day.components.year : nil
        let end = instant.flatMap { target == anchor.day ? $0 : clock.resolve(target, second: anchor.second) }
        return .init(target: target, days: days, age: age, remaining: end?.timeIntervalSince(now))
    }

    func dates(from first: AccountDay, through last: AccountDay) -> [AccountDay] {
        var days = [AccountDay]()
        var cursor = next(onOrAfter: first)
        while let day = cursor, day <= last {
            days.append(day)
            cursor = day.adding(days: 1).flatMap(next(onOrAfter:))
        }
        return days
    }

    private func next(onOrAfter cutoff: AccountDay) -> AccountDay? {
        let first = anchor.day
        if first >= cutoff { return first }
        if let holiday { return CountdownHoliday.next(holiday, from: cutoff) }
        switch frequency {
        case "daily", "weekly":
            let step = interval * (frequency == "weekly" ? 7 : 1)
            return first.adding(days: ((first.days(until: cutoff) + step - 1) / step) * step)
        case "monthly", "yearly":
            let origin = first.components, end = cutoff.components
            let months = (end.year - origin.year) * 12 + end.month - origin.month
            let step = interval * (frequency == "yearly" ? 12 : 1)
            var offset = months / step * step
            while let day = first.shifted(months: offset) {
                if day >= cutoff, frequency == "yearly" || day.components.day == origin.day { return day }
                offset += step
            }
            return nil
        default: return nil
        }
    }
}

/// Moving rules in CountdownHoliday.cs. The lunar table used for Calendar
/// captions includes 1900, but the reference holiday range begins in 1901.
private enum CountdownHoliday {
    private static let lunar: [String: (month: Int, day: Int)] = [
        "lunarEve": (12, 30), "springFestival": (1, 1), "lanternFestival": (1, 15),
        "dragonBoat": (5, 5), "qixi": (7, 7), "ghostFestival": (7, 15),
        "midAutumn": (8, 15), "doubleNinth": (9, 9),
        "littleNewYearNorth": (12, 23), "littleNewYearSouth": (12, 24)
    ]
    private static let fifth: Set<Int> = [
        2026, 2027, 2030, 2031, 2034, 2035, 2038, 2039, 2043, 2047, 2051, 2055, 2059, 2063, 2067, 2071
    ]

    static func next(_ key: String, from cutoff: AccountDay) -> AccountDay? {
        let years = lunar[key] != nil ? 1901...2100 : key == "qingming" ? 2024...2099 : 1...9999
        let start = max(years.lowerBound, cutoff.components.year - 1)
        guard start <= years.upperBound else { return nil }
        for year in start...min(start + 2, years.upperBound) {
            if let date = date(key, year: year), date >= cutoff { return date }
        }
        return nil
    }

    private static func date(_ key: String, year: Int) -> AccountDay? {
        if let fields = lunar[key] {
            let code = PinnedCalendars.lunar[year - 1900]
            let leap = (code >> 13) & 15
            let slot = fields.month + (leap > 0 && fields.month >= leap ? 1 : 0)
            func length(_ index: Int) -> Int { 29 + ((code >> (index - 1)) & 1) }
            let prior = (1..<slot).reduce(0) { $0 + length($1) }
            return AccountDay(ordinal: (code >> 17) + prior + min(fields.day, length(slot)) - 1)
        }
        func first(_ month: Int) -> AccountDay? { AccountDay.monthBounds((year - 1) * 12 + month - 1)?.start }
        func weekday(_ day: Int, in month: Int, number: Int) -> AccountDay? {
            guard let date = first(month) else { return nil }
            return date.adding(days: (day + 7 - date.weekday) % 7 + 7 * (number - 1))
        }
        switch key {
        case "qingming": return first(4)?.adding(days: fifth.contains(year) ? 4 : 3)
        case "mothers": return weekday(0, in: 5, number: 2)
        case "fathers": return weekday(0, in: 6, number: 3)
        case "thanksgiving": return weekday(4, in: 11, number: 4)
        default: return nil
        }
    }
}

extension AccountWorkspace {
    /// Check the exact projection when opening from an old or overflowing
    /// cell. The calendar day is part of the hit target, never a storage key.
    public func countdown(for row: AccountRecord) -> AccountCountdown? {
        guard state.schema == 3, row.key.profile == profile, let day = row.activityDay,
              let current = state.records[row.key], current.version == row.version,
              current.payload == row.payload, let item = AccountCountdown(current),
              item.dates(from: day, through: day) == [day] else { return nil }
        return item
    }
}
