import Foundation

/// A move carries the images the user saw. Validate both endpoints against
/// the current profile inside the write transaction before allocating ranks.
public struct PersonalListMove: Sendable {
    private enum Destination: Sendable {
        case relative(AccountRecord, after: Bool)
        case assign(AccountRecord?)
        case step(down: Bool)
    }

    private let source: AccountRecord
    private let destination: Destination
    public var movesTag: Bool { source.key.kind == "tag" }

    public static func allows(_ row: AccountRecord) -> Bool {
        guard row.key.scope == .personal, row.schema == 3, !row.deleted else { return false }
        return row.key.kind == "tag" || row.key.kind == "listGroup" || (row.key.kind == "project" && !row.isInbox &&
                                                row.payload["archived"] == .bool(false))
    }

    public init?(moving source: AccountRecord, relativeTo target: AccountRecord, after: Bool) {
        guard Self.allows(source), Self.allows(target), target.key != source.key,
              source.key.profile == target.key.profile else { return nil }
        if target.key.kind == "tag" || source.key.kind == "tag" {
            guard source.key.kind == target.key.kind, source.tagParent == target.tagParent else { return nil }
        } else if target.key.kind == "project" {
            guard source.key.kind == "project", source.payload["pinned"] == target.payload["pinned"] else { return nil }
        }
        self.source = source
        destination = .relative(target, after: after)
    }

    public init?(moving source: AccountRecord, down: Bool) {
        guard Self.allows(source) else { return nil }
        self.source = source
        destination = .step(down: down)
    }

    public init?(assigning source: AccountRecord, folder: AccountRecord?) {
        guard Self.allows(source), source.key.kind == "project" else { return nil }
        if let folder {
            guard Self.allows(folder), folder.key.kind == "listGroup", folder.key.profile == source.key.profile else { return nil }
        }
        self.source = source
        destination = .assign(folder)
    }

    private static let step: Int64 = 268_435_456

    /// Floor of the midpoint, including negative numbers and opposite Int64 limits.
    /// No integer between the endpoints means the reference renumbers this section.
    static func rank(between left: Int64?, and right: Int64?) -> Int64? {
        let span = step * 2
        let lower: Int64
        if let left { lower = left }
        else if let right { lower = max(right, .min + span) - span }
        else { return 0 }
        let upper = right ?? (min(lower, .max - span) + span)
        guard lower < upper, lower + 1 < upper else { return nil }
        return (lower & upper) + ((lower ^ upper) >> 1)
    }

    func changes(in rows: [AccountRecord]) throws -> [(AccountRecord, WireValue)] {
        func checked(_ record: AccountRecord) throws -> AccountRecord {
            guard let current = rows.first(where: { $0.key == record.key }),
                  try current.payload.encoded() == record.payload.encoded() else { throw ReplicaError.staleRecord }
            return current
        }
        let row = try checked(source)
        guard var fields = row.payload.object else { throw ReplicaError.staleRecord }
        var changes: [(AccountRecord, WireValue)] = []
        func finish() -> [(AccountRecord, WireValue)] {
            if .object(fields) != row.payload { changes.append((row, .object(fields))) }
            return changes
        }
        var anchor: RecordKey?
        var after = true
        switch destination {
        case let .assign(folder):
            if let folder { _ = try checked(folder) }
            fields["groupId"] = folder.map { .string($0.key.id) } ?? .null
            return finish()
        case let .relative(target, below):
            let target = try checked(target)
            if row.key.kind == "project" && target.key.kind == "listGroup" {
                fields["groupId"] = .string(target.key.id)
            } else {
                if row.key.kind == "project" { fields["groupId"] = target.payload["groupId"] }
                anchor = target.key
                after = below
            }
        case .step: break
        }
        if let group = fields["groupId"]?.string,
           !rows.contains(where: { !$0.deleted && $0.key.kind == "listGroup" && $0.key.id == group }) {
            throw ReplicaError.staleRecord
        }
        var peers = rows.filter { candidate in
            candidate.key.kind == row.key.kind && Self.allows(candidate) && candidate.tagParent == row.tagParent &&
                candidate.payload["pinned"] == fields["pinned"] && candidate.payload["groupId"] == fields["groupId"]
        }.sorted { a, b in
            if a.rank != b.rank { return (a.rank ?? 0) < (b.rank ?? 0) }
            return a.key.id.utf16.lexicographicallyPrecedes(b.key.id.utf16)
        }
        if case let .step(down) = destination {
            guard let start = peers.firstIndex(where: { $0.key == row.key }) else { throw ReplicaError.staleRecord }
            let adjacent = start + (down ? 1 : -1)
            guard peers.indices.contains(adjacent) else { return [] }
            anchor = peers[adjacent].key
            after = down
        }
        peers.removeAll { $0.key == row.key }
        var insertion = peers.count
        if let anchor {
            guard let index = peers.firstIndex(where: { $0.key == anchor }) else { throw ReplicaError.staleRecord }
            insertion = index + (after ? 1 : 0)
        }
        fields["sortOrder"] = .string(String(Self.placement(in: peers, at: insertion, updating: &changes)))
        return finish()
    }

    static func placement(in peers: [AccountRecord], at insertion: Int,
                          updating changes: inout [(AccountRecord, WireValue)]) -> Int64 {
        let left = insertion > 0 ? peers[insertion - 1].rank : nil
        let right = insertion < peers.count ? peers[insertion].rank : nil
        if let rank = Self.rank(between: left, and: right) {
            return rank
        } else {
            // ReserveRanksAfter writes changed peers first, then the moved item.
            for (index, peer) in peers.enumerated() {
                let rank = Int64(index) * Self.step
                guard peer.rank != rank, var next = peer.payload.object else { continue }
                next["sortOrder"] = .string(String(rank))
                changes.append((peer, .object(next)))
            }
            return Int64(insertion) * step - step / 2
        }
    }
}
