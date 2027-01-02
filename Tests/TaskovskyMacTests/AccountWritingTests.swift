import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testWritingBoldAndSlashHeadingUndoReopenAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .writing)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        let task = try XCTUnwrap(owner.inboxTasks.first)
        XCTAssertEqual(task.key.id, "W-log")
        XCTAssertEqual(task.content, "")

        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let offline = SearchReplayTransport(origin: origin)
        let model = try await launch(offline)
        model.selection = task.key
        let presentation = AccountDetailPresentation()
        let writing = AccountWriting()
        let panel = AccountPanel(model: model, presentation: presentation, writing: writing, openLocal: {})
        let final = "**Logbook**\n## Readings"
        func input(in view: NSView) async throws -> AccountWritingTextView {
            presentation.show()
            for _ in 0..<100 {
                view.layoutSubtreeIfNeeded()
                if let text = writing.input, text.window === view.window { return text }
                try await Task.sleep(for: .milliseconds(10))
            }
            return try XCTUnwrap(writing.input)
        }
        func settle() async throws { try await Task.sleep(for: .milliseconds(25)) }
        try await render(panel, name: "writing", widths: [1140]) { view, width in
            let editor = try await input(in: view)
            let window = try XCTUnwrap(view.window)
            XCTAssertTrue(window.makeFirstResponder(editor))
            let history = try XCTUnwrap(editor.undoManager)
            editor.insertText("Logbook", replacementRange: editor.selectedRange())
            editor.setSelectedRange(NSRange(location: 0, length: 7))
            writing.toggle(task.key)
            try await settle()
            XCTAssertEqual(writing.visible, task.key)
            XCTAssertTrue(window.firstResponder === editor, String(describing: window.firstResponder))
            try capture(view, name: "writing-selection", width: width)
            editor.apply(.bold)
            XCTAssertEqual(editor.string, "**Logbook**")
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 0, length: 11))
            XCTAssertEqual(model.detailDraft?.text.content, editor.string)
            try await settle()
            history.undo()
            XCTAssertEqual(editor.string, "Logbook")
            try await settle()
            history.redo()
            XCTAssertEqual(editor.string, "**Logbook**")
            editor.setSelectedRange(NSRange(location: 11, length: 0))
            editor.insertText("\n/", replacementRange: editor.selectedRange())
            let cancelled = editor.choices(slash: true, includeBold: true)
            XCTAssertEqual(cancelled.items.map(\.title), (1...6).map { "Heading \($0)" } +
                           ["Bulleted List", "Numbered List", "Check Item", "Toggle Check", "Bold",
                            "Italic", "Underline", "Strikethrough", "Highlight", "Code",
                            "Quote", "Code Block", "Horizontal Line", "Link"])
            editor.setSelectedRange(NSRange(location: 0, length: 0))
            cancelled.performActionForItem(at: 1)
            XCTAssertEqual(editor.string, "**Logbook**\n/")
            editor.setSelectedRange(NSRange(location: 13, length: 0))
            try await settle()
            editor.choices(slash: true, includeBold: true).performActionForItem(at: 1)
            XCTAssertEqual(editor.string, "**Logbook**\n## ")
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 15, length: 0))
            try await settle()
            history.undo()
            XCTAssertEqual(editor.string, "**Logbook**\n/")
            try await settle()
            history.redo()
            XCTAssertEqual(editor.string, "**Logbook**\n## ")
            editor.setSelectedRange(NSRange(location: 15, length: 0))
            editor.insertText("Readings", replacementRange: editor.selectedRange())
            XCTAssertEqual(editor.string, final)
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 23, length: 0))
            XCTAssertEqual(model.detailDraft?.text.content, final)
            XCTAssertFalse(try XCTUnwrap(model.detailDraft).introducesStructure)
            for index in [3, 16] {
                let font = try XCTUnwrap(editor.textStorage?.attribute(.font, at: index, effectiveRange: nil) as? NSFont)
                XCTAssertTrue(NSFontManager.shared.traits(of: font).contains(.boldFontMask))
            }
            try await settle()
            XCTAssertTrue(window.firstResponder === editor, String(describing: window.firstResponder))
            try await Task.sleep(for: .milliseconds(900))
            try await waitForIdle(model)
            XCTAssertNil(model.detailDraft)
            XCTAssertEqual(model.workspace?.state.pending, [task.key])
            XCTAssertEqual(model.workspace?.state.records[task.key]?.content, final)
            editor.moveToBeginningOfDocument(nil)
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 0, length: 0))
            editor.doCommand(by: #selector(NSResponder.moveToRightEndOfLineAndModifySelection(_:)))
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 0, length: 11))
            // Undo must still address this document after its local save.
            history.undo()
            XCTAssertEqual(editor.string, "**Logbook**\n## ")
            try await settle()
            history.redo()
            XCTAssertEqual(editor.string, final)
            XCTAssertNil(model.detailDraft)
        }
        let next = SearchReplayTransport(origin: origin)
        let restored = try await launch(next)
        try await settleOfflineRefresh(restored, transport: next)
        XCTAssertEqual(restored.selection, task.key)
        let saved = try XCTUnwrap(restored.workspace?.state.records[task.key])
        XCTAssertTrue(saved.supportsDescriptionEdit)
        XCTAssertEqual(saved.content, final)
        let compact = AccountPanel(model: restored, presentation: presentation, writing: writing, openLocal: {})
        try await render(compact.environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "writing-compact", widths: [581, 400], dark: true) { view, _ in
            let editor = try await input(in: view)
            XCTAssertEqual(editor.string, final)
            XCTAssertFalse(try XCTUnwrap(editor.undoManager).canUndo)
            if writing.visible == nil { writing.toggle(task.key) }
            XCTAssertEqual(editor.choices(slash: false, includeBold: false).items[1].title, "Заголовок 2")
            try await settle()
            let window = try XCTUnwrap(view.window)
            XCTAssertTrue(window.makeFirstResponder(nil))
            let manager = try XCTUnwrap(editor.layoutManager)
            manager.ensureLayout(for: try XCTUnwrap(editor.textContainer))
            for offset in [0, 9, 12, 14] {
                let glyph = manager.glyphIndexForCharacter(at: offset)
                XCTAssertTrue(manager.propertyForGlyph(at: glyph).contains(.null))
            }
            XCTAssertEqual(editor.string, final)
            try await settle()
        }
        await next.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await next.changes
        let replies = await next.replies
        XCTAssertEqual(replies.count, 1)
        let retry = SearchReplayTransport(origin: origin)
        await retry.connect(dropping: false)
        let synced = try await launch(retry)
        synced.syncNow()
        try await waitForIdle(synced)
        let replayed = await retry.changes
        XCTAssertFalse(lost.isEmpty)
        XCTAssertEqual(lost.last, replayed.first)
        XCTAssertTrue(synced.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(synced.workspace?.state.drafts, 0)
        XCTAssertEqual(synced.workspace?.state.records[task.key]?.content, final)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, fresh, clean) = try await populatedAccount(layout: .writing)
        XCTAssertEqual(clean.state.records[task.key]?.content, final)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
