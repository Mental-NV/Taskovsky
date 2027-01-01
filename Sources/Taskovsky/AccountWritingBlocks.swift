import AppKit
import TaskovskySync

extension AccountWritingTextView {
    private static let number = try! NSRegularExpression(pattern: #"\b\d+(?:\.\d+)?\b"#)

    func styleBlock(_ block: MarkdownBlock, in storage: NSTextStorage) {
        func paragraph(_ height: CGFloat, _ indent: CGFloat) -> NSParagraphStyle {
            let style = NSMutableParagraphStyle()
            style.minimumLineHeight = height
            style.firstLineHeadIndent = indent
            style.headIndent = indent
            style.tailIndent = -indent
            return style
        }
        switch block.kind {
        case .quote:
            storage.addAttributes([.paragraphStyle: paragraph(22, 14), .foregroundColor: NSColor.secondaryLabelColor],
                                  range: block.range)
        case .rule:
            storage.addAttributes([.paragraphStyle: paragraph(22, 0), .foregroundColor: NSColor.secondaryLabelColor],
                                  range: block.range)
        case .code:
            guard let closing = block.closing else { return }
            storage.addAttributes([.paragraphStyle: paragraph(22, 16),
                                   .font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)], range: block.range)
            storage.addAttributes([.paragraphStyle: paragraph(30, 12), .foregroundColor: NSColor.secondaryLabelColor],
                                  range: block.opening)
            storage.addAttributes([.paragraphStyle: paragraph(16, 12), .foregroundColor: NSColor.secondaryLabelColor,
                                   .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)], range: closing)
            for match in Self.number.matches(in: storage.string, range: block.range) {
                storage.addAttribute(.foregroundColor, value: NSColor.systemPink, range: match.range)
            }
        }
    }

    // Keep the drawing in document coordinates so wrapping, scrolling and
    // selection all use the same layout. No decoration enters the pasteboard.
    func drawBlock(_ block: MarkdownBlock, dirty: NSRect, hidden: Bool) {
        guard let manager = layoutManager, let container = textContainer else { return }
        // TextKit may assign suppressed markers to the preceding fragment.
        // Anchor to the visible text or its terminating newline instead.
        let limit = (textStorage?.length ?? 0) - 1
        let first = manager.glyphIndexForCharacter(at: min(limit, NSMaxRange(block.opening)))
        let last = manager.glyphIndexForCharacter(at: min(limit, NSMaxRange(block.range)))
        let top = manager.lineFragmentRect(forGlyphAt: first, effectiveRange: nil).minY
        let bottom = manager.lineFragmentRect(forGlyphAt: last, effectiveRange: nil).maxY
        let rect = NSRect(x: textContainerOrigin.x, y: textContainerOrigin.y + top,
                          width: container.containerSize.width, height: bottom - top)
        guard rect.intersects(dirty) else { return }
        switch block.kind {
        case .quote:
            NSColor.tertiaryLabelColor.setFill()
            NSBezierPath(roundedRect: NSRect(x: rect.minX + 1, y: rect.minY, width: 2, height: rect.height),
                         xRadius: 1, yRadius: 1).fill()
        case .rule:
            if hidden {
                NSColor.separatorColor.setFill()
                NSRect(x: rect.minX, y: floor(rect.midY), width: rect.width, height: 1).fill()
            }
        case .code:
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
            NSColor.labelColor.withAlphaComponent(0.055).setFill()
            path.fill()
            NSColor.labelColor.withAlphaComponent(0.06).setStroke()
            path.stroke()
            if hidden {
                let label = russian ? "Код" : "Code"
                label.draw(at: NSPoint(x: rect.minX + 12, y: rect.minY + 12),
                           withAttributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium),
                                            .foregroundColor: NSColor.secondaryLabelColor])
            }
        }
    }
}
