import Foundation

extension PersonalTaskRepeat {
    /// Values are ISO weekdays (Monday = 1) and signed positions in a month.
    /// A month number selects the yearly form. The start itself is always index zero.
    public enum Selection: Sendable, Equatable {
        case monthDays([Int], month: Int? = nil)
        case ordinal(Int, weekdays: [Int], month: Int? = nil)
        case dates([AccountDay])

        private var month: Int? {
            switch self {
            case .monthDays(_, let month), .ordinal(_, _, let month): return month
            case .dates: return nil
            }
        }

        func write(to fields: inout [String: WireValue], frequency: Frequency, interval: Int) throws {
            func numbers(_ values: [Int], _ range: ClosedRange<Int>) throws -> WireValue {
                guard !values.isEmpty, values.count == Set(values).count,
                      values.allSatisfy({ $0 != 0 && range.contains($0) }) else { throw Issue.selection }
                return .array(values.map { .integer(Int64($0)) })
            }
            if case let .dates(dates) = self {
                guard frequency == .custom, interval == 1, (1...1000).contains(dates.count),
                      zip(dates, dates.dropFirst()).allSatisfy({ $0 < $1 }) else { throw Issue.selection }
                fields["dates"] = .array(dates.map { .string($0.value) })
                return
            }
            guard frequency == (month == nil ? .monthly : .yearly) else { throw Issue.selection }
            if let month { fields["months"] = try numbers([month], 1...12) }
            switch self {
            case .monthDays(let days, _):
                fields["monthDays"] = try numbers(days, -31...31)
            case .ordinal(let position, let days, _):
                guard (-5...5).contains(position), position != 0 else { throw Issue.selection }
                fields["ordinal"] = .integer(Int64(position))
                fields["weekdays"] = try numbers(days, 1...7)
            case .dates: break
            }
        }

        // The caller compares the entire reconstructed pattern, including empty
        // selectors, so an unsupported combination is never silently simplified.
        static func read(_ pattern: WireValue) -> Self? {
            func numbers(_ key: String) -> [Int] {
                pattern[key]?.array?.compactMap { $0.integer.map(Int.init) } ?? []
            }
            if let dates = pattern["dates"]?.array {
                return .dates(dates.compactMap { $0.string.flatMap(AccountDay.init) })
            }
            let month = numbers("months").first
            if let ordinal = pattern["ordinal"]?.integer {
                return .ordinal(Int(ordinal), weekdays: numbers("weekdays"), month: month)
            }
            let days = numbers("monthDays")
            return days.isEmpty ? nil : .monthDays(days, month: month)
        }

        /// Core CalendarRecurrence.IsScheduled clips positive monthly selectors
        /// to month end. A nonexistent yearly date or fifth weekday contributes
        /// no occurrence. A date selected by several controls still counts once.
        private func positions(length: Int, firstISO: Int) -> [Int] {
            switch self {
            case .monthDays(let days, let month):
                let positions = days.compactMap { value -> Int? in
                    let day = value < 0 ? length + value + 1 : month == nil ? min(value, length) : value
                    return (1...length).contains(day) ? day : nil
                }
                return Set(positions).sorted()
            case .ordinal(let ordinal, let days, _):
                let lastISO = (firstISO + length - 2) % 7 + 1
                return days.compactMap { weekday -> Int? in
                    let day = ordinal > 0 ? 1 + (weekday + 7 - firstISO) % 7 + 7 * (ordinal - 1)
                        : length - (lastISO + 7 - weekday) % 7 + 7 * (ordinal + 1)
                    return (1...length).contains(day) ? day : nil
                }.sorted()
            case .dates: return []
            }
        }

        func date(after start: AccountDay, interval: Int, offset: Int, skipWeekends: Bool = false) -> AccountDay? {
            guard offset > 0 else { return start }
            if case let .dates(dates) = self {
                return offset <= dates.count ? dates[offset - 1] : nil
            }
            let origin = start.components
            let step = interval * (month == nil ? 1 : 12)
            var period = (origin.year - 1) * 12 + (month ?? origin.month) - 1
            var left = offset
            // There are only 28 combinations of month length and starting weekday.
            var cache = [Int: [Int]]()
            var firstRemaining = 0
            let cycle = 4800 / Self.gcd(4800, step)
            var passed = 0
            while let bounds = AccountDay.monthBounds(period) {
                let firstISO = bounds.start.ordinal % 7 + 1
                let key = bounds.length * 7 + firstISO
                let days = cache[key] ?? positions(length: bounds.length, firstISO: firstISO).filter { day in
                    !skipWeekends || (firstISO + day - 2) % 7 < 5
                }
                cache[key] = days
                let skipped = passed == 0 ? days.prefix { bounds.start.ordinal + $0 - 1 <= start.ordinal }.count : 0
                if left <= days.count - skipped { return bounds.start.adding(days: days[skipped + left - 1] - 1) }
                left -= days.count - skipped
                period += step
                passed += 1
                // The first month may be partial. Subsequent periods repeat
                // every 400 Gregorian years, including leap-century exceptions.
                if passed == 1 { firstRemaining = left }
                if passed == cycle + 1 {
                    let count = firstRemaining - left
                    guard count > 0 else { return nil }
                    let cycles = (left - 1) / count
                    period += cycles * cycle * step
                    left -= cycles * count
                }
            }
            return nil
        }

        private static func gcd(_ a: Int, _ b: Int) -> Int {
            b == 0 ? a : gcd(b, a % b)
        }
    }

    public func startIssue(_ start: AccountDay) -> Issue? {
        if let until, until < start { return .ending }
        if case .dates(let days) = selection, let first = days.first, first <= start { return .selection }
        return nil
    }
}
