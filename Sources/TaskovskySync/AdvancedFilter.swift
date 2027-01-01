import Foundation

/// SavedFilterDraft keeps empty slots and unset operators while editing.
/// Only a contiguous, connected run can become a saved query.
public struct AdvancedFilter: Equatable, Sendable {
    public enum Logic: String, Sendable { case all, any }
    public typealias Choice = PersonalFilterRule.Choice

    public indirect enum Expression: Equatable, Sendable {
        case choice(Choice), keyword(String), group(Logic, [Expression]), not(Expression)

        init?(_ value: WireValue) {
            guard value.object?.count == 1 else { return nil }
            if let choice = Choice(value) { self = .choice(choice) }
            else if let word = value["keyword"]?.string { self = .keyword(word) }
            else if let inner = value["not"], let child = Self(inner) { self = .not(child) }
            else {
                guard let key = value.object?.keys.first, let op = Logic(rawValue: key),
                      let list = value[key]?.array, !list.isEmpty else { return nil }
                let children = list.compactMap(Self.init)
                guard list.count == children.count else { return nil }
                self = .group(op, children)
            }
        }

        var wire: WireValue {
            switch self {
            case .choice(let item): item.wire
            case .keyword(let word): .object(["keyword": .string(word)])
            case .group(let op, let terms): .object([op.rawValue: .array(terms.map(\.wire))])
            case .not(let inner): .object(["not": inner.wire])
            }
        }

        public var excluded: Bool { if case .not = self { true } else { false } }
        public var included: Self { if case .not(let term) = self { term } else { self } }
        public var toggled: Self { excluded ? included : .not(self) }

        /// A same-category OR uses the multi-select picker. Other groups
        /// expose their individual children without flattening nested ORs.
        public var selection: [Choice] {
            switch self {
            case .choice(let value): return [value]
            case .group(.any, let terms):
                let values = terms.compactMap { term -> Choice? in
                    guard case .choice(let value) = term else { return nil }
                    return value
                }
                guard values.count == terms.count, let first = values.first,
                      values.allSatisfy({ $0.field == first.field }) else { return [] }
                return values
            default: return []
            }
        }

        public var children: [Self] {
            if case .group(_, let terms) = included, included.selection.isEmpty { return terms }
            return []
        }

        var choices: [Choice] {
            switch self {
            case .choice(let value): [value]
            case .keyword: []
            case .not(let term): term.choices
            case .group(_, let terms): terms.flatMap(\.choices)
            }
        }

        public static func combine(_ terms: [Self], with op: Logic = .any) -> Self? {
            terms.count > 1 ? .group(op, terms) : terms.first
        }

        fileprivate func replacing(_ path: ArraySlice<Int>, with term: Self?) -> Self? {
            guard let index = path.first else { return term }
            guard case .group(let op, var terms) = included, terms.indices.contains(index) else { return self }
            if let replacement = terms[index].replacing(path.dropFirst(), with: term) { terms[index] = replacement }
            else { terms.remove(at: index) }
            guard let result = Self.combine(terms, with: op) else { return nil }
            return excluded ? .not(result) : result
        }

        func matches(choice: (Choice) -> Bool, keyword: (String) -> Bool) -> Bool {
            switch self {
            case .choice(let value): choice(value)
            case .keyword(let word): keyword(word)
            case .not(let term): !term.matches(choice: choice, keyword: keyword)
            case .group(.all, let terms): terms.allSatisfy { $0.matches(choice: choice, keyword: keyword) }
            case .group(.any, let terms): terms.contains { $0.matches(choice: choice, keyword: keyword) }
            }
        }
    }

    public private(set) var cards: [Expression?]
    public private(set) var operators: [Logic?]

    public init(terms: [Expression] = [], match: Logic = .all) {
        cards = terms
        operators = Array(repeating: match, count: max(0, terms.count - 1))
        while cards.count < 2 { add() }
    }

    public mutating func add() {
        guard cards.count < 3 else { return }
        if !cards.isEmpty { operators.append(nil) }
        cards.append(nil)
    }

    public mutating func connect(_ op: Logic?, before index: Int) {
        guard index > 0, cards.indices.contains(index) else { return }
        operators[index - 1] = op
    }

    public mutating func replace(_ index: Int, path: [Int] = [], with term: Expression?) {
        guard cards.indices.contains(index) else { return }
        let next = path.isEmpty ? term : cards[index]?.replacing(path[...], with: term)
        if let next { cards[index] = next }
        else {
            cards.remove(at: index)
            operators.remove(at: max(0, index - 1))
            if cards.count < 2 { add() }
        }
    }

    var query: (match: Logic, terms: [Expression])? {
        let active = cards.indices.filter { cards[$0] != nil }
        guard let first = active.first, let head = cards[first],
              active.count == operators.compactMap({ $0 }).count + 1 else { return nil }
        var terms = [head], match = Logic.all
        for (offset, index) in active.dropFirst().enumerated() {
            guard index == active[offset] + 1, let op = operators[index - 1], let term = cards[index] else { return nil }
            // Operators associate left to right. Keep earlier terms together
            // every time the operator changes, including in reloaded filters.
            if offset > 0, op != match { terms = [.group(match, terms)] }
            match = op
            terms.append(term)
        }
        return (match, terms)
    }

    var expression: Expression? {
        guard issue == nil, let query else { return nil }
        return .group(query.match, query.terms)
    }

    public enum Issue: Equatable { case incomplete, limit, keyword }
    public var issue: Issue? {
        guard let query else { return .incomplete }
        var count = 0
        func validate(_ term: Expression, depth: Int) -> Issue? {
            count += 1
            guard count <= 32, depth <= 6 else { return .limit }
            switch term {
            case .choice: return nil
            case .keyword(let text):
                return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.utf16.count > 256 ? .keyword : nil
            case .not(let child): return validate(child, depth: depth + 1)
            case .group(_, let terms):
                guard !terms.isEmpty else { return .incomplete }
                for child in terms {
                    if let error = validate(child, depth: depth + 1) { return error }
                }
                return nil
            }
        }
        for term in query.terms {
            if let error = validate(term, depth: 1) { return error }
        }
        return nil
    }
}
