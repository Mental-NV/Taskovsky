import Foundation

/// A prompt applies to the specific subtree and direct files the user saw.
/// A sync can finish while it is on screen, so compare effective bytes again.
public struct PersonalTaskCopy: Sendable {
    let source: AccountRecord
    let generation: String
    private let tasks: [AccountRecord]
    private let files: [AccountRecord]

    public var asksForStatus: Bool {
        tasks.contains { item in
            item.isClosed || item.payload["checklist"]?.array?.contains { $0["completed"] == .bool(true) } == true
        }
    }

    public init(_ source: AccountRecord, in state: ReplicaSnapshot) throws {
        let key = source.key
        guard state.schema == 3, source.schema == 3, key.scope == .personal, key.kind == "task",
              let original = state.records[key], let project = original.projectID,
              try original.payload.encoded() == source.payload.encoded() else { throw ReplicaError.staleRecord }
        let list = try RecordKey(profile: key.profile, scope: .personal, kind: "project", id: project)
        guard state.records[list]?.payload["archived"] == .bool(false) else { throw ReplicaError.staleRecord }
        let rows = state.records.values.filter { !$0.deleted && $0.key.profile == key.profile && $0.key.scope == .personal }
        let linked = Set(rows.filter { $0.key.kind == "series" }.compactMap { $0.payload["linkedTaskId"]?.string })
        func ordinary(_ item: AccountRecord) -> Bool {
            item.key.kind == "task" && item.payload["lifecycle"] == .string("active") && !linked.contains(item.key.id)
        }
        guard ordinary(original) else { throw ReplicaError.staleRecord }
        let children = Dictionary(grouping: rows.filter(ordinary), by: { $0.payload["parentId"]?.string })
        var seen = Set<String>()
        var pending = [original]
        var tree = [AccountRecord]()
        while let row = pending.popLast() {
            guard row.projectID == project, seen.insert(row.key.id).inserted else { throw ReplicaError.staleRecord }
            tree.append(row)
            pending.append(contentsOf: PersonalBoard.ordered(children[row.key.id] ?? [], by: "siblingOrder").reversed())
        }
        self.source = original
        generation = state.generation
        tasks = tree
        files = PersonalBoard.ordered(rows.filter { row in
            row.key.kind == "attachment" && row.payload["commentId"] == .null && row.payload["ownerKind"] == nil &&
                row.payload["taskId"]?.string.map(seen.contains) == true
        }, by: "sortOrder")
    }

    static func rank(before rank: Int64, lower: Int64?) -> Int64 {
        let previous = lower ?? (max(Int64.min + 536_870_912, rank) - 536_870_912)
        // Floor the midpoint without adding two signed ranks directly.
        return (previous & rank) + ((previous ^ rank) >> 1)
    }

    func creations(in state: ReplicaSnapshot, keep: Bool, suffix: String) throws -> [CopyCreation] {
        let current = try Self(source, in: state)
        guard tasks.count == current.tasks.count, files.count == current.files.count else { throw ReplicaError.staleRecord }
        for (old, new) in zip(tasks + files, current.tasks + current.files) {
            guard old.key == new.key, try old.payload.encoded() == new.payload.encoded() else { throw ReplicaError.staleRecord }
        }
        let siblings = state.records.values.filter {
            $0.key.kind == "task" && $0.key.profile == source.key.profile && $0.key.scope == .personal &&
                $0.projectID == source.projectID && $0.payload["parentId"] == source.payload["parentId"]
        }
        let direct = Dictionary(grouping: files) { $0.payload["taskId"]?.string }
        var keys = [String: RecordKey]()
        var creations = [CopyCreation]()
        var attachments = [CopyCreation]()
        for row in tasks {
            let key = try RecordKey(profile: source.key.profile, scope: .personal, kind: "task", id: UUID().uuidString.lowercased())
            let child = row.key != source.key
            guard var fields = row.payload.object else { throw ReplicaError.staleRecord }
            if child {
                guard let parent = fields["parentId"]?.string, let copy = keys[parent] else { throw ReplicaError.staleRecord }
                fields["parentId"] = .string(copy.id)
            } else {
                guard let title = row.title else { throw ReplicaError.staleRecord }
                fields["title"] = .string(title + " " + suffix)
                for name in ["sortOrder", "siblingOrder"] {
                    guard let rank = fields[name]?.string.flatMap(Int64.init) else { throw ReplicaError.staleRecord }
                    let lower = siblings.compactMap { $0.payload[name]?.string.flatMap(Int64.init) }.filter { $0 < rank }.max()
                    fields[name] = .string(String(Self.rank(before: rank, lower: lower)))
                }
            }
            if !child || !keep {
                fields["status"] = .string("open")
                fields["completedAt"] = .null
            }
            // TaskBatch.DuplicateSelection resets child boxes even on Keep.
            try CopyCreation.prepare(&fields, owner: key, resetChecks: !keep || child,
                                     direct: direct[row.key.id] ?? [], files: &attachments)
            guard try WireValue.object(fields).encoded().count <= 65_536 else { throw PersonalTaskText.Issue.recordTooLarge }
            try CopyCreation.appendTask(key, .object(fields), to: &creations)
            keys[row.key.id] = key
        }
        return creations + attachments
    }
}
