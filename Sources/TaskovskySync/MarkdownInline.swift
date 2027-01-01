import Foundation

extension MarkdownFormat {
    var delimiter: String? {
        switch self {
        case .bold: "**"
        case .italic: "*"
        case .underline: "~"
        case .strike: "~~"
        case .highlight: "::"
        case .code: "`"
        default: nil
        }
    }
}

/// Exact UTF-16 marker ranges in the original source, never in a rendered
/// string. Inline code owns its contents, including style-like punctuation.
public struct MarkdownInline: Equatable, Sendable {
    public let format: MarkdownFormat
    public let range: NSRange
    public let opening: NSRange
    public let closing: NSRange

    private init(_ format: MarkdownFormat, _ start: Int, _ end: Int) {
        self.format = format
        range = NSRange(location: start, length: end - start)
        let width = format.delimiter!.utf16.count
        opening = NSRange(location: start, length: width)
        closing = NSRange(location: end - width, length: width)
    }

    // Parse complete runs. A single escaped symbol, unmatched fence or a
    // line break cannot close a preceding decoration.
    private static let tokens = try! NSRegularExpression(
        pattern: #"\\[^\r\n]|[\r\n]|``[^`\r\n]+``(?!`)|`+|\*+|~+|:+"#)

    public static func spans(in text: String) -> [Self] {
        let source = text as NSString
        let full = NSRange(location: 0, length: source.length)
        let literal = MarkdownBlock.literalRanges(in: text)
        var result: [Self] = []
        var pending: [String: Int] = [:]
        var code: Int?
        func whitespace(_ i: Int) -> Bool {
            guard i >= 0, i < source.length else { return true }
            return UnicodeScalar(source.character(at: i))?.properties.isWhitespace == true
        }
        for match in tokens.matches(in: text, range: full) {
            let range = match.range, start = range.location, end = NSMaxRange(range)
            if literal.contains(start) { continue }
            let token = source.substring(with: range)
            if token == "\r" || token == "\n" {
                pending.removeAll(keepingCapacity: true)
                code = nil
                continue
            }
            if token == "`" || token == "``" {
                if let opening = code {
                    if token == "`" { result.append(Self(.code, opening, end)) }
                    code = nil
                } else if token == "``" {
                    // A caret between the two empty code markers is editable.
                    result.append(Self(.code, start, end))
                } else { code = start }
                continue
            }
            guard code == nil else { continue }
            let style: MarkdownFormat
            switch token {
            case "*", "***": style = .italic
            case "**": style = .bold
            case "~", "~~~": style = .underline
            case "~~": style = .strike
            case "::": style = .highlight
            default: continue
            }
            if let opening = pending[token], !whitespace(start - 1) {
                result.append(Self(style, opening, end))
                if range.length == 3 {
                    result.append(Self(style == .italic ? .bold : .strike, opening + 1, end - 1))
                }
                pending[token] = nil
            } else if !whitespace(end) {
                pending[token] = start
            }
        }
        return result
    }

    /// Account writing owns only paired inline code and stacked styles.
    /// Check their contents and every unmatched marker with the normal
    /// structure guard. In particular never remove attachment syntax.
    static func guardedRemainder(_ text: String) -> String {
        guard text.contains("`") || text.contains("***") || text.contains("~~~") else { return text }
        let result = NSMutableString(string: text)
        for span in spans(in: text) where span.format == .code || span.format == .italic || span.format == .underline {
            result.replaceCharacters(in: span.opening, with: "M")
            result.replaceCharacters(in: span.closing, with: "M")
        }
        return result as String
    }
}
