import SwiftUI

@MainActor @Observable final class AccountTimeEntry {
    let field: AccountTaskDateEditor.Field
    let ru: Bool
    var text: String { didSet { if text != oldValue { invalid = false } } }
    var invalid = false
    var message: String { ru ? "Введите время, например 09:30." : "Enter a time such as 9:30 AM." }

    init(field: AccountTaskDateEditor.Field, seconds: Int, ru: Bool) {
        self.field = field
        self.ru = ru
        text = TaskDateText.time(seconds, ru: ru, precise: true)
    }
}

struct AccountTimePanel: View {
    let entry: AccountTimeEntry
    let close: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(entry.ru ? "Время" : "Time").font(.headline)
            Input(entry: entry, close: close).frame(maxWidth: .infinity).frame(height: 26)
            if entry.invalid {
                Text(entry.message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(entry.ru ? "Отмена" : "Cancel") { close(false) }.keyboardShortcut(.cancelAction)
                Button(entry.ru ? "ОК" : "OK") { close(true) }.keyboardShortcut(.defaultAction)
            }
        }
        .onExitCommand { close(false) }
    }

    private struct Input: NSViewRepresentable {
        let entry: AccountTimeEntry
        let close: (Bool) -> Void

        func makeNSView(context: Context) -> ClockBox {
            let view = ClockBox()
            view.entry = entry
            view.close = close
            view.isEditable = true
            view.completes = false
            view.numberOfVisibleItems = 8
            view.addItems(withObjectValues: (0..<96).map { TaskDateText.time($0 * 900, ru: entry.ru) })
            view.stringValue = entry.text
            view.delegate = view
            view.setAccessibilityIdentifier("PickerClock")
            view.setAccessibilityLabel(entry.ru ? "Время" : "Time")
            return view
        }

        func updateNSView(_ view: ClockBox, context: Context) {
            view.close = close
            view.setAccessibilityHelp(entry.invalid ? entry.message : nil)
            if entry.invalid { view.focusAndSelect() }
        }
    }

    private final class ClockBox: NSComboBox, NSComboBoxDelegate {
        var entry: AccountTimeEntry?
        var close: ((Bool) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { focusAndSelect() }
        }

        func focusAndSelect() {
            Task { @MainActor [weak self] in
                guard let self, let window = self.window else { return }
                window.makeFirstResponder(self)
                self.selectText(nil)
            }
        }

        func controlTextDidChange(_ obj: Notification) {
            entry?.text = stringValue
        }

        func comboBoxSelectionDidChange(_ notification: Notification) {
            if let value = objectValueOfSelectedItem as? String { entry?.text = value }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            if selector == #selector(NSResponder.insertNewline(_:)) {
                entry?.text = stringValue
                close?(true)
                return true
            }
            if selector == #selector(NSResponder.cancelOperation(_:)) {
                close?(false)
                return true
            }
            return false
        }
    }
}
