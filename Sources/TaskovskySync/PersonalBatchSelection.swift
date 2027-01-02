import Foundation

/// A menu owns the original selection, including rows that only contribute
/// to the count. Never infer a new target from the selection at dismissal.
public struct PersonalBatchSelection: Sendable {
    public enum Edit: Sendable {
        case priority(CapturePriority)
        case date(AccountDay?)
    }

    public let session: UUID
    let generation: String
    let selection: [AccountRecord]
    public let priorityKeys: Set<RecordKey>
    public let dateKeys: Set<RecordKey>
    public let commonPriority: CapturePriority?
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
        let priorities = Set(writable.filter { !$0.isNote }.compactMap(\.priority))
        commonPriority = priorities.count == 1 ? priorities.first : nil
        let ordinary = Self.ordinary(writable, in: owner.state)
        dateKeys = Set(ordinary.map(\.key))
        priorityKeys = Set(ordinary.filter { $0.taskProgress != nil }.map(\.key))
    }

    public var dated: [AccountRecord] {
        selection.filter { dateKeys.contains($0.key) && $0.payload["schedule"]?.object != nil }
    }

    public var showsShiftButton: Bool { priorityKeys.count == selection.count && !dated.isEmpty }

    /// The caption is in the display zone. Day arithmetic below uses the saved zone.
    public func commonSchedule(clock: AccountClock) -> AccountSchedule? {
        let ordinary = selection.filter { dateKeys.contains($0.key) }
        guard let first = ordinary.first, let schedule = first.payload["schedule"],
              schedule["start"]?.string != nil,
              ordinary.allSatisfy({ $0.payload["schedule"] == schedule }) else { return nil }
        return first.schedule(clock: clock)
    }

    static func writable(_ items: [AccountRecord], in state: ReplicaSnapshot) -> [AccountRecord] {
        items.filter { task in
            guard task.isNote || task.taskProgress != nil, task.payload["lifecycle"] == .string("active"),
                  let id = task.projectID,
                  let list = try? RecordKey(profile: task.key.profile, scope: .personal, kind: "project", id: id),
                  let project = state.records[list], !project.deleted else { return false }
            return project.payload["archived"] == .bool(false)
        }
    }

    static func ordinary(_ tasks: [AccountRecord], in state: ReplicaSnapshot) -> [AccountRecord] {
        let linked = Set(state.records.values.compactMap { row in
            row.key.kind == "series" && !row.deleted ? row.payload["linkedTaskId"]?.string : nil
        })
        return tasks.filter { $0.occurrence == nil && !linked.contains($0.key.id) }
    }

    func changes(in state: ReplicaSnapshot, edit: Edit) throws -> [(AccountRecord, WireValue)] {
        let eligible: Set<RecordKey>
        switch edit {
        case .priority: eligible = priorityKeys
        case .date: eligible = dateKeys
        }
        guard state.schema == 3, !state.paused, state.generation == generation, !eligible.isEmpty,
              Set(Self.ordinary(Self.writable(selection, in: state), in: state).map(\.key)) == dateKeys
        else { throw ReplicaError.staleRecord }
        var edits = [(AccountRecord, WireValue)]()
        for original in selection where original.occurrence == nil {
            guard let current = state.records[original.key], !current.deleted, current.schema == 3,
                  try current.payload.encoded() == original.payload.encoded() else { throw ReplicaError.staleRecord }
            guard eligible.contains(current.key) else { continue }
            let proposal: WireValue
            switch edit {
            case .priority(let value): proposal = try PersonalTaskChange.priority(value).applying(to: current)
            case .date(nil): proposal = try PersonalTaskChange.clearDate.applying(to: current)
            case .date(let day?): proposal = try Self.settingDay(day, on: current)
            }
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

    private static func settingDay(_ day: AccountDay, on task: AccountRecord) throws -> WireValue {
        guard var fields = task.payload.object, let schedule = fields["schedule"],
              let reminders = fields["reminders"]?.array else { throw ReplicaError.staleRecord }
        if schedule == .null {
            fields["schedule"] = .object(["mode": .string("allDay"), "timeZone": .null,
                                          "start": .string(day.value), "due": .null])
            fields["reminders"] = .array(reminders.filter { $0["anchor"] != .string("due") })
        } else {
            // SetBatchDate anchors at the first endpoint, even on a range crossing midnight.
            let zone = schedule["timeZone"]?.string.flatMap(TimeZone.init(identifier:)) ?? .gmt
            guard let start = task.schedule(clock: AccountClock(zone: zone))?.start.day else {
                throw ReplicaError.staleRecord
            }
            do {
                fields["schedule"] = try PersonalOccurrenceEdit.shift(schedule, days: start.days(until: day))
            } catch { throw PersonalTaskDate.Issue.outsideRange }
        }
        return .object(fields)
    }
}
