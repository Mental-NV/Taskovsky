import Foundation

/// One proposed switch in the current detail editor. Reversing it can
/// recover the original source or row identities, including entry dates.
/// This history is deliberately not part of the task or the sync protocol.
public struct PersonalChecklistConversion: Sendable, Identifiable {
    public enum Issue: Error, Equatable, Sendable {
        case entryLimit, textLimit, dateConfirmation, protectedSource
    }

    public let id = UUID()
    public let task: AccountRecord
    public let generation: String
    public let toChecklist: Bool
    public let clearsDates: Bool
    public let draft: PersonalTaskText
    private let before: WireValue
    let after: WireValue

    public init(_ task: AccountRecord, generation: String, draft: PersonalTaskText? = nil,
                previous: Self? = nil) throws {
        let text = draft ?? PersonalTaskText(task)
        guard let list = text.checklist, PersonalChecklist(task) != nil else { throw ReplicaError.staleRecord }
        let source = try text.mutation(for: task).payload
        guard var fields = source.object, let rows = source["checklist"]?.array else { throw ReplicaError.staleRecord }
        self.task = task
        self.generation = generation
        self.draft = text
        before = source
        toChecklist = !list.isVisible
        clearsDates = !toChecklist && rows.contains { $0["schedule"] != nil }

        if let previous, previous.task.key == task.key, previous.generation == generation,
           previous.toChecklist != toChecklist,
           try previous.after["content"]?.encoded() == source["content"]?.encoded(),
           try previous.after["checklist"]?.encoded() == source["checklist"]?.encoded() {
            fields["content"] = previous.before["content"]
            fields["checklist"] = previous.before["checklist"]
        } else if toChecklist {
            let (body, entries) = try Self.parse(text.content)
            fields["content"] = .string(body)
            fields["checklist"] = .array(entries)
        } else {
            fields["content"] = .string(try Self.render(text.content, rows))
            fields["checklist"] = .array([])
        }
        fields["checklistMode"] = toChecklist ? .bool(true) : nil
        after = .object(fields)
        guard try after.encoded().count <= 65_536 else { throw PersonalTaskText.Issue.recordTooLarge }
    }

    private static let divider = "\r\n  \r\n"

    private static func parse(_ content: String) throws -> (String, [WireValue]) {
        let normalized = content.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let split = normalized.range(of: "\n  \n")
        let body = split.map { String(normalized[..<$0.lowerBound]).replacingOccurrences(of: "\n", with: "\r\n") } ?? ""
        let items = split.map { normalized[$0.upperBound...] } ?? normalized[...]
        // A structural prefix could span the divider, for example fenced code.
        guard !PersonalTaskText.needsSpanEditor(body) else { throw Issue.protectedSource }
        var rows = [WireValue]()
        for line in items.split(separator: "\n") {
            let marker = line.drop(while: \.isWhitespace)
            let checked = marker.hasPrefix("- [x] ") || marker.hasPrefix("- [X] ")
            let title = String(checked || marker.hasPrefix("- [ ] ") ? marker.dropFirst(6) : line)
            if title.allSatisfy(\.isWhitespace) { continue }
            guard title.utf16.count <= 1024, rows.count < 200 else { throw Issue.entryLimit }
            guard !PersonalTaskText.needsSpanEditor(title) else { throw Issue.protectedSource }
            rows.append(.object([
                "id": .string(UUID().uuidString.lowercased()), "title": .string(title),
                "completed": .bool(checked), "sortOrder": .string(String(rows.count))
            ]))
        }
        return (body, rows)
    }

    private static func render(_ body: String, _ rows: [WireValue]) throws -> String {
        guard !PersonalTaskText.needsSpanEditor(body) else { throw Issue.protectedSource }
        let ordered = try rows.map { row -> (rank: Int64, id: String, line: String) in
            guard let rank = row["sortOrder"]?.string.flatMap(Int64.init), let id = row["id"]?.string,
                  let title = row["title"]?.string else { throw ReplicaError.staleRecord }
            guard !title.contains(where: \.isNewline), !PersonalTaskText.needsSpanEditor(title) else {
                throw Issue.protectedSource
            }
            return (rank, id, (row["completed"] == .bool(true) ? "- [x] " : "") + title)
        }.sorted { a, b in
            a.rank == b.rank ? a.id.utf16.lexicographicallyPrecedes(b.id.utf16) : a.rank < b.rank
        }
        let content = (body.isEmpty ? "" : body + divider) + ordered.map(\.line).joined(separator: "\r\n")
        guard content.utf16.count <= 32_768 else { throw Issue.textLimit }
        return content
    }
}
