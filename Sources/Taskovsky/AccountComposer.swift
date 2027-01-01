import AppKit
import SwiftUI
import TaskovskySync

/// Escape hides the same panel. Only Cancel, a successful submit, replacing
/// the list owner or leaving the session discard its editing state.
@MainActor final class AccountComposer: NSObject, ObservableObject, NSWindowDelegate, NSTextViewDelegate {
    enum Source { case list, global }
    static var russian: Bool { Locale.current.language.languageCode?.identifier == "ru" }
    private weak var model: MacAccount?
    let session: UUID
    let source: Source
    let initialProject: String
    let editor = AccountCaptureEditor()
    @Published var draft = CaptureDraft() {
        didSet {
            if error != nil { error = nil }
            if draft.destinations != oldValue.destinations { window?.title = captureTitle }
        }
    }
    @Published private(set) var destination: CaptureReference { didSet { window?.title = captureTitle } }
    @Published private(set) var priority: CapturePriority?
    @Published private(set) var expanded = false
    @Published var descriptionText = "" { didSet { if error != nil { error = nil } } }
    @Published var error: String?
    @Published var saving = false
    private(set) var window: NSPanel?
    weak var bodyInput: NSTextView?

    init(model: MacAccount, session: UUID, source: Source, destination: CaptureReference) {
        self.model = model
        self.session = session
        self.source = source
        initialProject = destination.key.id
        self.destination = destination
        super.init()
        editor.composer = self
    }

    func belongs(to workspace: AccountWorkspace) -> Bool {
        session == workspace.session && workspace.state.generation == destination.generation
            && workspace.profile == destination.key.profile && workspace.state.schema == 3
    }

    private var captureTitle: String {
        AccountCaptureField.addLabel(note: selectedList.isNoteList, russian: Self.russian)
    }

    var selectedList: CaptureReference { draft.references.first { !$0.isTag } ?? destination }
    var selectedTags: [CaptureReference] {
        guard let workspace = model?.workspace else { return [] }
        return draft.selectedTags(in: workspace)
    }
    var references: [CaptureReference] { [selectedList] + draft.references.filter { $0.isTag } }

    func chooseList(_ next: CaptureReference) {
        destination = next
        if let prior = draft.references.first(where: { !$0.isTag }) { editor.applyToolbar(draft.removingReference(prior.key)) }
        else { editor.focusTitle() }
    }

    func choosePriority(_ next: CapturePriority) {
        priority = next
        editor.applyToolbar(draft.removingPriority())
    }

    func toggleTag(_ tag: CaptureReference) {
        guard let workspace = model?.workspace else { return }
        editor.applyToolbar(draft.togglingTag(tag, in: workspace))
    }

    private var width: CGFloat = 600
    var height: CGFloat {
        132 + (expanded ? 108 : 0) + (editor.menu.map { CGFloat(min($0.choices.count, 5) * 34 + 16) } ?? 0)
    }

    func present() {
        guard let model, !saving else { return }
        let owner = source == .list ? model.primaryWindow : nil
        let area = owner?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        if window == nil {
            width = min(640, max(364, (owner?.frame.width ?? area.width) - 32))
            let panel = CapturePanel(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                                     styleMask: [.titled, .closable], backing: .buffered, defer: false)
            panel.composer = self
            panel.isReleasedWhenClosed = false
            panel.delegate = self
            panel.hidesOnDeactivate = false
            panel.isFloatingPanel = source == .global
            panel.title = captureTitle
            panel.identifier = NSUserInterfaceItemIdentifier(source == .list ? "WorkspaceCapture" : "GlobalCapture")
            let host = NSHostingView(rootView: AccountCaptureForm(model: model, composer: self, editor: editor))
            host.sizingOptions = []
            panel.contentView = host
            window = panel
            var frame = panel.frame
            let center = owner?.frame ?? area
            frame.origin = NSPoint(x: center.midX - frame.width / 2, y: center.midY - frame.height / 2)
            panel.setFrame(panel.constrainFrameRect(frame, to: owner?.screen ?? NSScreen.main), display: false)
        }
        guard let window else { return }
        if let owner, window.parent !== owner { owner.addChildWindow(window, ordered: .above) }
        if !NSApp.isActive { NSApp.activate() }
        window.makeKeyAndOrderFront(nil)
        if let sheet = window.attachedSheet { sheet.makeKey(); return }
        resize()
        window.contentView?.layoutSubtreeIfNeeded()
        editor.focusTitle()
        focusWhenReady(presenting: true)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        focusWhenReady()
    }

    private func focusWhenReady(presenting: Bool = false) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window, window.isVisible, window.attachedSheet == nil else { return }
            // A dismissing sheet or menu can restore the workspace after
            // the action. Only reclaim it for the original presentation.
            if presenting, !window.isKeyWindow, NSApp.isActive,
               NSApp.keyWindow === self.model?.primaryWindow || NSApp.keyWindow == nil {
                window.makeKeyAndOrderFront(nil)
            }
            guard !(window.firstResponder is NSTextView) else { return }
            window.contentView?.layoutSubtreeIfNeeded()
            self.editor.focusTitle()
        }
    }

    func resize() {
        guard let window else { return }
        var frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: width, height: height))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(window.constrainFrameRect(frame, to: window.screen), display: true)
    }

    func focusBody() {
        guard let window, window.isVisible, !saving else { return }
        expanded = true
        resize()
        // Tab must hand off before the next keystroke, even when expanding
        // for the first time. The editor remains mounted while collapsed.
        window.contentView?.layoutSubtreeIfNeeded()
        guard let bodyInput else { return }
        bodyInput.enclosingScrollView?.isHidden = false
        window.makeFirstResponder(bodyInput)
        let end = NSRange(location: bodyInput.string.utf16.count, length: 0)
        bodyInput.setSelectedRange(end)
        bodyInput.scrollRangeToVisible(end)
    }

    func dismiss() {
        guard !saving, let window else { return }
        window.makeFirstResponder(nil)
        window.parent?.removeChildWindow(window)
        window.orderOut(nil)
        if descriptionText.isEmpty { expanded = false }
        if source == .list { model?.primaryWindow?.makeKey() }
    }

    func cancel() { model?.discardCapture(self) }

    func close() {
        guard let window else { return }
        window.parent?.removeChildWindow(window)
        window.delegate = nil
        window.orderOut(nil)
        window.contentView = nil
        window.close()
        self.window = nil
        editor.reset()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        cancel()
        return false
    }

    func submit(another: Bool = false) {
        guard !saving, !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard descriptionText.unicodeScalars.count <= 32768, !descriptionText.utf8.contains(0) else {
            error = Self.russian ? "Описание должно содержать до 32 768 символов." : "Use up to 32,768 characters in the description."
            return
        }
        model?.submitCapture(self, another: another)
    }

    func textDidChange(_ notification: Notification) {
        guard let text = notification.object as? NSTextView, text === bodyInput else { return }
        descriptionText = text.string
    }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        switch selector {
        case #selector(NSResponder.insertBacktab(_:)), #selector(NSResponder.insertTab(_:)):
            editor.focusTitle()
        case #selector(NSResponder.cancelOperation(_:)): dismiss()
        default: return false
        }
        return true
    }
}

private final class CapturePanel: NSPanel {
    weak var composer: AccountComposer?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .control, .option])
        if let composer, attachedSheet == nil, (firstResponder as? NSTextView)?.hasMarkedText() != true {
            if (event.keyCode == 36 || event.keyCode == 76), flags == .command || flags == [.command, .shift] {
                composer.submit(another: flags.contains(.shift))
                return true
            }
            if flags == .command, event.characters?.lowercased() == "d" || event.charactersIgnoringModifiers?.lowercased() == "d" {
                return composer.editor.openDate()
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        if composer?.editor.cancel() != true { super.cancelOperation(sender) }
    }
}

private struct CaptureDescription: NSViewRepresentable {
    let composer: AccountComposer
    let expanded: Bool
    @Environment(\.isEnabled) private var enabled

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let input = scroll.documentView as? NSTextView else { return scroll }
        input.isRichText = false
        input.isAutomaticQuoteSubstitutionEnabled = false
        input.isAutomaticDashSubstitutionEnabled = false
        input.isAutomaticTextReplacementEnabled = false
        input.isAutomaticLinkDetectionEnabled = false
        input.font = .systemFont(ofSize: 14)
        input.drawsBackground = false
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        input.allowsUndo = true
        input.setAccessibilityIdentifier("CaptureBody")
        input.setAccessibilityLabel(AccountComposer.russian ? "Описание" : "Description")
        input.string = composer.descriptionText
        input.delegate = composer
        composer.bodyInput = input
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        scroll.isHidden = !expanded
        (scroll.documentView as? NSTextView)?.isEditable = enabled
    }
}

struct AccountCaptureForm: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var composer: AccountComposer
    @ObservedObject var editor: AccountCaptureEditor
    private let ru = AccountComposer.russian

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AccountCaptureField(model: model, editor: editor, composer: composer).frame(height: 30)
            if let menu = editor.menu {
                AccountCaptureSuggestions(menu: menu, selected: editor.selected,
                    priority: composer.draft.priority ?? composer.priority ?? model.workspace?.defaultPriority ?? .none,
                    choose: editor.accept)
                    .frame(maxWidth: 350)
            }
            ZStack(alignment: .topLeading) {
                CaptureDescription(composer: composer, expanded: composer.expanded)
                if composer.expanded && composer.descriptionText.isEmpty {
                    Text(ru ? "Описание" : "Description").foregroundStyle(.tertiary).padding(.leading, 5)
                        .allowsHitTesting(false).accessibilityIdentifier("BodyHint")
                }
            }
            .frame(height: composer.expanded ? 102 : 0)
            .accessibilityHidden(!composer.expanded)
            if let error = composer.error {
                Text(error).font(.callout).foregroundStyle(.red).lineLimit(2)
                    .accessibilityIdentifier("CaptureError")
            } else if !composer.expanded {
                Button(ru ? "Описание" : "Description", action: composer.focusBody)
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityIdentifier("ExpandDescription")
            }
            Spacer(minLength: 0)
            if let workspace = model.workspace {
                actions(workspace)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Color(nsColor: .windowBackgroundColor))
        .disabled(composer.saving || model.workspace?.state.paused != false)
        .onChange(of: editor.menu?.choices.count) { _, _ in composer.resize() }
        .onExitCommand { _ = editor.cancel() }
    }

    private func actions(_ workspace: AccountWorkspace) -> some View {
        let priority = composer.draft.priority ?? composer.priority ?? workspace.defaultPriority
        let destination = composer.selectedList
        return HStack(spacing: 8) {
            CaptureDateButton(editor: editor, day: workspace.captureDay(composer.draft, today: editor.today()),
                              firstWeekday: workspace.firstWeekday)
            if editor.allowsRepeat {
                Button(action: editor.openRepeat) {
                    Image(systemName: "repeat").frame(width: 20, height: 24)
                        .foregroundStyle(editor.repetition == nil ? Color.secondary : Color.accentColor)
                }
                .buttonStyle(.plain).accessibilityIdentifier("GlobalRepeat")
                .accessibilityLabel(ru ? "Повтор" : "Repeat")
                .help(editor.repetition?.label(ru: ru) ?? (ru ? "Повтор…" : "Repeat…"))
            }
            if !destination.isNoteList {
                Menu {
                    ForEach(CapturePriority.allCases, id: \.self) { value in
                        Button { composer.choosePriority(value) } label: {
                            Label(CaptureDraft.Choice.priority(value).caption(russian: ru),
                                  systemImage: priority == value ? "checkmark" : "flag")
                        }
                    }
                } label: {
                    Image(systemName: "flag").frame(width: 22, height: 24)
                }
                .overlay {
                    if priority != .none {
                        Image(systemName: "flag.fill").foregroundStyle(priority.flagColor)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(ru ? "Приоритет" : "Priority")
                .accessibilityValue(CaptureDraft.Choice.priority(priority).caption(russian: ru))
                .accessibilityIdentifier("GlobalPriority")
                .fixedSize()
            }
            Menu {
                ForEach(workspace.captureTags, id: \.key) { tag in
                    Button { composer.toggleTag(tag) } label: {
                        Label(tag.name, systemImage: composer.selectedTags.contains { $0.key == tag.key } ? "checkmark" : "tag")
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "tag")
                    if !composer.selectedTags.isEmpty { Text(String(composer.selectedTags.count)) }
                }.frame(minWidth: 22, minHeight: 24)
            }
            .fixedSize().accessibilityLabel(ru ? "Метки" : "Tags").accessibilityIdentifier("GlobalTags")
            Menu {
                ForEach(workspace.captureLists(russian: ru), id: \.key) { list in
                    Button { composer.chooseList(list) } label: {
                        Label(list.name, systemImage: list.key == destination.key ? "checkmark" : "list.bullet")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "list.bullet")
                    Text(destination.name).font(.callout).lineLimit(1).truncationMode(.tail)
                }.frame(minHeight: 24)
            }
            .help(destination.name).accessibilityLabel(destination.name).accessibilityIdentifier("Destination")
            Spacer(minLength: 0)
            Button(ru ? "Отмена" : "Cancel", action: composer.cancel).accessibilityIdentifier("Discard")
            Button(ru ? "Добавить" : "Add") { composer.submit() }
                .buttonStyle(.borderedProminent).accessibilityIdentifier("CaptureSave")
                .disabled(composer.draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden)
    }
}
