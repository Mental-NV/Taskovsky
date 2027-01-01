import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testBlockWritingCommandsUndoCancelAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .blockWriting)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        let task = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "W-log" })
        XCTAssertEqual(task.key.id, "W-log")
        let plain = "Watch the gauge"
        XCTAssertEqual(task.content, plain)
        let locked = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "W-locked" })
        XCTAssertFalse(locked.supportsWriting)
        let archived = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "W-hidden" })
        XCTAssertFalse(owner.canEditTitle(archived))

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
        let quote = "> Watch the gauge"
        let opening = quote + "\r\n\r\n```\r\n"
        let closing = "\r\n```\r\n\r\n"
        let fenced = opening + "pressure = 42" + closing
        let final = fenced + "---\r\n\r\n"
        let sample = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "W-range" })
        XCTAssertEqual(sample.content, "Before the test\n\n```\npressure = 42\n```\n\nAfter the test")
        XCTAssertTrue(sample.supportsWriting)
        XCTAssertFalse(sample.supportsDescriptionEdit)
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
        try await render(panel, name: "block-saved", widths: [1140]) { view, width in
            let editor = try await input(in: view)
            let window = try XCTUnwrap(view.window)
            XCTAssertTrue(window.makeFirstResponder(editor))
            let history = try XCTUnwrap(editor.undoManager)
            writing.toggle(task.key)
            try await settle()
            let options: Set<MarkdownFormat> = [.quote, .codeBlock, .horizontalLine]
            func choose(_ menu: NSMenu, _ title: String) throws {
                let position = menu.indexOfItem(withTitle: title)
                XCTAssertGreaterThanOrEqual(position, 0)
                guard position >= 0 else { return }
                menu.performActionForItem(at: position)
            }
            // Use the same save boundaries as the desktop case, independently
            // of whether a slow screenshot outlasts the autosave delay.
            @MainActor func save(_ expected: String) async throws {
                XCTAssertEqual(editor.string, expected)
                model.saveDetail()
                try await waitForIdle(model)
                for _ in 0..<100 where !editor.canFormat { try await settle() }
                XCTAssertTrue(editor.canFormat)
                XCTAssertNil(model.detailDraft)
                XCTAssertEqual(model.workspace?.state.records[task.key]?.content, expected)
            }
            let point = NSRange(location: 0, length: 0)
            editor.setSelectedRange(point)
            let stale = editor.choices(slash: false, includeBold: false, overflow: options)
            editor.selectAll(nil)
            try choose(stale, "Code Block")
            editor.isEditable = false
            editor.apply(.quote)
            editor.apply(.horizontalLine)
            XCTAssertEqual(editor.string, plain)
            XCTAssertNil(model.detailDraft)
            editor.isEditable = true
            editor.insertText("/", replacementRange: editor.selectedRange())
            try choose(editor.choices(slash: true, includeBold: true), "Code Block")
            XCTAssertEqual(editor.string, "```\r\n\r\n```\r\n\r\n")
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 5, length: 0))
            editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            try await settle()
            XCTAssertEqual(editor.string, plain)
            XCTAssertNil(model.detailDraft)
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)

            editor.setSelectedRange(point)
            let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
                timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "u",
                charactersIgnoringModifiers: "u", isARepeat: false, keyCode: 32))
            XCTAssertTrue(editor.performKeyEquivalent(with: key))
            try await settle()
            try await save(quote)
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 2, length: 0))
            XCTAssertEqual(writing.activeStyles, [.quote])
            XCTAssertTrue(window.firstResponder === editor)
            try capture(view, name: "block-quote", width: width)
            editor.moveToEndOfDocument(nil)
            let overflow = editor.choices(slash: false, includeBold: false, overflow: options)
            XCTAssertEqual(overflow.items.map(\.title), ["Quote", "Code Block", "Horizontal Line"])
            try choose(overflow, "Code Block")
            try await settle()
            try await save(opening + closing)
            XCTAssertEqual(editor.selectedRange(), NSRange(location: opening.utf16.count, length: 0))
            XCTAssertTrue(window.firstResponder === editor)
            editor.insertText("pressure = 42", replacementRange: editor.selectedRange())
            try await settle()
            try await save(fenced)
            let font = try XCTUnwrap(editor.textStorage?.attribute(.font, at: opening.utf16.count,
                                                                    effectiveRange: nil) as? NSFont)
            XCTAssertTrue(font.isFixedPitch)
            try capture(view, name: "block-type", width: width)
            editor.moveToEndOfDocument(nil)
            let menu = try XCTUnwrap(editor.writingMenu(at: fenced.utf16.count).item(withTitle: "Format")?.submenu)
            try choose(menu, "Horizontal Line")
            try await settle()
            XCTAssertEqual(editor.string, final)
            XCTAssertEqual(editor.selectedRange(), NSRange(location: final.utf16.count, length: 0))
            XCTAssertTrue(window.firstResponder === editor)
            try await save(final)
            history.undo()
            try await settle()
            XCTAssertEqual(editor.string, fenced)
            XCTAssertEqual(editor.selectedRange(), NSRange(location: fenced.utf16.count, length: 0))
            try await save(fenced)
            editor.apply(.horizontalLine)
            XCTAssertEqual(editor.string, final)
            try await save(final)
            XCTAssertEqual(model.workspace?.state.pending, [task.key])
        }
        let next = SearchReplayTransport(origin: origin)
        let restored = try await launch(next)
        try await settleOfflineRefresh(restored, transport: next)
        XCTAssertEqual(restored.selection, task.key)
        let saved = try XCTUnwrap(restored.workspace?.state.records[task.key])
        XCTAssertTrue(saved.supportsWriting)
        XCTAssertFalse(saved.supportsDescriptionEdit)
        XCTAssertEqual(saved.content, final)
        let compact = AccountPanel(model: restored, presentation: presentation, writing: writing, openLocal: {})
        try await render(compact.environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "block-compact", widths: [581, 400], dark: true) { view, _ in
            let editor = try await input(in: view)
            XCTAssertEqual(editor.string, final)
            XCTAssertFalse(try XCTUnwrap(editor.undoManager).canUndo)
            if writing.visible == nil { writing.toggle(task.key) }
            XCTAssertEqual(editor.choices(slash: false, includeBold: false, overflow: [.quote, .codeBlock, .horizontalLine])
                .items.map(\.title), ["Цитата", "Блок кода", "Горизонтальная линия"])
            try await settle()
            let window = try XCTUnwrap(view.window)
            XCTAssertTrue(window.makeFirstResponder(nil))
            let manager = try XCTUnwrap(editor.layoutManager)
            manager.ensureLayout(for: try XCTUnwrap(editor.textContainer))
            for block in MarkdownBlock.blocks(in: editor.string) {
                let glyph = manager.glyphIndexForCharacter(at: block.opening.location)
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
        let (_, fresh, clean) = try await populatedAccount(layout: .blockWriting)
        XCTAssertEqual(clean.state.records[task.key]?.content, final)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
