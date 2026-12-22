import Foundation

public enum CapturePriority: Int64, CaseIterable, Codable, Sendable {
    case high = 5, medium = 3, low = 1, none = 0
}

/// A token is an explicit choice over a span of literal text. Offsets use
/// UTF-16 so selections and replacements agree with the platform editors.
public struct CaptureDraft: Equatable, Sendable {
    public enum Choice: Hashable, Sendable {
        case dateCommand, priorityCommand, listCommand, tagsCommand
        case reference(CaptureReference)
        case createTag(String)
        case date(CaptureDayChoice, AccountDay)
        case priority(CapturePriority)

        public func caption(russian: Bool) -> String {
            if case .date(_, let day) = self {
                return day.caption(russian: russian, format: russian ? "d MMMM" : "MMMM d") + "  " + label(russian: russian)
            }
            return label(russian: russian)
        }

        fileprivate func label(russian: Bool) -> String {
            switch self {
            case .reference(let value): value.name
            case .createTag(let name): russian ? "Создать тег «" + name + "»" : "Create tag “" + name + "”"
            case .listCommand: russian ? "Список" : "List"
            case .tagsCommand: russian ? "Метки" : "Tags"
            case .dateCommand: russian ? "Дата" : "Date"
            case .date(let choice, let day): choice.label(day, russian: russian)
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
        let choice: Choice
        var range: NSRange

        var reference: CaptureReference? {
            if case .reference(let value) = choice { return value }
            return nil
        }
        var priority: CapturePriority? {
            if case .priority(let value) = choice { return value }
            return nil
        }
        var day: AccountDay? {
            if case .date(_, let value) = choice { return value }
            return nil
        }
    }

    public let text: String
    private var tokens = [Token]()
    public private(set) var ignoresDefaultDay = false
    public private(set) var excludedTags = Set<RecordKey>()
    public private(set) var chosenPriority: CapturePriority?
    public private(set) var chosenList: CaptureReference?
    public var alarm: Bool?
    public var repetition: PersonalTaskRepeat?
    private var toolbarTags = [CaptureReference]()
    private var pickedDay: AccountDay?
    private var retainedDay: AccountDay?
    private var dateToken: Token? { tokens.first { $0.day != nil } }
    public var references: [CaptureReference] { tokens.compactMap { $0.reference } + toolbarTags }

    public func selectedTags(in workspace: AccountWorkspace, context: CaptureReference? = nil) -> [CaptureReference] {
        let explicit = references.filter { $0.isTag }
        let included = Set(explicit.map { $0.key })
        let inherited = context.map { [$0] } ?? workspace.inheritedTags
        return inherited.filter { !excludedTags.contains($0.key) && !included.contains($0.key) } + explicit
    }

    public func togglingTag(_ tag: CaptureReference, in workspace: AccountWorkspace, context: CaptureReference? = nil) -> Self {
        guard tag.isTag, tag.key.profile == workspace.profile, tag.generation == workspace.state.generation else { return self }
        var next = self
        if selectedTags(in: workspace, context: context).contains(where: { $0.key == tag.key }) {
            next = removingReference(tag.key)
            next.toolbarTags.removeAll { $0.key == tag.key }
            next.excludedTags.insert(tag.key)
        } else {
            next.excludedTags.remove(tag.key)
            next.toolbarTags.append(tag)
        }
        return next
    }
    public var effectivePriority: CapturePriority? { priority ?? chosenPriority }
    public var destinations: [CaptureReference] {
        let values = references
        guard let chosenList, !values.contains(where: { !$0.isTag }) else { return values }
        return values + [chosenList]
    }

    public func selectingList(_ target: CaptureReference) -> Self {
        guard !target.isTag else { return self }
        var next = references.first(where: { !$0.isTag }).map { removingReference($0.key) } ?? self
        next.chosenList = target
        return next
    }

    public func selectingPriority(_ priority: CapturePriority) -> Self {
        var next = removingPriority()
        next.chosenPriority = priority
        return next
    }

    public var referenceRanges: [NSRange] { tokens.compactMap { $0.reference == nil ? nil : $0.range } }
    public var priority: CapturePriority? { tokens.compactMap { $0.priority }.first }
    public var priorityRange: NSRange? { tokens.first { $0.priority != nil }?.range }
    public var dateRange: NSRange? { dateToken?.range }
    public var day: AccountDay? { dateToken?.day ?? retainedDay ?? pickedDay }

    public init(_ text: String = "") { self.text = text }

    private func removal(_ token: Token) -> NSRange {
        var range = token.range
        let source = text as NSString
        if NSMaxRange(range) < source.length, source.character(at: NSMaxRange(range)) == 32 { range.length += 1 }
        return range
    }

    public var title: String {
        let literal = NSMutableString(string: text)
        for token in tokens.reversed() { literal.deleteCharacters(in: removal(token)) }
        return (literal as String).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func removing(_ range: NSRange) -> Self {
        changingText(to: (text as NSString).replacingCharacters(in: range, with: ""), replacing: range)
    }

    public func removingPriority() -> Self {
        guard let token = tokens.first(where: { $0.priority != nil }) else { return self }
        return removing(removal(token))
    }

    public func removingReference(_ key: RecordKey) -> Self {
        guard let token = tokens.first(where: { $0.reference?.key == key }) else { return self }
        return removing(removal(token))
    }

    public func settingDay(_ day: AccountDay?) -> Self {
        var next = dateToken.map { removing(removal($0)) } ?? self
        next.retainedDay = nil
        next.pickedDay = day
        next.ignoresDefaultDay = day == nil
        if day == nil {
            next.alarm = false
            next.repetition = nil
        }
        return next
    }

    /// Title Undo restores the literal marker. A previously selected date
    /// stays effective until explicitly cleared or the title is emptied.
    public func restoringAfterUndo(of current: Self) -> Self {
        var next = self
        next.retainedDay = dateToken == nil && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? current.dateToken?.day ?? current.retainedDay : nil
        return next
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
        next.pickedDay = pickedDay
        next.ignoresDefaultDay = ignoresDefaultDay
        next.excludedTags = excludedTags
        next.toolbarTags = toolbarTags
        next.chosenList = chosenList
        next.chosenPriority = chosenPriority
        next.alarm = alarm
        if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { next.retainedDay = retainedDay }
        guard !tokens.isEmpty else { return next }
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
        for var accepted in tokens {
            let range = accepted.range
            if NSMaxRange(change) <= range.location {
                accepted.range.location += new.count - old.count
            } else if change.location < NSMaxRange(range) { continue }
            let updated = accepted.range
            guard updated.location >= 0, NSMaxRange(updated) <= new.count,
                  new[updated.location..<NSMaxRange(updated)].elementsEqual(old[range.location..<NSMaxRange(range)]),
                  next.boundary(updated.location - 1), next.boundary(NSMaxRange(updated)) else { continue }
            next.tokens.append(accepted)
        }
        return next
    }

    public func menu(selection: NSRange, schema: Int64, russian: Bool,
                     today: AccountDay = CaptureMoment().today, workspace: AccountWorkspace? = nil,
                     allowNewTag: Bool = true, noteDestination: Bool = false) -> Menu? {
        let end = selection.location
        let source = text as NSString
        guard selection.length == 0, end > 0, end <= source.length else { return nil }
        for start in stride(from: end - 1, through: 0, by: -1) {
            let marker = source.character(at: start)
            let commands: [Choice]
            let tags = marker == 35 || marker == 0xff03
            switch marker {
            case 47, 0x3001: // / or 、
                guard schema == 3 else { return nil }
                var options: [Choice] = [.dateCommand]
                if !(references.first { !$0.isTag }?.isNoteList ?? chosenList?.isNoteList ?? noteDestination) { options.append(.priorityCommand) }
                if workspace != nil { options += [.listCommand, .tagsCommand] }
                commands = options
            case 94, 126, 35, 0xff03: // ^ or ~, # or ＃
                guard boundary(start - 1) else { continue }
                guard let workspace, !tags || schema >= 2 else { return nil }
                let targets = workspace.captureReferences(kind: tags ? "tag" : "project", russian: russian)
                let selected = Set(references.map { $0.key })
                commands = targets.filter { !$0.isTag || !selected.contains($0.key) }.map(Choice.reference)
            case 42: // *
                let last = AccountDay(ordinal: AccountDay.last)
                commands = [.date(.today, today), .date(.tomorrow, today.adding(days: 1) ?? last),
                            .date(.week, today.adding(days: 7) ?? last), .date(.month, today.nextMonth)]
            case 33, 0xff01: // ! or ！
                commands = CapturePriority.allCases.map(Choice.priority)
            default: continue
            }
            guard boundary(start - 1) else { continue }
            if tokens.contains(where: { NSLocationInRange(start, $0.range) }) { return nil }
            let query = source.substring(with: NSRange(location: start + 1, length: end - start - 1))
            let locale = Locale(identifier: russian ? "ru_RU" : "en_US")
            var choices = commands.filter {
                query.isEmpty || $0.caption(russian: russian).range(of: query, options: .caseInsensitive, locale: locale) != nil
            }
            if tags, allowNewTag, schema == 3, workspace?.state.paused == false, CaptureReference.validNewTag(query),
               !choices.contains(where: { $0.caption(russian: russian).caseInsensitiveCompare(query) == .orderedSame }),
               !references.contains(where: { $0.isTag && $0.name.caseInsensitiveCompare(query) == .orderedSame }) {
                choices.append(.createTag(query))
            }
            guard let first = choices.first else { return nil }
            let exact = choices.count == 1 && first.caption(russian: russian).caseInsensitiveCompare(query) == .orderedSame
            return Menu(choices: choices, exact: exact ? first : nil, russian: russian, source: self,
                        query: NSRange(location: start, length: end - start))
        }
        return nil
    }

    public func accept(_ choice: Choice, from menu: Menu, created: CaptureReference? = nil) -> (draft: Self, caret: Int)? {
        guard menu.choices.contains(choice), menu.source == self,
              menu.source.text.utf8.elementsEqual(text.utf8) else { return nil }
        var range = menu.query
        let source = text as NSString
        let resolved: Choice
        let previous: Token?
        switch choice {
        case .priorityCommand, .dateCommand, .listCommand, .tagsCommand:
            let command = choice == .dateCommand ? "*" : choice == .priorityCommand ? "!" : choice == .listCommand ? "~" : "#"
            let value = source.replacingCharacters(in: range, with: command)
            return (changingText(to: value, replacing: range), range.location + 1)
        case .createTag(let name):
            guard let created, created.isTag, created.name.caseInsensitiveCompare(name) == .orderedSame,
                  !references.contains(where: { $0.key == created.key }) else { return nil }
            resolved = .reference(created)
            previous = nil
        case .reference(let target):
            resolved = choice
            previous = target.isTag ? nil : tokens.first { $0.reference?.isTag == false }
        case .priority:
            resolved = choice
            previous = tokens.first { $0.priority != nil }
        case .date:
            resolved = choice
            previous = dateToken
        }
        let marker = source.substring(with: NSRange(location: range.location, length: 1))
        let label = marker + resolved.label(russian: menu.russian)
        var draft = self
        if let previous {
            let old = removal(previous)
            draft = removing(old)
            if old.location < range.location { range.location -= old.length }
        }
        let value = (draft.text as NSString).replacingCharacters(in: range, with: label + " ")
        draft = draft.changingText(to: value, replacing: range)
        if case .date = resolved { draft.retainedDay = nil }
        let span = NSRange(location: range.location, length: label.utf16.count)
        draft.tokens.append(Token(choice: resolved, range: span))
        draft.tokens.sort { $0.range.location < $1.range.location }
        return (draft, NSMaxRange(span) + 1)
    }
}
