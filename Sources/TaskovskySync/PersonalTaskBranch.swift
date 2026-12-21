import Foundation

/// A move is bound to the tree at pickup. The visible rows locate the gap,
/// but the complete projection determines ancestry, height and peer ranks.
public struct PersonalTaskBranch: Sendable {
    public struct Position: Equatable, Sendable {
        public let parent: String?
        public let section: String?
        public let before: String?
        public let depth: Int
        public let target: String
        public let below: Bool
        public internal(set) var isHeading = false
        public internal(set) var group: PersonalListOrder.Section? = nil
    }

    public let root: AccountRecord
    public let project: String
    public let generation: String
    public let depth: Int
    public let height: Int
    public let members: Set<String>
    private let tasks: [String: AccountRecord]
    private let view: AccountRecord?
    private let columns: [String: AccountRecord]
    private let fieldGroups: [String: PersonalListOrder.Section]
    private var keepsRanks: Bool { view?.payload["orderBy"] == .string("title") }
    private let linked: Set<String>
    let branch: [AccountRecord]
    private let savedEdit: (key: RecordKey, fields: WireValue)?

    public static func supports(_ project: String, in state: ReplicaSnapshot) -> Bool {
        guard state.schema == 3, !state.paused else { return false }
        guard let view = state.records.values.first(where: { row in
            row.key.scope == .personal && row.key.kind == "viewSort" && row.payload["view"] == .string("project") &&
                row.payload["targetId"] == .string(project)
        }) else { return true }
        let grouping = view.payload["groupBy"]?.string
        let mode = view.payload["orderBy"]?.string ?? ""
        if grouping != "none" || mode == "title" {
            guard let list = try? RecordKey(profile: view.key.profile, scope: .personal, kind: "project", id: project),
                  state.records[list]?.payload["layout"] == .string("list") else { return false }
        }
        return grouping.flatMap(PersonalListOrder.Group.init(rawValue:)) != nil && ["default", "manual", "title"].contains(mode)
    }

    public init(_ root: AccountRecord, in state: ReplicaSnapshot, saving edit: PersonalTaskText? = nil,
                of editing: AccountRecord? = nil) throws {
        try self.init(root, in: state, saving: edit, of: editing, linking: false)
    }

    init(_ root: AccountRecord, in state: ReplicaSnapshot, saving edit: PersonalTaskText? = nil,
         of editing: AccountRecord? = nil, linking: Bool) throws {
        let key = root.key
        guard key.kind == "task", key.scope == .personal, let project = root.projectID,
              state.schema == 3, !state.paused, root.schema == 3,
              linking || Self.supports(project, in: state), root.payload["itemType"] == .string("task"),
              root.payload["status"] == .string("open") || linking && root.isClosed,
              try state.records[RecordKey(profile: key.profile, scope: .personal, kind: "project",
                                          id: project)]?.payload["archived"] == .bool(false) else {
            throw ReplicaError.staleRecord
        }
        let records = state.records.values.filter { $0.key.profile == key.profile && $0.key.scope == .personal }
        let linked = Set(records.compactMap { $0.key.kind == "series" ? $0.payload["linkedTaskId"]?.string : nil })
        let active = records.filter { $0.key.kind == "task" && $0.payload["lifecycle"] == .string("active") }
        let rows = Dictionary(uniqueKeysWithValues: active.filter { $0.projectID == project }.map { ($0.key.id, $0) })
        guard !linked.contains(key.id), rows[key.id]?.version == root.version,
              try rows[key.id]?.payload.encoded() == root.payload.encoded() else { throw ReplicaError.staleRecord }
        let children = Dictionary(grouping: active, by: { $0.payload["parentId"]?.string })
        var seen = Set<String>()
        var items = [AccountRecord]()
        var height = 0
        func visit(_ row: AccountRecord, level: Int) throws {
            guard level <= 4, row.projectID == project, !linked.contains(row.key.id),
                  seen.insert(row.key.id).inserted else { throw ReplicaError.staleRecord }
            height = max(height, level)
            items.append(row)
            for child in PersonalBoard.ordered(children[row.key.id] ?? [], by: "siblingOrder") {
                try visit(child, level: level + 1)
            }
        }
        try visit(root, level: 0)
        guard let depth = Self.depth(of: root, in: rows), depth + height <= 4 else { throw ReplicaError.staleRecord }
        if let edit, let editing, editing.projectID == project {
            savedEdit = (editing.key, try edit.mutation(for: editing).payload)
        } else { savedEdit = nil }
        self.root = root
        self.project = project
        self.generation = state.generation
        self.depth = depth
        self.height = height
        self.branch = items
        self.members = seen
        self.tasks = rows
        let list = try RecordKey(profile: key.profile, scope: .personal, kind: "project", id: project)
        self.view = try state.records[PersonalListOrder.key(for: list)]
        var groups = [String: PersonalListOrder.Section]()
        if let code = view?.payload["groupBy"]?.string, let group = PersonalListOrder.Group(rawValue: code),
           group == .priority || group == .due {
            for task in rows.values {
                var top = task
                for _ in 0..<4 {
                    guard let id = top.payload["parentId"]?.string, let parent = rows[id] else { break }
                    top = parent
                }
                groups[task.key.id] = group.fieldSection(of: top)
            }
        }
        self.fieldGroups = groups
        self.columns = Dictionary(uniqueKeysWithValues: records.filter {
            $0.key.kind == "column" && $0.projectID == project
        }.map { ($0.key.id, $0) })
        self.linked = linked.intersection(rows.keys)
    }

    private static func depth(of task: AccountRecord, in rows: [String: AccountRecord]) -> Int? {
        var n = 0
        var item = task
        while let id = item.payload["parentId"]?.string {
            guard n < 4, let parent = rows[id] else { return nil }
            item = parent
            n += 1
        }
        return n
    }

    private func canParent(_ task: AccountRecord) -> Bool {
        task.payload["itemType"] == .string("task") && !task.isClosed && !linked.contains(task.key.id)
    }

    /// Resolve the vertical gap first, then clamp the requested indentation
    /// between the following row's depth and the preceding branch's capacity.
    public func placement(rows: [PersonalLists.Row], target: String, below: Bool, requested: Int) -> Position? {
        guard let index = rows.firstIndex(where: { $0.id == target }), let hit = tasks[target],
              rows[index].record.key == hit.key, !hit.isClosed,
              target == root.key.id || !members.contains(target) else { return nil }
        if let group = fieldGroups[target], group != fieldGroups[root.key.id] {
            return fieldPlacement(group, target: target, below: below)
        }
        let slot = index + (below ? 1 : 0)
        func neighbor(_ start: Int, step: Int) -> AccountRecord? {
            var i = start
            while rows.indices.contains(i) {
                let row = rows[i]
                if let item = tasks[row.id], !members.contains(row.id), !item.isClosed,
                   fieldGroups[row.id] == fieldGroups[target], item.taskSectionID == hit.taskSectionID { return item }
                i += step
            }
            return nil
        }
        let previous = neighbor(slot - 1, step: -1)
        let next = neighbor(slot, step: 1)
        let priorDepth = previous.flatMap { Self.depth(of: $0, in: tasks) } ?? -1
        let nextDepth = next.flatMap { Self.depth(of: $0, in: tasks) } ?? (next == nil ? 0 : -1)
        if previous != nil && priorDepth < 0 || nextDepth < 0 { return nil }
        let maximum = min(4 - height, max(0, priorDepth + (previous.map(canParent) == true ? 1 : 0)))
        guard nextDepth <= maximum else { return nil }
        let depth = min(maximum, max(nextDepth, requested))
        var parent = previous
        var level = priorDepth
        while level >= depth, let row = parent {
            parent = row.payload["parentId"]?.string.flatMap { tasks[$0] }
            level -= 1
        }
        if depth == 0 { parent = nil }
        if depth > 0, parent.map(canParent) != true { return nil }
        if let next, nextDepth == depth, next.taskPinned != root.taskPinned { return nil }
        let before = nextDepth == depth && next?.payload["parentId"]?.string == parent?.key.id ? next?.key.id : nil
        if keepsRanks, root.payload["parentId"]?.string == parent?.key.id,
           root.taskSectionID == hit.taskSectionID { return nil }
        return Position(parent: parent?.key.id, section: hit.taskSectionID, before: before,
                        depth: depth, target: target, below: below)
    }

    private func fieldPlacement(_ group: PersonalListOrder.Section, target: String?, below: Bool) -> Position? {
        guard depth == 0, fieldGroups[root.key.id] != group else { return nil }
        if let target {
            guard fieldGroups[target] == group, tasks[target]?.isClosed == false else { return nil }
        } else if !fieldGroups.values.contains(group) { return nil }
        return Position(parent: nil, section: root.taskSectionID, before: nil, depth: 0,
                        target: target ?? "", below: below, isHeading: target == nil, group: group)
    }

    public func placement(heading: PersonalListOrder.Section) -> Position? {
        if !fieldGroups.isEmpty { return fieldPlacement(heading, target: nil, below: true) }
        guard !columns.isEmpty, view == nil || view?.payload["groupBy"] == .string("section") else { return nil }
        let section: String?
        switch heading {
        case .pinned, .priority, .due: return nil
        case .unassigned:
            guard tasks.values.contains(where: { $0.taskSectionID == nil && !$0.taskPinned }) else { return nil }
            section = nil
        case .column(let id):
            guard columns[id] != nil else { return nil }
            section = id
        }
        if keepsRanks, root.payload["parentId"]?.string == nil, root.taskSectionID == section { return nil }
        return Position(parent: nil, section: section, before: nil, depth: 0,
                        target: section ?? "", below: true, isHeading: true)
    }

    typealias Edit = (AccountRecord, WireValue)

    func plan(_ point: Position, in state: ReplicaSnapshot) throws -> [Edit] {
        guard state.generation == generation, let source = state.records[root.key] else { throw ReplicaError.staleRecord }
        let live = try Self(source, in: state)
        guard live.project == project, live.tasks.keys == tasks.keys, live.members == members, live.linked == linked,
              live.view?.version == view?.version, try live.view?.payload.encoded() == view?.payload.encoded(),
              live.columns.keys == columns.keys else { throw ReplicaError.staleRecord }
        for (key, original) in columns {
            guard let column = live.columns[key], column.version == original.version,
                  try column.payload.encoded() == original.payload.encoded() else { throw ReplicaError.staleRecord }
        }
        if let group = point.group {
            guard live.fieldPlacement(group, target: point.isHeading ? nil : point.target, below: point.below) == point
            else { throw ReplicaError.staleRecord }
        } else if point.isHeading {
            let heading = point.section.map(PersonalListOrder.Section.column) ?? .unassigned
            guard live.placement(heading: heading) == point else { throw ReplicaError.staleRecord }
        } else {
            guard let target = live.tasks[point.target], !target.isClosed, target.taskSectionID == point.section,
                  point.target == root.key.id || !members.contains(point.target) else { throw ReplicaError.staleRecord }
        }
        for (id, original) in tasks {
            let expected = original.key == savedEdit?.key ? savedEdit?.fields : original.payload
            guard let current = live.tasks[id], current.version == original.version,
                  try current.payload.encoded() == expected?.encoded() else { throw ReplicaError.staleRecord }
        }
        if let group = point.group { return [(source, try group.applying(to: source))] }
        if let section = point.section {
            let key = try RecordKey(profile: root.key.profile, scope: .personal, kind: "column", id: section)
            guard state.records[key]?.projectID == project else { throw ReplicaError.staleRecord }
        }
        if let id = point.parent {
            guard !members.contains(id), let parent = live.tasks[id], live.canParent(parent),
                  parent.taskSectionID == point.section, let depth = Self.depth(of: parent, in: live.tasks),
                  depth + 1 == point.depth, depth + 1 + height <= 4 else { throw ReplicaError.staleRecord }
        } else if point.depth != 0 { throw ReplicaError.staleRecord }

        // A sorted gap identifies a parent and section only. The visual
        // neighbor must never become a manual sibling-order mutation.
        if keepsRanks {
            guard root.payload["parentId"]?.string != point.parent || root.taskSectionID != point.section else { return [] }
            return try live.branch.compactMap { row -> Edit? in
                guard var fields = row.payload.object else { throw ReplicaError.staleRecord }
                fields["columnId"] = point.section.map(WireValue.string) ?? .null
                if row.key == root.key { fields["parentId"] = point.parent.map(WireValue.string) ?? .null }
                return row.payload == .object(fields) ? nil : (row, .object(fields))
            }
        }

        let siblings = PersonalBoard.ordered(live.tasks.values.filter {
            $0.payload["parentId"]?.string == point.parent && $0.taskSectionID == point.section &&
                $0.taskPinned == root.taskPinned
        }, by: "siblingOrder")
        let peers = siblings.filter { !members.contains($0.key.id) }
        let slot: Int
        if let id = point.before {
            guard let index = peers.firstIndex(where: { $0.key.id == id }) else { throw ReplicaError.staleRecord }
            slot = index
        } else { slot = peers.count }
        var order = peers.map(\.key)
        order.insert(root.key, at: slot)
        guard siblings.map(\.key) != order else { return [] }

        var ranks = CaptureRanks()
        let rank = try ranks.reserve(in: peers, at: slot, field: "siblingOrder")
        var changes = [Edit]()
        for peer in peers {
            guard let next = ranks.changes[peer.key]?["siblingOrder"] else { continue }
            guard !linked.contains(peer.key.id), var fields = peer.payload.object else { throw ReplicaError.staleRecord }
            fields["siblingOrder"] = next
            changes.append((peer, .object(fields)))
        }
        for row in live.branch {
            guard var fields = row.payload.object else { throw ReplicaError.staleRecord }
            fields["columnId"] = point.section.map(WireValue.string) ?? .null
            if row.key == root.key {
                fields["parentId"] = point.parent.map(WireValue.string) ?? .null
                fields["siblingOrder"] = rank
            }
            if row.payload != .object(fields) { changes.append((row, .object(fields))) }
        }
        return changes
    }
}
