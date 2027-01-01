import Foundation

extension PersonalTaskRepeat {
    /// Select only strictly later dates. The origin counts once even when it
    /// falls outside the weekday selection. Filtering never moves the cadence.
    func intervalDate(after start: AccountDay, offset: Int) -> AccountDay? {
        switch frequency {
        case .daily:
            if !skipWeekends { return start.adding(days: offset * interval) }
            // The weekday of a daily cadence repeats after seven steps at most.
            let steps = (1...7).filter { (start.weekday + 6 + interval * $0) % 7 < 5 }
            guard !steps.isEmpty else { return nil }
            let step = (offset - 1) / steps.count * 7 + steps[(offset - 1) % steps.count]
            return start.adding(days: step * interval)
        case .weekly:
            let first = (weekStart ?? 2) - 1
            let relative = (start.weekday - first + 7) % 7
            let weekdays = weeklyDays.isEmpty ? [(start.weekday + 6) % 7 + 1] : weeklyDays
            let positions = weekdays.filter { !skipWeekends || $0 <= 5 }.map { ($0 + 7 - first) % 7 }.sorted()
            guard !positions.isEmpty else { return nil }
            let remaining = positions.filter { $0 > relative }
            if offset <= remaining.count { return start.adding(days: remaining[offset - 1] - relative) }
            let index = offset - remaining.count - 1
            let distance = (index / positions.count + 1) * interval * 7 + positions[index % positions.count] - relative
            return start.adding(days: distance)
        case .monthly, .yearly:
            // Repeat by completion resets the selectors to the completion day.
            let parts = start.components
            let rule = Selection.monthDays([parts.day], month: frequency == .yearly ? parts.month : nil)
            return rule.date(after: start, interval: interval, offset: offset, skipWeekends: skipWeekends)
        case .custom:
            return nil
        }
    }
}
