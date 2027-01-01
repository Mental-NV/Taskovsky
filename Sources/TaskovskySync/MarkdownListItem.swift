import Foundation

/// Source coordinates for a list marker, independent of its visual treatment.
public struct MarkdownListItem: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case bullet, number, check(Bool)
    }

    public let marker: NSRange
    public let body: NSRange
    public let kind: Kind

    private static let prefix = try! NSRegularExpression(
        pattern: #"(?m)^ *([-*+] \[([ xX])\] |[-*+] |[0-9]+\. )([^\r\n]*)"#)

    public static func items(in text: String) -> [Self] {
        let source = text as NSString
        let literal = MarkdownBlock.literalRanges(in: text)
        return prefix.matches(in: text, range: NSRange(location: 0, length: source.length)).compactMap { match in
            guard !literal.contains(match.range.location) else { return nil }
            let marker = match.range(at: 1)
            let state = match.range(at: 2)
            let kind: Kind = state.location != NSNotFound
                ? .check(source.character(at: state.location) != 32)
                : marker.length == 2 ? .bullet : .number
            return Self(marker: marker, body: match.range(at: 3), kind: kind)
        }
    }

    // The direct checkbox action changes one character. The keyboard command
    // operates on whole line prefixes and has different behavior for + and *.
    public func toggle(in text: String, selection: NSRange) -> MarkdownFormat.Edit? {
        guard case .check(let checked) = kind, selection.location >= 0, selection.length >= 0,
              selection.location <= text.utf16.count, selection.length <= text.utf16.count - selection.location,
              Self.items(in: text).contains(self) else { return nil }
        return MarkdownFormat.Edit(range: NSRange(location: marker.location + 3, length: 1),
                                   replacement: checked ? " " : "x", selection: selection)
    }

    /// Recognize only complete supported prefixes. Reapply the existing source
    /// guard to the remainder, including the text inside each list item.
    static func needsSpanEditor(_ text: String) -> Bool {
        guard PersonalTaskText.needsSpanEditor(text, allowHeadings: true) else { return false }
        guard !text.contains("attachment:") else { return true }
        let plain = MarkdownBlock.guardedRemainder(text)
        let range = NSRange(location: 0, length: plain.utf16.count)
        let remainder = prefix.stringByReplacingMatches(in: plain, range: range, withTemplate: "$3")
        let literal = MarkdownLink.guardedRemainder(remainder)
        return PersonalTaskText.needsSpanEditor(MarkdownInline.guardedRemainder(literal), allowHeadings: true)
    }
}
