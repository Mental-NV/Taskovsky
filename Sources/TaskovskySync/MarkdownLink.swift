import Foundation

/// Only treat complete, editable inline links as spans. Unknown syntax stays
/// in the source guard, including images, references, code and attachments.
public struct MarkdownLink: Sendable, Equatable {
    public let range: NSRange
    public let labelRange: NSRange
    public let label: String
    public let address: String

    private static let named = try! NSRegularExpression(
        pattern: #"(?<![!\\\[])\[((?:\\[\\\[\]]|[^\[\]\\\r\n<>`])*)\]\((?:<([^\s<>\\]+)>|([^\s<>\\()]+))\)"#)
    private static let plain = try! NSRegularExpression(pattern: #"(?i)https?://[^\s<>\[\]()]+"#)
    private static let literal = try! NSRegularExpression(pattern: #"(?<!\S)\[\["#)

    public static func validAddress(_ input: String) -> Bool {
        guard !input.unicodeScalars.contains(where: {
            $0.properties.isWhitespace || $0.properties.generalCategory == .control || "<>\\".unicodeScalars.contains($0)
        }), let parts = URLComponents(string: input) else { return false }
        switch parts.scheme?.lowercased() {
        case "https", "http": return parts.host?.isEmpty == false && (1...65535).contains(parts.port ?? 443)
        case "mailto": return parts.host == nil && !parts.path.isEmpty
        default: return false
        }
    }

    public static func formatted(label: String, address: String) -> String {
        let name = label.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
        let url = address.contains("(") || address.contains(")") ? "<" + address + ">" : address
        return "[" + name + "](" + url + ")"
    }

    public static func spans(in text: String) -> [Self] {
        let source = text as NSString
        let literal = MarkdownBlock.literalRanges(in: text)
        let code = text.contains("`") ? MarkdownInline.spans(in: text).filter { $0.format == .code } : []
        return named.matches(in: text, range: NSRange(location: 0, length: source.length)).compactMap { match in
            guard !literal.contains(match.range.location),
                  !code.contains(where: { NSLocationInRange(match.range.location, $0.range) }) else { return nil }
            let name = match.range(at: 1)
            let url = source.substring(with: match.range(at: match.range(at: 2).location == NSNotFound ? 3 : 2))
            guard validAddress(url), Range(match.range, in: text) != nil else { return nil }
            let label = source.substring(with: name).replacingOccurrences(
                of: #"\\([\\\[\]])"#, with: "$1", options: .regularExpression)
            return Self(range: match.range, labelRange: name, label: label, address: url)
        }
    }

    static func guardedRemainder(_ text: String) -> String {
        guard text.contains("[") else { return text }
        let result = NSMutableString(string: text)
        for link in spans(in: text).reversed() { result.replaceCharacters(in: link.range, with: "L") }
        // A dismissed query survives a save. Leave any subsequent brackets,
        // escapes, code or tag syntax subject to the normal rich-text guard.
        return literal.stringByReplacingMatches(in: result as String, range: NSRange(location: 0, length: result.length),
                                                withTemplate: "Q")
    }

    public static func address(in text: String, at offset: Int) -> String? {
        guard offset >= 0, offset <= text.utf16.count else { return nil }
        guard !MarkdownBlock.literalRanges(in: text).contains(offset) else { return nil }
        if text.contains("`"), MarkdownInline.spans(in: text).contains(where: {
            $0.format == .code && NSLocationInRange(offset, $0.range)
        }) { return nil }
        if let link = spans(in: text).first(where: { NSLocationInRange(offset, $0.range) }) { return link.address }
        let line = (text as NSString).lineRange(for: NSRange(location: offset, length: 0))
        let match = plain.matches(in: text, range: line).first { offset >= $0.range.location && offset <= NSMaxRange($0.range) }
        return match.map { (text as NSString).substring(with: $0.range) }
    }

    private static func preview(_ value: String) -> String {
        // Strip only known block markers. In fenced code the delimiters
        // inside the block are literal, even when they resemble links.
        let text = NSMutableString(string: value)
        for span in spans(in: value).reversed() { text.replaceCharacters(in: span.range, with: span.label) }
        let source = text as String
        var markers = IndexSet()
        for block in MarkdownBlock.blocks(in: source) {
            markers.insert(integersIn: block.opening.location..<NSMaxRange(block.opening))
            if let end = block.closing { markers.insert(integersIn: end.location..<NSMaxRange(end)) }
        }
        for item in MarkdownListItem.items(in: source) {
            let end = item.marker.location + (item.kind == .number ? item.marker.length : 2)
            markers.insert(integersIn: item.marker.location..<end)
        }
        for style in MarkdownInline.spans(in: source) {
            for marker in [style.opening, style.closing] {
                markers.insert(integersIn: marker.location..<NSMaxRange(marker))
            }
        }
        for range in markers.rangeView.reversed() { text.deleteCharacters(in: NSRange(range)) }
        return (text as String).replacingOccurrences(of: #"(?m)^#{1,6} "#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[ \t]*[\r\n]+[ \t]*"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Capture the original bytes as well as the selection. A pull may
    /// replace even a canonically equivalent string while a dialog is open.
    public struct Draft: Sendable {
        public let original: String
        public let selection: NSRange
        public let link: MarkdownLink?
        public let label: String

        public init?(_ text: String, selection: NSRange, replacingSlash: Bool = false) {
            guard selection.location >= 0, selection.length >= 0, selection.location <= text.utf16.count,
                  selection.length <= text.utf16.count - selection.location, MarkdownFormat.aligned(selection, in: text),
                  let range = Range(selection, in: text)
            else { return nil }
            original = text
            if replacingSlash {
                guard selection.length == 0, MarkdownFormat.acceptsSlash(in: text, at: selection.location - 1) else { return nil }
                self.selection = NSRange(location: selection.location - 1, length: 1)
                label = ""
                link = nil
                return
            }
            self.selection = selection
            let spans = MarkdownLink.spans(in: text)
            let start = selection.location
            let found = spans.first { NSLocationInRange(start, $0.range) } ??
                spans.first { selection.length == 0 && NSMaxRange($0.range) == start }
            link = found.flatMap { NSMaxRange(selection) <= NSMaxRange($0.range) ? $0 : nil }
            label = link?.label ?? MarkdownLink.preview(String(text[range]))
        }

        public func edit(in current: String, label: String, address: String?) -> MarkdownFormat.Edit? {
            guard original.utf8.elementsEqual(current.utf8) else { return nil }
            let replacement: String
            if let address {
                let url = address.trimmingCharacters(in: .whitespacesAndNewlines)
                guard MarkdownLink.validAddress(url) else { return nil }
                let name = label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? url : label
                replacement = MarkdownLink.formatted(label: name, address: url)
            } else {
                guard link != nil else { return nil }
                replacement = label
            }
            return MarkdownLink.replacing(link?.range ?? selection, with: replacement)
        }
    }

    public static func replacing(_ range: NSRange, with replacement: String) -> MarkdownFormat.Edit {
        MarkdownFormat.Edit(range: range, replacement: replacement,
                            selection: NSRange(location: range.location + replacement.utf16.count, length: 0))
    }

    public struct Query: Sendable {
        public let range: NSRange
        public let literal: String
        public var words: String { String(literal.dropFirst(2)) }

        public init?(_ text: String, selection: NSRange) {
            guard selection.length == 0, selection.location >= 2, selection.location <= text.utf16.count,
                  MarkdownFormat.aligned(selection, in: text), let end = Range(selection, in: text)?.lowerBound else { return nil }
            let start = text[..<end].lastIndex(where: \.isWhitespace).map { text.index(after: $0) } ?? text.startIndex
            let token = text[start..<end]
            guard !MarkdownBlock.literalRanges(in: text).contains(selection.location),
                  token.hasPrefix("[[") || token.hasPrefix("【【") else { return nil }
            range = NSRange(start..<end, in: text)
            literal = String(token)
        }

        public func accepting(_ replacement: String, in text: String, selection: NSRange) -> MarkdownFormat.Edit? {
            guard let current = Query(text, selection: selection), current.range == range,
                  current.literal.utf8.elementsEqual(literal.utf8) else { return nil }
            return MarkdownLink.replacing(range, with: replacement)
        }
    }
}
