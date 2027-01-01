import AppKit
import SwiftUI
import TaskovskySync

// macOS disables the standard close button on an attached sheet. Route
// its close shortcut and explicit Close through the same draft validation.
private final class WritingWindow: NSWindow {
    override func performClose(_ sender: Any?) {
        if sheetParent != nil, let editor = delegate as? AccountTaskWindow {
            _ = editor.windowShouldClose(self)
        } else { super.performClose(sender) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if sheetParent != nil, event.modifierFlags.intersection([.command, .control, .shift, .option]) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// An auxiliary editor owns its original image and its Undo stack even when
/// the main window changes selection. Only the account owns the replica.
@MainActor @Observable
final class AccountTaskWindow: NSObject, NSWindowDelegate {
    weak var model: MacAccount?
    let session: UUID
    let generation: String
    let board: Bool
    let writing = AccountWriting()
    let window: NSWindow
    private(set) var item: AccountRecord
    private(set) var text: PersonalTaskText
    private(set) var error: String?
    private(set) var changed = false
    private(set) var saving = false
    private var completions: [(Bool) -> Void] = []
    private var placement: Task<Void, Never>?
    private var closed = false

    var dirty: Bool { PersonalTaskText(item) != text }
    var editable: Bool { model?.workspace?.canEditTitle(item) == true && !saving && !closed }

    init(_ model: MacAccount, workspace: AccountWorkspace, item: AccountRecord, board: Bool) {
        self.model = model
        self.board = board
        self.item = item
        session = workspace.session
        generation = workspace.state.generation
        text = PersonalTaskText(item)
        window = WritingWindow(contentRect: .zero, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
        window.title = text.title
        if board {
            // AppKit drops the title bar when attaching to the owner.
            window.contentMinSize = CGSize(width: 320, height: 280)
            window.setContentSize(CGSize(width: 450, height: 368))
        } else {
            window.minSize = CGSize(width: 404, height: 300)
            window.level = .floating
            window.setFrame(CGRect(x: 0, y: 0, width: 406, height: 320), display: false)
        }
        window.center()
        if !board, let saved = model.navigation?.taskFrames?[item.key.id],
           let screen = model.primaryWindow?.screen ?? NSScreen.main,
           let frame = AccountWindow.fitted(saved, screens: NSScreen.screens.map(\.visibleFrame),
                                            fallback: screen.visibleFrame, minimum: window.minSize) {
            window.setFrame(frame, display: false)
        }
        let view = NSHostingView(rootView: AccountWindowDetail(model: model, editor: self))
        view.sizingOptions = []
        window.contentView = view
        window.delegate = self
    }

    func show() {
        if board, let parent = model?.primaryWindow { parent.beginSheet(window) }
        else { activate() }
    }

    func activate() {
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }

    func belongs(to workspace: AccountWorkspace?) -> Bool {
        workspace?.session == session && workspace?.state.generation == generation &&
            workspace?.profile == item.key.profile
    }

    func refresh(_ workspace: AccountWorkspace?) {
        guard belongs(to: workspace), let record = workspace?.state.records[item.key],
              !record.deleted, !record.isTrashed else { finish(); return }
        guard !saving else { return }
        if dirty {
            changed = PersonalTaskText(record) != PersonalTaskText(item) || record.projectID != item.projectID ||
                record.version != item.version
        } else { load(record) }
    }

    private func load(_ record: AccountRecord) {
        item = record
        text = PersonalTaskText(record)
        window.title = text.title
        error = nil
        changed = false
    }

    func edit(_ update: (inout PersonalTaskText) -> Void) {
        guard editable else { return }
        var candidate = text
        update(&candidate)
        guard candidate != text, item.supportsWriting || candidate.content.utf8.elementsEqual(text.content.utf8) else { return }
        text = candidate
        error = nil
        if !dirty && changed { cancel() }
    }

    func cancel() {
        guard !saving, let latest = model?.workspace?.state.records[item.key] else { return }
        load(latest)
    }

    func save(_ completion: @escaping (Bool) -> Void) {
        guard !closed, let model else { completion(false); return }
        guard dirty || saving else { completion(true); return }
        completions.append(completion)
        guard !saving else { return }
        saving = true
        Task {
            do {
                let result = try await model.commitWindow(self, text: text)
                if !closed { load(result) }
            } catch { self.error = MacAccount.describe(error) }
            saving = false
            let callbacks = completions
            completions.removeAll()
            let saved = error == nil && !dirty
            for callback in callbacks { callback(saved) }
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if writing.input?.hasMarkedText() == true { return false }
        if !dirty && !saving && !board { return true }
        save { [weak self] saved in if saved { self?.finish() } }
        return false
    }

    func windowDidMove(_ notification: Notification) { schedulePlacement() }
    func windowDidResize(_ notification: Notification) { schedulePlacement() }

    private func schedulePlacement() {
        guard !board && !closed else { return }
        placement?.cancel()
        placement = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            self?.rememberFrame()
        }
    }

    func rememberFrame() {
        guard !board, !window.styleMask.contains(.fullScreen), !window.isMiniaturized else { return }
        model?.rememberTaskWindow(self, frame: window.frame)
    }

    private func finish() {
        guard !closed else { return }
        if let parent = window.sheetParent { parent.endSheet(window) }
        window.close()
    }

    func windowWillClose(_ notification: Notification) {
        closed = true
        placement?.cancel()
        rememberFrame()
        window.delegate = nil
        model?.forgetTaskWindow(self)
        window.contentView = nil
    }
}

private struct AccountWindowDetail: View {
    @ObservedObject var model: MacAccount
    let editor: AccountTaskWindow
    @Environment(\.locale) private var locale
    @FocusState private var titleFocused: Bool

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let item = editor.item
        let writing = editor.writing
        let page = writing.immersive == item.key
        let enabled = editor.editable && model.operation == nil && !model.adding
        VStack(alignment: .leading, spacing: 8) {
            let title = item.titleFieldLabel(ru: ru)
            TextField(title, text: Binding(get: { editor.text.title }, set: { value in editor.edit { $0.title = value } }))
                .font(.system(size: 19, weight: .semibold)).textFieldStyle(.plain)
                .disabled(!enabled).focused($titleFocused)
                .accessibilityIdentifier("DetachedTitle").accessibilityLabel(title)
                .onSubmit { editor.save { _ in } }
            if let failure = editor.error {
                Text(failure).font(.callout).foregroundStyle(.red).accessibilityIdentifier("DetachedError")
            } else if editor.changed {
                Text(ru ? "Задача изменилась. Правки сохранятся в черновиках." :
                        "This task changed. Your edit will be kept in Parked drafts.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if item.supportsWriting {
                AccountDescriptionField(model: model, item: item, text: editor.text.content,
                                        writing: writing, readOnly: !enabled, detached: editor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onDisappear { writing.close(item.key) }
            } else {
                Label("Read-only Markdown", systemImage: "lock").font(.callout).foregroundStyle(.secondary)
                ScrollView { Text(verbatim: editor.text.content).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading) }
            }
            if writing.visible == item.key && item.supportsWriting {
                AccountFormatBar(writing: writing, key: item.key, ru: ru)
            }
            if !page {
                Divider()
                HStack {
                    if editor.dirty {
                        Button(ru ? "Отмена" : "Cancel") { editor.cancel() }.disabled(editor.saving)
                        Button(ru ? "Сохранить" : "Save") { editor.save { _ in } }
                            .keyboardShortcut(.return, modifiers: .command).disabled(!enabled)
                    } else {
                        Text(verbatim: model.lists?.entries.first { $0.id == item.projectID }?.name ?? "")
                            .lineLimit(1).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    if item.supportsWriting && enabled {
                        AccountFormatButton(writing: writing, key: item.key, ru: ru)
                    }
                    Button(ru ? "Закрыть" : "Close") { editor.window.performClose(nil) }
                }
            }
        }
        .padding(16).frame(maxWidth: page ? 578 : .infinity)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { if editor.board { titleFocused = true } }
        .onExitCommand {
            if page { writing.switchPage(item.key) }
            else if editor.dirty { editor.cancel() }
            else if writing.visible == item.key { writing.close(item.key) }
            else { editor.window.performClose(nil) }
        }
    }
}
