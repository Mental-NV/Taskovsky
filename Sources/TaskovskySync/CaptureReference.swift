import Foundation

/// Titles are presentation only. Keep the chosen identity through renames,
/// and refuse to transfer it to another account or server generation.
public struct CaptureReference: Hashable, Sendable {
    public let key: RecordKey
    public let generation: String
    public let name: String
    public let isNoteList: Bool
    public var isTag: Bool { key.kind == "tag" }

    init?(_ record: AccountRecord, generation: String, russian: Bool) {
        guard !record.deleted, record.key.scope == .personal,
              record.key.kind == "tag" || (record.key.kind == "project" && record.payload["archived"] == .bool(false)),
              let title = record.payload["name"]?.string else { return nil }
        key = record.key
        self.generation = generation
        name = record.isInbox ? (russian ? "Входящие" : "Inbox") : title
        isNoteList = record.payload["listType"] == .string("note")
    }

    static func validNewTag(_ name: String) -> Bool {
        guard (1...64).contains(name.utf16.count), !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        let banned = CharacterSet(charactersIn: " #:\"*?<>|/\\")
        return !name.unicodeScalars.contains { $0.properties.generalCategory == .control || banned.contains($0) }
    }
}

public enum CaptureIssue: Error, Equatable, Sendable {
    case unavailableList, missingSection, deletedTag, invalidTag, tooManyTags, missingDate
}

extension AccountWorkspace {
    public func captureLists(russian: Bool) -> [CaptureReference] {
        captureReferences(kind: "project", russian: russian)
    }

    public var captureTags: [CaptureReference] { captureReferences(kind: "tag", russian: false) }

    func captureReferences(kind: String, russian: Bool) -> [CaptureReference] {
        state.records.values.filter { $0.key.kind == kind && $0.key.profile == profile }
            .sorted {
                let left = $0.rank ?? 0, right = $1.rank ?? 0
                return left == right ? $0.key.id.utf16.lexicographicallyPrecedes($1.key.id.utf16) : left < right
            }
            .compactMap { CaptureReference($0, generation: state.generation, russian: russian) }
    }

    /// Convert a pasted task address locally. Never fetch the URL or interpret
    /// Markdown, multiple lines, credentials, or another server as a task.
    public func pastedCaptureLink(_ input: String, russian: Bool) -> String? {
        guard state.schema == 3, !input.utf8.contains(10), !input.utf8.contains(13) else { return nil }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let split = text.firstIndex(of: " ") ?? text.endIndex
        let address = String(text[..<split])
        guard !address.hasPrefix("["), let id = taskLinkID(address) else { return nil }
        var label = text[split...].trimmingCharacters(in: .whitespacesAndNewlines)
        if label.isEmpty {
            label = linkRecord(id)?.title ?? (russian ? "Моя задача" : "My Task")
        }
        return MarkdownLink.formatted(label: label, address: address)
    }
}
