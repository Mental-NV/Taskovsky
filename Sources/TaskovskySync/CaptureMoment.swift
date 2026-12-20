import Foundation

/// Resolve suggestions against one clock reading. The selected day stays
/// fixed even when the editor is left open across midnight.
public struct CaptureMoment: Sendable {
    let now: Date
    let zone: TimeZone

    public init(now: Date = Date(), zone: TimeZone = .current) {
        self.now = now
        self.zone = zone
    }

    public var today: AccountDay { AccountClock(zone: zone).local(now).day }

    /// Build wall components before resolving the zone. Calendar normalizes
    /// skipped times forward and uses the earlier instant for repeated times.
    private func local(_ day: AccountDay, minute: Int) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let (year, month, date) = day.components
        guard let start = calendar.date(from: DateComponents(year: year, month: month, day: date, minute: minute))
        else { throw WireError.malformed }
        return start
    }

    func schedule(_ day: AccountDay, defaults: WireValue?) throws -> (value: WireValue, reminders: WireValue) {
        let duration = defaults?["durationMinutes"]?.integer.map(Int.init)
        let allDay = (duration ?? 0).isMultiple(of: 1440)
        let value: WireValue
        if allDay {
            var due = WireValue.null
            if let duration {
                guard let last = day.adding(days: duration / 1440 - 1) else { throw WireError.malformed }
                due = .string(last.value)
            }
            value = .object(["mode": .string("allDay"), "start": .string(day.value), "due": due, "timeZone": .null])
        } else if let duration {
            let time = AccountClock(zone: zone).local(now)
            let hour = time.second / 3600
            let next = hour == 23 && time.day != day ? hour : hour + 1
            let start = try local(day, minute: next * 60)
            let end = start.addingTimeInterval(Double(duration) * 60)
            let iso = ISO8601DateFormatter()
            value = .object(["mode": .string("instant"), "timeZone": .string(zone.identifier),
                             "start": .string(iso.string(from: start)), "due": .string(iso.string(from: end))])
        } else { throw WireError.malformed }

        guard var offset = defaults?[allDay ? "allDayReminder" : "timedReminder"]?.integer else { return (value, .array([])) }
        if allDay {
            let midnight = try local(day, minute: 0)
            offset = try Int64(local(day, minute: Int(offset)).timeIntervalSince(midnight) / 60)
        }
        let reminder: WireValue = .object(["id": .string(UUID().uuidString.lowercased()), "anchor": .string("start"),
                                           "offsetMinutes": .integer(offset)])
        return (value, .array([reminder]))
    }
}

public enum CaptureDayChoice: Hashable, Sendable {
    case today, tomorrow, week, month

    func label(_ day: AccountDay, russian: Bool) -> String {
        switch self {
        case .today: return russian ? "Сегодня" : "Today"
        case .tomorrow: return russian ? "Завтра" : "Tomorrow"
        case .week:
            let weekday = day.caption(russian: russian, format: "EEE")
            return (russian ? "Следующий " : "Next ") + weekday.prefix(1).uppercased() + weekday.dropFirst()
        case .month: return russian ? "Следующий месяц" : "Next Month"
        }
    }
}

extension AccountDay {
    func caption(russian: Bool, format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: russian ? "ru_RU" : "en_US")
        formatter.timeZone = .gmt
        formatter.dateFormat = format
        return formatter.string(from: utcMidnight)
    }

    public func captureCaption(today: AccountDay, russian: Bool) -> String {
        if self == today { return CaptureDayChoice.today.label(self, russian: russian) }
        if self == today.adding(days: 1) { return CaptureDayChoice.tomorrow.label(self, russian: russian) }
        if components.year != today.components.year { return caption(russian: russian, format: russian ? "dd.MM.yyyy" : "M/d/yyyy") }
        return caption(russian: russian, format: russian ? "d MMMM" : "MMMM d")
    }
}
