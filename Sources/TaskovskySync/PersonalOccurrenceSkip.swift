import Foundation

/// Hold the series shown when the user opened the action. A future Calendar
/// preview can be skipped, but never becomes a completable planning record.
public struct PersonalOccurrenceSkip: Sendable {
    public let session: UUID
    public let series: RecordKey
    public let index: Int
    public let task: AccountRecord
    public let future: Bool
    let generation: String
    let original: WireValue
    public var rule: PersonalTaskRepeat? { PersonalTaskRepeat(original) }

    public func isCurrent(in workspace: AccountWorkspace) -> Bool {
        session == workspace.session && (try? validate(workspace.state)) != nil
    }

    public init?(_ task: AccountRecord, in owner: AccountWorkspace) {
        guard let item = task.occurrence else { return nil }
        self.init(task, owner, item.series, item.index, item.original, future: false)
    }

    public init?(_ entry: AccountCalendarPage.Entry, in owner: AccountWorkspace) {
        guard let item = entry.preview else { return nil }
        self.init(entry.record, owner, item.series, item.index, item.original, future: true)
    }

    private init?(_ task: AccountRecord, _ owner: AccountWorkspace, _ series: RecordKey, _ index: Int,
                  _ original: WireValue, future: Bool) {
        guard series.profile == owner.profile, task.key.profile == owner.profile else { return nil }
        self.task = task
        self.series = series
        self.index = index
        self.original = original
        self.future = future
        session = owner.session
        generation = owner.state.generation
        guard (try? validate(owner.state)) != nil else { return nil }
    }

    struct Plan {
        let series: AccountRecord
        let next: WireValue
        var effects: [(AccountRecord, WireValue)] = []
    }

    func validate(_ state: ReplicaSnapshot) throws -> (AccountRecord, AccountRecord?) {
        guard !state.paused, state.schema == 3, state.generation == generation,
              task.key.kind == "task", task.key.scope == .personal, series.scope == .personal,
              task.payload["lifecycle"] == .string("active"), task.payload["status"] == .string("open"),
              let project = task.projectID, let row = state.records[series],
              let current = row.payload["nextIndex"]?.integer, future ? index > current : index == current,
              try row.payload.encoded() == original.encoded(),
              state.records[try RecordKey(profile: series.profile, scope: .personal, kind: "project",
                                          id: project)]?.payload["archived"] == .bool(false)
        else { throw ReplicaError.staleRecord }
        let linked = try original["linkedTaskId"]?.string.flatMap { id in
            state.records[try RecordKey(profile: series.profile, scope: .personal, kind: "task", id: id)]
        }
        guard let head = PersonalTaskRepeat.head(of: row, linked: linked),
              let schedule = PersonalTaskRepeat.schedule(original, index: index),
              var fields = original["template"]?.object else { throw ReplicaError.staleRecord }
        fields["schedule"] = schedule
        let expected = try PersonalTaskRepeat.occurrenceTask(series, index, payload: .object(fields))
        guard state.records[expected.key] == nil, task.key == (future ? expected.key : head.key),
              try expected.payload.encoded() == task.payload.encoded() else { throw ReplicaError.staleRecord }
        let excluded = original["excludedIndexes"]?.array ?? []
        guard !excluded.contains(.integer(Int64(index))), !future || excluded.count < 10000 else {
            throw ReplicaError.staleRecord
        }
        return (row, linked)
    }

    func plan(in state: ReplicaSnapshot, resolvedAt: Date) throws -> Plan {
        let (row, linked) = try validate(state)
        if future {
            guard var fields = original.object else { throw ReplicaError.staleRecord }
            var keys = original["excludedIndexes"]?.array?.compactMap(\.integer) ?? []
            keys.append(Int64(index))
            fields["excludedIndexes"] = .array(keys.sorted().map(WireValue.integer))
            return Plan(series: row, next: .object(fields))
        }
        let next = try PersonalTaskRepeat.advance(original, resolvedAt: resolvedAt)
        var result = Plan(series: row, next: next)
        if let linked {
            guard var fields = task.payload.object else { throw ReplicaError.staleRecord }
            if next["finished"] == .bool(true) {
                fields["status"] = .string("abandoned")
                fields["completedAt"] = .null
            } else {
                guard let key = next["nextIndex"]?.integer,
                      let schedule = PersonalTaskRepeat.schedule(next, index: Int(key)) else {
                    throw ReplicaError.staleRecord
                }
                fields["schedule"] = schedule
            }
            result.effects.append((linked, .object(fields)))
        }
        return result
    }
}
