import SwiftUI

struct AccountChoiceField: NSViewRepresentable {
    let identifier: String
    let label: String
    let values: [(String, String)]
    @Binding var selection: String
    @Environment(\.isEnabled) private var enabled

    final class Control: NSPopUpButton {
        var changed: ((String) -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override var canBecomeKeyView: Bool { isEnabled }
        @objc func selectValue() {
            if let id = selectedItem?.representedObject as? String { changed?(id) }
        }
        override func keyDown(with event: NSEvent) {
            if [125, 126].contains(event.keyCode),
               event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
                let next = indexOfSelectedItem + (event.keyCode == 125 ? 1 : -1)
                if itemArray.indices.contains(next) {
                    selectItem(at: next)
                    selectValue()
                }
            } else { super.keyDown(with: event) }
        }
    }

    func makeNSView(context: Context) -> Control {
        let field = Control(frame: .zero, pullsDown: false)
        field.target = field
        field.action = #selector(Control.selectValue)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setAccessibilityIdentifier(identifier)
        return field
    }

    func updateNSView(_ field: Control, context: Context) {
        field.setAccessibilityLabel(label)
        field.isEnabled = enabled
        field.changed = { selection = $0 }
        // Adding by title to NSPopUpButton would merge same-named entries.
        if field.itemArray.count != values.count || zip(field.itemArray, values).contains(where: {
            $0.representedObject as? String != $1.0 || $0.title != $1.1
        }) {
            field.removeAllItems()
            for (id, name) in values {
                let item = NSMenuItem(title: name, action: nil, keyEquivalent: "")
                item.representedObject = id
                field.menu?.addItem(item)
            }
        }
        if let index = values.firstIndex(where: { $0.0 == selection }) { field.selectItem(at: index) }
    }
}
