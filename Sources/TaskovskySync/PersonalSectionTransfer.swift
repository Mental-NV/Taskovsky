import CryptoKit
import Foundation

/// A section is one server command. The reader can receive its effects
/// across several groups before the final column image arrives.
public struct PersonalSectionTransfer: Sendable {
    public enum Issue: Error, Equatable { case invalidDestination, requiresTasks, changed }
    public let session: UUID
    let generation: String
    public let source: AccountRecord
    public let column: AccountRecord
    public let destinations: [AccountRecord]
    public let fromList: Bool
    private let stamp: String

    public init?(_ key: RecordKey, fromList: Bool, in owner: AccountWorkspace) {
        let state = owner.state
        guard owner.supportsSectionTransfers, state.schema == 3, !state.paused, key.profile == owner.profile,
              key.kind == "column", key.scope == .personal, let column = state.records[key],
              let project = column.projectID else { return nil }
        let lists = state.records.values.filter { $0.key.kind == "project" && $0.key.scope == .personal &&
            $0.payload["archived"] == .bool(false) }
        guard let source = lists.first(where: { $0.key.id == project }),
              source.payload["layout"] == .string(fromList ? "list" : "board"),
              let stamp = try? SectionMembers.stamp(SectionMembers.transfer(column, in: state), location: true)
        else { return nil }
        session = owner.session
        generation = state.generation
        self.column = column
        self.source = source
        self.fromList = fromList
        self.stamp = stamp
        destinations = PersonalBoard.ordered(lists.filter { $0.key != source.key }, by: "sortOrder")
    }

    public func displayed(_ text: String, locale: Locale = .current) -> [AccountRecord] {
        let options = matches(text, locale: locale)
        guard !fromList, text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return options }
        return PersonalBoard.ordered(options + [source], by: "sortOrder")
    }

    public func name(_ item: AccountRecord) -> String { item.payload["name"]?.string ?? "" }

    public func matches(_ text: String, locale: Locale = .current) -> [AccountRecord] {
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if term.isEmpty { return destinations }
        return destinations.filter {
            $0.payload["name"]?.string?.range(of: term, options: .caseInsensitive, locale: locale) != nil
        }
    }

    struct Plan {
        let request: WireValue
        let image: WireValue
        let effects: [(AccountRecord, WireValue)]
    }

    func plan(_ destination: RecordKey, in state: ReplicaSnapshot) throws -> Plan {
        guard generation == state.generation, state.schema == 3, !state.paused,
              state.records[source.key]?.payload["archived"] == .bool(false),
              state.records[source.key]?.payload["layout"] == .string(fromList ? "list" : "board"),
              try state.records[column.key]?.payload.encoded() == column.payload.encoded(),
              var next = column.payload.object else { throw ReplicaError.staleRecord }
        guard destinations.contains(where: { $0.key == destination }), let target = state.records[destination],
              target.payload["archived"] == .bool(false) else { throw Issue.invalidDestination }
        let members = SectionMembers.transfer(column, in: state)
        guard try SectionMembers.stamp(members, location: true) == stamp else { throw Issue.changed }
        func moves(_ task: WireValue) -> Bool {
            task["lifecycle"] == .string("active") &&
                (!fromList || task["pinned"] != .bool(true) && task["status"] == .string("open"))
        }
        let moved = Set(members.compactMap { $0.key.kind == "task" && moves($0.payload) ? $0.key.id : nil })
        var effects: [(AccountRecord, WireValue)] = []
        for record in members {
            let item = SectionMembers.task(record)
            guard var fields = item.object else { throw ReplicaError.staleRecord }
            let moving = moves(item)
            fields["columnId"] = moving ? .string(column.key.id) : .null
            if moving { fields["projectId"] = .string(destination.id) }
            if let parent = fields["parentId"]?.string, moving != moved.contains(parent) { fields["parentId"] = .null }
            if moving && target.payload["listType"] == .string("note") &&
                (record.key.kind != "task" || fields["itemType"] != .string("note") || fields["parentId"] != .null) {
                throw Issue.requiresTasks
            }
            let replacement = try SectionMembers.replacing(record, with: fields)
            if replacement != record.payload { effects.append((record, replacement)) }
        }
        let peers = state.records.values.filter { $0.key.kind == "column" && $0.key.scope == .personal &&
            $0.projectID == destination.id }
        let gap = CaptureRanks.step
        let highest = peers.compactMap(\.rank).max() ?? 0
        let rank: Int64
        if highest == .max {
            for (index, peer) in PersonalBoard.ordered(peers, by: "sortOrder").enumerated() {
                guard var value = peer.payload.object else { throw ReplicaError.staleRecord }
                value["sortOrder"] = .string(String(Int64(index) * gap))
                if WireValue.object(value) != peer.payload { effects.append((peer, .object(value))) }
            }
            rank = Int64(peers.count) * gap
        } else {
            rank = highest > .max - gap ? .max : highest + gap
        }
        next["sortOrder"] = .string(String(rank))
        next["projectId"] = .string(destination.id)
        return Plan(request: .object(["projectId": .string(destination.id), "view": .string(fromList ? "list" : "board"),
                                      "memberStamp": .string(stamp)]), image: .object(next), effects: effects)
    }
}

enum SectionMembers {
    static func task(_ row: AccountRecord) -> WireValue {
        row.key.kind == "series" ? row.payload["template"] ?? .null : row.payload
    }

    static func replacing(_ row: AccountRecord, with task: [String: WireValue]) throws -> WireValue {
        guard row.key.kind == "series" else { return .object(task) }
        guard var fields = row.payload.object else { throw ReplicaError.staleRecord }
        fields["template"] = .object(task)
        fields["projectId"] = task["projectId"]
        return .object(fields)
    }

    static func transfer(_ column: AccountRecord, in state: ReplicaSnapshot) -> [AccountRecord] {
        let rows = state.records.values.filter { $0.key.scope == .personal && !$0.deleted &&
            ($0.key.kind == "task" || $0.key.kind == "series") && $0.projectID == column.projectID }
        let children = Dictionary(grouping: rows, by: { task($0)["parentId"]?.string })
        var pending = rows.filter { task($0)["columnId"] == .string(column.key.id) }
        var members: [AccountRecord] = []
        var visited = Set<RecordKey>()
        while let row = pending.popLast() {
            guard visited.insert(row.key).inserted else { continue }
            members.append(row)
            if row.key.kind == "task" { pending += children[row.key.id] ?? [] }
        }
        return members
    }

    static func stamp(_ members: [AccountRecord], location: Bool) throws -> String {
        let sorted = members.sorted {
            $0.key.kind == $1.key.kind ? $0.key.id.utf16.lexicographicallyPrecedes($1.key.id.utf16) : $0.key.kind < $1.key.kind
        }
        let rows = sorted.map { row -> WireValue in
            let values = task(row)
            var identity: [WireValue] = [.string(row.key.kind), .string(row.key.id), values["itemType"] ?? .null,
                                         values["status"] ?? .null, values["lifecycle"] ?? .null,
                                         .bool(values["pinned"] == .bool(true)), values["parentId"] ?? .null]
            if location {
                identity += [values["columnId"] ?? .null, row.payload["linkedTaskId"] ?? .null]
            }
            return .array(identity)
        }
        let data = try WireValue.array(rows).encoded(forStamp: true)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
