import SwiftUI
import TaskovskySync

/// The inline editor occupies one additional row so the list can retain
/// the original task selection and the scroll anchor during insertion.
struct AccountRelativeField: View {
    @ObservedObject var model: MacAccount
    let draft: MacAccount.RelativeDraft
    let depth: Int
    var flat = false
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let child = draft.insert.child
        let label = child ? (ru ? "Новая подзадача" : "New subtask") : (ru ? "Новая задача ниже" : "New task below")
        HStack(spacing: 6) {
            AccountRelativeInput(model: model, draft: draft, label: label, enabled: !model.savingDetail)
            if let error = draft.error {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    .help(error).accessibilityLabel(error)
            }
        }
        .padding(.leading, (flat ? 52 : 78) + CGFloat(min(depth, 4)) * 20 + (child ? 16 : 0))
        .padding(.trailing, 8).frame(height: 40)
    }
}

/// The row can appear during Return handling, before the old button has
/// relinquished focus. Wait until it is attached and consume each request once.
struct AccountRelativeInput: NSViewRepresentable {
    let model: MacAccount
    let draft: MacAccount.RelativeDraft
    let label: String
    let enabled: Bool

    final class Field: NSTextField, NSTextFieldDelegate {
        var owner: AccountRelativeInput?
        var focused: UUID?

        override func viewDidUnhide() {
            super.viewDidUnhide()
            applyFocus()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { applyFocus() }
        }

        func applyFocus() {
            guard isEnabled, let request = owner?.draft.focus, focused != request else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isEnabled, self.focused != request, let owner = self.owner,
                      owner.model.relativeDraft?.focus == request, let window = self.window, window.attachedSheet == nil,
                      window.makeFirstResponder(self), let editor = self.currentEditor() else { return }
                self.focused = request
                self.scrollToVisible(self.bounds)
                editor.selectAll(nil)
            }
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let owner, (currentEditor() as? NSTextView)?.hasMarkedText() != true else { return }
            owner.model.editRelative(owner.draft, title: stringValue)
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            // SwiftUI briefly hides the row while a resized list scrolls it
            // back into view. Restore the editor when the row returns.
            if isHiddenOrHasHiddenAncestor {
                focused = nil
                return
            }
            guard owner?.model.relativeDraft?.error == nil else { return }
            commit()
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText(), let owner, owner.model.relativeDraft?.id == owner.draft.id else { return false }
            if selector == #selector(NSResponder.cancelOperation(_:)) {
                owner.model.cancelRelative()
                return true
            }
            if selector == #selector(NSResponder.insertNewline(_:)) {
                commit()
                return true
            }
            return false
        }

        private func commit() {
            guard let owner, owner.model.relativeDraft?.id == owner.draft.id, !owner.model.savingDetail else { return }
            owner.model.editRelative(owner.draft, title: stringValue)
            owner.model.saveDetail()
        }
    }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.delegate = field
        field.usesSingleLineMode = true
        field.font = .systemFont(ofSize: 14)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setAccessibilityIdentifier("inline-" + draft.insert.anchor.key.id)
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        field.owner = self
        field.isEnabled = enabled
        field.placeholderString = label
        field.setAccessibilityLabel(label)
        field.setAccessibilityHelp(draft.error)
        if field.currentEditor() == nil && !field.stringValue.utf8.elementsEqual(draft.title.utf8) {
            field.stringValue = draft.title
        }
        field.applyFocus()
    }
}
