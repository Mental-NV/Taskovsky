import SwiftUI

/// Capture the native field editor's UTF-16 caret before Return or Backspace.
/// The same control stays mounted when a local blank becomes a saved entry.
struct AccountChecklistField: NSViewRepresentable {
    struct Focus: Equatable {
        let id: String
        let offset: Int
        let token = UUID()
    }
    let id: String
    let title: String
    let checked: Bool
    let placeholder: String
    let request: Focus?
    let edit: (String) -> Void
    let finish: () -> Void
    let split: (Int) -> Void
    let merge: () -> Bool
    let cancel: () -> Void
    let move: (Int) -> Void

    final class Editor: NSObject, NSTextFieldDelegate {
        var owner: AccountChecklistField
        var lastRequest: UUID?
        init(_ owner: AccountChecklistField) { self.owner = owner }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField,
                  (field.currentEditor() as? NSTextView)?.hasMarkedText() != true else { return }
            owner.edit(field.stringValue)
        }

        func controlTextDidEndEditing(_ notification: Notification) { owner.finish() }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            let modifiers = NSApp.currentEvent?.modifierFlags.intersection([.command, .option, .shift, .control]) ?? []
            if modifiers == [.command, .option], let key = NSApp.currentEvent?.keyCode, key == 125 || key == 126 {
                owner.move(key == 125 ? 1 : -1)
                return true
            }
            guard modifiers.isEmpty else { return false }
            if selector == #selector(NSResponder.cancelOperation(_:)) {
                owner.cancel()
                return true
            }
            if selector == #selector(NSResponder.insertNewline(_:)) {
                owner.split(textView.selectedRange().location)
                return true
            }
            if selector == #selector(NSResponder.deleteBackward(_:)), textView.selectedRange() == NSRange(location: 0, length: 0) {
                return owner.merge()
            }
            return false
        }
    }

    // An inserted row can receive its request before SwiftUI attaches it
    // to the window or enables editing after the local transaction.
    final class Input: NSTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { applyFocus() }
        }

        func applyFocus() {
            guard isEnabled, let editor = delegate as? Editor, let request = editor.owner.request,
                  editor.owner.id == request.id, editor.lastRequest != request.token else { return }
            DispatchQueue.main.async { [weak self, weak editor] in
                guard let self, self.isEnabled, let editor, editor.owner.request == request,
                      editor.lastRequest != request.token, let window = self.window, window.attachedSheet == nil,
                      window.makeFirstResponder(self), let input = self.currentEditor() else { return }
                editor.lastRequest = request.token
                self.scrollToVisible(self.bounds)
                input.selectedRange = NSRange(location: min(request.offset, self.stringValue.utf16.count), length: 0)
            }
        }
    }

    func makeCoordinator() -> Editor { Editor(self) }
    func makeNSView(context: Context) -> Input {
        let field = Input()
        field.isBordered = false
        field.drawsBackground = false
        field.usesSingleLineMode = false
        field.lineBreakMode = .byWordWrapping
        field.cell?.wraps = true
        field.cell?.isScrollable = false
        field.font = .systemFont(ofSize: 14)
        field.focusRingType = .none
        field.delegate = context.coordinator
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setAccessibilityIdentifier("ChecklistTitle-" + id)
        return field
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView field: Input, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let size = field.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: max(18, ceil(size.height)))
    }

    func updateNSView(_ field: Input, context: Context) {
        let editor = context.coordinator
        editor.owner = self
        field.isEnabled = context.environment.isEnabled
        field.placeholderString = placeholder
        field.setAccessibilityLabel(placeholder)
        field.textColor = checked ? .secondaryLabelColor : .labelColor
        if let input = field.currentEditor() as? NSTextView {
            if !input.hasMarkedText(), !input.string.utf8.elementsEqual(title.utf8) { input.string = title }
        } else if !field.stringValue.utf8.elementsEqual(title.utf8) {
            field.stringValue = title
        }
        field.applyFocus()
    }
}
