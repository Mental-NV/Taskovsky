import Foundation

/// Profile-local Calendar preferences. None are part of a sync mutation.
public struct AccountCalendarDisplay: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case task, event, note, habit, focusRecord, countdown, course
    }

    public enum Colors: String, Codable, Sendable { case list, tag, priority }

    public var weekends = true
    public var subtasks = true
    public var checklist = false
    public var modern = false
    public var standardYear = false
    public var colors = Colors.list
    public var icons: Set<Kind> = [.countdown]

    public init() {}

    public func includes(weekday: Int, in mode: AccountTimeline.Mode) -> Bool {
        weekends || !(mode == .week || mode == .month || mode == .multiWeek) || (1...5).contains(weekday)
    }

    func color(for row: AccountRecord, lists: [String: String], tags: [String: String]) -> String? {
        if row.calendarKind == .course { return row.payload["details"]?["course"]?["color"]?.string }
        if row.key.kind == "task" {
            switch colors {
            case .priority:
                switch row.payload["priority"]?.integer ?? 0 {
                case 5: return "#E13E39"
                case 3: return "#FBA80E"
                case 0: break
                default: return "#4772FA"
                }
            case .tag:
                for value in row.payload["tagIds"]?.array ?? [] {
                    if let id = value.string, let color = tags[id] { return color }
                }
            case .list: break
            }
        }
        return row.projectID.flatMap { lists[$0] }
    }
}

extension AccountRecord {
    public var calendarKind: AccountCalendarDisplay.Kind? {
        if key.kind == "event", payload["details"]?["course"]?.object != nil { return .course }
        if key.kind == "task", payload["itemType"] == .string("note") { return .note }
        return .init(rawValue: key.kind)
    }

    public var calendarDone: Bool { calendarStep?.completed ?? (activityDone || isClosed) }

    public var countdownIcon: String? {
        guard key.kind == "countdown" else { return nil }
        if let icon = payload["details"]?["icon"]?.string, !icon.isEmpty { return icon }
        switch payload["details"]?["type"]?.string {
        case "birthday": return "countdown_birthday"
        case "anniversary": return "countdown_wedding_anniversary"
        case "holiday": return "countdown_new_year_day"
        default: return "countdown_countdown"
        }
    }
}
