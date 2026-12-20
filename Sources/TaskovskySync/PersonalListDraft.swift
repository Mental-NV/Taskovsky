import Foundation

/// New v3 personal lists only. The Inbox and all existing images are left intact.
public struct PersonalListDraft: Equatable, Sendable {
    public enum Kind: String, Sendable, CaseIterable { case task, note, mixed }
    public enum Layout: String, Sendable, CaseIterable { case list, board, timeline }
    public enum Issue: Error, Equatable, Sendable {
        case empty, tooLong, leadingHash, punctuation, duplicate, missingFolder, invalidLayout, invalidColor, invalidIcon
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

    public init(folder: String? = nil) { self.folder = folder }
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

    public func issue(_ draft: PersonalListDraft) -> PersonalListDraft.Issue? {
        let title = draft.trimmed
        let visible = draft.emoji + title
        if visible.isEmpty { return .empty }
        if !draft.emoji.isEmpty && ListIconCatalog.shared?.icon(draft.emoji) == nil { return .invalidIcon }
        if draft.name.utf16.count > draft.nameLimit { return .tooLong }
        if visible.unicodeScalars.first == "#" || visible.unicodeScalars.first == "＃" { return .leadingHash }
        if title.rangeOfCharacter(from: CharacterSet(charactersIn: "\":*?<>|/\\\r\n")) != nil { return .punctuation }
        if names[draft.folder]?.contains(Data(visible.utf8)) == true { return .duplicate }
        if let folder = draft.folder, !folders.contains(where: { $0.id == folder }) { return .missingFolder }
        if !draft.allows(draft.layout) { return .invalidLayout }
        if let color = draft.color, color.utf8.count != 7 || color.first != "#" ||
            !color.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit && !$0.isLowercase }) { return .invalidColor }
        return nil
    }

    func payload(_ draft: PersonalListDraft) throws -> WireValue {
        if let problem = issue(draft) { throw problem }
        return .object([
            "name": .string(draft.trimmed.isEmpty ? draft.emoji : draft.trimmed),
            "color": draft.color.map(WireValue.string) ?? .null,
            "isInbox": .bool(false), "archived": .bool(false), "sortOrder": .string(String(order)),
            "groupId": draft.folder.map(WireValue.string) ?? .null, "listType": .string(draft.kind.rawValue),
            "layout": .string(draft.layout.rawValue),
            "emoji": .string(draft.trimmed.isEmpty ? "" : draft.emoji),
            "showInSmartLists": .bool(draft.showInSmartLists), "pinned": .bool(false)
        ])
    }
}
