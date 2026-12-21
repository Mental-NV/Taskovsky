import Foundation

/// A display column and a stored section are different when a board has
/// unassigned cards. Never rewrite a card's column just to display it.
public struct PersonalBoard: Sendable {
    public struct Target: Hashable, Sendable {
        public let project: CaptureReference
        public let column: RecordKey?
    }

    public struct Lane: Identifiable, Sendable {
        public var id: String { target.column?.id ?? "" }
        public let target: Target
        public let name: String?
        public let cards: [PersonalLists.Row]
    }

    public let lanes: [Lane]

    public func showingCompleted(_ show: Bool) -> Self {
        guard !show else { return self }
        return PersonalBoard(lanes: lanes.map { lane in
            Lane(target: lane.target, name: lane.name, cards: lane.cards.filter { !$0.record.isClosed })
        })
    }

    private init(lanes: [Lane]) { self.lanes = lanes }

    static func ordered(_ rows: [AccountRecord], by field: String) -> [AccountRecord] {
        rows.sorted { a, b in
            let left = a.payload[field]?.string.flatMap(Int64.init) ?? 0
            let right = b.payload[field]?.string.flatMap(Int64.init) ?? 0
            return left == right ? a.key.id.utf16.lexicographicallyPrecedes(b.key.id.utf16) : left < right
        }
    }

    struct Columns {
        let ordered: [AccountRecord]
        let ids: Set<String>

        init(_ columns: [AccountRecord], project: String) {
            ordered = PersonalBoard.ordered(columns.filter { !$0.deleted && $0.projectID == project }, by: "sortOrder")
            ids = Set(ordered.map(\.key.id))
        }

        func displayed(_ card: AccountRecord) -> String? {
            if let id = card.payload["columnId"]?.string, ids.contains(id) { return id }
            return ordered.first?.key.id
        }
    }

    init(project: CaptureReference, columns: [AccountRecord], rows: [AccountRecord], tags: [String: String]) {
        let sections = Columns(columns, project: project.key.id)
        let groups = Dictionary(grouping: Self.ordered(rows, by: "cardOrder"), by: sections.displayed)
        let lanes: [AccountRecord?] = sections.ordered.isEmpty ? [nil] : sections.ordered
        self.lanes = lanes.map { column in
            let cards = (groups[column?.key.id] ?? []).map { task in
                let labels = task.payload["tagIds"]?.array?.compactMap { $0.string.flatMap { tags[$0] } }
                return PersonalLists.Row(record: task, depth: 0, parent: task.payload["parentId"]?.string,
                                         expanded: nil, tagSummary: labels?.joined(separator: " · ") ?? "")
            }
            return Lane(target: Target(project: project, column: column?.key),
                        name: column?.payload["name"]?.string, cards: cards)
        }
    }
}

/// Replica.ReserveRanksAfter reserves halfway into a two-step gap. If the
/// edge is saturated, accumulate both order changes in a single task edit.
struct CaptureRanks {
    static let step: Int64 = 268_435_456
    private(set) var changes = [RecordKey: [String: WireValue]]()

    mutating func reserve(_ peers: [AccountRecord], field: String, bottom: Bool) throws -> WireValue {
        let ordered = PersonalBoard.ordered(peers, by: field)
        return try reserve(in: ordered, at: bottom ? ordered.count : 0, field: field)
    }

    /// The caller has already sorted and removed the moving branch.
    mutating func reserve(in ordered: [AccountRecord], at slot: Int, field: String) throws -> WireValue {
        guard (0...ordered.count).contains(slot) else { throw ReplicaError.staleRecord }
        guard !ordered.isEmpty else { return .string("0") }
        func number(_ index: Int) throws -> Int64 {
            guard let value = ordered[index].payload[field]?.string.flatMap(Int64.init) else { throw ReplicaError.staleRecord }
            return value
        }
        if let rank = try Self.midpoint(slot: slot, count: ordered.count, number: number) {
            return .string(String(rank))
        }
        for (index, peer) in ordered.enumerated() {
            let rank = WireValue.string(String(Int64(index) * Self.step))
            if peer.payload[field] != rank { changes[peer.key, default: [:]][field] = rank }
        }
        return .string(String(Int64(slot - 1) * Self.step + Self.step / 2))
    }

    static func midpoint(slot: Int, count: Int, number: (Int) throws -> Int64) throws -> Int64? {
        guard count > 0 else { return 0 }
        let span = 2 * Self.step
        let left: Int64
        if slot == 0 {
            let first = try number(0)
            left = first < .min + span ? .min : first - span
        } else { left = try number(slot - 1) }
        let right = slot < count ? try number(slot) : (left > .max - span ? .max : left + span)
        guard left < right, left + 1 < right else { return nil }
        return (left & right) + ((left ^ right) >> 1)
    }
}
