import AppKit
import SwiftUI
import TaskovskySync

/// All transient controls belong to the description in one account window.
/// Never dispatch through a global first responder or the system URL opener.
@MainActor final class AccountLinkControls: NSObject, NSPopoverDelegate {
    private weak var input: AccountWritingTextView?
    private weak var model: MacAccount?
    private var session: UUID?
    private var generation: String?
    private(set) var form: NSPopover?
    private var picker: NSWindow?
    private var editor: AccountSearchEditor?
    private var pending: MarkdownLink.Draft?
    private var panel: NSPanel?
    private var query: MarkdownLink.Query?
    private(set) var matches = [AccountSearch.Hit]()
    private(set) var selected = 0

    init(_ input: AccountWritingTextView) { self.input = input }

    func bind(_ model: MacAccount) {
        self.model = model
        session = model.workspace?.session
        generation = model.workspace?.state.generation
    }

    private var workspace: AccountWorkspace? {
        guard let owner = model?.workspace, owner.session == session, owner.state.generation == generation,
              input?.owner?.profile == owner.profile else { return nil }
        return owner
    }

    func validate() {
        guard form != nil || picker != nil || panel != nil else { return }
        guard let workspace, input?.canFormat == true else { close(); return }
        if let editor { editor.refresh(AccountSearch(workspace), teamFilters: workspace.supportsTeamFilters) }
        if panel != nil {
            guard let query, let input, let current = MarkdownLink.Query(input.string, selection: input.selectedRange()),
                  current.literal.utf8.elementsEqual(query.literal.utf8), current.range == query.range else {
                dismissSuggestions()
                return
            }
            let fresh = AccountSearch(workspace).taskLinkSuggestions(query.words)
            if fresh.map(\.id) != matches.map(\.id) || fresh.map(\.record.title) != matches.map(\.record.title) {
                dismissSuggestions()
            }
        }
    }

    func close() {
        dismissSuggestions()
        pending = nil
        form?.close()
        form = nil
        if let picker { picker.sheetParent?.endSheet(picker) }
        picker = nil
        editor = nil
    }

    func addItems(to menu: NSMenu) {
        guard let input, let workspace else { return }
        let ru = input.russian
        let selection = input.selectedRange()
        func add(_ name: String, _ id: String, _ action: Selector) -> NSMenuItem {
            let item = menu.addItem(withTitle: name, action: action, keyEquivalent: "")
            item.target = self
            item.setAccessibilityIdentifier(id)
            return item
        }
        menu.addItem(.separator())
        if input.canFormat {
            let editing = MarkdownLink.Draft(input.string, selection: selection)?.link != nil
            let title = editing ? (ru ? "Изменить ссылку…" : "Edit Link…") : (ru ? "Вставить ссылку…" : "Insert Link…")
            let edit = add(title, "EditWebLink", #selector(edit))
            edit.keyEquivalent = "k"
            _ = add(ru ? "Вставить ссылку на задачу…" : "Insert Task Link…", "InsertTaskLink", #selector(pick))
        }
        let open = add(ru ? "Открыть ссылку на задачу" : "Open Task Link", "OpenTaskLink", #selector(openLink(_:)))
        let address = MarkdownLink.address(in: input.string, at: selection.location)
            ?? MarkdownLink.address(in: input.string, at: selection.location - 1)
        if let address, workspace.taskLinkID(address) != nil {
            open.representedObject = address
        } else {
            open.action = nil
            open.isEnabled = false
        }
    }

    @objc private func openLink(_ sender: NSMenuItem) {
        guard let address = sender.representedObject as? String, let input else { return }
        let start = input.selectedRange().location
        guard MarkdownLink.address(in: input.string, at: start) == address ||
                MarkdownLink.address(in: input.string, at: start - 1) == address else { return }
        follow(address)
    }

    func follow(at offset: Int) -> Bool {
        guard let input, let address = MarkdownLink.address(in: input.string, at: offset),
              workspace?.taskLinkID(address) != nil else { return false }
        follow(address)
        return true
    }

    private func follow(_ address: String) {
        guard let input, !input.hasMarkedText(), let source = input.owner, let workspace else { return }
        model?.followTaskLink(address, from: source, session: workspace.session, russian: input.russian)
    }

    private func begin() -> MarkdownLink.Draft? {
        dismissSuggestions()
        guard pending == nil, workspace != nil, let input, input.canFormat,
              let draft = MarkdownLink.Draft(input.string, selection: input.selectedRange()) else { return nil }
        pending = draft
        return draft
    }

    private func finish(_ change: MarkdownFormat.Edit?) {
        guard let draft = pending else { return }
        close()
        guard let input, workspace != nil, input.canFormat,
              input.string.utf8.elementsEqual(draft.original.utf8),
              input.window?.makeFirstResponder(input) == true else { return }
        if let change { input.perform(change) }
        else { input.setSelectedRange(draft.selection) }
    }

    @objc func edit() {
        guard let input, let window = input.window, let draft = begin() else { return }
        let popup = NSPopover()
        popup.behavior = .transient
        popup.delegate = self
        popup.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let body = AccountLinkForm(draft: draft, ru: input.russian) { [weak self] change in
            self?.finish(change)
        }
        popup.contentViewController = NSHostingController(rootView: body)
        form = popup
        let anchor = input.firstRect(forCharacterRange: draft.selection, actualRange: nil)
        popup.show(relativeTo: input.convert(window.convertFromScreen(anchor), from: nil), of: input, preferredEdge: .maxY)
    }

    func popoverDidClose(_ notification: Notification) {
        guard let popup = notification.object as? NSPopover, popup === form else { return }
        form = nil
        finish(nil)
    }

    @objc func pick() {
        guard let model, let owner = workspace, let input, let window = input.window,
              window.attachedSheet == nil, let draft = begin() else { return }
        let search = AccountSearchEditor(query: "", filters: .init(), owner: owner)
        let body = AccountSearchSheet(model: model, editor: search,
                                      width: min(558, max(360, window.frame.width - 20)),
                                      height: min(458, max(310, window.frame.height - 68))) { [weak self] hit in
            guard let self, self.editor === search else { return }
            guard let hit, search.matches.contains(where: { $0.id == hit.id }),
                  let replacement = self.workspace?.taskLink(for: hit.id) else { self.finish(nil); return }
            model.rememberLinkSearch(search.query)
            self.finish(MarkdownLink.replacing(draft.selection, with: replacement))
        }
        let sheet = NSWindow(contentViewController: NSHostingController(rootView:
            body.environment(\.locale, Locale(identifier: input.russian ? "ru_RU" : "en_US"))))
        sheet.title = input.russian ? "Вставить ссылку на задачу" : "Insert Task Link"
        sheet.styleMask = [.titled]
        picker = sheet
        editor = search
        window.beginSheet(sheet)
    }

    func dismissSuggestions() {
        if let panel {
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
        panel = nil
        query = nil
        matches = []
        selected = 0
    }

    func refreshSuggestions() {
        dismissSuggestions()
        guard let input, input.canFormat, let window = input.window, window.firstResponder === input,
              let query = MarkdownLink.Query(input.string, selection: input.selectedRange()),
              let owner = workspace else { return }
        matches = AccountSearch(owner).taskLinkSuggestions(query.words)
        guard !matches.isEmpty else { return }
        self.query = query
        let popup = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 210, height: min(7, matches.count) * 34 + 8),
                            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        popup.isOpaque = false
        popup.backgroundColor = .clear
        popup.hasShadow = true
        popup.hidesOnDeactivate = true
        popup.becomesKeyOnlyIfNeeded = true
        popup.animationBehavior = .none
        panel = popup
        renderSuggestions()
        positionSuggestions()
        if panel != nil { window.addChildWindow(popup, ordered: .above) }
    }

    func positionSuggestions() {
        guard let panel, let input, let window = input.window, let screen = window.screen else { return }
        let caret = input.firstRect(forCharacterRange: input.selectedRange(), actualRange: nil)
        guard input.visibleRect.intersects(input.convert(window.convertFromScreen(caret), from: nil).insetBy(dx: -1, dy: -1))
        else { dismissSuggestions(); return }
        let screenRect = screen.visibleFrame
        let x = min(max(screenRect.minX, caret.minX), screenRect.maxX - panel.frame.width)
        let below = caret.minY - panel.frame.height - 4
        let y = below >= screenRect.minY ? below : caret.maxY + 4
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func renderSuggestions() {
        guard let panel else { return }
        let list = AccountLinkChoices(matches: matches, selected: selected, ru: input?.russian == true) { [weak self] key in
            self?.accept(key)
        }
        panel.contentView = NSHostingView(rootView: list.frame(width: panel.frame.width, height: panel.frame.height))
    }

    func handle(_ event: NSEvent) -> Bool {
        guard panel != nil, !matches.isEmpty, input?.hasMarkedText() == false,
              event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty else { return false }
        switch event.keyCode {
        case 125, 126:
            let step = event.keyCode == 125 ? 1 : matches.count - 1
            selected = (selected + step) % matches.count
            renderSuggestions()
        case 36, 76: accept(matches[selected].id)
        case 53: dismissSuggestions()
        default: return false
        }
        return true
    }

    func accept(_ key: RecordKey) {
        defer { dismissSuggestions() }
        guard let input, input.canFormat, input.window?.firstResponder === input,
              matches.contains(where: { $0.id == key }), let query, let owner = workspace,
              let replacement = owner.taskLink(for: key),
              let edit = query.accepting(replacement, in: input.string, selection: input.selectedRange()) else { return }
        input.perform(edit)
    }
}

private struct AccountLinkChoices: View {
    let matches: [AccountSearch.Hit]
    let selected: Int
    let ru: Bool
    let choose: (RecordKey) -> Void
    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(matches) { hit in
                        let active = matches[selected].id == hit.id
                        Button { choose(hit.id) } label: {
                            Text(verbatim: hit.record.title ?? "").lineLimit(1).padding(.horizontal, 8)
                                .frame(maxWidth: .infinity, alignment: .leading).frame(height: 34)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).focusable(false)
                        .background(active ? Color.primary.opacity(0.09) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .accessibilityIdentifier("TaskLinkMatch-" + hit.id.searchID).id(hit.id)
                    }
                }
            }
            .onAppear { reader.scrollTo(matches[selected].id) }
        }
        .padding(4).background(.background, in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .contain).accessibilityIdentifier("TaskLinkMatches")
        .accessibilityLabel(ru ? "Ссылки на задачи" : "Task link suggestions")
    }
}

private struct AccountLinkForm: View {
    let draft: MarkdownLink.Draft
    let ru: Bool
    let finish: (MarkdownFormat.Edit?) -> Void
    @State private var name: String
    @State private var address: String
    @State private var invalid = false
    private enum Field { case name, url }
    @FocusState private var field: Field?

    init(draft: MarkdownLink.Draft, ru: Bool, finish: @escaping (MarkdownFormat.Edit?) -> Void) {
        self.draft = draft
        self.ru = ru
        self.finish = finish
        _name = State(initialValue: draft.label)
        _address = State(initialValue: draft.link?.address ?? "")
    }

    private func save() {
        guard let result = draft.edit(in: draft.original, label: name, address: address) else {
            invalid = true
            field = .url
            return
        }
        finish(result)
    }

    var body: some View {
        VStack(spacing: 11) {
            Text(draft.link == nil ? (ru ? "Добавить ссылку" : "Add Link") : (ru ? "Изменить ссылку" : "Edit Link"))
                .font(.headline)
            TextField(ru ? "Текст ссылки" : "Link Name", text: $name)
                .focused($field, equals: .name).accessibilityIdentifier("LinkLabel")
            TextField(ru ? "Адрес ссылки" : "Link URL", text: $address)
                .focused($field, equals: .url).accessibilityIdentifier("LinkUrl")
            if invalid {
                Text(ru ? "Введите корректный адрес сайта или электронной почты." : "Enter a valid web or email URL.")
                    .foregroundStyle(.red).font(.callout).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("LinkError")
            }
            HStack {
                if draft.link != nil {
                    Button(ru ? "Удалить ссылку" : "Remove Link") {
                        finish(draft.edit(in: draft.original, label: name, address: nil))
                    }.accessibilityIdentifier("RemoveLink")
                }
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { finish(nil) }.keyboardShortcut(.cancelAction)
                Button("OK", action: save).keyboardShortcut(.defaultAction)
            }
        }
        .textFieldStyle(.roundedBorder).padding(16).frame(width: draft.link == nil ? 286 : 332)
        .onAppear { field = draft.link != nil || name.isEmpty ? .name : .url }
        .onSubmit(save)
    }
}
