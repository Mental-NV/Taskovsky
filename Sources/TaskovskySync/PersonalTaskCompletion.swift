import Foundation

extension AccountRecord {
    public var isCompleted: Bool { payload["status"] == .string("completed") }
    public var isAbandoned: Bool { payload["status"] == .string("abandoned") }
    public var isClosed: Bool { isCompleted || isAbandoned }

    public func completionTime(in clock: AccountClock) -> AccountClock.Position? {
        guard isCompleted, let value = payload["completedAt"]?.string,
              let instant = ISO8601DateFormatter().date(from: value) else { return nil }
        return clock.local(instant)
    }
}

/// Undo is conditional on the exact image that the command wrote. A later
/// edit, including another device's change, must never be reversed with it.
public struct PersonalTaskCompletion: Sendable {
    public enum Action: Sendable, Equatable {
        case toggle, complete, abandon, correct(AccountDay)
    }
    public enum Outcome: Sendable { case reopened, completed, abandoned, corrected, unchanged }
    public enum Issue: Error, Equatable, Sendable { case futureDay, missingDay }

    let before: AccountRecord
    let after: WireValue
    let generation: String
    public let outcome: Outcome
    public var key: RecordKey { before.key }
    public var completed: Bool { after["status"] == .string("completed") }

    init(_ task: AccountRecord, generation: String, now: Date, action: Action = .toggle, zone: TimeZone = .current) throws {
        guard task.schema == 3, task.key.kind == "task", task.key.scope == .personal,
              task.payload["itemType"] == .string("task"), task.payload["lifecycle"] == .string("active"),
              var fields = task.payload.object else { throw ReplicaError.staleRecord }
        before = task
        self.generation = generation
        switch action {
        case .correct(let day):
            let clock = AccountClock(zone: zone)
            guard let time = task.completionTime(in: clock) else { throw ReplicaError.staleRecord }
            guard day <= clock.local(now).day else { throw Issue.futureDay }
            if day == time.day {
                outcome = .unchanged
            } else {
                // Preserve local wall time to the second. Resolve a gap forward
                // and an overlap to its first occurrence, as in AtLeniently.
                let parts = day.components
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = zone
                let wall = DateComponents(year: parts.year, month: parts.month, day: parts.day,
                                          hour: time.second / 3600, minute: time.second / 60 % 60, second: time.second % 60)
                guard let instant = calendar.date(from: wall), clock.local(instant).day == day else { throw Issue.missingDay }
                fields["completedAt"] = .string(ISO8601DateFormatter().string(from: instant))
                outcome = .corrected
            }
        case .complete where task.isCompleted, .abandon where task.isAbandoned:
            outcome = .unchanged
        case .toggle where task.isClosed:
            fields["status"] = .string("open")
            fields["completedAt"] = .null
            outcome = .reopened
        case .toggle, .complete, .abandon:
            let abandon = action == .abandon
            fields["status"] = .string(abandon ? "abandoned" : "completed")
            fields["completedAt"] = abandon ? .null : .string(ISO8601DateFormatter().string(from: now))
            outcome = abandon ? .abandoned : .completed
            // ReminderOccurrence.Prune removes the snooze on a closed owner.
            // Keep the original in the undo image with every other field.
            if let reminders = fields["reminders"]?.array {
                fields["reminders"] = .array(reminders.map { value in
                    guard var reminder = value.object else { return value }
                    reminder["snooze"] = nil
                    return .object(reminder)
                })
            }
        }
        after = .object(fields)
    }

    public func matches(_ item: AccountRecord) -> Bool {
        guard key == item.key, let expected = try? after.encoded() else { return false }
        return (try? item.payload.encoded()) == expected
    }
}
