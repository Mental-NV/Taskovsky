import Foundation

/// Removing a column uses direct physical members. Transfers between
/// projects also follow descendants, which is a different operation.
public struct PersonalSectionRemoval: Sendable {
    public enum Choice: String, Sendable, CaseIterable { case trashOpen, trashAll, trashBoard, move }
    public enum Content: Sendable { case tasks, notes, mixed }
    public enum Issue: Error, Equatable { case changed, target, choice }
    public let session: UUID
    let generation: String
    public let column: AccountRecord
    public let layout: PersonalListDraft.Layout
    public var fromList: Bool { layout == .list }
    public let content: Content
    public let openContent: Content?
    public let offersChoices: Bool
    public let targets: [AccountRecord]
    private let stamp: String
    public var choice: Choice
    public var target: String?

    public init?(_ key: RecordKey, fromList: Bool, in owner: AccountWorkspace) {
        self.init(key, layout: fromList ? .list : .board, in: owner)
    }

    public init?(_ key: RecordKey, layout: PersonalListDraft.Layout, in owner: AccountWorkspace) {
        let fromList = layout == .list
        let state = owner.state
        guard owner.supportsSectionActions, state.schema == 3, !state.paused, key.profile == owner.profile,
              key.kind == "column", key.scope == .personal, let column = state.records[key], let project = column.projectID,
              let source = state.records.values.first(where: { $0.key.kind == "project" && $0.key.scope == .personal &&
                  $0.key.id == project && $0.payload["archived"] == .bool(false) }),
              source.payload["layout"] == .string(layout.rawValue),
              let stamp = try? SectionMembers.stamp(Self.members(column, in: state), location: false) else { return nil }
        session = owner.session
        generation = state.generation
        self.column = column
        self.layout = layout
        self.stamp = stamp
        targets = PersonalBoard.ordered(state.records.values.filter { $0.key.kind == "column" && $0.key != key &&
            $0.key.scope == .personal && $0.projectID == project }, by: "sortOrder")
        let visible = state.planningRecords.filter { $0.key.kind == "task" && $0.key.scope == .personal &&
            $0.payload["columnId"] == .string(key.id) && $0.payload["lifecycle"] == .string("active") }
        offersChoices = visible.contains { !fromList || $0.payload["pinned"] != .bool(true) }
        let tasks = visible.filter { $0.payload["itemType"] != .string("note") }
        let notes = tasks.count < visible.count
        let closed = tasks.contains { $0.payload["status"] != .string("open") }
        let open = tasks.contains { $0.payload["status"] == .string("open") }
        content = notes ? (tasks.isEmpty ? .notes : .mixed) : .tasks
        openContent = fromList && closed && (open || notes) ? (open ? content : .notes) : nil
        choice = !offersChoices ? .move : !fromList ? .trashBoard : openContent == nil ? .trashAll : .trashOpen
    }

    public var choices: [Choice] {
        if !offersChoices { return [.move] }
        if !fromList { return [.trashBoard, .move] }
        return openContent == nil ? [.trashAll, .move] : [.trashOpen, .trashAll, .move]
    }

    public func name(_ item: AccountRecord) -> String { item.payload["name"]?.string ?? "" }

    private static func members(_ column: AccountRecord, in state: ReplicaSnapshot) -> [AccountRecord] {
        state.records.values.filter { row in
            row.key.scope == .personal && !row.deleted && (row.key.kind == "task" || row.key.kind == "series") &&
                SectionMembers.task(row)["columnId"] == .string(column.key.id)
        }
    }

    struct Plan {
        let request: WireValue
        let destination: RecordKey?
        let effects: [(AccountRecord, WireValue)]
    }

    func plan(in state: ReplicaSnapshot) throws -> Plan {
        guard state.schema == 3, !state.paused, state.generation == generation, let project = column.projectID,
              try state.records[column.key]?.payload.encoded() == column.payload.encoded(),
              state.records.values.contains(where: { $0.key.kind == "project" && $0.key.scope == .personal &&
                  $0.key.id == project && $0.payload["archived"] == .bool(false) &&
                  $0.payload["layout"] == .string(layout.rawValue) }) else { throw ReplicaError.staleRecord }
        guard choices.contains(choice) else { throw Issue.choice }
        var destination: RecordKey?
        if let target {
            guard offersChoices, choice == .move, let key = targets.first(where: { $0.key.id == target })?.key,
                  state.records[key]?.projectID == project else { throw Issue.target }
            destination = key
        }
        let members = Self.members(column, in: state)
        guard try SectionMembers.stamp(members, location: false) == stamp else { throw Issue.changed }
        func trash(_ task: WireValue) -> Bool {
            choice == .trashBoard || task["pinned"] != .bool(true) &&
                (choice == .trashAll || choice == .trashOpen && task["status"] == .string("open"))
        }
        let retained = Set(members.compactMap { row -> String? in
            row.key.kind == "task" && row.payload["lifecycle"] == .string("active") && !trash(row.payload) ? row.key.id : nil
        })
        let effects = try members.map { row -> (AccountRecord, WireValue) in
            let task = SectionMembers.task(row)
            guard var fields = task.object else { throw ReplicaError.staleRecord }
            let active = task["lifecycle"] == .string("active")
            fields["columnId"] = active && choice == .move ? target.map(WireValue.string) ?? .null : .null
            if active && trash(task) {
                fields["lifecycle"] = .string("trash")
                fields["reminders"] = fields["reminders"]?.withoutSnoozes
            } else if active, choice != .move, let parent = fields["parentId"]?.string, !retained.contains(parent) {
                fields["parentId"] = .null
            }
            return (row, try SectionMembers.replacing(row, with: fields))
        }
        return Plan(request: .object(["action": .string(choice.rawValue), "targetId": target.map(WireValue.string) ?? .null,
                                      "memberStamp": .string(stamp)]), destination: destination, effects: effects)
    }
}
