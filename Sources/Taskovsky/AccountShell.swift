import AppKit
import SwiftUI

/// The primary scene owns the workspace. Settings and detached editors must
/// never become the target of a Dock reopen or a menu bar activation.
@MainActor final class AccountShell: NSObject {
    static let windowID = "taskovsky-workspace"
    private(set) weak var account: MacAccount?
    private(set) weak var window: NSWindow?
    private var open: (() -> Void)?

    func configure(_ model: MacAccount?, open: @escaping () -> Void) {
        if account !== model {
            account?.closeCaptures()
            account?.primaryWindow = nil
        }
        account = model
        model?.primaryWindow = window
        self.open = model == nil ? nil : open
        if model == nil { attach(nil) }
    }

    func attach(_ target: NSWindow?) {
        guard window !== target else { return }
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: window)
        window = target
        account?.primaryWindow = target
        if let target {
            NotificationCenter.default.addObserver(self, selector: #selector(closing(_:)),
                                                   name: NSWindow.willCloseNotification, object: target)
        }
    }

    @objc private func closing(_ note: Notification) {
        guard let closing = note.object as? NSWindow, closing === window else { return }
        attach(nil)
        guard let account else { return }
        account.listCapture?.dismiss()
        if account.workspace == nil { account.password = "" }
        guard account.detailDraft != nil else { return }
        // SwiftUI owns the window delegate. A failed local write brings the
        // same account back with the unsaved title and its validation error.
        account.saveDetail { [weak self, weak account] saved in
            guard !saved, let account, self?.account === account else { return }
            self?.restore()
        }
    }

    @objc func restore() {
        guard account != nil else { return }
        NSApp.activate()
        guard let window else {
            open?()
            return
        }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        window.attachedSheet?.makeKey()
    }

    @objc func quickAdd() { account?.showCapture(.global) }

    @objc func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(quickAdd) || account?.canCapture(.global) == true
    }

    func menu() -> NSMenu {
        let menu = NSMenu(title: "Taskovsky")
        menu.addItem(withTitle: "Open Taskovsky", action: #selector(restore), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quick Add…", action: #selector(quickAdd), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Taskovsky", action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q").target = NSApp
        return menu
    }
}

struct AccountShellAttachment: NSViewRepresentable {
    let shell: AccountShell
    func makeNSView(context: Context) -> Anchor { Anchor(shell: shell) }
    func updateNSView(_ view: Anchor, context: Context) {}

    final class Anchor: NSView {
        weak var shell: AccountShell?
        init(shell: AccountShell) {
            self.shell = shell
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { shell?.attach(window) }
        }
    }
}
