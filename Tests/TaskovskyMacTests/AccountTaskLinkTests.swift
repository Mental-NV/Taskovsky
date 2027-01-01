import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testWritingTaskLinksCancelResolveAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .taskLinks)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func find(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(owner.state.records.values.first { $0.key.id == id })
        }
        let task = try find("W-links"), target = try find("W-beacon"), done = try find("W-complete")
        let address = try XCTUnwrap(owner.taskAddress(target))
        let completed = try XCTUnwrap(owner.taskAddress(done))
        let first = "See [Mooring beta](" + address + ")"
        let both = first + " and [Mooring completed](" + completed + ")"
        let final = both + " [[alpha"
        XCTAssertEqual(task.content, "")
        XCTAssertNil(owner.taskAddress(try find("W-trash")))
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

        let session = try XCTUnwrap(model.workspace?.session)
        func follow(_ value: String) {
            model.followTaskLink(value, from: task.key, session: session, russian: false)
        }
        model.changeDescription("Keep my draft", of: task)
        follow(address.replacingOccurrences(of: "W-beacon", with: "W-trash"))
        XCTAssertTrue(model.status.contains("unavailable"))
        follow(address.replacingOccurrences(of: "127.0.0.1", with: "localhost"))
        model.followTaskLink(address, from: task.key, session: UUID(), russian: false)
        XCTAssertEqual(model.selection, task.key)
        XCTAssertEqual(model.detailDraft?.text.content, "Keep my draft")
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.changeDescription(String(repeating: "a", count: 32_769), of: task)
        follow(address)
        try await waitForIdle(model)
        XCTAssertEqual(model.selection, task.key)
        XCTAssertTrue(model.detailDraft?.error?.contains("32,768") == true)
        model.cancelDetail()
        follow(completed)
        XCTAssertEqual(model.navigation?.closedView, .completed)
        XCTAssertEqual(model.selection, done.key)
        model.navigate(to: "W-bay")
        let parent = try find("W-survey"), radio = try find("W-radio")
        model.toggleBranch(parent.key)
        XCTAssertFalse(model.visibleRows.contains { $0.record.key == radio.key })
        model.navigate(to: owner.inbox)
        model.selection = task.key
        follow(address.replacingOccurrences(of: "W-beacon", with: "W-radio"))
        XCTAssertEqual(model.navigation?.project, "W-bay")
        XCTAssertEqual(model.selection, radio.key)
        XCTAssertTrue(model.visibleRows.contains { $0.record.key == radio.key })
        model.navigate(to: owner.inbox)
        model.selection = task.key

        try await render(panel, name: "link-original", widths: [1140]) { view, width in
            let editor = try await input(in: view)
            let window = try XCTUnwrap(view.window)
            XCTAssertTrue(window.makeFirstResponder(editor))
            let history = try XCTUnwrap(editor.undoManager)
            @MainActor func key(_ code: UInt16) throws -> Bool {
                try editor.links.handle(XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                    modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                    characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)))
            }
            @MainActor func type(_ text: String) async throws {
                editor.breakUndoCoalescing()
                editor.insertText(text, replacementRange: editor.selectedRange())
                editor.breakUndoCoalescing()
                try await settle()
                XCTAssertTrue(editor.canFormat)
                XCTAssertTrue(window.firstResponder === editor, String(describing: window.firstResponder))
                XCTAssertNotNil(MarkdownLink.Query(editor.string, selection: editor.selectedRange()))
                editor.links.refreshSuggestions()
                if editor.links.matches.isEmpty {
                    let caret = editor.firstRect(forCharacterRange: editor.selectedRange(), actualRange: nil)
                    XCTFail("Caret \(caret), view \(editor.visibleRect), local \(editor.convert(window.convertFromScreen(caret), from: nil))")
                }
            }
            try await type("See [[moor")
            XCTAssertEqual(editor.links.matches.map(\.id), [try find("W-lead").key, target.key, done.key])
            XCTAssertTrue(try key(126))
            XCTAssertEqual(editor.links.selected, 2)
            XCTAssertTrue(try key(125))
            XCTAssertEqual(editor.links.selected, 0)
            XCTAssertTrue(try key(125))
            XCTAssertTrue(try key(36))
            XCTAssertEqual(editor.string, first)
            try await settle()
            history.undo()
            XCTAssertEqual(editor.string, "See [[moor")
            try await settle()
            history.redo()
            XCTAssertEqual(editor.string, first)
            try await settle()
            editor.setSelectedRange(NSRange(location: first.utf16.count, length: 0))
            try await type(" and [[completed")
            XCTAssertEqual(editor.links.matches.map(\.id), [done.key])
            editor.links.accept(done.key)
            XCTAssertEqual(editor.string, both)
            try await settle()
            try await type(" [[alpha")
            XCTAssertTrue(try key(53))
            XCTAssertTrue(editor.links.matches.isEmpty)
            XCTAssertEqual(editor.string, final)
            XCTAssertEqual(model.detailDraft?.text.content, final)
            XCTAssertFalse(try XCTUnwrap(model.detailDraft).introducesStructure)
            editor.setSelectedRange(NSRange(location: 5, length: 0))
            let menu = NSMenu()
            editor.links.addItems(to: menu)
            XCTAssertEqual(menu.item(withTitle: "Open Task Link")?.representedObject as? String, address)
            XCTAssertNotNil(menu.item(withTitle: "Edit Link…"))
            try capture(view, name: "link-accepted", width: width)
            XCTAssertTrue(editor.links.follow(at: 5))
            try await waitForIdle(model)
            XCTAssertEqual(model.selection, target.key)
            XCTAssertNil(model.detailDraft)
            XCTAssertEqual(model.workspace?.state.pending, [task.key])
            XCTAssertEqual(model.workspace?.state.records[task.key]?.content, final)
        }
        let next = SearchReplayTransport(origin: origin)
        let restored = try await launch(next)
        try await settleOfflineRefresh(restored, transport: next)
        XCTAssertEqual(restored.selection, target.key)
        restored.selection = task.key
        let compact = AccountPanel(model: restored, presentation: presentation, writing: writing, openLocal: {})
        try await render(compact.environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "link-compact", widths: [581, 400], dark: true) { view, _ in
            let editor = try await input(in: view)
            XCTAssertEqual(editor.string, final)
            XCTAssertTrue(editor.isEditable)
            XCTAssertEqual(MarkdownLink.spans(in: editor.string).map(\.address), [address, completed])
            XCTAssertFalse(try XCTUnwrap(editor.undoManager).canUndo)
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
        let (_, fresh, clean) = try await populatedAccount(layout: .taskLinks)
        XCTAssertEqual(clean.state.records[task.key]?.content, final)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
