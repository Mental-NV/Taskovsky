import AppKit
import Carbon.HIToolbox
import SwiftUI
import TaskovskySync

/// Offsets in the editor and in the spelling service are UTF-16. Both
/// endpoints of a word count, including the end of a line.
struct WritingWord: Equatable {
    let value: String
    let range: NSRange

    private static let pattern = try! NSRegularExpression(pattern: #"\p{L}[\p{L}\p{M}]*(?:['’][\p{L}\p{M}]+)*"#)

    init?(_ text: String, at offset: Int) {
        let source = text as NSString
        guard (0...source.length).contains(offset) else { return nil }
        let line = source.lineRange(for: NSRange(location: offset, length: 0))
        guard let match = Self.pattern.matches(in: text, range: line).first(where: {
            $0.range.location <= offset && NSMaxRange($0.range) >= offset
        }), Self.aligned(match.range, in: text) else { return nil }
        range = match.range
        value = source.substring(with: range)
    }

    static func aligned(_ range: NSRange, in text: String) -> Bool {
        let source = text as NSString
        guard range.location >= 0, range.location <= source.length, range.length >= 0,
              range.length <= source.length - range.location else { return false }
        return [range.location, NSMaxRange(range)].allSatisfy {
            $0 == source.length || source.rangeOfComposedCharacterSequence(at: $0).location == $0
        }
    }

    func stillPresent(in text: String) -> Bool {
        Self.aligned(range, in: text) && (text as NSString).substring(with: range).utf8.elementsEqual(value.utf8)
    }
}

@MainActor final class AccountWritingActions: NSObject {
    private weak var input: AccountWritingTextView?
    private weak var model: MacAccount?
    private var session: UUID?
    private var generation: String?
    private var ignored = Set<String>()
    private(set) var picker: NSWindow?

    init(_ input: AccountWritingTextView) { self.input = input }

    func bind(_ model: MacAccount) {
        self.model = model
        session = model.workspace?.session
        generation = model.workspace?.state.generation
    }

    private var active: MacAccount? {
        guard let model, let workspace = model.workspace, workspace.session == session,
              workspace.state.generation == generation, let input,
              input.owner?.profile == workspace.profile, input.canFormat else { return nil }
        return model
    }

    private static var inputLanguage: String {
        if let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
           let languages = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages),
           let first = (Unmanaged<NSArray>.fromOpaque(languages).takeUnretainedValue() as? [String])?.first {
            return first.replacingOccurrences(of: "-", with: "_")
        }
        return NSSpellChecker.shared.language()
    }

    // Nil is a correct or unknown word. An empty list is an error for
    // which the dictionary has no guesses. Do not learn or ignore globally.
    static func suggestions(_ word: String, language: String) -> [String]? {
        let checker = NSSpellChecker.shared
        let tag = NSSpellChecker.uniqueSpellDocumentTag()
        defer { checker.closeSpellDocument(withTag: tag) }
        let error = checker.checkSpelling(of: word, startingAt: 0, language: language, wrap: false,
                                          inSpellDocumentWithTag: tag, wordCount: nil)
        guard error.location == 0 else { return nil }
        return checker.guesses(forWordRange: error, in: word, language: language, inSpellDocumentWithTag: tag) ?? []
    }

    var lookup: (String) -> [String]? = { suggestions($0, language: inputLanguage) }

    private struct Correction {
        let word: WritingWord
        let replacement: String?
    }

    func addItems(to menu: NSMenu, offset: Int) {
        guard let input, let settings = active?.navigation else { return }
        let ru = input.russian
        func add(_ name: String, _ id: String, _ action: Selector, to parent: NSMenu) -> NSMenuItem {
            let item = parent.addItem(withTitle: name, action: action, keyEquivalent: "")
            item.target = self
            item.setAccessibilityIdentifier(id)
            return item
        }
        if settings.checksSpelling, let word = WritingWord(input.string, at: offset),
           !ignored.contains(word.value.lowercased()), let options = lookup(word.value) {
            var seen = Set<String>()
            for option in options where seen.insert(option).inserted {
                let item = add(option, "SpellingSuggestion-" + option, #selector(correct(_:)), to: menu)
                item.representedObject = Correction(word: word, replacement: option)
                item.attributedTitle = NSAttributedString(string: option, attributes: [
                    .font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
                ])
                if seen.count == 8 { break }
            }
            if seen.isEmpty {
                menu.addItem(withTitle: ru ? "Нет вариантов исправления" : "No spelling suggestions",
                             action: nil, keyEquivalent: "").isEnabled = false
            }
            let ignore = add(ru ? "Пропустить" : "Ignore Spelling", "IgnoreSpelling", #selector(correct(_:)), to: menu)
            ignore.representedObject = Correction(word: word, replacement: nil)
            menu.addItem(.separator())
        }
        let spelling = menu.addItem(withTitle: ru ? "Правописание" : "Spelling", action: nil, keyEquivalent: "")
        spelling.setAccessibilityIdentifier("EditorSpelling")
        let submenu = NSMenu()
        let name = settings.checksSpelling ? (ru ? "Отключить проверку" : "Turn off spelling check")
                                          : (ru ? "Включить проверку" : "Turn on spelling check")
        _ = add(name, "ToggleEditorSpelling", #selector(toggle), to: submenu)
        spelling.submenu = submenu
        let emoji = add(ru ? "Вставить эмодзи…" : "Insert Emoji…", "InsertEditorEmoji", #selector(pick), to: menu)
        if ListIconCatalog.shared == nil { emoji.action = nil; emoji.isEnabled = false }
        menu.addItem(.separator())
    }

    @objc private func toggle() { active?.toggleEditorSpelling() }

    @objc private func correct(_ sender: NSMenuItem) {
        guard active?.navigation?.checksSpelling == true, let input,
              let change = sender.representedObject as? Correction,
              !ignored.contains(change.word.value.lowercased()), change.word.stillPresent(in: input.string),
              input.window?.makeFirstResponder(input) == true else { return }
        if let replacement = change.replacement {
            input.replaceSource(change.word.range, with: replacement)
        } else {
            ignored.insert(change.word.value.lowercased())
        }
    }

    func close() {
        guard let sheet = picker else { return }
        picker = nil
        sheet.sheetParent?.endSheet(sheet)
    }

    struct Insertion {
        fileprivate let original: String
        fileprivate let selection: NSRange
    }

    func insertion() -> Insertion? {
        guard active != nil, let input, WritingWord.aligned(input.selectedRange(), in: input.string) else { return nil }
        return Insertion(original: input.string, selection: input.selectedRange())
    }

    func finish(_ insertion: Insertion, with glyph: String?) {
        guard let model = active, let input, input.string.utf8.elementsEqual(insertion.original.utf8),
              input.window?.makeFirstResponder(input) == true else { return }
        input.setSelectedRange(insertion.selection)
        guard let glyph, glyph.isEmpty || ListIconCatalog.shared?.icon(glyph) != nil else { return }
        if !glyph.isEmpty { model.rememberEditorEmoji(glyph) }
        input.replaceSource(insertion.selection, with: glyph)
    }

    @objc func pick() {
        guard let input, let window = input.window, picker == nil, window.attachedSheet == nil,
              let settings = active?.navigation, let catalog = ListIconCatalog.shared,
              let insertion = insertion() else { return }
        let sheet = NSWindow()
        sheet.styleMask = [.titled]
        sheet.title = input.russian ? "Вставить эмодзи" : "Insert Emoji"
        let body = WritingEmojiPicker(catalog: catalog, recent: settings.listIcons,
                                      height: min(363, max(172, window.frame.height - 80))) { [weak self, weak sheet] glyph in
            guard let self, let sheet, self.picker === sheet else { return }
            self.close()
            self.finish(insertion, with: glyph)
        }
        sheet.contentViewController = NSHostingController(rootView:
            body.environment(\.locale, Locale(identifier: input.russian ? "ru_RU" : "en_US")))
        picker = sheet
        window.beginSheet(sheet)
    }
}

private struct WritingEmojiPicker: View {
    let catalog: ListIconCatalog
    let recent: [String]
    let height: Double
    let finish: (String?) -> Void
    @State private var preview = ""

    var body: some View {
        AccountListIconPicker(catalog: catalog, recent: recent, selected: preview, apply: { glyph, close in
            if close { finish(glyph) }
            else if let glyph { preview = glyph }
        }, maxHeight: height)
    }
}
