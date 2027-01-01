import Foundation

/// Title, description and checklist share one image and one commit. String equality in
/// Swift folds canonically equivalent scalars, which would lose source edits.
public struct PersonalTaskText: Equatable, Sendable {
    private let owner: RecordKey
    public var title: String
    public var content: String
    public var checklist: PersonalChecklist?

    public init(_ item: AccountRecord) {
        owner = item.key
        checklist = PersonalChecklist(item)
        title = item.title ?? ""
        content = item.content ?? ""
    }

    public static func == (left: Self, right: Self) -> Bool {
        left.owner == right.owner && left.title.utf8.elementsEqual(right.title.utf8) && left.content.utf8.elementsEqual(right.content.utf8) &&
            left.checklist == right.checklist
    }

    public var needsSpanEditor: Bool { Self.needsSpanEditor(content, allowHeadings: true) }

    public var needsWritingProtection: Bool { MarkdownListItem.needsSpanEditor(content) }

    // Checklist conversion still treats headings as structure.
    static func needsSpanEditor(_ content: String, allowHeadings: Bool = false) -> Bool {
        if content.contains(where: { "[]<>`\\".contains($0) }) || content.contains("attachment:") { return true }
        for line in content.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("    ") || line.hasPrefix("\t") { return true }
            let start = line.drop(while: { $0 == " " })
            if start.hasPrefix("#") {
                let hashes = line.prefix { $0 == "#" }.count
                if !allowHeadings || !(1...6).contains(hashes) || !line.dropFirst(hashes).hasPrefix(" ") { return true }
            }
            if ["- ", "* ", "+ ", "~~~", "---", "***", "___"].contains(where: start.hasPrefix) { return true }
            let afterDigits = start.drop(while: \.isNumber)
            if afterDigits.startIndex != start.startIndex && (afterDigits.hasPrefix(". ") || afterDigits.hasPrefix(") ")) {
                return true
            }
        }
        return false
    }

    public enum Issue: Error, Equatable, Sendable { case protectedSource, tooLong, recordTooLarge }

    func mutation(for item: AccountRecord) throws -> Mutation {
        guard item.occurrence == nil else { throw ReplicaError.staleRecord }
        return try Mutation(key: item.key, schema: item.schema, base: item.version, operation: .put,
                            payload: .object(fields(for: item)))
    }

    func fields(for item: AccountRecord) throws -> [String: WireValue] {
        guard item.key == owner, item.key.kind == "task", !item.deleted, item.payload["lifecycle"] == .string("active"),
              var fields = item.payload.object else { throw ReplicaError.staleRecord }
        if item.content?.utf8.elementsEqual(content.utf8) != true {
            guard item.supportsWriting else { throw Issue.protectedSource }
            guard content.unicodeScalars.count <= 32_768 else { throw Issue.tooLong }
            fields["content"] = .string(content)
        }
        if let checklist, checklist != PersonalChecklist(item) {
            fields["checklist"] = try checklist.payload(for: item)
        }
        fields["title"] = .string(title)
        guard try WireValue.object(fields).encoded().count <= 65_536 else { throw Issue.recordTooLarge }
        return fields
    }
}

extension AccountRecord {
    /// The writing editor maps list controls to source offsets. Simpler
    /// description fields and checklist conversion keep their stricter guards.
    public var supportsWriting: Bool {
        guard key.kind == "task", schema == 3, let content else { return false }
        return !MarkdownListItem.needsSpanEditor(content)
    }

    public var supportsDescriptionEdit: Bool {
        guard key.kind == "task", schema == 3, let content else { return false }
        return !PersonalTaskText.needsSpanEditor(content, allowHeadings: true)
    }
}
