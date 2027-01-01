import AppKit
import SwiftUI
import TaskovskySync

/// Commands belong to the detail in this window, never to the shared field editor.
@MainActor @Observable
final class AccountWriting {
    private(set) var visible: RecordKey?
    private(set) var immersive: RecordKey?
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

struct AccountFormatBar: View {
    let writing: AccountWriting
    let key: RecordKey
    let ru: Bool

    private func listButton(_ action: MarkdownFormat, _ image: String, _ id: String,
                            _ title: String, _ shortcut: String) -> some View {
        Button {
            if writing.input?.owner == key { writing.input?.apply(action) }
        } label: {
            Image(systemName: image).font(.system(size: 14)).frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .accessibilityIdentifier("Format-" + id)
        .accessibilityLabel(title)
        .help(title + " (" + shortcut + ")")
    }

    var body: some View {
        let active = writing.immersive == key
        let name = active ? (ru ? "Выйти из режима погружения" : "Exit immersive writing")
                          : (ru ? "Режим погружения" : "Immersive writing")
        HStack(spacing: 0) {
            Button { writing.switchPage(key) } label: {
                Image(systemName: active ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .accessibilityIdentifier("ImmersiveWriting")
            .accessibilityLabel(name).help(name)
            Divider().frame(height: 18).padding(.horizontal, 5)
            Button { if writing.input?.owner == key { writing.input?.showChoices(slash: false) } } label: {
                Text(verbatim: "H").font(.system(size: 16)).frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .accessibilityLabel(ru ? "Заголовок" : "Heading")
            .accessibilityIdentifier("Format-Heading")
            .help(ru ? "Заголовок" : "Heading")
            Button { if writing.input?.owner == key { writing.input?.apply(.bold) } } label: {
                Image(systemName: "bold").font(.system(size: 15)).frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .accessibilityLabel(ru ? "Полужирный" : "Bold")
            .accessibilityIdentifier("Format-Bold")
            .help(ru ? "Полужирный (⌘B)" : "Bold (⌘B)")
            Divider().frame(height: 18).padding(.horizontal, 5)
            listButton(.checklist, "checkmark.square", "Checklist", ru ? "Список дел" : "Check Item", "⇧⌘S")
            listButton(.bullet, "list.bullet", "Bullet", ru ? "Маркированный список" : "Bulleted List", "⇧⌘8")
            listButton(.numbered, "list.number", "Number", ru ? "Нумерованный список" : "Numbered List", "⇧⌘7")
            Divider().frame(height: 18).padding(.horizontal, 5)
            Button { if writing.input?.owner == key { writing.input?.links.edit() } } label: {
                Image(systemName: "link").frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .accessibilityIdentifier("Format-Link")
            .accessibilityLabel(ru ? "Ссылка" : "Link")
            .help(ru ? "Ссылка (⌘K)" : "Link (⌘K)")
        }
        .buttonStyle(.plain).padding(.horizontal, 5).padding(.vertical, active ? 6 : 2)
        .background(.background, in: RoundedRectangle(cornerRadius: 9))
        .shadow(color: .black.opacity(0.16), radius: 7, y: 2)
        .frame(maxWidth: .infinity)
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
            if flags == [.command, .shift] {
                switch key {
                case "7", "&": apply(.numbered)
                case "8", "*": apply(.bullet)
                case "s", "ы": apply(.checklist)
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
        replaceSource(change.range, with: change.replacement, selecting: change.selection)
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

    func showChoices(slash: Bool) {
        guard canFormat, let window, window.makeFirstResponder(self) else { return }
        let range = selectedRange()
        let anchor = firstRect(forCharacterRange: NSRange(location: range.location, length: 0), actualRange: nil)
        let point = convert(window.convertFromScreen(anchor).origin, from: nil)
        let menu = choices(slash: slash, includeBold: slash)
        menu.popUp(positioning: nil, at: point, in: self)
    }

    private struct Choice {
        let command: MarkdownFormat
        let source: String
        let selection: NSRange
        let slash: Bool
    }

    func choices(slash: Bool, includeBold: Bool) -> NSMenu {
        let menu = NSMenu()
        let selection = selectedRange(), source = string
        func add(_ command: MarkdownFormat, label: String, id: String) {
            let item = NSMenuItem(title: label, action: #selector(choose(_:)), keyEquivalent: "")
            item.target = self
            item.setAccessibilityIdentifier(id)
            item.representedObject = Choice(command: command, source: source, selection: selection, slash: slash)
            menu.addItem(item)
        }
        for level in 1...6 {
            add(.heading(level), label: (russian ? "Заголовок " : "Heading ") + String(level), id: "Format-Heading\(level)")
        }
        if includeBold {
            add(.bullet, label: russian ? "Маркированный список" : "Bulleted List", id: "Format-Bullet")
            add(.numbered, label: russian ? "Нумерованный список" : "Numbered List", id: "Format-Number")
            add(.checklist, label: russian ? "Список дел" : "Check Item", id: "Format-Checklist")
            add(.toggleCheck, label: russian ? "Отметить пункт" : "Toggle Check", id: "Format-ToggleCheck")
            add(.bold, label: russian ? "Полужирный" : "Bold", id: "Format-Bold")
        }
        return menu
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? Choice, canFormat,
              choice.selection == selectedRange(), choice.source.utf8.elementsEqual(string.utf8) else { return }
        apply(choice.command, slash: choice.slash)
    }

    // When the caret leaves a line, suppress just its syntax glyphs.
    // Retain the original character indexes for copy, accessibility and Undo.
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
        if let selection, NSMaxRange(selection) <= source.length {
            let line = source.lineRange(for: selection)
            next.remove(integersIn: line.location..<NSMaxRange(line))
        }
        let difference = next.symmetricDifference(suppressedMarkers)
        suppressedMarkers = next
        guard let start = difference.first, let last = difference.last, start < source.length else { return }
        layoutManager?.invalidateGlyphs(forCharacterRange: NSRange(location: start, length: min(last + 1, source.length) - start),
                                       changeInLength: 0, actualCharacterRange: nil)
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
    private static let styles = try! NSRegularExpression(pattern: #"(?m)^(#{1,6} )[^\r\n]*|\*\*[^*\r\n]+\*\*"#)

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
        for match in Self.styles.matches(in: body, range: range) {
            let heading = match.range(at: 1)
            let size: CGFloat = heading.location == NSNotFound ? 14 : max(14, 20 - CGFloat(heading.length))
            storage.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: size), range: match.range)
            if heading.location != NSNotFound {
                markers.insert(integersIn: heading.location..<NSMaxRange(heading))
                storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: heading)
            } else {
                for offset in [match.range.location, NSMaxRange(match.range) - 2] {
                    markers.insert(integersIn: offset..<(offset + 2))
                    storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor,
                                         range: NSRange(location: offset, length: 2))
                }
            }
        }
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
        storage.endEditing()
        typingAttributes = base
        reveal(selection: window?.firstResponder === self ? selectedRange() : nil)
    }
}
