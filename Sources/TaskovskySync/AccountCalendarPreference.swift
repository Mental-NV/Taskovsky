import Foundation

public enum AccountCalendarPreference: Sendable {
    case startWeek(Int)
    case additional(AccountAlternateCalendar)

    static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

    var key: String {
        switch self {
        case .startWeek: "weekStart"
        case .additional: "alternateCalendar"
        }
    }

    func value(allDays: Bool, additional: Bool) throws -> WireValue {
        switch self {
        case .startWeek(let day):
            guard (1...7).contains(day), allDays || day <= 2 else { throw ReplicaError.staleRecord }
            return .string(Self.weekdays[day - 1])
        case .additional(let calendar):
            guard additional else { throw ReplicaError.staleRecord }
            return .string(calendar.rawValue)
        }
    }
}

extension AccountWorkspace {
    public var firstWeekday: Int {
        guard let value = preferencePayload("weekStart")?["value"]?.string,
              let index = AccountCalendarPreference.weekdays.firstIndex(of: value) else { return 1 }
        return index + 1
    }

    public var additionalCalendar: AccountAlternateCalendar {
        preferencePayload("alternateCalendar")?["value"]?.string.flatMap(AccountAlternateCalendar.init(rawValue:)) ?? .none
    }
}
