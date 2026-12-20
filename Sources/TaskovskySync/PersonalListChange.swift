import Foundation

public enum PersonalListChange: Sendable {
    case pin(Bool)
    case archive(Bool)
    case makeDefault(replacing: String?)
    case edit(PersonalListDraft)
    case delete

    public enum Issue: Error, Equatable, Sendable {
        case defaultList
        case tooManySnoozes
        case hasTasks, hasSections, tooManyViews
    }

    /// Run before prompting and again against the projected rows in the write
    /// transaction. History, Trash and repeats are invisible in an open list.
    public static func checkDeletion(_ original: AccountRecord, in state: ReplicaSnapshot) throws {
        let key = original.key
        guard key.kind == "project", key.scope == .personal, let current = state.records[key],
              !current.deleted, !current.isInbox, try original.payload.encoded() == current.payload.encoded()
        else { throw ReplicaError.staleRecord }
        let children = state.records.values.lazy.filter { $0.key.scope == .personal && $0.projectID == key.id }
        if children.contains(where: { $0.key.kind == "task" || $0.key.kind == "series" }) { throw Issue.hasTasks }
        if children.contains(where: { $0.key.kind == "column" }) { throw Issue.hasSections }
    }

    static func deletionEffects(for project: String, in state: ReplicaSnapshot) throws -> [(AccountRecord, WireValue)] {
        let views = state.records.values.filter { row in
            row.key.scope == .personal && row.key.kind == "viewSort" &&
                row.payload["view"] == .string("project") && row.payload["targetId"] == .string(project)
        }
        guard views.count < 64 else { throw Issue.tooManyViews }
        return views.map { ($0, .null) }
    }

    static func canCapture(_ item: AccountRecord) -> Bool {
        item.key.kind == "project" && item.key.scope == .personal && !item.deleted &&
            item.payload["archived"] == .bool(false) && item.payload["listType"] != .string("note")
    }

    static func destination(_ preferred: String?, among projects: [String: AccountRecord], inbox: String) -> String? {
        // A shared destination requires membership and permission data.
        // Leave it unresolved until that workspace can be verified.
        if preferred?.hasPrefix("shared/") == true { return nil }
        guard let preferred, let project = projects[preferred], canCapture(project) else { return inbox }
        return preferred
    }

    static func captureDefaults(_ original: AccountRecord?, target: String) -> WireValue {
        var fields = original?.payload["value"]?.object ?? [
            "date": .string("none"), "durationMinutes": .null, "timedReminder": .null,
            "allDayReminder": .null, "tagIds": .array([]), "recognizeDate": .bool(true)
        ]
        fields["projectId"] = .string(target)
        return .object(["key": .string("captureDefaults"), "value": .object(fields)])
    }

    static func archiveEffects(for project: String, in state: ReplicaSnapshot) throws -> [(AccountRecord, WireValue)] {
        var changes = [(AccountRecord, WireValue)]()
        for row in state.records.values where row.key.kind == "task" && row.projectID == project {
            guard var fields = row.payload.object, let reminders = fields["reminders"]?.array,
                  reminders.contains(where: { $0["snooze"] != nil }) else { continue }
            guard changes.count < 63 else { throw Issue.tooManySnoozes }
            fields["reminders"] = .array(reminders.map { value in
                guard var reminder = value.object else { return value }
                reminder["snooze"] = nil
                return .object(reminder)
            })
            changes.append((row, .object(fields)))
        }
        return changes
    }
}
