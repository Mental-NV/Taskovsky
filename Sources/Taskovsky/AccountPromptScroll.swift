import SwiftUI

final class AccountPromptScroll: NSScrollView {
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

struct AccountPromptLabel: NSViewRepresentable {
    let text: String
    let width: CGFloat
    let height: CGFloat
    let scroll: AccountPromptScroll
    var identifier = "Prompt"

    static func height(for text: String, width: CGFloat) -> CGFloat {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = .systemFont(ofSize: 14)
        return ceil(field.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 14)
        label.setAccessibilityIdentifier(identifier)
        scroll.setAccessibilityIdentifier(identifier + "Scroll")
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = label
        return scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        if let label = view.documentView as? NSTextField, !label.stringValue.utf8.elementsEqual(text.utf8) {
            label.stringValue = text
        }
        view.documentView?.setFrameSize(NSSize(width: width, height: height))
    }
}
