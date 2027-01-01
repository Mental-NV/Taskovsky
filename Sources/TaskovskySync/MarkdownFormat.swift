import Foundation

/// One source edit, including the selection after replacing a typed slash.
/// NSTextView and the pinned document editor both count UTF-16 code units.
public enum MarkdownFormat: Hashable, Sendable {
    case bold, italic, underline, strike, highlight, code
    case heading(Int)
    case quote, codeBlock, horizontalLine
    case numbered, bullet, checklist, toggleCheck, indent

    public struct Edit: Equatable, Sendable {
        public let range: NSRange
        public let replacement: String
        public let selection: NSRange
    }

    // A UTF-16 coordinate may point at a trailing surrogate or combining
    // mark. Never replace part of a composed character.
    static func aligned(_ range: NSRange, in text: String) -> Bool {
        let source = text as NSString
        func boundary(_ offset: Int) -> Bool {
            offset == source.length || source.rangeOfComposedCharacterSequence(at: offset).location == offset
        }
        return boundary(range.location) && boundary(NSMaxRange(range))
    }

    public static func acceptsSlash(in text: String, at offset: Int) -> Bool {
        let source = text as NSString
        guard offset >= 0, offset < source.length, source.character(at: offset) == 47,
              aligned(NSRange(location: offset, length: 1), in: text) else { return false }
        if offset == 0 { return true }
        guard let previous = UnicodeScalar(source.character(at: offset - 1)) else { return false }
        return previous.properties.isWhitespace
    }

    public func edit(_ text: String, selection: NSRange, removingSlash: Bool = false) -> Edit? {
        let source = text as NSString
        guard selection.location >= 0, selection.location <= source.length,
              selection.length >= 0, selection.length <= source.length - selection.location,
              Self.aligned(selection, in: text) else { return nil }
        if removingSlash {
            let slash = selection.location - 1
            guard selection.length == 0, Self.acceptsSlash(in: text, at: slash) else { return nil }
            let stripped = source.replacingCharacters(in: NSRange(location: slash, length: 1), with: "")
            // The command may change a prefix well before the slash. Preserve
            // everything in between and replace the pair in one undoable edit.
            guard let inner = edit(stripped, selection: NSRange(location: slash, length: 0)) else { return nil }
            let union = NSUnionRange(inner.range, NSRange(location: slash, length: 0))
            let next = (stripped as NSString).replacingCharacters(in: inner.range, with: inner.replacement)
            let length = union.length - inner.range.length + inner.replacement.utf16.count
            return Edit(range: NSRange(location: union.location, length: union.length + 1),
                        replacement: (next as NSString).substring(with: NSRange(location: union.location, length: length)),
                        selection: inner.selection)
        }
        switch self {
        case .bold, .italic, .underline, .strike, .highlight, .code:
            var start = selection.location, end = NSMaxRange(selection)
            func word(_ offset: Int) -> Bool {
                guard let c = UnicodeScalar(source.character(at: offset)) else { return false }
                switch c.properties.generalCategory {
                case .lowercaseLetter, .uppercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber:
                    return true
                default: return c == "_" || c == "*"
                }
            }
            if start == end, end < source.length, word(start) {
                while start > 0, word(start - 1) { start -= 1 }
                while end < source.length, word(end) { end += 1 }
            }
            let range = NSRange(location: start, length: end - start)
            guard Self.aligned(range, in: text), let span = Range(range, in: text) else { return nil }
            let old = text[span]
            guard let mark = delimiter else { return nil }
            let width = mark.utf16.count
            // A single marker wraps an existing double style. On the next
            // toggle the triple prefix loses just its outer delimiter.
            let double = (mark == "*" || mark == "~") && old.hasPrefix(mark + mark)
                && !old.hasPrefix(mark + mark + mark)
            let remove = !double && range.length >= 2 * width && old.hasPrefix(mark) && old.hasSuffix(mark)
            let replacement = remove ? String(old.dropFirst(width).dropLast(width)) : mark + old + mark
            let selected = range.length == 0 ? NSRange(location: start + width, length: 0)
                : NSRange(location: start, length: replacement.utf16.count)
            return Edit(range: range, replacement: replacement, selection: selected)
        case .quote: return lines(source, selection) { _, _ in "> " }
        case .codeBlock, .horizontalLine:
            return MarkdownBlock.insert(in: source, selection: selection, code: self == .codeBlock)
        case .heading(let level):
            guard (1...6).contains(level) else { return nil }
            return lines(source, selection) { _, _ in String(repeating: "#", count: level) + " " }
        case .numbered: return lines(source, selection) { index, _ in "\(index + 1). " }
        case .bullet: return lines(source, selection) { _, _ in "* " }
        case .checklist: return lines(source, selection) { _, _ in "- [ ] " }
        case .toggleCheck: return lines(source, selection) { _, old in old == "- [x] " ? "- [ ] " : "- [x] " }
        case .indent: return lines(source, selection, indent: true) { _, _ in "    " }
        }
    }

    private func lines(_ source: NSString, _ selection: NSRange, indent: Bool = false,
                       marker: (Int, String) -> String) -> Edit? {
        // End at the last selected character, even for a selection ending with CRLF.
        let lines = source.lineRange(for: selection)
        let fragment = source.substring(with: lines) as NSString
        let matches = Self.prefix.matches(in: fragment as String, range: NSRange(location: 0, length: fragment.length))
        let changes = matches.filter { $0.range.location < fragment.length || fragment.length == 0 }
            .enumerated().map { index, match in
                let range = indent ? NSRange(location: match.range.location, length: 0) : match.range(at: 1)
                let old = fragment.substring(with: range)
                return (range, old, marker(index, old))
            }
        guard !changes.isEmpty else { return nil }
        let clear = changes.allSatisfy { $0.1 == $0.2 }
        var start = selection.location, end = NSMaxRange(selection)
        let result = NSMutableString(string: fragment)
        for (prefix, _, replacement) in changes.reversed() {
            let next = clear ? "" : replacement
            let offset = lines.location + prefix.location
            func move(_ position: Int) -> Int {
                position < offset ? position : offset + next.utf16.count + max(0, position - offset - prefix.length)
            }
            result.replaceCharacters(in: prefix, with: next)
            start = move(start)
            end = move(end)
        }
        return Edit(range: lines, replacement: result as String,
                    selection: NSRange(location: start, length: max(0, end - start)))
    }

    private static let prefix = try! NSRegularExpression(
        pattern: #"(?m)^ *((?:#{1,6} |[-*+] \[[ xX]\] |[-*+>] |[0-9]+\. )?)"#)
}
