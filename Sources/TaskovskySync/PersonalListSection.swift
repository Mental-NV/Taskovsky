import Foundation

/// A List section is the same column a board uses. Changing the heading
/// never assigns a task to it or rewrites any of its current members.
public struct PersonalListSection: Sendable {
    public enum Issue: Error, Equatable { case empty, invalidName, duplicate }
    public let key: RecordKey
    public let order: PersonalListOrder
    public let original: AccountRecord?
    private let anchor: AccountRecord?
    private let after: Bool
    public var name: String

    public var isTimeline: Bool { order.project.payload["layout"] == .string("timeline") }
    public var headingID: String { original?.key.id ?? anchor?.key.id ?? "" }
    public var isBoardRename: Bool { order.project.payload["layout"] == .string("board") }

    /// Board headings are stored columns even when the saved List sort
    /// groups tasks by date, priority or another field.
    public init?(renaming lane: PersonalBoard.Lane, in owner: AccountWorkspace) {
        let project = lane.target.project
        guard owner.state.schema == 3, !owner.state.paused, owner.state.generation == project.generation,
              project.key.profile == owner.profile, project.key.scope == .personal,
              let board = owner.state.records[project.key], board.payload["layout"] == .string("board"),
              board.payload["archived"] == .bool(false), let id = lane.target.column,
              let column = owner.state.records[id], column.projectID == board.key.id,
              let title = column.payload["name"]?.string, let label = lane.name,
              title.utf8.elementsEqual(label.utf8) else { return nil }
        let columns = owner.state.records.values.filter {
            $0.key.kind == "column" && $0.key.scope == .personal && $0.projectID == board.key.id && !$0.deleted
        }
        order = PersonalListOrder(board, columns: columns, owner: owner)
        key = id
        original = column
        name = title
        anchor = nil
        after = true
    }

    public init?(_ order: PersonalListOrder, editing id: String? = nil, beside neighbor: String? = nil, after: Bool = true) {
        // Timeline groups locally, independently of the saved List order.
        // Its heading menu inserts beside a neighbor but never moves a column.
        let timeline = order.project.payload["layout"] == .string("timeline")
        guard order.project.key.scope == .personal, order.project.payload["archived"] == .bool(false),
              timeline ? (id == nil || neighbor == nil) :
                (order.supportsSections && order.group == .section && order.project.payload["layout"] == .string("list"))
        else { return nil }
        self.order = order
        self.after = after
        if let id {
            guard let column = order.columns.first(where: { $0.key.id == id }),
                  let label = column.payload["name"]?.string else { return nil }
            original = column
            key = column.key
            name = label
        } else {
            guard let fresh = try? RecordKey(profile: order.project.key.profile, scope: .personal,
                                             kind: "column", id: UUID().uuidString.lowercased()) else { return nil }
            original = nil
            key = fresh
            name = ""
        }
        anchor = order.columns.first { $0.key.id == neighbor }
        if neighbor != nil && (anchor == nil || neighbor == id) { return nil }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var issue: Issue? { check(order.columns) }
    public var unchanged: Bool {
        guard anchor == nil, let old = original?.payload["name"]?.string else { return false }
        return trimmed.utf8.elementsEqual(old.utf8)
    }

    private func check(_ peers: [AccountRecord]) -> Issue? {
        let value = trimmed
        guard !value.isEmpty else { return .empty }
        let reserved = CharacterSet(charactersIn: "#\\/:\"*?<>|")
        if value.utf16.count > 64 || value.unicodeScalars.contains(where: reserved.contains) { return .invalidName }
        if peers.contains(where: {
            $0.key != key && $0.payload["name"]?.string?.utf8.elementsEqual(value.utf8) == true
        }) { return .duplicate }
        return nil
    }

    struct Plan {
        let edits: [(AccountRecord, WireValue)]
        let payload: WireValue
        let base: Int64?
    }

    func plan(in state: ReplicaSnapshot) throws -> Plan? {
        let list = order.project.key
        let view = try PersonalListOrder.key(for: list)
        guard state.schema == 3, !state.paused, state.generation == order.generation,
              state.records[list]?.payload["archived"] == .bool(false),
              state.records[list]?.payload["layout"] == order.project.payload["layout"],
              isBoardRename || isTimeline || (state.records[view]?.payload["groupBy"]?.string ?? "section") == "section",
              try state.records[key]?.payload.encoded() == original?.payload.encoded() else { throw ReplicaError.staleRecord }
        let columns = state.records.values.filter { !$0.deleted && $0.key.scope == .personal &&
            $0.key.kind == "column" && $0.projectID == list.id }
        if let issue = check(columns) { throw issue }
        if unchanged { return nil }
        let current = state.records[key]
        var fields = current?.payload.object ?? ["projectId": .string(list.id)]
        fields["name"] = .string(trimmed)
        var edits: [(AccountRecord, WireValue)] = []
        if current == nil || anchor != nil {
            let peers = PersonalBoard.ordered(columns.filter { $0.key != key }, by: "sortOrder")
            let slot: Int
            if let anchor {
                guard let index = peers.firstIndex(where: { $0.key == anchor.key }) else { throw ReplicaError.staleRecord }
                slot = index + (after ? 1 : 0)
            } else { slot = peers.count }
            var ranks = CaptureRanks()
            fields["sortOrder"] = try ranks.reserve(in: peers, at: slot, field: "sortOrder")
            for peer in peers {
                guard let changes = ranks.changes[peer.key], var value = peer.payload.object else { continue }
                value.merge(changes) { _, rank in rank }
                edits.append((peer, .object(value)))
            }
        }
        let payload = WireValue.object(fields)
        if edits.isEmpty, try current?.payload.encoded() == payload.encoded() { return nil }
        return Plan(edits: edits, payload: payload, base: current?.version)
    }
}

extension PersonalListSection {
    public struct Capture: Sendable {
        let project: CaptureReference
        public let column: RecordKey?

        public init?(_ order: PersonalListOrder, section: PersonalListOrder.Section) {
            guard order.supportsSections, order.group == .section,
                  let owner = CaptureReference(order.project, generation: order.generation, russian: false) else { return nil }
            project = owner
            switch section {
            case .unassigned: column = nil
            case .column(let id):
                guard let row = order.columns.first(where: { $0.key.id == id }) else { return nil }
                column = row.key
            default: return nil
            }
        }
    }
}
