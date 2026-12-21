import AppKit
import SwiftUI
import TaskovskySync

/// The service stores source text. Disable typographic substitutions and
/// maintain a per-task undo stack independent of the title and Quick Add.
struct AccountDescriptionField: NSViewRepresentable {
    let model: MacAccount
    let item: AccountRecord
    let text: String
    @Environment(\.locale) private var locale
    @Environment(\.isEnabled) private var enabled

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let view = scroll.documentView as? NSTextView else { return scroll }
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
        context.coordinator.input = view
        view.delegate = context.coordinator
        view.allowsUndo = true
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView else { return }
        context.coordinator.field = self
        view.isEditable = enabled
        view.setAccessibilityLabel(locale.language.languageCode?.identifier == "ru" ? "Описание" : "Description")
        guard !view.hasMarkedText(), !view.string.utf8.elementsEqual(text.utf8) else { return }
        // Cancel or an incoming image must invalidate Undo from the old text.
        view.string = text
        context.coordinator.history.removeAllActions()
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var field: AccountDescriptionField
        let history = UndoManager()
        weak var input: NSTextView?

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

        func textDidChange(_ notification: Notification) { publish() }
        @objc private func replayed(_ notification: Notification) { publish() }

        private func publish() {
            guard let input, !input.hasMarkedText() else { return }
            field.model.changeDescription(input.string, of: field.item)
        }

        func textView(_ view: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !view.hasMarkedText() else { return false }
            switch selector {
            case #selector(NSResponder.cancelOperation(_:)) where field.model.detailDraft != nil:
                field.model.cancelDetail()
            case #selector(NSResponder.insertBacktab(_:)): view.window?.selectPreviousKeyView(view)
            case #selector(NSResponder.insertTab(_:)): view.window?.selectNextKeyView(view)
            default: return false
            }
            return true
        }
    }
}
