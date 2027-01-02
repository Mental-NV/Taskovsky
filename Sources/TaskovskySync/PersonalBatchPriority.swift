import Foundation

/// A menu owns the original selection, including rows that only contribute
/// to the count. Never infer a new target from the selection at dismissal.
public struct PersonalBatchPriority: Sendable {
    public let session: UUID
    let generation: String
    let selection: [AccountRecord]
    public let eligible: Set<RecordKey>
    public let common: CapturePriority?
    public var keys: Set<RecordKey> { Set(selection.map(\.key)) }

    public init?(_ owner: AccountWorkspace, selection: [AccountRecord]) {
        guard owner.state.schema == 3, !owner.state.paused, selection.count >= 2,
              Set(selection.map(\.key)).count == selection.count,
              selection.allSatisfy({ $0.key.profile == owner.profile && $0.key.scope == .personal &&
                  $0.key.kind == "task" && !$0.deleted && $0.schema == 3 && $0.calendarStep == nil })
        else { return nil }
        session = owner.session
        generation = owner.state.generation
        self.selection = selection
        let writable = Self.writable(selection, in: owner.state)
        let priorities = Set(writable.compactMap(\.priority))
        common = priorities.count == 1 ? priorities.first : nil
        eligible = Self.ordinary(writable, in: owner.state)
    }

    private static func writable(_ items: [AccountRecord], in state: ReplicaSnapshot) -> [AccountRecord] {
        items.filter { task in
            guard task.taskProgress != nil, task.payload["lifecycle"] == .string("active"),
                  let id = task.projectID,
                  let list = try? RecordKey(profile: task.key.profile, scope: .personal, kind: "project", id: id),
                  let project = state.records[list], !project.deleted else { return false }
            return project.payload["archived"] == .bool(false)
        }
    }

    private static func ordinary(_ tasks: [AccountRecord], in state: ReplicaSnapshot) -> Set<RecordKey> {
        let linked = Set(state.records.values.compactMap { row in
            row.key.kind == "series" && !row.deleted ? row.payload["linkedTaskId"]?.string : nil
        })
        return Set(tasks.compactMap { task in
            task.occurrence == nil && !linked.contains(task.key.id) ? task.key : nil
        })
    }

    func changes(in state: ReplicaSnapshot, priority: CapturePriority) throws -> [(AccountRecord, WireValue)] {
        guard state.schema == 3, !state.paused, state.generation == generation, !eligible.isEmpty,
              Self.ordinary(Self.writable(selection, in: state), in: state) == eligible
        else { throw ReplicaError.staleRecord }
        var edits = [(AccountRecord, WireValue)]()
        for original in selection where original.occurrence == nil {
            guard let current = state.records[original.key], !current.deleted, current.schema == 3,
                  try current.payload.encoded() == original.payload.encoded() else { throw ReplicaError.staleRecord }
            guard eligible.contains(current.key) else { continue }
            let proposal = try PersonalTaskChange.priority(priority).applying(to: current)
            guard var fields = proposal.object, let reminders = fields["reminders"]?.array else {
                throw ReplicaError.staleRecord
            }
            let schedule = fields["schedule"] ?? .null
            fields["reminders"] = .array(reminders.map {
                PersonalTaskReminder.prune($0, schedule: schedule, open: !current.isClosed)
            })
            if current.payload != .object(fields) { edits.append((current, .object(fields))) }
        }
        return edits
    }
}
