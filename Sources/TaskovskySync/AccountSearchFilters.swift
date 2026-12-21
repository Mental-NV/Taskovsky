import Foundation

extension AccountSearch {
    public struct Option: Identifiable, Sendable {
        public let id: String
        public let name: String

        static func precedes(_ left: Self, _ right: Self) -> Bool {
            let comparison = left.name.localizedCaseInsensitiveCompare(right.name)
            if comparison != .orderedSame { return comparison == .orderedAscending }
            return left.id.utf16.lexicographicallyPrecedes(right.id.utf16)
        }
    }

    /// The full-results dialog uses conjunction, exact tag membership and
    /// inclusive civil dates. These are local criteria, never a saved filter.
    public struct Filters: Codable, Equatable, Sendable {
        public enum Status: String, Codable, Sendable { case open, completed, abandoned }
        public enum Item: String, Codable, Sendable { case task, note }
        public enum Period: String, CaseIterable, Codable, Sendable {
            case today, tomorrow, yesterday, thisWeek, nextWeek, lastWeek, thisMonth, lastMonth, undated, custom
        }
        public enum Issue { case incomplete, reversed }
        public var project: String?
        public var tag: String?
        public var priority: CapturePriority?
        public var status: Status?
        public var type: Item?
        public var assignee: String?
        public var period: Period?
        public var from = ""
        public var through = ""

        public init() {}

        public var issue: Issue? {
            guard period == .custom else { return nil }
            guard let start = AccountDay(from), let end = AccountDay(through) else { return .incomplete }
            return start > end ? .reversed : nil
        }

        public var applied: Self {
            var value = self
            if period != .custom { value.from = ""; value.through = "" }
            return value
        }

        public var isEmpty: Bool { applied == Self() }

        func range(today: AccountDay, firstWeekday: Int) -> ClosedRange<AccountDay>? {
            func shifted(_ day: AccountDay, _ delta: Int) -> AccountDay {
                day.adding(days: delta) ?? AccountDay(ordinal: delta < 0 ? 0 : AccountDay.last)
            }
            switch period {
            case nil, .undated: return nil
            case .custom:
                guard let start = AccountDay(from), let end = AccountDay(through), start <= end else { return nil }
                return start...end
            case .today, .tomorrow, .yesterday:
                let day = shifted(today, period == .today ? 0 : period == .tomorrow ? 1 : -1)
                return day...day
            case .thisWeek, .nextWeek, .lastWeek:
                let delta = period == .lastWeek ? -7 : period == .nextWeek ? 7 : 0
                let first = shifted(today, delta - (8 + today.weekday - firstWeekday) % 7)
                return first...shifted(first, 6)
            case .thisMonth, .lastMonth:
                let first = shifted(today, 1 - today.components.day)
                if period == .lastMonth, let end = first.adding(days: -1) {
                    return shifted(end, 1 - end.components.day)...end
                }
                let end = first.components.year == 9999 && first.components.month == 12
                    ? AccountDay(ordinal: AccountDay.last) : shifted(first.nextMonth, -1)
                return first...end
            }
        }

        func matches(_ hit: Hit, range: ClosedRange<AccountDay>?, clock: AccountClock) -> Bool {
            let fields = hit.record.payload
            if let project, project != hit.project { return false }
            if let tag, fields["tagIds"]?.array?.contains(.string(tag)) != true { return false }
            if let priority, hit.record.priority != priority { return false }
            if let status, fields["status"] != .string(status.rawValue) { return false }
            if let type, fields["itemType"] != .string(type.rawValue) { return false }
            if let assignee {
                switch assignee {
                case "me": if hit.assignee != hit.id.profile.account.uuidString.lowercased() { return false }
                case "others": if hit.assignee == nil || hit.assignee == hit.id.profile.account.uuidString.lowercased() { return false }
                case "assigned": if hit.assignee == nil { return false }
                case "unassigned": if hit.assignee != nil { return false }
                default: if hit.assignee != assignee { return false }
                }
            }
            if period == .undated { return fields["schedule"] == .null }
            guard let range else { return period == nil }
            guard let timing = hit.record.schedule(clock: clock) else { return false }
            return timing.start.day <= range.upperBound && timing.listDate.day >= range.lowerBound
        }
    }
}
