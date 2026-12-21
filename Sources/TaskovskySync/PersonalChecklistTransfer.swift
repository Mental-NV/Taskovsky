import CryptoKit
import Foundation

/// A branch move is one server command. The new checklist and the trashed
/// tasks are projections of that command, never separate submissions.
public struct PersonalChecklistTransfer: Identifiable, Sendable {
    public enum Issue: Error, Equatable, Sendable {
        case unavailable, invalidBranch, repeating, tooManyTasks, missingAnchor, tooManyTags, changedBranch
    }
    public let id = UUID()
    public let roots: [AccountRecord]
    public let destination: AccountRecord
    public let anchor: String
    public let anchorTitle: String
    public let above: Bool
    public let session: UUID
    let generation: String
    private let seed: String
    private let stamp: String

    public init(roots: [AccountRecord], destination: AccountRecord, anchor: String, above: Bool,
                in owner: AccountWorkspace, seed: UUID = UUID()) throws {
        guard owner.supportsChecklistTransfers else { throw Issue.unavailable }
        guard !owner.state.paused, owner.canToggleCompletion(destination),
              let row = PersonalChecklist(destination)?.entries.first(where: { $0.id == anchor }) else {
            throw Issue.missingAnchor
        }
        self.roots = roots
        self.destination = destination
        self.anchor = anchor
        self.anchorTitle = row.title
        self.above = above
        self.session = owner.session
        self.generation = owner.state.generation
        self.seed = seed.uuidString.lowercased()
        let members = try Self.branch(roots, destination: destination, in: owner.state)
        self.stamp = try Self.sourceStamp(members)
        _ = try projection(members)
    }

    struct Plan {
        let request: WireValue
        let destination: WireValue
        let effects: [(AccountRecord, WireValue)]
    }

    func plan(in state: ReplicaSnapshot) throws -> Plan {
        guard state.generation == generation else { throw ReplicaError.staleRequest }
        let members = try Self.branch(roots, destination: destination, in: state)
        guard try Self.sourceStamp(members) == stamp else { throw Issue.changedBranch }
        return try projection(members)
    }

    public static func accepts(_ source: AccountRecord, destination: AccountRecord, in owner: AccountWorkspace) -> Bool {
        guard owner.supportsChecklistTransfers, !owner.state.paused,
              PersonalChecklist(destination)?.entries.isEmpty == false else { return false }
        return (try? branch([source], destination: destination, in: owner.state)) != nil
    }

    public func afterSaving(_ task: AccountRecord, in owner: AccountWorkspace) throws -> Self {
        guard task.key == destination.key, owner.session == session, owner.state.generation == generation else {
            throw ReplicaError.staleRequest
        }
        let current = try Self(roots: roots, destination: task, anchor: anchor, above: above, in: owner)
        guard current.stamp == stamp else { throw Issue.changedBranch }
        return current
    }

    public func validate(in owner: AccountWorkspace) throws {
        guard owner.session == session, owner.supportsChecklistTransfers, !owner.state.paused else { throw Issue.unavailable }
        _ = try plan(in: owner.state)
    }

    static func branch(_ roots: [AccountRecord], destination: AccountRecord,
                       in state: ReplicaSnapshot) throws -> [AccountRecord] {
        let target = destination.key
        guard state.schema == 3, target.kind == "task", target.scope == .personal,
              let project = destination.projectID, !roots.isEmpty, let first = roots.first,
              destination.payload["itemType"] == .string("task"), destination.payload["status"] == .string("open"),
              destination.payload["lifecycle"] == .string("active"),
              try state.records[target]?.payload.encoded() == destination.payload.encoded(),
              try state.records[RecordKey(profile: target.profile, scope: .personal, kind: "project",
                                           id: project)]?.payload["archived"] == .bool(false) else {
            throw ReplicaError.staleRecord
        }
        let rows = state.records.values.filter { $0.key.profile == target.profile && $0.key.scope == .personal && !$0.deleted }
        let active = rows.filter { $0.key.kind == "task" && $0.payload["lifecycle"] == .string("active") }
        let children = Dictionary(grouping: active, by: { $0.payload["parentId"]?.string })
        var members = [AccountRecord]()
        var seen = Set<String>()
        func visit(_ row: AccountRecord) throws {
            guard row.key != target, row.projectID == project, row.payload["itemType"] == .string("task"),
                  seen.insert(row.key.id).inserted else { throw Issue.invalidBranch }
            guard members.count < 63 else { throw Issue.tooManyTasks }
            members.append(row)
            let nested = (children[row.key.id] ?? []).sorted {
                let left = $0.payload["siblingOrder"]?.string.flatMap(Int64.init) ?? 0
                let right = $1.payload["siblingOrder"]?.string.flatMap(Int64.init) ?? 0
                return left == right ? $0.key.id.utf16.lexicographicallyPrecedes($1.key.id.utf16) : left < right
            }
            for child in nested { try visit(child) }
        }
        for root in roots {
            guard root.key.kind == "task", root.key.scope == .personal, root.key.profile == target.profile,
                  root.taskPinned == first.taskPinned, root.payload["status"] == .string("open"),
                  root.payload["lifecycle"] == .string("active"),
                  try state.records[root.key]?.payload.encoded() == root.payload.encoded() else { throw Issue.changedBranch }
            try visit(root)
        }
        for series in rows where series.key.kind == "series" {
            if let id = series.payload["linkedTaskId"]?.string, id == target.id || seen.contains(id) { throw Issue.repeating }
            if let parent = series.payload["template"]?["parentId"]?.string, seen.contains(parent) { throw Issue.repeating }
        }
        return members
    }

    static func sourceStamp(_ members: [AccountRecord]) throws -> String {
        let pairs = WireValue.array(members.map { .array([.string($0.key.id), $0.payload]) })
        return SHA256.hash(data: try pairs.encoded(forStamp: true)).map { String(format: "%02x", $0) }.joined()
    }

    static func entryID(seed: String, index: Int) -> String {
        // Guid(byte[]) uses little-endian fields for the first 4, 2 and 2 bytes.
        let b = Array(SHA256.hash(data: Data("\(seed)/\(index)".utf8)))
        return UUID(uuid: (b[3], b[2], b[1], b[0], b[5], b[4], b[7], b[6],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15])).uuidString.lowercased()
    }

    private static func ordered(_ task: AccountRecord) throws -> [[String: WireValue]] {
        guard let rows = task.payload["checklist"]?.array else { throw ReplicaError.staleRecord }
        return try rows.map { value -> [String: WireValue] in
            guard let row = value.object, row["sortOrder"]?.string.flatMap(Int64.init) != nil,
                  row["id"]?.string != nil else { throw ReplicaError.staleRecord }
            return row
        }.sorted {
            let lhs = $0["sortOrder"]?.string.flatMap(Int64.init) ?? 0
            let rhs = $1["sortOrder"]?.string.flatMap(Int64.init) ?? 0
            return lhs == rhs ? ($0["id"]?.string ?? "").utf16.lexicographicallyPrecedes(($1["id"]?.string ?? "").utf16) : lhs < rhs
        }
    }

    private func projection(_ members: [AccountRecord]) throws -> Plan {
        var entries = try Self.ordered(destination)
        guard var fields = destination.payload.object,
              let index = entries.firstIndex(where: { $0["id"] == .string(anchor) }) else { throw Issue.missingAnchor }
        var added = [[String: WireValue]]()
        func append(_ title: String?, checked: Bool = false, date: WireValue? = nil) throws {
            guard let title, !title.allSatisfy(\.isWhitespace) else { return }
            guard title.utf16.count <= 1024, entries.count + added.count < 200 else {
                throw PersonalChecklistConversion.Issue.entryLimit
            }
            var row: [String: WireValue] = ["id": .string(Self.entryID(seed: seed, index: added.count)),
                                            "title": .string(title), "completed": .bool(checked)]
            if var schedule = date?.object, schedule["start"]?.string != nil {
                schedule["due"] = .null
                row["schedule"] = .object(schedule)
            }
            added.append(row)
        }
        var effects = [(AccountRecord, WireValue)]()
        for member in members {
            try append(member.title, date: member.payload["schedule"])
            try append(member.content)
            for row in try Self.ordered(member) {
                try append(row["title"]?.string, checked: row["completed"] == .bool(true), date: row["schedule"])
            }
            guard var original = member.payload.object else { throw ReplicaError.staleRecord }
            original["lifecycle"] = .string("trash")
            original["reminders"] = original["reminders"]?.withoutSnoozes
            effects.append((member, .object(original)))
        }
        entries.insert(contentsOf: added, at: index + (above ? 0 : 1))
        for i in entries.indices { entries[i]["sortOrder"] = .string(String(i)) }
        fields["checklist"] = .array(entries.map(WireValue.object))
        fields["checklistMode"] = .bool(true)
        var tags = Set<String>()
        let ids = ([destination] + roots).flatMap { $0.payload["tagIds"]?.array ?? [] }
            .compactMap(\.string).filter { tags.insert($0).inserted }
        guard ids.count <= 64 else { throw Issue.tooManyTags }
        fields["tagIds"] = .array(ids.map(WireValue.string))
        let desired = WireValue.object(fields)
        guard try desired.encoded().count <= 65_536 else { throw PersonalTaskText.Issue.recordTooLarge }
        guard try Contract.load(3).acceptsPayload("task", desired) else { throw Issue.invalidBranch }
        let request = WireValue.object(["roots": .array(roots.map { .string($0.key.id) }),
                                        "anchor": .string(anchor), "above": .bool(above),
                                        "seed": .string(seed), "sourceStamp": .string(stamp)])
        return Plan(request: request, destination: desired, effects: effects)
    }
}
