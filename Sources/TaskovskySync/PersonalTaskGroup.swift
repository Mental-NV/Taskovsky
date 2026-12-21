import Foundation

extension PersonalListOrder.Group {
    /// Shell.ViewOrder computes the raw key in the schedule's own zone.
    /// After sorting, hierarchy rows inherit the displayed parent's heading.
    func fieldSection(of task: AccountRecord) -> PersonalListOrder.Section? {
        switch self {
        case .priority: return .priority(task.priority ?? .none)
        case .due:
            let clock = task.payload["schedule"]?.scheduleClock ?? AccountClock(zone: .gmt)
            return .due(task.schedule(clock: clock)?.listDate.day)
        case .none, .section: return nil
        }
    }
}

extension PersonalListOrder.Section {
    var fieldSortKey: String? {
        // Ordinal order of the reference labels, independent of UI language.
        switch self {
        case .priority(.high): "High"
        case .priority(.low): "Low"
        case .priority(.medium): "Medium"
        case .priority(.none): "No priority"
        case .due(let day): day?.value ?? "No due date"
        default: nil
        }
    }

    /// DropTaskInGroup issues one root edit. Neither a heading nor a task
    /// inside it identifies a destination column, parent or sibling slot.
    func applying(to root: AccountRecord) throws -> WireValue {
        guard var fields = root.payload.object, root.payload["parentId"] == .null else {
            throw ReplicaError.staleRecord
        }
        switch self {
        case .priority(let level):
            fields["priority"] = .integer(level.rawValue)
        case .due(nil):
            fields["schedule"] = .null
            fields["reminders"] = .array([])
        case .due(let day?):
            if let schedule = fields["schedule"], schedule != .null {
                fields["schedule"] = try schedule.shiftingListDate(to: day)
            } else {
                fields["schedule"] = .object(["mode": .string("allDay"), "timeZone": .null,
                                              "start": .string(day.value), "due": .null])
                fields["reminders"] = .array((fields["reminders"]?.array ?? []).filter {
                    $0["anchor"] != .string("due")
                })
            }
            // Replica.Edit prunes snoozes when the schedule identity changes.
            if fields["schedule"] != root.payload["schedule"] {
                fields["reminders"] = fields["reminders"]?.withoutSnoozes
            }
        default: throw ReplicaError.staleRecord
        }
        return .object(fields)
    }
}

private extension WireValue {
    var scheduleClock: AccountClock? {
        if self["mode"] != .string("instant") { return AccountClock(zone: .gmt) }
        guard let id = self["timeZone"]?.string, let zone = TimeZone(identifier: id) else { return nil }
        return AccountClock(zone: zone)
    }

    func shiftingListDate(to day: AccountDay) throws -> WireValue {
        guard var fields = object, let mode = fields["mode"]?.string, let clock = scheduleClock,
              let original = AccountSchedule(self, clock: clock) else { throw WireError.malformed }
        let days = original.listDate.day.days(until: day)
        for endpoint in ["start", "due"] {
            guard let text = fields[endpoint]?.string else { continue }
            let wall = clock.position(text, mode: mode)
            guard let next = wall.day.adding(days: days) else { throw WireError.malformed }
            if mode == "instant" {
                guard let instant = clock.resolve(next, second: wall.second) else { throw WireError.malformed }
                fields[endpoint] = .string(ISO8601DateFormatter().string(from: instant))
            } else {
                fields[endpoint] = .string(next.value + text.dropFirst(10))
            }
        }
        // A spring gap can push the start past the shifted end.
        if let start = fields["start"]?.string, let due = fields["due"]?.string, due < start {
            fields["due"] = .string(start)
        }
        return .object(fields)
    }
}
