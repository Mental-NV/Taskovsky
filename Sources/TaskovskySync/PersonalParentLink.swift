import Foundation

/// A parent choice belongs to the branch and destination ancestry shown by
/// the picker. Descendants need not be visible and the source can be closed.
public struct PersonalParentLink: Sendable {
    public enum Issue: Error, Equatable, Sendable { case needsConfirmation }
    public let session: UUID
    public let root: AccountRecord
    public let current: AccountRecord?
    private let tree: PersonalTaskBranch
    private let index: AccountSearch
    private let candidates: [RecordKey: AccountSearch.Hit]
    private let initial: [AccountSearch.Hit]
    private let snapshot: ReplicaSnapshot

    public init(_ task: AccountRecord, in owner: AccountWorkspace) throws {
        guard task.key.profile == owner.profile else { throw ReplicaError.staleRecord }
        let tree = try PersonalTaskBranch(task, in: owner.state, linking: true)
        let index = AccountSearch(owner, personalOnly: true)
        let linked = Self.series(in: owner.state, profile: owner.profile)
        let current = owner.parent(of: task).flatMap { linked.contains($0.key.id) ? nil : $0 }
        let choices = index.hits.filter {
            !$0.isNote && !linked.contains($0.id.id) && !tree.members.contains($0.id.id) &&
                $0.id != current?.key && $0.record.payload["status"] == .string("open")
        }
        let candidates = Dictionary(uniqueKeysWithValues: choices.map { ($0.id, $0) })
        var seen = Set<RecordKey>()
        let keys = owner.state.recentCreations + candidates.keys.sorted { $0.id.utf16.lexicographicallyPrecedes($1.id.utf16) }
        var recent = [AccountSearch.Hit]()
        for key in keys where seen.insert(key).inserted {
            if let hit = candidates[key] { recent.append(hit) }
            if recent.count == 15 { break }
        }
        initial = recent
        self.tree = tree
        self.index = index
        self.candidates = candidates
        self.current = current
        session = owner.session
        root = task
        snapshot = owner.state
    }

    private static func series(in state: ReplicaSnapshot, profile: ProfileID) -> Set<String> {
        Set(state.records.values.compactMap {
            $0.key.profile == profile && $0.key.scope == .personal && $0.key.kind == "series"
                ? $0.payload["linkedTaskId"]?.string : nil
        })
    }

    public func results(_ query: String) -> [AccountSearch.Hit] {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return initial }
        return index.results(query).filter { candidates[$0.id] != nil }
    }

    private func lineage(_ target: RecordKey, in state: ReplicaSnapshot) throws -> [AccountRecord] {
        guard let chosen = candidates[target] else { throw ReplicaError.staleRecord }
        let linked = Self.series(in: state, profile: root.key.profile)
        let list = try RecordKey(profile: root.key.profile, scope: .personal, kind: "project", id: chosen.project)
        guard state.records[list]?.payload["archived"] == .bool(false) else { throw ReplicaError.staleRecord }
        var result = [AccountRecord]()
        var cursor: RecordKey? = target
        while let key = cursor {
            guard result.count < 5, !tree.members.contains(key.id), !linked.contains(key.id),
                  let row = state.records[key], row.projectID == chosen.project,
                  row.payload["lifecycle"] == .string("active"), row.payload["itemType"] == .string("task"),
                  let before = snapshot.records[key], before.version == row.version,
                  try before.payload.encoded() == row.payload.encoded() else { throw ReplicaError.staleRecord }
            result.append(row)
            cursor = try row.payload["parentId"]?.string.map {
                try RecordKey(profile: root.key.profile, scope: .personal, kind: "task", id: $0)
            }
        }
        return result
    }

    public func needsConfirmation(_ target: RecordKey) throws -> Bool {
        try lineage(target, in: snapshot).count + tree.height > 4
    }

    struct Plan {
        var edits: [(AccountRecord, WireValue)]
        var effects: [(AccountRecord, WireValue)]
        var parent: RecordKey?
    }

    func plan(_ target: RecordKey?, flatten: Bool, in state: ReplicaSnapshot) throws -> Plan {
        guard snapshot.generation == state.generation, target != nil || current != nil else {
            throw ReplicaError.staleRecord
        }
        // A pending title save can be acknowledged while the picker
        // is open. Accept only the next version of that identical image.
        guard let source = state.records[root.key], try source.payload.encoded() == root.payload.encoded() else {
            throw ReplicaError.staleRecord
        }
        let acknowledged = snapshot.pending.contains(root.key) && !state.pending.contains(root.key)
            && source.version > root.version && source.version - root.version == 1
            && state.drafts == snapshot.drafts
        let live = try PersonalTaskBranch(source, in: state, linking: true)
        guard tree.members == live.members else { throw ReplicaError.staleRecord }
        for row in live.branch {
            guard let before = snapshot.records[row.key],
                  before.version == row.version || (row.key == root.key && acknowledged),
                  try before.payload.encoded() == row.payload.encoded() else { throw ReplicaError.staleRecord }
        }
        let chain = try target.map { try lineage($0, in: state) } ?? []
        guard chain.count + tree.height <= 4 || flatten else { throw Issue.needsConfirmation }
        // A level-five target supplies its own parent. Further overflow
        // follows the most recent level-four ancestor, in pre-order.
        let attachment = chain.count == 5 ? chain[1] : chain.first
        let destination = attachment?.projectID ?? tree.project
        let section = attachment?.taskSectionID
        let cross = destination != tree.project
        let move = PersonalTaskMove(source, project: destination, section: section)
        let effects = cross ? try move.plan(in: state)?.effects ?? [] : []
        if let section {
            let key = try RecordKey(profile: root.key.profile, scope: .personal, kind: "column", id: section)
            guard state.records[key]?.projectID == destination else { throw ReplicaError.staleRecord }
        }
        let linked = Self.series(in: state, profile: root.key.profile)
        let peers = state.records.values.filter { row in
            guard row.key.profile == root.key.profile, row.key.scope == .personal, row.key.kind == "task",
                  row.payload["lifecycle"] == .string("active") else { return false }
            if cross && tree.members.contains(row.key.id) { return true }
            return row.projectID == destination && row.taskSectionID == section
        }
        var groups = Dictionary(grouping: PersonalBoard.ordered(peers, by: "siblingOrder"),
                                by: { $0.payload["parentId"]?.string })
        var positions = [String: (depth: Int, parent: String?)]()
        var parents = [RecordKey: WireValue]()
        var ranks = [RecordKey: Int64]()
        var reordered = [AccountRecord]()
        var moved = [AccountRecord]()
        for row in live.branch {
            let previous = row.payload["parentId"]?.string
            let above = previous.flatMap { positions[$0] }
            var parent = above == nil ? attachment?.key.id : previous
            var depth = above.map { $0.depth + 1 } ?? min(4, chain.count)
            if let above, depth > 4 { parent = above.parent; depth = 4 }
            positions[row.key.id] = (depth, parent)
            guard parent != previous else { continue }
            parents[row.key] = parent.map(WireValue.string) ?? .null
            moved.append(row)
            let siblings = groups[parent] ?? []
            let count = siblings.count
            let next = try CaptureRanks.midpoint(slot: count, count: count) { i in
                let peer = siblings[i]
                guard let value = ranks[peer.key] ?? peer.payload["siblingOrder"]?.string.flatMap(Int64.init) else {
                    throw ReplicaError.staleRecord
                }
                return value
            }
            if let next { ranks[row.key] = next }
            else {
                for (i, peer) in siblings.enumerated() {
                    let rank = Int64(i) * CaptureRanks.step
                    if ranks[peer.key] == nil && peer.payload["siblingOrder"] != .string(String(rank)) {
                        guard !linked.contains(peer.key.id) else { throw ReplicaError.staleRecord }
                        reordered.append(peer)
                    }
                    ranks[peer.key] = rank
                }
                ranks[row.key] = Int64(count - 1) * CaptureRanks.step + CaptureRanks.step / 2
            }
            groups[parent, default: []].append(row)
        }
        // The server first relocates every descendant with the root. A
        // flattened child or re-spaced peer must use that returned version.
        let ordered = reordered.filter { !tree.members.contains($0.key.id) } + moved +
            reordered.filter { tree.members.contains($0.key.id) }
        let edits = try ordered.map { row -> (AccountRecord, WireValue) in
            guard var fields = row.payload.object, let rank = ranks[row.key] else { throw ReplicaError.staleRecord }
            if let parent = parents[row.key] {
                fields["parentId"] = parent
                fields["projectId"] = .string(destination)
                fields["columnId"] = section.map(WireValue.string) ?? .null
            } else if cross && tree.members.contains(row.key.id) {
                fields["projectId"] = .string(destination)
                fields["columnId"] = section.map(WireValue.string) ?? .null
            }
            fields["siblingOrder"] = .string(String(rank))
            return (row, .object(fields))
        }
        return Plan(edits: edits, effects: effects, parent: attachment?.key)
    }
}
