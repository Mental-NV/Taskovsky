import Foundation

/// A relative insert uses the selected task's list and section. Only the
/// default priority applies here. Quick Add placement, dates and tags do not.
public struct PersonalRelativeTask: Sendable {
    public enum Issue: Error, Equatable, Sendable { case depth, title, linkedRank }
    public let anchor: AccountRecord
    public let child: Bool
    public let generation: String

    public init(_ anchor: AccountRecord, child: Bool, in state: ReplicaSnapshot) throws {
        self.anchor = anchor
        self.child = child
        generation = state.generation
        _ = try check(in: state)
    }

    private func check(in state: ReplicaSnapshot) throws -> AccountRecord {
        guard generation == state.generation, !state.paused, state.schema == 3,
              anchor.key.kind == "task", anchor.key.scope == .personal,
              let current = state.records[anchor.key], let list = current.projectID,
              list == anchor.projectID, current.payload["parentId"] == anchor.payload["parentId"],
              current.payload["columnId"] == anchor.payload["columnId"],
              current.payload["lifecycle"] == .string("active"), current.payload["status"] == .string("open"),
              current.payload["itemType"] == .string("task") else { throw ReplicaError.staleRecord }
        func key(_ kind: String, _ id: String) throws -> RecordKey {
            try RecordKey(profile: anchor.key.profile, scope: .personal, kind: kind, id: id)
        }
        guard try state.records[key("project", list)]?.payload["archived"] == .bool(false),
              !state.records.values.contains(where: {
                  $0.key.kind == "series" && $0.key.scope == .personal && $0.payload["linkedTaskId"]?.string == current.key.id
              }) else { throw ReplicaError.staleRecord }
        if let column = current.payload["columnId"]?.string {
            guard try state.records[key("column", column)]?.projectID == list else { throw ReplicaError.staleRecord }
        }
        var cursor = current
        var seen = Set([cursor.key.id])
        while let parent = cursor.payload["parentId"]?.string {
            guard seen.insert(parent).inserted, let item = try state.records[key("task", parent)],
                  item.projectID == list, item.payload["itemType"] == .string("task") else { throw ReplicaError.staleRecord }
            cursor = item
        }
        guard seen.count + (child ? 1 : 0) <= 5 else { throw Issue.depth }
        return current
    }

    // The exclusive upper bound at the end of a group can be Int64.max + 1.
    static func rank(after left: Int64, before right: Int64?) -> Int64? {
        if let right {
            guard left < right, left + 1 < right else { return nil }
            return (left & right) + ((left ^ right) >> 1)
        }
        guard left < .max else { return nil }
        if left <= .max - 2048 { return left + 1024 }
        return left + (.max - left + 1) / 2
    }

    struct Plan {
        var edits: [(AccountRecord, WireValue)]
        var fields: WireValue
    }

    func plan(_ input: String, in state: ReplicaSnapshot) throws -> Plan {
        let title = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.unicodeScalars.count <= 1024 else { throw Issue.title }
        let current = try check(in: state)
        let parent: WireValue = child ? .string(current.key.id) : current.payload["parentId"] ?? .null
        let peers = PersonalBoard.ordered(state.records.values.filter { item in
            item.key.kind == "task" && item.key.profile == current.key.profile && item.key.scope == .personal &&
                item.projectID == current.projectID && item.payload["parentId"] == parent
        }, by: "siblingOrder")
        let index: Int
        if child { index = peers.count }
        else if let i = peers.firstIndex(where: { $0.key == current.key }) { index = i + 1 }
        else { throw ReplicaError.staleRecord }
        func order(_ item: AccountRecord) throws -> Int64 {
            guard let value = item.payload["siblingOrder"]?.string.flatMap(Int64.init) else { throw ReplicaError.staleRecord }
            return value
        }
        let left = index == 0 ? -1024 : try order(peers[index - 1])
        let right = index == peers.count ? nil : try order(peers[index])
        let rank: Int64
        var edits = [(AccountRecord, WireValue)]()
        if let available = Self.rank(after: left, before: right) {
            rank = available
        } else {
            let linked = Set(state.records.values.compactMap { record in
                record.key.kind == "series" && record.key.scope == .personal ? record.payload["linkedTaskId"]?.string : nil
            })
            for (i, peer) in peers.enumerated() {
                let spaced = Int64(i < index ? i : i + 1) * 1024
                guard try order(peer) != spaced else { continue }
                guard !linked.contains(peer.key.id), var fields = peer.payload.object else { throw Issue.linkedRank }
                fields["siblingOrder"] = .string(String(spaced))
                edits.append((peer, .object(fields)))
            }
            rank = Int64(index) * 1024
        }
        let priority = try RecordKey(profile: current.key.profile, scope: .personal, kind: "preference", id: "defaultPriority")
        return Plan(edits: edits, fields: .object([
            "projectId": current.payload["projectId"] ?? .null, "title": .string(title), "content": .string(""),
            "priority": state.records[priority]?.payload["value"] ?? .integer(0),
            "status": .string("open"), "lifecycle": .string("active"), "sortOrder": .string("0"),
            "schedule": .null, "completedAt": .null, "checklist": .array([]), "reminders": .array([]),
            "parentId": parent, "columnId": current.payload["columnId"] ?? .null,
            "siblingOrder": .string(String(rank)), "cardOrder": .string("0"), "tagIds": .array([]),
            "itemType": .string("task"), "pinned": .bool(false), "progress": .integer(0)
        ]))
    }
}

extension AccountWorkspace {
    public func parent(of task: AccountRecord) -> AccountRecord? {
        guard task.key.profile == profile, task.key.scope == .personal, task.key.kind == "task",
              let id = state.records[task.key]?.payload["parentId"]?.string,
              let key = try? RecordKey(profile: profile, scope: .personal, kind: "task", id: id),
              let parent = state.records[key], parent.projectID == task.projectID,
              parent.payload["lifecycle"] == .string("active"), parent.payload["itemType"] != .string("note") else { return nil }
        return parent
    }
}
