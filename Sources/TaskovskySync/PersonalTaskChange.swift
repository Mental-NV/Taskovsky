import Foundation

/// Account percentages are stored independently from checklist entries.
extension AccountRecord {
    public var taskProgress: Int? {
        guard key.kind == "task", schema == 3, payload["itemType"] == .string("task"),
              let value = payload["progress"]?.integer, (0...100).contains(value) else { return nil }
        return Int(value)
    }

    public var visibleProgress: Int? {
        guard payload["status"] == .string("open"), let value = taskProgress, value > 0 else { return nil }
        return value
    }

    public var taskPinned: Bool { key.kind == "task" && payload["pinned"] == .bool(true) }
}

public enum PersonalTaskChange: Sendable {
    case date(PersonalTaskDate)
    case timelineStart(PersonalProjectTimeline.Placement, AccountDay)
    case clearDate
    case priority(CapturePriority)
    case pin(Bool)
    case properties(pinned: Bool, progress: String?)

    public enum Issue: Error, Equatable, Sendable { case invalidProgress }

    public static func percentage(_ text: String) throws -> Int64 {
        // TaskProgress accepts three digits. Do not silently clamp a paste,
        // round a fraction, or treat an empty draft as zero.
        guard (1...3).contains(text.utf8.count), text.utf8.allSatisfy({ (48...57).contains($0) }),
              let value = Int64(text), value <= 100 else { throw Issue.invalidProgress }
        return value
    }

    func applying(to task: AccountRecord) throws -> WireValue {
        guard task.schema == 3, task.key.kind == "task", task.key.scope == .personal, !task.deleted,
              task.payload["lifecycle"] == .string("active"), var fields = task.payload.object else {
            throw ReplicaError.staleRecord
        }
        switch self {
        case .date(let value):
            try value.apply(to: task, fields: &fields)
        case .timelineStart(let source, let day):
            guard source.task.key == task.key, try source.task.payload.encoded() == task.payload.encoded() else {
                throw ReplicaError.staleRecord
            }
            fields["schedule"] = .object([
                "mode": .string("allDay"), "start": .string(day.value), "due": .null, "timeZone": .null
            ])
        case .clearDate:
            fields["schedule"] = .null
            fields["reminders"] = .array([])
        case .priority(let value):
            guard task.taskProgress != nil else { throw ReplicaError.staleRecord }
            fields["priority"] = .integer(value.rawValue)
        case .pin(let value):
            fields["pinned"] = .bool(value)
        case .properties(let pinned, let text):
            if let text {
                guard task.taskProgress != nil else { throw ReplicaError.staleRecord }
                fields["progress"] = .integer(try Self.percentage(text))
            } else if fields["itemType"] != .string("note") {
                throw Issue.invalidProgress
            }
            fields["pinned"] = .bool(pinned)
        }
        return .object(fields)
    }
}
