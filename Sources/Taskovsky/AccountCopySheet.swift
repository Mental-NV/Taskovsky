import AppKit
import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountCopyEditor: Identifiable {
    let id = UUID()
    let session: UUID
    let generation: String
    let source: AccountRecord
    let name: String
    var policy = ListCopyPolicy.incomplete
    var failure: String?

    init(workspace: AccountWorkspace, source: AccountRecord, name: String) {
        session = workspace.session
        generation = workspace.state.generation
        self.source = source
        self.name = name
    }

    func belongs(to workspace: AccountWorkspace) -> Bool {
        workspace.session == session && workspace.state.generation == generation && workspace.state.schema == 3
    }
}

private extension ListCopyPolicy {
    var label: String {
        switch self {
        case .incomplete: "Only incomplete tasks"
        case .keep: "All tasks, preserving completed status"
        case .reset: "All tasks, resetting completed status"
        }
    }
}

struct AccountCopySheet: View {
    @ObservedObject var model: MacAccount
    let editor: AccountCopyEditor
    let width: CGFloat
    let availableHeight: CGFloat
    @State private var scroll = CopyPromptScroll()

    private var prompt: String { "Choose which tasks to copy from “\(editor.name)”." }
    private var promptWidth: CGFloat { width - 72 }
    private var textHeight: CGFloat {
        let field = NSTextField(wrappingLabelWithString: prompt)
        field.font = .systemFont(ofSize: 14)
        return ceil(field.sizeThatFits(NSSize(width: promptWidth, height: .greatestFiniteMagnitude)).height)
    }
    private var controlsHeight: CGFloat { editor.failure == nil ? 230 : 268 }
    private var promptHeight: CGFloat {
        let line = NSLayoutManager().defaultLineHeight(for: .systemFont(ofSize: 14))
        let lines = max(1, floor((availableHeight - controlsHeight) / line))
        return min(lines * line, textHeight)
    }
    var contentHeight: CGFloat { controlsHeight + promptHeight }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Duplicate List").font(.system(size: 17, weight: .semibold)).padding(.bottom, 18)
            CopyPrompt(text: prompt, width: promptWidth, height: textHeight, scroll: scroll)
                .frame(height: promptHeight).padding(.bottom, 13)
            ForEach(ListCopyPolicy.allCases, id: \.self) { option in
                CopyRadio(option: option, checked: option == editor.policy, choose: { editor.policy = option },
                          move: { step in
                              let choices = ListCopyPolicy.allCases
                              editor.policy = choices[(editor.policy.rawValue + choices.count + step) % choices.count]
                          }, scroll: scroll, submit: { model.confirmCopy(editor) }, cancel: { model.cancelCopy(editor) })
                    .frame(height: 27)
            }
            if let message = editor.failure {
                Text(message).foregroundStyle(.red).frame(height: 38).accessibilityIdentifier("CopyFailure")
            }
            Spacer(minLength: 8)
            HStack(spacing: 12) {
                Spacer()
                Button("Cancel") { model.cancelCopy(editor) }.keyboardShortcut(.cancelAction)
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in model.cancelCopy(editor); return .handled }
                    .accessibilityIdentifier("CancelCopy")
                Button("Copy list") { model.confirmCopy(editor) }.keyboardShortcut(.defaultAction)
                    .focusable(true, interactions: .edit)
                    .onKeyPress(.space) { model.confirmCopy(editor); return .handled }
                    .accessibilityIdentifier("ConfirmCopy")
            }.controlSize(.large)
        }
        .padding(.horizontal, 28).padding(.vertical, 24)
        .frame(width: width, height: contentHeight)
        .disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .onExitCommand { model.cancelCopy(editor) }
    }
}

final class CopyPromptScroll: NSScrollView {
    // A wrapping NSTextField is a label, so it has no insertion point for
    // AppKit's beginning/end-of-document responder actions.
    func goToEdge(end: Bool) {
        guard let label = documentView else { return }
        let limit = max(0, label.bounds.height - contentView.bounds.height)
        let y = label.isFlipped == end ? limit : 0
        contentView.scroll(to: NSPoint(x: 0, y: y))
        reflectScrolledClipView(contentView)
    }
}

private struct CopyPrompt: NSViewRepresentable {
    let text: String
    let width: CGFloat
    let height: CGFloat
    let scroll: CopyPromptScroll

    func makeNSView(context: Context) -> NSScrollView {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 14)
        label.setAccessibilityIdentifier("Prompt")
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = label
        return scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        view.documentView?.setFrameSize(NSSize(width: width, height: height))
    }
}

/// Native radio buttons expose the checked option and accept first responder
/// even when keyboard navigation is disabled for ordinary push buttons.
private struct CopyRadio: NSViewRepresentable {
    let option: ListCopyPolicy
    let checked: Bool
    let choose: () -> Void
    let move: (Int) -> Void
    let scroll: CopyPromptScroll
    let submit: () -> Void
    let cancel: () -> Void

    final class Radio: NSButton {
        var owner: CopyRadio?
        override var acceptsFirstResponder: Bool { owner?.checked == true }
        override var canBecomeKeyView: Bool { isEnabled && acceptsFirstResponder }
        @objc func selectPolicy() { owner?.choose() }

        override func keyDown(with event: NSEvent) {
            guard let owner, event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else {
                super.keyDown(with: event)
                return
            }
            switch event.keyCode {
            case 123, 126: owner.move(-1)
            case 124, 125: owner.move(1)
            case 36, 76: owner.submit()
            case 53: owner.cancel()
            case 115: owner.scroll.goToEdge(end: false)
            case 119: owner.scroll.goToEdge(end: true)
            case 116: owner.scroll.pageUp(nil)
            case 121: owner.scroll.pageDown(nil)
            default: super.keyDown(with: event)
            }
        }
    }

    func makeNSView(context: Context) -> Radio {
        let button = Radio()
        button.setButtonType(.radio)
        button.title = option.label
        button.font = .systemFont(ofSize: 14)
        button.target = button
        button.action = #selector(Radio.selectPolicy)
        button.setAccessibilityIdentifier(["UncompletedRadio", "KeepCompletedRadio", "ResetStatusRadio"][option.rawValue])
        return button
    }

    func updateNSView(_ button: Radio, context: Context) {
        let focus = checked && button.owner?.checked != true
        button.owner = self
        button.state = checked ? .on : .off
        button.isEnabled = context.environment.isEnabled
        if focus {
            DispatchQueue.main.async { [weak button] in
                guard let button, button.owner?.checked == true else { return }
                button.window?.makeFirstResponder(button)
            }
        }
    }
}
