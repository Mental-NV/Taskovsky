import Foundation

/// A task's checklist is one ordered array. A date travels with its entry
/// even when a checked item stops advertising an active reminder.
public struct PersonalChecklist: Equatable, Sendable {
    public enum Issue: Error, Equatable, Sendable {
        case emptyTitle(String), tooLong(String), tooMany, invalidCaret
    }

    public struct Entry: Identifiable, Equatable, Sendable {
        public let id: String
        public fileprivate(set) var title: String
        public fileprivate(set) var completed: Bool
        fileprivate let originalDate: WireValue?
        fileprivate(set) var date: WireValue?

        fileprivate init(id: String, title: String, completed: Bool, date: WireValue?) {
            self.id = id
            self.title = title
            self.completed = completed
            self.date = date
            originalDate = date
        }

        public func schedule(clock: AccountClock) -> AccountSchedule? {
            date.flatMap { AccountSchedule($0, clock: clock) }
        }

        public static func == (left: Self, right: Self) -> Bool {
            left.id == right.id && left.title.utf8.elementsEqual(right.title.utf8) &&
                left.completed == right.completed && left.date == right.date
        }
    }

    /// Keep a new blank line local until the user actually enters text.
    public struct Insertion: Sendable {
        public let entry: Entry
        public let index: Int
    }

    private let owner: RecordKey
    private let explicitMode: Bool
    public private(set) var entries: [Entry]
    public var isVisible: Bool { explicitMode || !entries.isEmpty }
    public var checkedCount: Int { entries.filter(\.completed).count }

    public init?(_ task: AccountRecord) {
        guard task.schema == 3, task.key.kind == "task", task.key.scope == .personal,
              task.payload["itemType"] == .string("task"), let values = task.payload["checklist"]?.array else { return nil }
        owner = task.key
        explicitMode = task.payload["checklistMode"] == .bool(true)
        entries = values.compactMap { row in
            guard let id = row["id"]?.string, let title = row["title"]?.string else { return nil }
            return Entry(id: id, title: title, completed: row["completed"] == .bool(true), date: row["schedule"])
        }
        guard entries.count == values.count, Set(entries.map(\.id)).count == values.count else { return nil }
    }

    private func index(_ id: String) throws -> Int {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { throw ReplicaError.staleRecord }
        return i
    }

    public mutating func rename(_ id: String, to title: String) throws {
        entries[try index(id)].title = title
    }

    public mutating func toggle(_ id: String) throws {
        entries[try index(id)].completed.toggle()
    }

    public mutating func schedule(_ draft: ChecklistDate) throws {
        let i = try index(draft.entry.id)
        guard entries[i] == draft.entry else { throw ReplicaError.staleRecord }
        entries[i].date = try draft.schedule()
    }

    public mutating func remove(_ id: String) throws {
        entries.remove(at: try index(id))
    }

    public mutating func move(_ id: String, to destination: Int) throws {
        let start = try index(id)
        guard entries.indices.contains(destination) else { throw ReplicaError.staleRecord }
        if destination != start {
            let item = entries.remove(at: start)
            entries.insert(item, at: destination)
        }
    }

    public func blank(at index: Int) throws -> Insertion {
        guard entries.count < 200 else { throw Issue.tooMany }
        guard (0...entries.count).contains(index) else { throw ReplicaError.staleRecord }
        return Insertion(entry: Entry(id: UUID().uuidString.lowercased(), title: "", completed: false, date: nil), index: index)
    }

    public mutating func insert(_ line: Insertion, title: String) throws {
        guard entries.count < 200 else { throw Issue.tooMany }
        guard (0...entries.count).contains(line.index), !entries.contains(where: { $0.id == line.entry.id }) else {
            throw ReplicaError.staleRecord
        }
        var entry = line.entry
        entry.title = title
        entries.insert(entry, at: line.index)
    }

    /// An empty suffix or a checked row creates only a focus target. For a
    /// split, the preceding half keeps the original ID, schedule and state.
    public mutating func split(_ id: String, at caret: Int) throws -> Insertion? {
        let i = try index(id)
        let entry = entries[i]
        guard !entry.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let units = entry.title.utf16
        guard caret >= 0, let offset = units.index(units.startIndex, offsetBy: caret, limitedBy: units.endIndex),
              let point = String.Index(offset, within: entry.title) else { throw Issue.invalidCaret }
        let leading = String(entry.title[..<point])
        let above = entry.completed || leading.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let line = try blank(at: above ? i : i + 1)
        if !above {
            entries[i].title = leading
            let tail = String(entry.title[point...])
            if !tail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try insert(line, title: tail)
            }
        }
        return line
    }

    public mutating func mergeIntoPrevious(_ id: String) throws -> Entry? {
        let i = try index(id)
        guard i > 0 else { return nil }
        let merged = entries[i - 1].title + entries[i].title
        guard merged.unicodeScalars.count <= 1024 else { throw Issue.tooLong(entries[i - 1].id) }
        entries[i - 1].title = merged
        entries.remove(at: i)
        return entries[i - 1]
    }

    func payload(for task: AccountRecord) throws -> WireValue {
        guard task.key == owner, task.schema == 3, task.payload["itemType"] == .string("task"),
              let original = task.payload["checklist"]?.array else { throw ReplicaError.staleRecord }
        guard entries.count <= 200 else { throw Issue.tooMany }
        let ids = original.compactMap { $0["id"]?.string }
        guard ids.count == original.count, Set(ids).count == ids.count else { throw ReplicaError.staleRecord }
        let sameOrder = ids == entries.map(\.id)
        let byID = Dictionary(uniqueKeysWithValues: zip(ids, original))
        return .array(try entries.enumerated().map { index, entry in
            guard !entry.title.trimmingCharacters(in: CharacterSet(charactersIn: " \t\r\n")).isEmpty else {
                throw Issue.emptyTitle(entry.id)
            }
            guard entry.title.unicodeScalars.count <= 1024 else { throw Issue.tooLong(entry.id) }
            var fields = byID[entry.id]?.object ?? ["id": .string(entry.id)]
            guard fields["schedule"] == entry.originalDate else { throw ReplicaError.staleRecord }
            fields["schedule"] = entry.date
            fields["title"] = .string(entry.title)
            fields["completed"] = .bool(entry.completed)
            if !sameOrder { fields["sortOrder"] = .string(String(index)) }
            return .object(fields)
        })
    }
}
