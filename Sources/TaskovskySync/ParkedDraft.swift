import Foundation

/// Recovery is read-only. The desired image can predate the active contract
/// and its record might no longer exist. Never decode it as a current edit.
public struct ParkedDraft: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let content: String
    public let reason: String
    public let createdAt: String?
    public let savedFields: String

    init(row: [ProfileDatabase.Value]) throws {
        guard row.count == 19, let uid = row[0].text, let generation = row[1].text,
              let kind = row[2].text, let record = row[3].text, let bytes = row[5].data,
              let reason = row[7].text else { throw ReplicaError.incompatibleDatabase }
        let image = try WireValue.parse(bytes)
        let desired = image["payload"]
        id = uid
        title = desired?["title"]?.string ?? desired?["name"]?.string ?? desired?["template"]?["title"]?.string
            ?? desired?["fileName"]?.string ?? (row[17].data != nil ? "Merge tags" : desired == .null ? "Delete " + kind : kind)
        content = desired?["content"]?.string ?? title
        self.reason = reason
        createdAt = row[9].text
        var fields: [String: WireValue] = [
            "uid": .string(uid), "generation": .string(generation), "kind": .string(kind), "id": .string(record),
            "desired": image, "reason": .string(reason),
            "frozen": try row[6].data.map(WireValue.parse) ?? .null,
            "evidence": try row[8].data.map(WireValue.parse) ?? .null
        ]
        for (index, name) in [(4, "baseVersion"), (10, "acceptedSequence"), (11, "acceptedVersion")] {
            fields[name] = row[index].number.map { .string(String($0)) } ?? .null
        }
        if let createdAt { fields["createdAt"] = .string(createdAt) }
        if let predecessor = row[12].text { fields["predecessor"] = .string(predecessor) }

        if let dependency = row[13].text { fields["dependency"] = .string(dependency) }
        if let source = row[14].text { fields["seriesSource"] = .string(source) }
        if let command = row[15].data { fields["checklistMove"] = try WireValue.parse(command) }

        if let command = row[16].data { fields["repeatCommand"] = try WireValue.parse(command) }
        if let command = row[17].data { fields["mergeTag"] = try WireValue.parse(command) }
        if let command = row[18].data {
            fields[desired == .null ? "removeSection" : "moveSection"] = try WireValue.parse(command)
        }

        // Format a separate display copy. The original frozen bytes, optional
        // fields and raw Markdown in SQLite remain untouched.
        let raw = try WireValue.object(fields).encoded()
        let object = try JSONSerialization.jsonObject(with: raw)
        let pretty = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        savedFields = String(decoding: pretty, as: UTF8.self)
    }
}

extension ProfileReplica {
    func parkedDrafts() throws -> [ParkedDraft] {
        try db.rows("""
            SELECT uid,generation,kind,id,base,desired,frozen,reason,receipt,created_at,accepted_sequence,accepted_version,predecessor,dependency,series_source,checklist_move,repeat_command,tag_merge,section_action
            FROM drafts ORDER BY rowid
            """).map(ParkedDraft.init)
    }
}
