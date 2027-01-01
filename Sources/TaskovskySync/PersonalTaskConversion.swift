import Foundation

/// A conversion uses the original payload as its Undo image. A second
/// conversion in the opposite direction cannot recover the discarded fields.
public struct PersonalTaskConversion: Sendable {
    public enum Issue: Error { case contentTooLong }

    let session: UUID
    let generation: String
    private let items: [AccountRecord]
    public var keys: [RecordKey] { items.map(\.key) }
    public var toNote: Bool { !items[0].isNote }

    public init?(_ owner: AccountWorkspace, selection: [AccountRecord]) {
        guard owner.state.schema == 3, let first = selection.first,
              Set(selection.map(\.key)).count == selection.count,
              selection.allSatisfy({ $0.schema == 3 && !$0.deleted && $0.isNote == first.isNote
                  && owner.canEditTitle($0) }),
              Self.allowsSelection(selection, in: owner.state) else { return nil }
        session = owner.session
        generation = owner.state.generation
        items = selection
    }

    /// TaskBatchPanel applies these restrictions only to multi-selection.
    private static func allowsSelection(_ selection: [AccountRecord], in state: ReplicaSnapshot) -> Bool {
        if selection.count == 1 { return true }
        guard selection.allSatisfy({ $0.payload["status"] == .string("open") && $0.payload["parentId"] == .null })
        else { return false }
        let ids = Set(selection.map(\.key.id))
        return !state.records.values.contains {
            $0.key.kind == "task" && !$0.deleted && $0.payload["parentId"]?.string.map(ids.contains) == true
        }
    }

    func changes(in state: ReplicaSnapshot, undo: Bool) throws -> [(AccountRecord, WireValue)] {
        guard state.schema == 3, generation == state.generation, !state.paused,
              Self.allowsSelection(items, in: state) else { throw ReplicaError.staleRecord }
        let linked = Set(state.records.values.compactMap { $0.key.kind == "series" ? $0.payload["linkedTaskId"]?.string : nil })
        return try items.map { original in
            let key = original.key
            guard let current = state.records[key], !current.deleted, current.schema == 3,
                  current.payload["lifecycle"] == .string("active"), !linked.contains(key.id),
                  let project = current.projectID,
                  let list = try? RecordKey(profile: key.profile, scope: .personal, kind: "project", id: project),
                  state.records[list]?.payload["archived"] == .bool(false),
                  var fields = original.payload.object else { throw ReplicaError.staleRecord }
            if toNote {
                Self.convertToNote(&fields)
                if let text = fields["content"]?.string, text.unicodeScalars.count > 32_768 {
                    throw Issue.contentTooLong
                }
            } else {
                fields["itemType"] = .string("task")
            }
            let after = WireValue.object(fields)
            let expected = undo ? after : original.payload
            guard try current.payload.encoded() == expected.encoded() else { throw ReplicaError.staleRecord }
            return (current, undo ? original.payload : after)
        }
    }

    /// TaskTemplates.SetItemType appends plain checklist titles in rank
    /// order. Preserve the original content verbatim, including its EOLs.
    static func convertToNote(_ fields: inout [String: WireValue]) {
        fields["itemType"] = .string("note")
        fields["checklistMode"] = nil
        fields["priority"] = .integer(0)
        fields["progress"] = .integer(0)
        fields["status"] = .string("open")
        fields["completedAt"] = .null
        if let rows = fields["checklist"]?.array, !rows.isEmpty {
            func rank(_ row: WireValue) -> Int64 { row["sortOrder"]?.string.flatMap(Int64.init) ?? 0 }
            var text = fields["content"]?.string ?? ""
            let breakLine = "\r\n  \r\n"
            if !text.isEmpty && !text.hasSuffix(breakLine) { text += breakLine }
            text += rows.sorted { rank($0) < rank($1) }.compactMap { $0["title"]?.string }.joined(separator: "\r\n")
            fields["content"] = .string(text)
            fields["checklist"] = .array([])
        }
        if var schedule = fields["schedule"]?.object {
            schedule["due"] = .null
            fields["schedule"] = schedule["start"]?.string == nil ? .null : .object(schedule)
        }
        let hasStart = fields["schedule"]?["start"]?.string != nil
        fields["reminders"] = .array((fields["reminders"]?.array ?? []).filter {
            hasStart && $0["anchor"] == .string("start")
        }.map { PersonalTaskReminder.prune($0, schedule: fields["schedule"] ?? .null, open: true) })
    }
}
