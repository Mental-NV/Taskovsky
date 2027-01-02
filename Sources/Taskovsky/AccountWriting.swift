import AppKit
import SwiftUI
import TaskovskySync

/// Commands belong to the detail in this window, never to the shared field editor.
@MainActor @Observable
final class AccountWriting {
    private(set) var visible: RecordKey?
    private(set) var immersive: RecordKey?
    var activeStyles: Set<MarkdownFormat> = []
    @ObservationIgnored weak var input: AccountWritingTextView?

    func toggle(_ key: RecordKey) {
        guard let input, input.owner == key, input.isEditable, !input.hasMarkedText() else { return }
        if visible == key { close(key) } else { visible = key }
        input.window?.makeFirstResponder(input)
    }

    func switchPage(_ key: RecordKey) {
        guard visible == key, let input, input.owner == key, !input.hasMarkedText(),
              immersive == key || input.canFormat else { return }
        immersive = immersive == key ? nil : key
        input.window?.makeFirstResponder(input)
    }

    func close(_ key: RecordKey) {
        if immersive == key { immersive = nil }
        if visible == key { visible = nil }
    }
}

struct AccountFormatButton: View {
    let writing: AccountWriting
    let key: RecordKey
    let ru: Bool

    var body: some View {
        Button { writing.toggle(key) } label: {
            Text(verbatim: "A").font(.system(size: 15)).underline().frame(width: 26, height: 24)
                .background(writing.visible == key ? Color.primary.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("DetailFormat")
        .accessibilityLabel(ru ? "Формат" : "Format")
        .accessibilityAddTraits(writing.visible == key ? .isSelected : [])
        .help(ru ? "Формат" : "Format")
    }
}

private struct WritingStyle {
    let format: MarkdownFormat
    let id: String
    let image: String
    let name: String
    let translation: String
    let shortcut: String

    var identifier: String { "Format-" + id }
    func label(_ russian: Bool) -> String { russian ? translation : name }

    static let all = [
        WritingStyle(format: .bold, id: "Bold", image: "bold", name: "Bold", translation: "Полужирный", shortcut: "⌘B"),
        WritingStyle(format: .italic, id: "Italic", image: "italic", name: "Italic", translation: "Курсив", shortcut: "⌘I"),
        WritingStyle(format: .underline, id: "Underline", image: "underline", name: "Underline", translation: "Подчёркнутый", shortcut: "⌘U"),
        WritingStyle(format: .strike, id: "Strikethrough", image: "strikethrough", name: "Strikethrough", translation: "Зачёркнутый", shortcut: "⇧⌘X"),
        WritingStyle(format: .highlight, id: "Highlight", image: "highlighter", name: "Highlight", translation: "Выделение", shortcut: "⇧⌘Y"),
        WritingStyle(format: .code, id: "Code", image: "chevron.left.forwardslash.chevron.right", name: "Code", translation: "Код", shortcut: "⌥⌘`"),
        WritingStyle(format: .quote, id: "Quote", image: "quote.opening", name: "Quote", translation: "Цитата", shortcut: "⇧⌘U"),
        WritingStyle(format: .codeBlock, id: "Codeblock", image: "curlybraces.square", name: "Code Block", translation: "Блок кода", shortcut: ""),
        WritingStyle(format: .horizontalLine, id: "Horizontalline", image: "rectangle.split.1x2", name: "Horizontal Line", translation: "Горизонтальная линия", shortcut: "")
    ]
}

struct AccountFormatBar: View {
    let writing: AccountWriting
    let key: RecordKey
    let ru: Bool

    private func listButton(_ action: MarkdownFormat, _ image: String, _ id: String,
                            _ title: String, _ shortcut: String, width: CGFloat) -> some View {
        Button {
            if writing.input?.owner == key { writing.input?.apply(action) }
        } label: {
            Image(systemName: image).font(.system(size: 14)).frame(width: width, height: 28).contentShape(Rectangle())
                .accessibilityHidden(true)
        }
        .accessibilityIdentifier("Format-" + id)
        .accessibilityLabel(title)
        // The checkmark symbol describes the command, not the current paragraph.
        .accessibilityRemoveTraits(.isSelected)
        .help(title + " (" + shortcut + ")")
    }

    @ViewBuilder private func style(_ action: MarkdownFormat, width: CGFloat) -> some View {
        if let tool = WritingStyle.all.first(where: { $0.format == action }) {
            let selected = writing.activeStyles.contains(action)
            Button {
                if writing.input?.owner == key { writing.input?.apply(action) }
            } label: {
                Group {
                    if action == .horizontalLine {
                        Canvas { context, size in
                            for y: CGFloat in [2, 7, 12] {
                                var path = Path()
                                path.move(to: CGPoint(x: 0, y: y))
                                path.addLine(to: CGPoint(x: size.width, y: y))
                                context.stroke(path, with: .foreground,
                                               style: StrokeStyle(lineWidth: 1.25, dash: y == 7 ? [] : [2, 2]))
                            }
                        }.frame(width: 14, height: 14)
                    } else {
                        Image(systemName: tool.image).font(.system(size: 14))
                    }
                }
                    .overlay(alignment: .bottom) {
                        if action == .highlight {
                            Capsule().fill(Color.yellow).frame(width: 11, height: 2).offset(y: 2)
                        }
                    }
                    .frame(width: 22, height: 22)
                    .background(selected ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 5))
                    .frame(width: width, height: 28).contentShape(Rectangle())
            }
            .accessibilityLabel(tool.label(ru))
            .accessibilityIdentifier(tool.identifier)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help(tool.label(ru) + (tool.shortcut.isEmpty ? "" : " (" + tool.shortcut + ")"))
        }
    }

    private var separator: some View { Divider().frame(height: 16).padding(.horizontal, 4) }

    private func strip(available: CGFloat) -> some View {
        let active = writing.immersive == key
        let name = active ? (ru ? "Выйти из режима погружения" : "Exit immersive writing")
                          : (ru ? "Режим погружения" : "Immersive writing")
        let wide = available >= 466
        let expanded = available >= 382
        let middle = available >= 318
        let count: CGFloat = wide ? 15 : expanded ? 13 : middle ? 10 : 9
        let width = min(28, max(22, floor((available - (expanded ? 46 : 37)) / count)))
        return HStack(spacing: 0) {
            Button { writing.switchPage(key) } label: {
                Image(systemName: active ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .frame(width: width, height: 28).contentShape(Rectangle())
            }
            .accessibilityIdentifier("ImmersiveWriting")
            .accessibilityLabel(name).help(name)
            separator
            Button { if writing.input?.owner == key { writing.input?.showChoices(slash: false) } } label: {
                Text(verbatim: "H").font(.system(size: 16)).frame(width: width, height: 28).contentShape(Rectangle())
            }
            .accessibilityLabel(ru ? "Заголовок" : "Heading")
            .accessibilityIdentifier("Format-Heading")
            .help(ru ? "Заголовок" : "Heading")
            style(.bold, width: width)
            style(.highlight, width: width)
            separator
            listButton(.checklist, "checkmark.square", "Checklist", ru ? "Список дел" : "Check Item", "⇧⌘S", width: width)
            listButton(.bullet, "list.bullet", "Bullet", ru ? "Маркированный список" : "Bulleted List", "⇧⌘8", width: width)
            listButton(.numbered, "list.number", "Number", ru ? "Нумерованный список" : "Numbered List", "⇧⌘7", width: width)
            separator
            if middle { style(.italic, width: width) }
            if expanded {
                style(.underline, width: width)
                style(.strike, width: width)
                if wide { style(.horizontalLine, width: width) }
                separator
            }
            Button { if writing.input?.owner == key { writing.input?.links.edit() } } label: {
                Image(systemName: "link").frame(width: width, height: 28).contentShape(Rectangle())
            }
            .accessibilityIdentifier("Format-Link")
            .accessibilityLabel(ru ? "Ссылка" : "Link")
            .help(ru ? "Ссылка (⌘K)" : "Link (⌘K)")
            if expanded { style(.code, width: width) }
            if wide {
                style(.quote, width: width)
                style(.codeBlock, width: width)
            } else {
                Button {
                    if writing.input?.owner == key {
                        var overflow: Set<MarkdownFormat> = [.quote, .codeBlock, .horizontalLine]
                        if !expanded { overflow.formUnion([.underline, .strike, .code]) }
                        if !middle { overflow.insert(.italic) }
                        writing.input?.showChoices(slash: false, overflow: overflow)
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: width, height: 28).contentShape(Rectangle())
                }
                .accessibilityIdentifier("MoreWritingStyles")
                .accessibilityLabel(ru ? "Ещё" : "More")
                .help(ru ? "Другие стили" : "More styles")
            }
        }
        .buttonStyle(.plain).padding(.horizontal, 5).padding(.vertical, active ? 6 : 2)
        .background(.background, in: RoundedRectangle(cornerRadius: 9))
        .shadow(color: .black.opacity(0.16), radius: 7, y: 2)
    }

    var body: some View {
        GeometryReader { bounds in
            strip(available: bounds.size.width).frame(maxWidth: .infinity)
        }
        .frame(height: writing.immersive == key ? 40 : 32)
        .onAppear {
            // The first keystroke also swaps the date controls for Save and
            // Cancel. Reassert body focus once the new button strip is mounted.
            guard let input = writing.input, input.owner == key, input.isEditable,
                  !input.hasMarkedText() else { return }
            input.window?.makeFirstResponder(input)
        }
    }
}

/// NSTextView is a leaf to assistive technologies. Expose visible checkboxes
/// alongside the editable text without inserting attachments into the document.
final class AccountWritingScrollView: NSScrollView {
    override func accessibilityChildren() -> [Any]? {
        let children = super.accessibilityChildren() ?? []
        guard let input = documentView as? AccountWritingTextView else { return children }
        return children + input.checkButtons
    }
}

/// Keep the native source input, composition session and UndoManager. Only
/// keyboard entry can trigger slash commands. Paste, sync and replay cannot.
final class AccountWritingTextView: NSTextView, NSLayoutManagerDelegate {
    weak var writing: AccountWriting?
    private var inline: [MarkdownInline] = []
    var owner: RecordKey?
    var russian = false
    var writingPage = false {
        didSet {
            guard oldValue != writingPage else { return }
            refreshStyle()
            restoreCaret()
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = frame.width != newSize.width
        super.setFrameSize(newSize)
        if changed && window?.firstResponder === self { restoreCaret() }
    }

    // Wait for SwiftUI to lay out the new page and TextKit to rewrap it.
    // Never steal focus back after a second navigation.
    private func restoreCaret() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window, window.firstResponder === self, !hasMarkedText() else { return }
            scrollRangeToVisible(selectedRange())
        }
    }
    var permitted: () -> Bool = { false }

    lazy var links = AccountLinkControls(self)
    lazy var actions = AccountWritingActions(self)

    var canFormat: Bool {
        isEditable && !hasMarkedText() && selectedRanges.count == 1 && permitted()
    }

    override func paste(_ sender: Any?) {
        _ = readSelection(from: .general, type: .string)
    }

    override func pasteAsPlainText(_ sender: Any?) { paste(sender) }

    override func readSelection(from pasteboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard isEditable, !hasMarkedText(), type == .string, pasteboard.types?.contains(.string) == true,
              let plain = pasteboard.string(forType: .string) else { return false }
        breakUndoCoalescing()
        insertText(plain, replacementRange: selectedRange())
        breakUndoCoalescing()
        return true
    }

    override func keyDown(with event: NSEvent) {
        if openWritingMenu(event) || links.handle(event) { return }
        let old = string
        let slash = event.characters == "/" && canFormat
        let start = selectedRange().location
        super.keyDown(with: event)
        if slash, selectedRange() == NSRange(location: start + 1, length: 0),
           MarkdownFormat.acceptsSlash(in: string, at: start) {
            showChoices(slash: true)
        } else if !old.utf8.elementsEqual(string.utf8) {
            links.refreshSuggestions()
        } else if selectedRange().location != start {
            links.dismissSuggestions()
        }
    }

    override func mouseDown(with event: NSEvent) {
        links.dismissSuggestions()
        if event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command {
            let point = convert(event.locationInWindow, from: nil)
            if links.follow(at: characterIndexForInsertion(at: point)) { return }
        }
        super.mouseDown(with: event)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            links.close()
            actions.close()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func doCommand(by selector: Selector) {
        let name = NSStringFromSelector(selector)
        guard !hasMarkedText(), !suppressedMarkers.isEmpty,
              name.hasPrefix("move") || name.hasPrefix("delete") else {
            super.doCommand(by: selector)
            return
        }
        // TextKit extends a selection across a newline when the next line
        // starts with null glyphs. Resolve movement and deletion against the
        // source, then lay out the newly active line.
        reveal(selection: NSRange(location: 0, length: (string as NSString).length))
        super.doCommand(by: selector)
        reveal(selection: selectedRange())
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if openWritingMenu(event) { return true }
        if window?.firstResponder === self, canFormat, let key = event.charactersIgnoringModifiers?.lowercased() {
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if flags == .command && (key == "k" || key == "л") { links.edit(); return true }
            if flags == .command && (key == "b" || key == "и") { apply(.bold); return true }
            if flags == .command && (key == "i" || key == "ш") { apply(.italic); return true }
            if flags == .command && (key == "u" || key == "г") { apply(.underline); return true }
            if flags == [.command, .option] && (key == "`" || key == "ё" || event.keyCode == 50) {
                apply(.code)
                return true
            }
            if flags == [.command, .shift] {
                switch key {
                case "x", "ч": apply(.strike)
                case "y", "н": apply(.highlight)
                case "7", "&": apply(.numbered)
                case "8", "*": apply(.bullet)
                case "s", "ы": apply(.checklist)
                case "u", "г": apply(.quote)
                default: return super.performKeyEquivalent(with: event)
                }
                return true
            }
            if flags == [.command, .shift, .option] && (key == "d" || key == "в") {
                apply(.toggleCheck)
                return true
            }
            if flags == [.command, .option], let level = Int(key), (1...6).contains(level) {
                apply(.heading(level))
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    func apply(_ command: MarkdownFormat, slash: Bool = false) {
        guard canFormat, let window, window.makeFirstResponder(self),
              let change = command.edit(string, selection: selectedRange(), removingSlash: slash) else { return }
        perform(change)
    }

    func perform(_ change: MarkdownFormat.Edit) {
        // AppKit replays an insertion with a collapsed caret. Record the two
        // selections on either side of its edit so the last callback in each
        // direction runs after the original string has been restored.
        let history = undoManager
        history?.beginUndoGrouping()
        defer { history?.endUndoGrouping() }
        rememberSelection(selectedRange(), onRedo: false)
        replaceSource(change.range, with: change.replacement, selecting: change.selection)
        rememberSelection(change.selection, onRedo: true)
    }

    private func rememberSelection(_ range: NSRange, onRedo: Bool) {
        undoManager?.registerUndo(withTarget: self) { editor in
            editor.rememberSelection(range, onRedo: onRedo)
            guard editor.undoManager?.isRedoing == onRedo, NSMaxRange(range) <= editor.string.utf16.count else { return }
            editor.setSelectedRange(range)
            editor.scrollRangeToVisible(range)
        }
    }

    func replaceSource(_ range: NSRange, with text: String, selecting selection: NSRange? = nil) {
        breakUndoCoalescing()
        insertText(text, replacementRange: range)
        breakUndoCoalescing()
        let result = selection ?? NSRange(location: range.location + text.utf16.count, length: 0)
        setSelectedRange(result)
        scrollRangeToVisible(result)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard canFormat else {
            let menu = super.menu(for: event)
            if let menu { links.addItems(to: menu) }
            return menu
        }
        let pointer = event.type == .rightMouseDown || event.type == .leftMouseDown
        let offset = pointer ? characterIndexForInsertion(at: convert(event.locationInWindow, from: nil))
                             : selectedRange().location
        return writingMenu(at: offset)
    }

    private func openWritingMenu(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard (flags == .shift && event.keyCode == 109) || (flags == .control && event.keyCode == 36),
              let window, window.firstResponder === self, canFormat else { return false }
        let offset = selectedRange().location
        let anchor = firstRect(forCharacterRange: NSRange(location: offset, length: 0), actualRange: nil)
        let point = convert(window.convertFromScreen(anchor).origin, from: nil)
        writingMenu(at: offset).popUp(positioning: nil, at: point, in: self)
        return true
    }

    func writingMenu(at offset: Int) -> NSMenu {
        links.dismissSuggestions()
        let menu = NSMenu()
        guard canFormat else { return menu }
        actions.addItems(to: menu, offset: offset)
        // Keep editing commands on this source. The default text menu can
        // learn words system-wide or bypass the profile's spelling preference.
        func add(_ name: String, _ action: Selector, _ key: String) {
            menu.addItem(withTitle: name, action: action, keyEquivalent: key).target = self
        }
        add(russian ? "Вырезать" : "Cut", #selector(cut(_:)), "x")
        add(russian ? "Скопировать" : "Copy", #selector(copy(_:)), "c")
        add(russian ? "Вставить" : "Paste", #selector(paste(_:)), "v")
        add(russian ? "Выбрать всё" : "Select All", #selector(selectAll(_:)), "a")
        links.addItems(to: menu)
        let title = russian ? "Формат" : "Format"
        let format = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        format.submenu = choices(slash: false, includeBold: true)
        menu.addItem(.separator())
        menu.addItem(format)
        return menu
    }

    func showChoices(slash: Bool, overflow: Set<MarkdownFormat>? = nil) {
        guard canFormat, let window, window.makeFirstResponder(self) else { return }
        let range = selectedRange()
        let anchor = firstRect(forCharacterRange: NSRange(location: range.location, length: 0), actualRange: nil)
        let point = convert(window.convertFromScreen(anchor).origin, from: nil)
        let menu = choices(slash: slash, includeBold: slash, overflow: overflow)
        menu.popUp(positioning: nil, at: point, in: self)
    }

    private struct Choice {
        let command: MarkdownFormat?
        let source: String
        let selection: NSRange
        let slash: Bool
    }

    func choices(slash: Bool, includeBold: Bool, overflow: Set<MarkdownFormat>? = nil) -> NSMenu {
        let menu = NSMenu()
        let selection = selectedRange(), source = string
        func add(_ command: MarkdownFormat?, label: String, id: String) {
            let item = NSMenuItem(title: label, action: #selector(choose(_:)), keyEquivalent: "")
            item.target = self
            item.setAccessibilityIdentifier(id)
            item.representedObject = Choice(command: command, source: source, selection: selection, slash: slash)
            menu.addItem(item)
        }
        if let overflow {
            for style in WritingStyle.all where overflow.contains(style.format) {
                add(style.format, label: style.label(russian), id: style.identifier)
            }
            return menu
        }
        for level in 1...6 {
            add(.heading(level), label: (russian ? "Заголовок " : "Heading ") + String(level), id: "Format-Heading\(level)")
        }
        if includeBold {
            add(.bullet, label: russian ? "Маркированный список" : "Bulleted List", id: "Format-Bullet")
            add(.numbered, label: russian ? "Нумерованный список" : "Numbered List", id: "Format-Number")
            add(.checklist, label: russian ? "Список дел" : "Check Item", id: "Format-Checklist")
            add(.toggleCheck, label: russian ? "Отметить пункт" : "Toggle Check", id: "Format-ToggleCheck")
            for style in WritingStyle.all {
                add(style.format, label: style.label(russian), id: style.identifier)
            }
            add(nil, label: russian ? "Ссылка" : "Link", id: "Format-Link")
        }
        return menu
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? Choice, canFormat,
              choice.selection == selectedRange(), choice.source.utf8.elementsEqual(string.utf8) else { return }
        if let command = choice.command { apply(command, slash: choice.slash) }
        else { links.presentLink(slash: choice.slash) }
    }

    // When the caret leaves a line, suppress just its syntax glyphs.
    // Retain the original character indexes for copy, accessibility and Undo.
    private var blocks = [MarkdownBlock]()
    private var markers = IndexSet()
    private var bullets = IndexSet()
    private var suppressedMarkers = IndexSet()

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { reveal(selection: selectedRange()) }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted { links.dismissSuggestions(); reveal(selection: nil) }
        return accepted
    }

    func reveal(selection: NSRange?) {
        var next = markers
        let source = string as NSString
        if writing?.input === self, let writing {
            var active = Set(inline.compactMap { span -> MarkdownFormat? in
                guard let selection, selection.location >= span.range.location,
                      NSMaxRange(selection) <= NSMaxRange(span.range),
                      selection.length > 0 || selection.location < NSMaxRange(span.range) else { return nil }
                return span.format
            })
            if let selection, blocks.contains(where: {
                $0.kind == .quote && selection.location >= $0.range.location && NSMaxRange(selection) <= NSMaxRange($0.range)
            }) { active.insert(.quote) }
            if active != writing.activeStyles {
                writing.activeStyles = active
                // A solid selection otherwise completely covers the highlight.
                let selectionColor = NSColor.selectedTextBackgroundColor
                selectedTextAttributes[.backgroundColor] = active.contains(.highlight)
                    ? selectionColor.blended(withFraction: 0.35, of: .systemYellow) ?? selectionColor : selectionColor
            }
        }
        if let selection, NSMaxRange(selection) <= source.length {
            let line = source.lineRange(for: selection)
            next.remove(integersIn: line.location..<NSMaxRange(line))
        }
        let difference = next.symmetricDifference(suppressedMarkers)
        suppressedMarkers = next
        guard let start = difference.first, let last = difference.last, start < source.length else { return }
        let range = NSRange(location: start, length: min(last + 1, source.length) - start)
        layoutManager?.invalidateGlyphs(forCharacterRange: range, changeInLength: 0, actualCharacterRange: nil)
        layoutManager?.invalidateLayout(forCharacterRange: range, actualCharacterRange: nil)
        layoutManager?.invalidateDisplay(forCharacterRange: range)
    }

    func layoutManager(_ manager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
                       properties: UnsafePointer<NSLayoutManager.GlyphProperty>,
                       characterIndexes indexes: UnsafePointer<Int>, font: NSFont, forGlyphRange range: NSRange) -> Int {
        guard !suppressedMarkers.isEmpty || !bullets.isEmpty else { return 0 }
        var shaped = Array(UnsafeBufferPointer(start: glyphs, count: range.length))
        if !bullets.isEmpty {
            var symbol: UniChar = 0x2022, bullet: CGGlyph = 0
            if CTFontGetGlyphsForCharacters(font as CTFont, &symbol, &bullet, 1) {
                for i in shaped.indices where bullets.contains(indexes[i]) { shaped[i] = bullet }
            }
        }
        var flags = Array(UnsafeBufferPointer(start: properties, count: range.length))
        for i in flags.indices where suppressedMarkers.contains(indexes[i]) { flags[i].insert(.null) }
        manager.setGlyphs(shaped, properties: flags, characterIndexes: indexes, font: font, forGlyphRange: range)
        return range.length
    }

    private var listItems: [MarkdownListItem] = []
    private var controls: [Int: NSButton] = [:]
    fileprivate var checkButtons: [NSButton] { controls.values.sorted { $0.tag < $1.tag } }
    private weak var observedClip: NSClipView?

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        if let observedClip {
            NotificationCenter.default.removeObserver(self, name: NSView.boundsDidChangeNotification, object: observedClip)
        }
        observedClip = enclosingScrollView?.contentView
        if let observedClip {
            observedClip.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(scrollChanged),
                                                   name: NSView.boundsDidChangeNotification, object: observedClip)
        }
    }

    @objc private func scrollChanged() { needsLayout = true }

    override func layout() {
        super.layout()
        layoutMarkers()
        links.positionSuggestions()
    }

    // The string is always plain Markdown. Only the currently visible markers
    // need views, even in a long note. Keep a control tied to its source line.
    private func layoutMarkers() {
        guard !listItems.isEmpty || !controls.isEmpty, let manager = layoutManager, let container = textContainer,
              !hasMarkedText() else { return }
        let origin = textContainerOrigin
        let rect = visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = manager.glyphRange(forBoundingRect: rect, in: container)
        let visible = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var unused = Set(controls.keys)
        let body = string as NSString
        for item in listItems where NSIntersectionRange(item.marker, visible).length > 0 {
            guard NSMaxRange(item.body) <= body.length else { continue }
            let offset = item.marker.location
            let range = manager.glyphRange(forCharacterRange: item.marker, actualCharacterRange: nil)
            let box = manager.boundingRect(forGlyphRange: range, in: container)
            let button: NSButton
            if let existing = controls[offset] {
                button = existing
                unused.remove(offset)
            } else {
                button = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggleItem(_:)))
                button.controlSize = .small
                button.tag = offset
                button.setAccessibilityIdentifier("MarkdownCheck-\(offset)")
                addSubview(button)
                button.setAccessibilityParent(enclosingScrollView)
                controls[offset] = button
            }
            guard case .check(let checked) = item.kind else { continue }
            button.state = checked ? .on : .off
            button.isEnabled = isEditable
            let line = body.substring(with: item.body)
            let title = russian ? "Отметить пункт" : "Toggle checklist item"
            button.setAccessibilityLabel(line.isEmpty ? title : title + ", " + line)
            button.frame = NSRect(x: origin.x + box.minX, y: round(origin.y + box.midY - 9), width: 18, height: 18)
        }
        for key in unused { controls.removeValue(forKey: key)?.removeFromSuperview() }
    }

    @objc private func toggleItem(_ sender: NSButton) {
        guard controls[sender.tag] === sender,
              let item = listItems.first(where: { $0.marker.location == sender.tag }),
              case .check(let previous) = item.kind else { return }
        sender.state = previous ? .on : .off
        guard canFormat, let window, window.makeFirstResponder(self),
              let change = item.toggle(in: string, selection: selectedRange()) else { return }
        perform(change)
    }

    // Styling never changes source length or creates a formatting payload.
    // Use UTF-16 in both the backing store and the layout so that selecting a
    // styled word, copying it and undoing still refer to the same characters.
    private static let headings = try! NSRegularExpression(pattern: #"(?m)^(#{1,6} )[^\r\n]*"#)

    private func render(_ span: MarkdownInline, in storage: NSTextStorage) {
        let characters = NSRange(location: NSMaxRange(span.opening),
                                 length: span.closing.location - NSMaxRange(span.opening))
        switch span.format {
        case .italic, .bold:
            let trait: NSFontTraitMask = span.format == .italic ? .italicFontMask : .boldFontMask
            storage.enumerateAttribute(.font, in: span.range) { value, range, _ in
                guard let font = value as? NSFont else { return }
                let styled = NSFontManager.shared.convert(font, toHaveTrait: trait)
                storage.addAttribute(.font, value: styled, range: range)
            }
        case .underline:
            storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: span.range)
        case .strike:
            storage.addAttributes([.strikethroughStyle: NSUnderlineStyle.single.rawValue,
                                   .foregroundColor: NSColor.secondaryLabelColor], range: span.range)
        case .highlight:
            storage.addAttribute(.backgroundColor, value: NSColor.systemYellow.withAlphaComponent(0.38), range: characters)
        case .code:
            storage.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: 13, weight: .regular),
                                   .backgroundColor: NSColor.labelColor.withAlphaComponent(0.08)], range: characters)
        default: return
        }
        for mark in [span.opening, span.closing] {
            markers.insert(integersIn: mark.location..<NSMaxRange(mark))
            storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: mark)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let length = textStorage?.length ?? 0
        for block in blocks where NSMaxRange(block.range) <= length {
            drawBlock(block, dirty: dirtyRect, hidden: suppressedMarkers.contains(block.opening.location))
        }
        super.draw(dirtyRect)
    }

    func refreshStyle() {
        guard !hasMarkedText(), let storage = textStorage else { return }
        let body = string
        let range = NSRange(location: 0, length: storage.length)
        var base: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor.labelColor]
        if writingPage {
            let style = NSMutableParagraphStyle()
            style.minimumLineHeight = 22
            base[.paragraphStyle] = style
        }
        markers = IndexSet()
        bullets = IndexSet()
        storage.beginEditing()
        storage.setAttributes(base, range: range)
        blocks = MarkdownBlock.blocks(in: body)
        var literal = IndexSet()
        for block in blocks {
            if block.kind == .code { literal.insert(integersIn: block.range.location..<NSMaxRange(block.range)) }
            for mark in [block.opening, block.closing].compactMap({ $0 }) {
                markers.insert(integersIn: mark.location..<NSMaxRange(mark))
            }
            styleBlock(block, in: storage)
        }
        for match in Self.headings.matches(in: body, range: range) where !literal.contains(match.range.location) {
            let heading = match.range(at: 1)
            let size = max(14, 20 - CGFloat(heading.length))
            storage.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: size), range: match.range)
            markers.insert(integersIn: heading.location..<NSMaxRange(heading))
            storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: heading)
        }
        inline = MarkdownInline.spans(in: body)
        for span in inline { render(span, in: storage) }
        for link in MarkdownLink.spans(in: body) {
            storage.addAttribute(.foregroundColor, value: NSColor.linkColor, range: link.range)
            markers.insert(link.range.location)
            markers.insert(integersIn: NSMaxRange(link.labelRange)..<NSMaxRange(link.range))
        }
        let items = MarkdownListItem.items(in: body)
        listItems = items.filter {
            if case .check = $0.kind { return true }
            return false
        }
        for item in items {
            switch item.kind {
            case .number: break
            case .bullet:
                // Preserve both source positions. A bullet glyph replaces
                // only the marker, never the character in the document.
                bullets.insert(item.marker.location)
            case .check(let checked):
                storage.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: 5.5, weight: .regular),
                                       .foregroundColor: NSColor.clear], range: item.marker)
                if checked {
                    storage.addAttributes([.strikethroughStyle: NSUnderlineStyle.single.rawValue,
                                           .foregroundColor: NSColor.secondaryLabelColor], range: item.body)
                }
            }
        }
        needsLayout = true
        needsDisplay = true
        storage.endEditing()
        typingAttributes = base
        reveal(selection: window?.firstResponder === self ? selectedRange() : nil)
    }
}
