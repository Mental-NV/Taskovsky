import AppKit

/// Keep pointer and keyboard activation on the same responder. A SwiftUI
/// Menu with an extra focusable wrapper can draw a ring but ignore Space.
final class AccountMenuButton: NSButton {
    var resignBeforeAction = true
    var commands: [String: () -> Void] = [:]
    override var acceptsFirstResponder: Bool { isEnabled }
    override var canBecomeKeyView: Bool { isEnabled }

    @objc func openMenu() {
        guard isEnabled, let menu else { return }
        window?.makeFirstResponder(self)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY), in: self)
    }

    @objc func choose(_ item: NSMenuItem) {
        guard isEnabled, let id = item.identifier else { return }
        // Resign before SwiftUI replaces the heading control with the
        // disabled glyph. AppKit must not traverse a changing key loop.
        if resignBeforeAction, window?.firstResponder === self { window?.makeFirstResponder(nil) }
        commands[id.rawValue]?()
    }

    override func keyDown(with event: NSEvent) {
        if [36, 49, 76, 125, 126].contains(event.keyCode),
           event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
            performClick(nil)
        } else { super.keyDown(with: event) }
    }
}
