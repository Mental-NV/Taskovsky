import Foundation

public enum CapturePriority: Int64, CaseIterable, Sendable {
    case high = 5, medium = 3, low = 1, none = 0
}

/// A token is an explicit choice over a span of literal text. Offsets use
/// UTF-16 so selections and replacements agree with the platform editors.
public struct CaptureDraft: Equatable, Sendable {
    public enum Choice: Hashable, Sendable {
        case priorityCommand
        case priority(CapturePriority)

        public func caption(russian: Bool) -> String {
            switch self {
            case .priorityCommand: russian ? "Приоритет" : "Priority"
            case .priority(.high): russian ? "Высокая" : "High"
            case .priority(.medium): russian ? "Средняя" : "Medium"
            case .priority(.low): russian ? "Низкая" : "Low"
            case .priority(.none): russian ? "Обычная" : "None"
            }
        }
    }

    public struct Menu: Equatable, Sendable {
        public let choices: [Choice]
        public let exact: Choice?
        public let russian: Bool
        fileprivate let source: CaptureDraft
        fileprivate let query: NSRange
    }

    private struct Token: Equatable, Sendable {
        let priority: CapturePriority
        var range: NSRange
    }
    public let text: String
    private var token: Token?
    public var priority: CapturePriority? { token?.priority }
    public var priorityRange: NSRange? { token?.range }

    public init(_ text: String = "") { self.text = text }

    private var removal: NSRange? {
        guard var range = token?.range else { return nil }
        let source = text as NSString
        if NSMaxRange(range) < source.length, source.character(at: NSMaxRange(range)) == 32 { range.length += 1 }
        return range
    }

    public var title: String {
        let literal = removal.map { (text as NSString).replacingCharacters(in: $0, with: "") } ?? text
        return literal.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func boundary(_ index: Int) -> Bool {
        let source = text as NSString
        if index < 0 || index >= source.length { return true }
        guard let scalar = Unicode.Scalar(source.character(at: index)) else { return false }
        return CharacterSet.whitespacesAndNewlines.contains(scalar)
    }

    /// The edited range disambiguates replacing a selection with identical
    /// text. If unavailable, use the common prefix and suffix of the values.
    public func changingText(to value: String, replacing selection: NSRange? = nil) -> Self {
        var next = Self(value)
        guard var accepted = token else { return next }
        let old = Array(text.utf16), new = Array(value.utf16)
        let change: NSRange
        if let selection, selection.location >= 0, selection.location <= old.count,
           selection.length >= 0, selection.length <= old.count - selection.location {
            change = selection
        } else {
            var start = 0, end = 0
            let limit = min(old.count, new.count)
            while start < limit, old[start] == new[start] { start += 1 }
            while start + end < limit, old[old.count - end - 1] == new[new.count - end - 1] { end += 1 }
            change = NSRange(location: start, length: old.count - start - end)
        }
        let range = accepted.range
        if NSMaxRange(change) <= range.location {
            accepted.range.location += new.count - old.count
        } else if change.location < NSMaxRange(range) { return next }
        let updated = accepted.range
        guard updated.location >= 0, NSMaxRange(updated) <= new.count,
              new[updated.location..<NSMaxRange(updated)].elementsEqual(old[range.location..<NSMaxRange(range)]),
              next.boundary(updated.location - 1), next.boundary(NSMaxRange(updated)) else { return next }
        next.token = accepted
        return next
    }

    public func menu(selection: NSRange, schema: Int64, russian: Bool) -> Menu? {
        let end = selection.location
        let source = text as NSString
        guard selection.length == 0, end > 0, end <= source.length else { return nil }
        for start in stride(from: end - 1, through: 0, by: -1) {
            let marker = source.character(at: start)
            let commands: [Choice]
            switch marker {
            case 47, 0x3001: // / or 、
                guard schema == 3 else { return nil }
                commands = [.priorityCommand]
            case 33, 0xff01: // ! or ！
                commands = CapturePriority.allCases.map(Choice.priority)
            default: continue
            }
            guard boundary(start - 1) else { continue }
            if let range = token?.range, NSLocationInRange(start, range) { return nil }
            let query = source.substring(with: NSRange(location: start + 1, length: end - start - 1))
            let locale = Locale(identifier: russian ? "ru_RU" : "en_US")
            let choices = commands.filter {
                query.isEmpty || $0.caption(russian: russian).range(of: query, options: .caseInsensitive, locale: locale) != nil
            }
            guard let first = choices.first else { return nil }
            let exact = choices.count == 1 && first.caption(russian: russian).caseInsensitiveCompare(query) == .orderedSame
            return Menu(choices: choices, exact: exact ? first : nil, russian: russian, source: self,
                        query: NSRange(location: start, length: end - start))
        }
        return nil
    }

    public func accept(_ choice: Choice, from menu: Menu) -> (draft: Self, caret: Int)? {
        guard menu.choices.contains(choice), menu.source.token == token,
              menu.source.text.utf8.elementsEqual(text.utf8) else { return nil }
        var range = menu.query
        let source = text as NSString
        switch choice {
        case .priorityCommand:
            let value = source.replacingCharacters(in: range, with: "!")
            return (changingText(to: value, replacing: range), range.location + 1)
        case .priority(let priority):
            let marker = source.substring(with: NSRange(location: range.location, length: 1))
            let label = marker + choice.caption(russian: menu.russian)
            let buffer = NSMutableString(string: text)
            if let removal {
                buffer.deleteCharacters(in: removal)
                if removal.location < range.location { range.location -= removal.length }
            }
            buffer.replaceCharacters(in: range, with: label + " ")
            var draft = Self(buffer as String)
            draft.token = Token(priority: priority, range: NSRange(location: range.location, length: label.utf16.count))
            return (draft, range.location + label.utf16.count + 1)
        }
    }
}
