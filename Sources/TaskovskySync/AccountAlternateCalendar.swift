import Foundation

extension AccountDay {
    /// Match GregorianCalendar.GetWeekOfYear. A partial January week can
    /// belong to December, but a December date never becomes next year's W1.
    public func weekNumber(firstWeekday: Int, minimumDays: Int) -> Int {
        let c = components
        let first = moving(months: 1 - c.month).monthStart
        let day = first.days(until: self)
        let weekday = (1...7).contains(firstWeekday) ? firstWeekday : 1
        let offset = (first.weekday + 8 - weekday) % 7
        let required = minimumDays == 7 || minimumDays == 4 ? minimumDays : 1
        let start = 7 - offset < required ? 7 - offset : -offset
        if day >= start { return (day - start) / 7 + 1 }
        if let prior = first.adding(days: -1) {
            return prior.weekNumber(firstWeekday: weekday, minimumDays: required)
        }
        // At year 1 the reference uses a 365-day predecessor.
        return offset == 8 - required ? 53 : 52
    }
}

public enum AccountAlternateCalendar: String, Sendable, CaseIterable {
    case none, lunar, hebcal, hijri, kuwaiti = "hijri-kuwaiti", saudi = "hijri-saudi"
    case shaka, korean = "korean-lunar", persian, vietnam

    private typealias Tables = PinnedCalendars
    private struct Parts {
        var month: Int
        let day: Int
        var leap = false
        var extra = false
        var last = false

        init(_ month: Int, _ day: Int) {
            self.month = month
            self.day = day
        }
    }

    public func caption(_ date: AccountDay, russian: Bool, picker: Bool = false) -> String {
        guard let parts = convert(date), parts.day >= 1 else { return "" }
        var month = parts.month
        let day = parts.day
        if self == .lunar {
            if picker, let holiday = Self.holiday(date, parts) { return holiday }
            if day == 1 {
                let names = ["正月","二月","三月","四月","五月","六月","七月","八月","九月","十月","冬月","腊月"]
                return (parts.leap ? "闰" : "") + names[month - 1]
            }
            if day == 10 { return "初十" }
            if day == 20 { return "二十" }
            if day == 30 { return "三十" }
            return String([Character]("初十廿")[day / 10]) + String([Character]("日一二三四五六七八九")[day % 10])
        }
        if day != 1 {
            if self == .korean { return String(day) + "일" }
            if !russian || self == .shaka || self == .vietnam { return String(day) }
            let days = self == .hebcal ? Tables.hebcalDays : self == .persian ? Tables.persianDays : Tables.hijriDays
            return day <= days.count ? days[day - 1] : ""
        }
        if self == .vietnam { return "1/" + String(month) }
        if self == .hebcal && parts.extra {
            if month == 6 { return russian ? "אֲדָר א" : "Ada Ⅰ" }
            if month == 7 { return russian ? "אֲדָר ב'" : "Ada Ⅱ" }
            if month > 7 { month -= 1 }
        }
        let names: [String]
        switch self {
        case .korean: names = Tables.koreanEnglishMonths
        case .shaka: names = Tables.shakaEnglishMonths
        case .hebcal: names = russian ? Tables.hebcalMonths : Tables.hebcalEnglishMonths
        case .persian: names = russian ? Tables.persianMonths : Tables.persianEnglishMonths
        default: names = russian ? Tables.hijriMonths : Tables.hijriEnglishMonths
        }
        guard month > 0, month <= names.count else { return "" }
        return (self == .korean && parts.leap ? "윤" : "") + names[month - 1]
    }

    private func convert(_ date: AccountDay) -> Parts? {
        guard self != .none else { return nil }
        let (year, month, day) = date.components
        switch self {
        case .none: return nil
        case .lunar:
            guard year <= 2100 else { return nil }
            return table(date, Tables.lunar)
        case .vietnam:
            guard year <= 2199 else { return nil }
            return table(date, Tables.vietnam)
        case .korean:
            guard date.value <= "2051-02-10" else { return nil }
            return table(date, Tables.korean)
        case .hebcal:
            guard year >= 1583, date.value <= "2239-09-29" else { return nil }
            return table(date, Tables.hebrew)
        case .saudi:
            guard date.value <= "2077-11-16" else { return nil }
            return table(date, Tables.saudi)
        case .shaka, .persian:
            guard self == .shaka ? (1900...2999).contains(year) : year >= 622 else { return nil }
            let leap = { (y: Int) in y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) }
            func march(_ y: Int) -> Int {
                if self == .shaka { return leap(y) ? 21 : 22 }
                return Int(Tables.persian[y - 622]) - 64
            }
            let thisMarch = date.moving(months: 3 - month).monthStart
            let current = thisMarch.days(until: date) >= march(year) - 1
            let y = current ? year : year - 1
            guard y >= 622 else { return nil }
            let start = current ? thisMarch : thisMarch.moving(months: -12)
            var remaining = start.days(until: date) - (march(y) - 1)
            let first = self == .shaka && !leap(y) ? 30 : 31
            if remaining < first { return Parts(1, remaining + 1) }
            remaining -= first
            if remaining < 155 { return Parts(2 + remaining / 31, remaining % 31 + 1) }
            remaining -= 155
            return Parts(7 + remaining / 30, remaining % 30 + 1)
        case .hijri:
            // HijriAdjustment -1. The underlying .NET calendar throws on
            // 622-07-18, one day before the adjusted epoch.
            guard let epoch = AccountDay("0622-07-19"), epoch <= date else { return nil }
            var days = epoch.days(until: date) % 10631
            for y in 1...30 {
                let length = (11 * y + 14) % 30 < 11 ? 355 : 354
                if days < length { break }
                days -= length
            }
            let m = min(12, 1 + days / 59 * 2 + (days % 59 >= 30 ? 1 : 0))
            return Parts(m, days - (m - 1) * 29 - m / 2 + 1)
        case .kuwaiti:
            guard date.value >= "0622-07-16" else { return nil }
            let m = month < 3 ? month + 12 : month
            let y = month < 3 ? year - 1 : year
            let century = y / 100
            var correction = y < 1583 ? 0 : 2 - century + century / 4
            if y == 1582 && (m > 10 || m == 10 && day > 4) { correction = -10 }
            let julian = (1461 * (y + 4716)) / 4 + (306001 * (m + 1)) / 10000 + day + correction - 1524
            let cycle = Double((julian - 1948084) % 10631)
            let year = floor((cycle - 0.1335) / 354.3666666666667)
            let elapsed = cycle - floor(year * 354.3666666666667 + 0.1335)
            let index = min(12, floor((elapsed + 28.5001) / 29.5))
            return Parts(Int(index), Int(elapsed - floor(29.5001 * index - 29)))
        }
    }

    private func table(_ date: AccountDay, _ years: [Int]) -> Parts? {
        let ordinal = date.ordinal
        var low = 0, high = years.count
        while low < high {
            let middle = (low + high) / 2
            if years[middle] >> 17 <= ordinal { low = middle + 1 } else { high = middle }
        }
        guard low > 0 else { return nil }
        let code = years[low - 1]
        var offset = ordinal - (code >> 17)
        let leap = (code >> 13) & 15
        let count = leap == 0 ? 12 : 13
        for index in 1...count {
            let days = 29 + ((code >> (index - 1)) & 1)
            if offset < days {
                var parts = Parts(index, offset + 1)
                parts.extra = leap != 0
                parts.leap = index == leap
                parts.last = index == count && parts.day == days
                if self == .korean {
                    let allowed = Tables.koreanLeapMonths[918 + low - 1]
                    parts.leap = parts.leap && allowed == index
                    if let allowed, index > allowed || parts.leap { parts.month -= 1 }
                } else if self != .hebcal && leap > 0 && index >= leap {
                    parts.month -= 1
                }
                return parts
            }
            offset -= days
        }
        // Some historical Korean years end up to 30 days before the
        // next encoded year. .NET continues the day count in a spare month.
        if self == .korean && offset < 30 { return Parts(count + 1, offset + 1) }
        return nil
    }

    private static func holiday(_ date: AccountDay, _ p: Parts) -> String? {
        let c = date.components
        switch (c.month, c.day) {
        case (1, 1): return "元旦"
        case (2, 14): return "情人节"
        case (3, 8): return "妇女节"
        case (4, 1): return "愚人节"
        case (5, 1): return "劳动节"
        case (6, 1): return "儿童节"
        case (7, 1): return "建党节"
        case (8, 1): return "建军节"
        case (9, 10): return "教师节"
        case (10, 1): return "国庆节"
        case (10, 31): return "万圣夜"
        case (12, 24): return "平安夜"
        case (12, 25): return "圣诞节"
        default: break
        }
        if p.last { return "除夕" }
        if !p.leap {
            switch (p.month, p.day) {
            case (1, 1): return "春节"
            case (1, 15): return "元宵节"
            case (5, 5): return "端午节"
            case (7, 7): return "七夕"
            case (7, 15): return "中元节"
            case (8, 15): return "中秋节"
            case (9, 9): return "重阳节"
            case (12, 8): return "腊八节"
            case (12, 23): return "北方小年"
            case (12, 24): return "南方小年"
            default: break
            }
        }
        switch (c.month, (c.day - 1) / 7 + 1, date.weekday) {
        case (5, 2, 0): return "母亲节"
        case (6, 3, 0): return "父亲节"
        case (11, 4, 4): return "感恩节"
        default: return nil
        }
    }
}
