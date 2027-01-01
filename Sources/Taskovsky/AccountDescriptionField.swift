import AppKit
import SwiftUI
import TaskovskySync

/// The service stores source text. Disable typographic substitutions and
/// maintain a per-task undo stack independent of the title and Quick Add.
struct AccountDescriptionField: NSViewRepresentable {
    let model: MacAccount
    let item: AccountRecord
    let text: String
    let writing: AccountWriting
    var readOnly = false
    var detached: AccountTaskWindow?
    @Environment(\.locale) private var locale
    @Environment(\.isEnabled) private var enabled

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = AccountWritingScrollView()
        let view = AccountWritingTextView(frame: .zero)
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.autoresizingMask = [.width]
        view.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        view.textContainer?.widthTracksTextView = true
        scroll.documentView = view
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        view.isRichText = false
        view.importsGraphics = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.font = .systemFont(ofSize: 14)
        view.textContainer?.lineFragmentPadding = 0
        view.textContainerInset = NSSize(width: 0, height: 4)
        view.drawsBackground = false
        view.setAccessibilityIdentifier("AccountTaskDescription")
        view.string = text
        view.layoutManager?.delegate = view
        view.owner = item.key
        view.writing = writing
        view.links.bind(model)
        view.actions.bind(model)
        view.isEditable = enabled && !readOnly
        view.permitted = { [weak coordinator = context.coordinator] in coordinator?.canFormat == true }
        view.refreshStyle()
        context.coordinator.input = view
        writing.input = view
        view.delegate = context.coordinator
        view.allowsUndo = true
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? AccountWritingTextView else { return }
        view.russian = locale.language.languageCode?.identifier == "ru"
        writing.input = view
        context.coordinator.field = self
        view.isEditable = enabled && !readOnly
        view.writingPage = writing.immersive == item.key
        view.links.validate()
        if !view.canFormat { view.actions.close() }
        view.setAccessibilityLabel(locale.language.languageCode?.identifier == "ru" ? "Описание" : "Description")
        guard !view.hasMarkedText(), !view.string.utf8.elementsEqual(text.utf8) else { return }
        // Cancel or an incoming image must invalidate Undo from the old text.
        view.links.close()
        view.actions.close()
        view.string = text
        context.coordinator.history.removeAllActions()
        view.refreshStyle()
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var field: AccountDescriptionField
        let history = UndoManager()
        weak var input: AccountWritingTextView?

        var canFormat: Bool {
            let model = field.model, item = field.item
            guard let input, field.writing.input === input, model.operation == nil, !model.adding,
                  model.relativeDraft == nil, let workspace = model.workspace,
                  workspace.canEditTitle(item), item.supportsWriting,
                  let current = workspace.state.records[item.key],
                  current.content?.utf8.elementsEqual(item.content?.utf8 ?? "".utf8) == true else { return false }
            if let editor = field.detached {
                return editor.editable && !editor.text.needsWritingProtection &&
                    input.string.utf8.elementsEqual(editor.text.content.utf8)
            }
            let selected = model.navigation?.searchQuery == nil ? model.selection == item.key :
                model.navigation?.searchSelection == item.key.id
            if let draft = model.detailDraft {
                guard draft.original.key == item.key, !draft.introducesStructure else { return false }
            }
            return selected && input.string.utf8.elementsEqual((model.detailDraft?.text.content ?? current.content ?? "").utf8)
        }

        init(_ field: AccountDescriptionField) {
            self.field = field
            super.init()
            history.levelsOfUndo = 100
            // NSTextView can update its backing store during Undo before a
            // delegate text change arrives. A synchronous Save must see it.
            for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(self, selector: #selector(replayed(_:)), name: name, object: history)
            }
        }

        func undoManager(for view: NSTextView) -> UndoManager? { history }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let input, input.window?.firstResponder === input, !input.hasMarkedText() else { return }
            if input.selectedRange().length > 0 { input.links.dismissSuggestions() }
            input.reveal(selection: input.selectedRange())
        }

        func textDidChange(_ notification: Notification) { publish() }
        @objc private func replayed(_ notification: Notification) { publish() }

        private func publish() {
            guard let input, !input.hasMarkedText() else { return }
            input.refreshStyle()
            if let editor = field.detached { editor.edit { $0.content = input.string } }
            else { field.model.changeDescription(input.string, of: field.item) }
        }

        func textView(_ view: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !view.hasMarkedText() else { return false }
            switch selector {
            case #selector(NSResponder.cancelOperation(_:)) where field.writing.immersive == field.item.key:
                field.writing.switchPage(field.item.key)
            case #selector(NSResponder.cancelOperation(_:)) where field.detached != nil:
                guard let editor = field.detached, !editor.saving else { return true }
                if editor.dirty {
                    editor.cancel()
                    input?.string = editor.text.content
                    history.removeAllActions()
                    input?.refreshStyle()
                } else if field.writing.visible == field.item.key {
                    field.writing.close(field.item.key)
                } else {
                    editor.window.performClose(nil)
                }
            case #selector(NSResponder.cancelOperation(_:)) where field.model.detailDraft != nil:
                field.model.cancelDetail()
                // A command and Escape may arrive before SwiftUI sees the draft.
                // In that case the next render has the same value as the last.
                if field.model.detailDraft == nil, let input,
                   let current = field.model.workspace?.state.records[field.item.key]?.content {
                    input.string = current
                    history.removeAllActions()
                    input.refreshStyle()
                }
            case #selector(NSResponder.cancelOperation(_:)) where field.writing.visible == field.item.key:
                field.writing.close(field.item.key)
            case #selector(NSResponder.insertBacktab(_:)): view.window?.selectPreviousKeyView(view)
            case #selector(NSResponder.insertTab(_:)):
                if let input, input.selectedRange().length > 0, canFormat {
                    input.apply(.indent)
                } else {
                    view.window?.selectNextKeyView(view)
                }
            default: return false
            }
            return true
        }
    }
}
