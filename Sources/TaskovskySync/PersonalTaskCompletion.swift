import Foundation

extension AccountRecord {
    public var isCompleted: Bool { payload["status"] == .string("completed") }
    public var isClosed: Bool { isCompleted || payload["status"] == .string("abandoned") }
}

/// Undo is conditional on the exact image that the command wrote. A later
/// edit, including another device's change, must never be reversed with it.
public struct PersonalTaskCompletion: Sendable {
    let before: AccountRecord
    let after: WireValue
    let generation: String
    public var key: RecordKey { before.key }
    public var completed: Bool { !before.isClosed }

    init(_ task: AccountRecord, generation: String, now: Date) throws {
        guard task.schema == 3, task.key.kind == "task", task.key.scope == .personal,
              task.payload["itemType"] == .string("task"), task.payload["lifecycle"] == .string("active"),
              var fields = task.payload.object else { throw ReplicaError.staleRecord }
        before = task
        self.generation = generation
        fields["status"] = .string(task.isClosed ? "open" : "completed")
        fields["completedAt"] = task.isClosed ? .null : .string(ISO8601DateFormatter().string(from: now))
        // ReminderOccurrence.Prune removes the snooze on a closed owner.
        // Keep the original in the undo image, along with every other field.
        if !task.isClosed, let reminders = fields["reminders"]?.array {
            fields["reminders"] = .array(reminders.map { value in
                guard var reminder = value.object else { return value }
                reminder["snooze"] = nil
                return .object(reminder)
            })
        }
        after = .object(fields)
    }

    public func matches(_ item: AccountRecord) -> Bool {
        guard key == item.key, let expected = try? after.encoded() else { return false }
        return (try? item.payload.encoded()) == expected
    }
}
