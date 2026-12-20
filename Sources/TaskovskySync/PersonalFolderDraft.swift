import Foundation

/// FolderDialog requires text even when the picker supplied an icon.
/// listGroup has no emoji field. The icon prefixes the untrimmed text.
public struct PersonalFolderDraft: Equatable, Sendable {
    public enum Issue: Error, Equatable, Sendable { case empty, tooLong, invalidIcon }
    public var name = ""
    public var icon = ""

    public init() {}

    public var issue: Issue? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .empty }
        if name.utf16.count > 64 { return .tooLong }
        if !icon.isEmpty && ListIconCatalog.shared?.icon(icon) == nil { return .invalidIcon }
        return nil
    }

    var title: String { (icon + name).trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension PersonalListCatalog {
    func payload(_ folder: PersonalFolderDraft) throws -> WireValue {
        if let issue = folder.issue { throw issue }
        return .object(["name": .string(folder.title), "sortOrder": .string(String(order))])
    }
}
