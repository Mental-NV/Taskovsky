import AppKit
import TaskovskySync

private final class LinkPanel: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        dirtyRect.fill()
    }
}

private final class LinkField: NSTextField {
    private func acquiredFocus() { (delegate as? AccountLinkForm)?.refreshFocus(self) }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { acquiredFocus() }
        return accepted
    }

    override func mouseDown(with event: NSEvent) {
        if currentEditor() == nil { window?.makeFirstResponder(self) }
        super.mouseDown(with: event)
        acquiredFocus()
    }
}

private final class LinkFieldBorder: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(subviews.first)
    }
}

/// Own the field editor while the popover is visible. Selection on entry
/// matters: typing a new name must replace the entire previous label.
@MainActor final class AccountLinkForm: NSViewController, NSTextFieldDelegate {
    private let draft: MarkdownLink.Draft
    private let ru: Bool
    private let finish: (MarkdownFormat.Edit?) -> Void
    let name: NSTextField = LinkField()
    let address: NSTextField = LinkField()
    let error = NSTextField(wrappingLabelWithString: "")

    init(draft: MarkdownLink.Draft, ru: Bool, finish: @escaping (MarkdownFormat.Edit?) -> Void) {
        self.draft = draft
        self.ru = ru
        self.finish = finish
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let editing = draft.link != nil
        let root = LinkPanel(frame: NSRect(x: 0, y: 0, width: 296, height: 212))
        let title = editing ? (ru ? "Изменить ссылку" : "Edit Link") : (ru ? "Добавить ссылку" : "Add Link")
        let heading = NSTextField(labelWithString: title)
        heading.alignment = .center
        heading.font = .systemFont(ofSize: 16, weight: .medium)
        heading.frame = NSRect(x: 20, y: 174, width: 256, height: 22)
        heading.autoresizingMask = .minYMargin
        root.addSubview(heading)

        func add(_ field: NSTextField, _ label: String, _ key: String, _ value: String, _ y: CGFloat) {
            let border = LinkFieldBorder(frame: NSRect(x: 20, y: y, width: 256, height: 36))
            border.autoresizingMask = .minYMargin
            border.wantsLayer = true
            border.layer?.cornerRadius = 8
            border.layer?.borderWidth = 1
            field.frame = NSRect(x: 12, y: 8, width: 232, height: 19)
            field.isBordered = false
            field.drawsBackground = false
            field.focusRingType = .none
            field.font = .systemFont(ofSize: 13)
            field.usesSingleLineMode = true
            field.cell?.isScrollable = true
            field.placeholderString = label
            field.setAccessibilityLabel(label)
            field.setAccessibilityIdentifier(key)
            field.stringValue = value
            field.delegate = self
            field.target = self
            field.action = #selector(save)
            field.cell?.sendsActionOnEndEditing = false
            border.addSubview(field)
            root.addSubview(border)
        }
        add(name, ru ? "Текст ссылки" : "Link Name", "LinkLabel", draft.label, 120)
        add(address, ru ? "Адрес ссылки" : "Link URL", "LinkUrl", draft.link?.address ?? "", 74)
        name.nextKeyView = address
        error.stringValue = ru ? "Введите корректный адрес сайта или электронной почты." : "Enter a valid web or email URL."
        error.font = .systemFont(ofSize: 12)
        error.textColor = .systemRed
        error.frame = NSRect(x: 20, y: 51, width: 256, height: ru ? 36 : 18)
        error.setAccessibilityIdentifier("LinkError")
        error.isHidden = true
        root.addSubview(error)

        func button(_ label: String, _ id: String, _ action: Selector, _ x: CGFloat, _ width: CGFloat, _ key: String = "") {
            let button = NSButton(title: label, target: self, action: action)
            button.setAccessibilityIdentifier(id)
            button.bezelStyle = .rounded
            button.keyEquivalent = key
            button.frame = NSRect(x: x, y: 16, width: width, height: 30)
            root.addSubview(button)
        }
        button(ru ? "Отмена" : "Cancel", "CancelLink", #selector(cancel), editing ? 14 : 94, 76, "\u{1b}")
        if editing {
            button(ru ? "Удалить ссылку" : "Remove Link", "RemoveLink", #selector(remove), 92, ru ? 128 : 112)
        }
        let width: CGFloat = editing ? (ru ? 60 : 76) : 100
        button("OK", "SaveLink", #selector(save), (editing ? 282 : 276) - width, width, "\r")
        view = root
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        let field = draft.link != nil || draft.label.isEmpty ? name : address
        field.selectText(nil)
        refreshFocus()
    }

    fileprivate func refreshFocus(_ focused: NSTextField? = nil) {
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            for field in [name, address] {
                let selected = focused.map { $0 === field } ?? (field.currentEditor() != nil)
                let color = selected ? NSColor.controlAccentColor : NSColor.separatorColor
                field.superview?.layer?.borderColor = color.cgColor
            }
        }
    }

    func controlTextDidBeginEditing(_ obj: Notification) { refreshFocus() }
    func controlTextDidEndEditing(_ obj: Notification) { refreshFocus() }

    @objc private func cancel() { finish(nil) }

    @objc private func remove() {
        finish(draft.edit(in: draft.original, label: name.stringValue, address: nil))
    }

    @objc private func save() {
        guard let edit = draft.edit(in: draft.original, label: name.stringValue, address: address.stringValue) else {
            if error.isHidden {
                preferredContentSize = NSSize(width: 296, height: 212 + error.frame.height)
                error.isHidden = false
            }
            view.window?.makeFirstResponder(address)
            refreshFocus()
            return
        }
        finish(edit)
    }
}
