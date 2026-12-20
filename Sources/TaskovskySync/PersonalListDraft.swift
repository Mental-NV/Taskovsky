import Foundation

/// The editable fields of a v3 personal list. Inbox accepts only a color change.
public struct PersonalListDraft: Equatable, Sendable {
    public enum Kind: String, Sendable, CaseIterable { case task, note, mixed }
    public enum Layout: String, Sendable, CaseIterable { case list, board, timeline }
    public enum Issue: Error, Equatable, Sendable {
        case empty, tooLong, leadingHash, punctuation, duplicate, missingFolder, invalidLayout, invalidColor, invalidIcon, invalidOrder
    }

    public var name = ""
    // Selecting an icon in EditProjectDialog reduces the remaining input
    // budget but never truncates text the user has already entered.
    public private(set) var nameLimit = 64
    public var emoji = "" {
        didSet { nameLimit = max(64 - emoji.utf16.count, min(64, name.utf16.count)) }
    }
    public var color: String?
    public var folder: String?
    public var kind = Kind.task {
        didSet { if !allows(layout) { layout = .list } }
    }
    public var layout = Layout.list
    public var showInSmartLists = true
    // Applied only to existing lists. Creation allocates an order from
    // the current projection and always starts unpinned and unarchived.
    public var order = ""
    public var pinned = false
    public var archived = false

    public init(folder: String? = nil) { self.folder = folder }
    public init(editing record: AccountRecord) {
        self.init(folder: record.payload["groupId"]?.string)
        name = record.payload["name"]?.string ?? ""
        var glyph = record.payload["emoji"]?.string ?? ""
        if glyph.isEmpty, let first = name.first, ListIconCatalog.shared?.icon(String(first)) != nil {
            glyph = String(name.removeFirst())
        }
        emoji = glyph
        color = record.payload["color"]?.string
        kind = record.payload["listType"]?.string.flatMap(Kind.init(rawValue:)) ?? .task
        layout = record.payload["layout"]?.string.flatMap(Layout.init(rawValue:)) ?? .list
        showInSmartLists = record.payload["showInSmartLists"] != .bool(false)
        order = record.payload["sortOrder"]?.string ?? ""
        pinned = record.payload["pinned"] == .bool(true)
        archived = record.payload["archived"] == .bool(true)
    }

    var rank: Int64? { Int64(order.trimmingCharacters(in: .whitespacesAndNewlines)) }
    public func allows(_ view: Layout) -> Bool { kind != .note || view != .timeline }
    var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Validate against committed records and pending edits, both in the editor
/// and again inside the transaction that allocates the list's order.
public struct PersonalListCatalog: Sendable {
    public struct Folder: Identifiable, Equatable, Sendable {
        public let id: String
        public let name: String
    }
    public let folders: [Folder]
    private let names: [String?: Set<Data>]
    let order: Int64

    init(_ records: [AccountRecord]) {
        let groups = records.filter { !$0.deleted && $0.key.kind == "listGroup" }.sorted {
            if $0.rank != $1.rank { return ($0.rank ?? 0) < ($1.rank ?? 0) }
            return $0.key.id.utf16.lexicographicallyPrecedes($1.key.id.utf16)
        }
        folders = groups.map { Folder(id: $0.key.id, name: $0.payload["name"]?.string ?? "") }
        var first = groups.first?.rank
        var names = [String?: Set<Data>]()
        for row in records where !row.deleted && row.key.kind == "project" && !row.isInbox {
            let name = (row.payload["emoji"]?.string ?? "") + (row.payload["name"]?.string ?? "")
            // The Windows comparison is ordinal, including decomposed text.
            let bytes = Data(name.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
            names[row.payload["groupId"]?.string, default: []].insert(bytes)
            if row.payload["archived"] != .bool(true), let rank = row.rank {
                first = min(first ?? rank, rank)
            }
        }
        self.names = names
        let step: Int64 = 268_435_456
        order = max(Int64.min + step, first ?? step) - step
    }

    public func issue(_ draft: PersonalListDraft, editing original: AccountRecord? = nil) -> PersonalListDraft.Issue? {
        if let color = draft.color, color.utf8.count != 7 || color.first != "#" ||
            !color.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit && !$0.isLowercase }) { return .invalidColor }
        if original?.isInbox == true { return nil }
        if original != nil && draft.rank == nil { return .invalidOrder }
        if let folder = draft.folder, !folders.contains(where: { $0.id == folder }) { return .missingFolder }
        if !draft.allows(draft.layout) { return .invalidLayout }
        let title = draft.trimmed
        let visible = draft.emoji + title
        if visible.isEmpty { return .empty }
        let previous = original.map(PersonalListDraft.init(editing:))
        if !draft.emoji.isEmpty && previous?.emoji != draft.emoji && ListIconCatalog.shared?.icon(draft.emoji) == nil {
            return .invalidIcon
        }
        if let previous, previous.folder == draft.folder,
           (previous.emoji + previous.trimmed).utf8.elementsEqual(visible.utf8) { return nil }
        if draft.name.utf16.count > draft.nameLimit && previous?.name != draft.name { return .tooLong }
        if visible.unicodeScalars.first == "#" || visible.unicodeScalars.first == "＃" { return .leadingHash }
        if title.rangeOfCharacter(from: CharacterSet(charactersIn: "\":*?<>|/\\\r\n")) != nil { return .punctuation }
        if names[draft.folder]?.contains(Data(visible.utf8)) == true { return .duplicate }
        return nil
    }

    func payload(_ draft: PersonalListDraft, editing original: AccountRecord? = nil) throws -> WireValue {
        if let problem = issue(draft, editing: original) { throw problem }
        var fields = original?.payload.object ?? ["isInbox": .bool(false)]
        fields["color"] = draft.color.map(WireValue.string) ?? .null
        if original?.isInbox == true { return .object(fields) }
        // Opening an older list can split a leading emoji for display. Keep the
        // stored spelling, whitespace and glyph placement on unrelated edits.
        let previous = original.map(PersonalListDraft.init(editing:))
        if previous?.name.utf8.elementsEqual(draft.name.utf8) != true ||
            previous?.emoji.utf8.elementsEqual(draft.emoji.utf8) != true {
            fields["name"] = .string(draft.trimmed.isEmpty ? draft.emoji : draft.trimmed)
            fields["emoji"] = .string(draft.trimmed.isEmpty ? "" : draft.emoji)
        }
        fields["groupId"] = draft.folder.map(WireValue.string) ?? .null
        fields["listType"] = .string(draft.kind.rawValue)
        fields["layout"] = .string(draft.layout.rawValue)
        fields["showInSmartLists"] = .bool(draft.showInSmartLists)
        fields["archived"] = .bool(original != nil && draft.archived)
        fields["pinned"] = .bool(original != nil && draft.pinned)
        let rank = original.flatMap { _ in draft.rank } ?? order
        fields["sortOrder"] = .string(String(rank))
        return .object(fields)
    }
}
