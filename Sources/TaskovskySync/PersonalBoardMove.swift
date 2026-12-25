import Foundation

/// Place an existing card relative to another card, or at the end of a lane.
/// The visible lane locates the drop. The full snapshot supplies the ranks.
public struct PersonalBoardMove: Sendable {
    public let card: AccountRecord
    public let target: PersonalBoard.Target
    public let anchor: AccountRecord?
    public let after: Bool

    public init(_ card: AccountRecord, to target: PersonalBoard.Target, anchor: AccountRecord?, after: Bool) {
        self.card = card
        self.target = target
        self.anchor = anchor
        self.after = after
    }

    public enum Issue: Error { case repeatingCard }

    func plan(in state: ReplicaSnapshot) throws -> [(AccountRecord, WireValue)] {
        let project = target.project.key
        guard state.schema == 3, !state.paused, state.generation == target.project.generation,
              project.scope == .personal, project.kind == "project",
              let list = state.records[project], list.payload["layout"] == .string("board"),
              list.payload["archived"] == .bool(false),
              card.key.scope == .personal, card.key.profile == project.profile, card.key.kind == "task",
              card.projectID == project.id, card.payload["lifecycle"] == .string("active")
        else { throw ReplicaError.staleRecord }
        let rows = state.planningRecords.filter {
            $0.key.scope == .personal && $0.key.profile == project.profile && $0.projectID == project.id && !$0.deleted
        }
        let columns = PersonalBoard.Columns(rows.filter { $0.key.kind == "column" }, project: project.id)
        if let column = target.column {
            guard columns.ordered.contains(where: { $0.key == column }) else { throw ReplicaError.staleRecord }
        } else if !columns.ordered.isEmpty { throw ReplicaError.staleRecord }
        let active = rows.filter { $0.key.kind == "task" && $0.payload["lifecycle"] == .string("active") }
        guard let current = active.first(where: { $0.key == card.key }), current.version == card.version,
              current.occurrence == card.occurrence, try current.payload.encoded() == card.payload.encoded(),
              var fields = current.payload.object else { throw ReplicaError.staleRecord }
        if anchor?.key == card.key { return [] }
        let column = target.column?.id
        let peers = PersonalBoard.ordered(active.filter {
            $0.key != card.key && columns.displayed($0) == column
        }, by: "cardOrder")
        let slot: Int
        if let anchor {
            guard let index = peers.firstIndex(where: { $0.key == anchor.key }),
                  peers[index].occurrence == anchor.occurrence,
                  peers[index].payload["cardOrder"] == anchor.payload["cardOrder"],
                  peers[index].payload["columnId"] == anchor.payload["columnId"] else { throw ReplicaError.staleRecord }
            slot = index + (after ? 1 : 0)
        } else {
            slot = peers.count
        }
        if columns.displayed(current) != column {
            fields["columnId"] = column.map(WireValue.string) ?? .null
        }
        var ranks = CaptureRanks()
        fields["cardOrder"] = try ranks.reserve(in: peers, at: slot, field: "cardOrder")
        let linked = Set(state.records.values.compactMap { $0.key.kind == "series" ? $0.payload["linkedTaskId"]?.string : nil })
        var changes = [(AccountRecord, WireValue)]()
        func append(_ row: AccountRecord, _ payload: WireValue) throws {
            guard row.occurrence == nil, !linked.contains(row.key.id) else { throw Issue.repeatingCard }
            changes.append((row, payload))
        }
        for peer in peers {
            guard let changes = ranks.changes[peer.key], var payload = peer.payload.object else { continue }
            payload["cardOrder"] = changes["cardOrder"]
            try append(peer, .object(payload))
        }
        if try WireValue.object(fields).encoded() != current.payload.encoded() {
            try append(current, .object(fields))
        }
        return changes
    }
}
