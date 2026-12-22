import Foundation

extension AccountRecord {
    public var isTrashed: Bool { key.kind == "task" && payload["lifecycle"] == .string("trash") }
}

extension AccountWorkspace {
    public func canRestoreTrash(_ task: AccountRecord) -> Bool {
        guard let occurrence = task.occurrence else { return canManageTrash(task) }
        guard supportsSectionActions, !state.paused, state.schema == 3, task.key.profile == profile,
              task.key.scope == .personal, task.isTrashed, let series = state.records[occurrence.series],
              series.payload == occurrence.original,
              let head = PersonalTaskRepeat.head(of: series, linked: state.records[task.key]) else { return false }
        return head.key == task.key && head.occurrence == occurrence && head.payload == task.payload
    }

    public func canManageTrash(_ task: AccountRecord) -> Bool {
        guard !state.paused, state.schema == 3, task.key.profile == profile, task.key.scope == .personal,
              task.isTrashed, state.records[task.key]?.isTrashed == true else { return false }
        return !state.records.values.contains { $0.key.kind == "series" && $0.payload["linkedTaskId"]?.string == task.key.id }
    }
}

extension WireValue {
    var withoutSnoozes: WireValue {
        guard let reminders = array else { return self }
        return .array(reminders.map { value in
            guard var reminder = value.object else { return value }
            reminder["snooze"] = nil
            return .object(reminder)
        })
    }
}

/// A lifecycle command holds the image shown to the user. Recheck it and
/// anything a permanent deletion would affect in the same transaction as
/// the outbox write. Only the root is transmitted.
public struct PersonalTaskLifecycle: Sendable {
    public enum Action: Equatable, Sendable { case trash, restore(String), purge }
    public enum Issue: Error, Equatable, Sendable { case tooManyRelated, changedRelated }

    public let task: AccountRecord
    public let action: Action
    let generation: String
    private let related: [RecordKey: Data]
    private let pending: Bool

    public init(_ task: AccountRecord, action: Action, in workspace: AccountWorkspace) throws {
        let allowed = switch action {
        case .trash: workspace.canEditTitle(task)
        case .restore: workspace.canRestoreTrash(task)
        case .purge: workspace.canManageTrash(task)
        }
        guard workspace.state.schema == 3, task.schema == 3, allowed else {
            throw ReplicaError.staleRecord
        }
        self.task = task
        self.action = action
        generation = workspace.state.generation
        pending = workspace.state.pending.contains(task.key)
        related = action == .purge ? try Self.images(Self.purgeEffects(task, in: workspace.state)) : [:]
    }

    struct Plan {
        let current: AccountRecord
        let payload: WireValue
        var destination: RecordKey?
        var restoreRequest: WireValue?
        var effects: [(AccountRecord, WireValue)] = []
    }

    /// The current occurrence can be a projection without a stored task.
    /// Restore the series and rebuild its linked task at the same index.
    private func restoreSeries(_ occurrence: PersonalTaskOccurrence, to project: String,
                               in state: ReplicaSnapshot) throws -> Plan {
        let linked = state.records[task.key]
        let list = try RecordKey(profile: task.key.profile, scope: .personal, kind: "project", id: project)
        guard let destination = state.records[list], destination.payload["archived"] == .bool(false),
              destination.payload["listType"] != .string("note") else { throw PersonalTaskMove.Issue.missingList }
        guard task.isTrashed, let series = state.records[occurrence.series],
              try series.payload.encoded() == occurrence.original.encoded(),
              let head = PersonalTaskRepeat.head(of: series, linked: linked), head.key == task.key,
              head.occurrence == occurrence, try head.payload.encoded() == task.payload.encoded(),
              var next = series.payload.object, var fields = next["template"]?.object else { throw ReplicaError.staleRecord }
        fields["lifecycle"] = .string("active")
        if next["projectId"] != .string(project) {
            next["projectId"] = .string(project)
            fields["projectId"] = .string(project)
            fields["columnId"] = .null
            fields["parentId"] = .null
        }
        next["template"] = .object(fields)
        var plan = Plan(current: series, payload: .object(next), destination: list,
                        restoreRequest: .object(["projectId": .string(project)]))
        if let linked {
            guard let schedule = PersonalTaskRepeat.schedule(plan.payload, index: occurrence.index) else {
                throw ReplicaError.staleRecord
            }
            fields["schedule"] = schedule
            plan.effects = [(linked, .object(fields))]
        }
        return plan
    }

    func plan(in state: ReplicaSnapshot) throws -> Plan {
        guard state.generation == generation, state.schema == 3 else { throw ReplicaError.staleRequest }
        if let occurrence = task.occurrence, case .restore(let project) = action {
            return try restoreSeries(occurrence, to: project, in: state)
        }
        guard let current = state.records[task.key], let source = current.projectID,
              try current.payload.encoded() == task.payload.encoded(),
              !state.records.values.contains(where: {
                  $0.key.kind == "series" && $0.payload["linkedTaskId"]?.string == task.key.id
              }), var fields = current.payload.object else { throw ReplicaError.staleRecord }
        switch action {
        case .trash:
            let list = try RecordKey(profile: task.key.profile, scope: .personal, kind: "project", id: source)
            guard fields["lifecycle"] == .string("active"), state.records[list]?.payload["archived"] == .bool(false)
            else { throw ReplicaError.staleRecord }
            fields["lifecycle"] = .string("trash")
            fields["reminders"] = fields["reminders"]?.withoutSnoozes
            return Plan(current: current, payload: .object(fields), destination: list)
        case .restore(let project):
            guard current.isTrashed, let move = try PersonalTaskMove(current, project: project, section: nil)
                .plan(in: state, restoring: true) else { throw ReplicaError.staleRecord }
            return Plan(current: current, payload: move.root.1, destination: move.owner, effects: move.effects)
        case .purge:
            guard current.isTrashed, pending || task.version == current.version else { throw ReplicaError.staleRecord }
            let effects = try Self.purgeEffects(current, in: state)
            guard try Self.images(effects) == related else { throw Issue.changedRelated }
            return Plan(current: current, payload: .null, effects: effects)
        }
    }

    private static func images(_ effects: [(AccountRecord, WireValue)]) throws -> [RecordKey: Data] {
        try Dictionary(uniqueKeysWithValues: effects.map { record, _ in (record.key, try record.payload.encoded()) })
    }

    /// Sync.AffectedImages lifts direct children one level, detaches focus
    /// history and removes task-owned files and comments, including files
    /// attached to a comment. A series-owned file may have the same taskId.
    private static func purgeEffects(_ task: AccountRecord, in state: ReplicaSnapshot) throws -> [(AccountRecord, WireValue)] {
        var result = [(AccountRecord, WireValue)]()
        let id = task.key.id
        for row in state.records.values where row.key.profile == task.key.profile && row.key.scope == .personal {
            guard var fields = row.payload.object else { continue }
            let payload: WireValue
            switch row.key.kind {
            case "task" where fields["parentId"] == .string(id):
                fields["parentId"] = task.payload["parentId"] ?? .null
                payload = .object(fields)
            case "series" where fields["template"]?["parentId"] == .string(id):
                guard var template = fields["template"]?.object else { throw ReplicaError.staleRecord }
                template["parentId"] = task.payload["parentId"] ?? .null
                fields["template"] = .object(template)
                payload = .object(fields)
            case "attachment", "comment", "focusRecord", "timer":
                guard fields["taskId"] == .string(id), fields["ownerKind"]?.string == nil else { continue }
                fields["taskId"] = .null
                payload = row.key.kind == "attachment" || row.key.kind == "comment" ? .null : .object(fields)
            default: continue
            }
            guard result.count < 63 else { throw Issue.tooManyRelated }
            result.append((row, payload))
        }
        return result
    }
}
