import Foundation

/// Source ranges are UTF-16. A complete fenced block owns all of its lines,
/// including anything that would normally be a checkbox, link or decoration.
public struct MarkdownBlock: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case quote, code, rule }
    public let kind: Kind
    public let range: NSRange
    public let opening: NSRange
    public let closing: NSRange?

    private static let marker = try! NSRegularExpression(pattern: #"(?m)^(?:( {0,3}> )[^\r\n]*|`{3,}$|---$)"#)

    public static func blocks(in text: String) -> [Self] {
        guard text.contains("> ") || text.contains("```") || text.contains("---") else { return [] }
        let source = text as NSString
        var result = [Self]()
        var fence: NSRange?
        for match in marker.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            let range = match.range
            let symbol = source.character(at: range.location)
            if let start = fence {
                guard symbol == 96, range.length >= start.length else { continue }
                // Only literal, matched fences are editable. An irregular
                // close leaves the opening visible to the structure guard.
                guard range.length == start.length else { break }
                result.append(Self(kind: .code, range: NSUnionRange(start, range), opening: start, closing: range))
                fence = nil
            } else if symbol == 96 {
                fence = range
            } else if symbol == 45 {
                // A dash underline immediately after text may be a heading.
                let previous = range.location
                if previous == 0 || breaks(in: source, from: previous - 1, step: -1) == 2 {
                    result.append(Self(kind: .rule, range: range, opening: range, closing: nil))
                }
            } else {
                result.append(Self(kind: .quote, range: range, opening: match.range(at: 1), closing: nil))
            }
        }
        return result
    }

    static func literalRanges(in text: String) -> IndexSet {
        var result = IndexSet()
        if text.contains("```") {
            for block in blocks(in: text) where block.kind == .code {
                result.insert(integersIn: block.range.location..<NSMaxRange(block.range))
            }
        }
        return result
    }

    static func guardedRemainder(_ text: String) -> String {
        let blocks = blocks(in: text)
        guard !blocks.isEmpty else { return text }
        let result = NSMutableString(string: text)
        for block in blocks.reversed() {
            if block.kind == .quote {
                result.deleteCharacters(in: block.opening)
            } else {
                result.replaceCharacters(in: block.range, with: "B")
            }
        }
        return result as String
    }

    // Count adjacent delimiters in either direction. CRLF is one break.
    private static func breaks(in source: NSString, from offset: Int, step: Int) -> Int {
        var i = offset, count = 0
        while i >= 0, i < source.length, count < 2 {
            let ch = source.character(at: i)
            guard ch == 13 || ch == 10 else { break }
            if ch == 10 || i + 1 == source.length || source.character(at: i + 1) != 10 { count += 1 }
            i += step
        }
        return count
    }

    static func insert(in source: NSString, selection: NSRange, code: Bool) -> MarkdownFormat.Edit {
        let target = code ? selection : NSRange(location: NSMaxRange(selection), length: 0)
        let start = target.location
        var line = 0, end = 0, content = 0
        source.getLineStart(&line, end: &end, contentsEnd: &content, for: NSRange(location: start, length: 0))
        if end == content && line > 0 {
            source.getLineStart(nil, end: &end, contentsEnd: &content, for: NSRange(location: line - 1, length: 0))
        }
        let newline = end > content ? source.substring(with: NSRange(location: content, length: end - content)) : "\r\n"
        func gap(_ offset: Int, _ direction: Int) -> String {
            String(repeating: newline, count: 2 - breaks(in: source, from: offset, step: direction))
        }
        let before = start == 0 ? "" : gap(start - 1, -1)
        let after = gap(NSMaxRange(target), 1)
        if code {
            let body = source.substring(with: target)
            var width = 3, run = 0
            for byte in body.utf8 {
                run = byte == 96 ? run + 1 : 0
                width = max(width, run + 1)
            }
            let fence = String(repeating: "`", count: width)
            let opening = before + fence + newline
            return .init(range: target, replacement: opening + body + newline + fence + after,
                         selection: NSRange(location: start + opening.utf16.count, length: target.length))
        }
        let replacement = before + "---" + after
        return .init(range: target, replacement: replacement,
                     selection: NSRange(location: start + replacement.utf16.count, length: 0))
    }
}
