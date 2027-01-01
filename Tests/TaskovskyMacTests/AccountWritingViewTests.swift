import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testWritingViewsRetainCaretAndGuardDetachedChanges() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .writingViews)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func find(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(owner.state.records.values.first { $0.key.id == id })
        }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let account = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            account.restore()
            try await waitForIdle(account)
            return account
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        defer { for editor in Array(model.taskWindows.values) { editor.window.close() } }
        let task = try find("W-log"), tide = try find("W-tide"), other = try find("W-other")
        let initial = "Retain the opening\nReplace this line"
        let edited = "Retain the opening\nMeasured in immersive view after resize"
        let final = edited + "\nConfirmed in separate detail"
        let long = try XCTUnwrap(tide.content)
        let writing = AccountWriting()
        let presentation = AccountDetailPresentation()
        let panel = AccountPanel(model: model, presentation: presentation, writing: writing, openLocal: {})
        func settle(_ view: NSView) async throws {
            try await Task.sleep(for: .milliseconds(55))
            view.layoutSubtreeIfNeeded()
        }
        func wait(_ editor: AccountTaskWindow) async throws {
            for _ in 0..<200 where editor.saving { try await Task.sleep(for: .milliseconds(15)) }
            XCTAssertFalse(editor.saving)
        }
        func close(_ editor: AccountTaskWindow) async throws {
            editor.window.performClose(nil)
            try await wait(editor)
            XCTAssertNil(model.taskWindows[editor.item.key])
        }
        model.openTaskWindow(try find("W-trash"))
        XCTAssertTrue(model.taskWindows.isEmpty)
        let hidden = try find("W-hidden")
        model.openTaskWindow(hidden)
        let archived = try XCTUnwrap(model.taskWindows[hidden.key])
        XCTAssertFalse(archived.editable)
        archived.edit { $0.title = "Do not write" }
        XCTAssertFalse(archived.dirty)
        try await close(archived)
        let locked = try find("W-locked")
        model.openTaskWindow(locked)
        let protected = try XCTUnwrap(model.taskWindows[locked.key])
        XCTAssertFalse(protected.item.supportsWriting)
        protected.edit { $0.content = "Do not flatten" }
        XCTAssertFalse(protected.dirty)
        try await close(protected)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)

        let card = try find("W-card")
        model.navigate(to: "W-board")
        XCTAssertEqual(model.currentBoard, "W-board")
        let board = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 700, height: 500),
                             styleMask: [.titled], backing: .buffered, defer: false)
        board.isReleasedWhenClosed = false
        board.center()
        board.orderFront(nil)
        model.primaryWindow = board
        model.openTaskWindow(card, fromBoard: true)
        let sheet = try XCTUnwrap(model.taskWindows[card.key])
        try await settle(try XCTUnwrap(sheet.window.contentView))
        XCTAssertTrue(sheet.window.sheetParent === board)
        XCTAssertEqual(sheet.window.frame.size, CGSize(width: 450, height: 368))
        try await close(sheet)
        XCTAssertEqual(model.selection, card.key)
        XCTAssertNil(model.navigation?.taskFrames?[card.key.id])
        model.primaryWindow = nil
        board.close()
        model.navigate(to: owner.inbox)
        model.selection = task.key
        model.changeTitle("", of: task)
        model.openTaskWindow(task)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertTrue(model.taskWindows.isEmpty)
        model.cancelDetail()
        let size = CGSize(width: 526, height: 420)
        try await render(panel, name: "views-return", widths: [1140]) { view, width in
            let input = try XCTUnwrap(writing.input)
            let window = try XCTUnwrap(view.window)
            model.primaryWindow = window
            defer { model.primaryWindow = nil }
            XCTAssertEqual(input.string, initial)
            XCTAssertTrue(window.makeFirstResponder(input))
            let range = (initial as NSString).range(of: "Replace this line")
            input.setSelectedRange(range)
            writing.toggle(task.key)
            writing.switchPage(other.key)
            XCTAssertNil(writing.immersive)
            writing.switchPage(task.key)
            try await settle(view)
            XCTAssertTrue(writing.input === input && window.firstResponder === input)
            XCTAssertEqual(input.selectedRange(), range)
            XCTAssertTrue(input.writingPage)
            XCTAssertNil(model.detailDraft)
            try capture(view, name: "views-selection", width: width)
            input.insertText("Measured in immersive view", replacementRange: input.selectedRange())
            let history = try XCTUnwrap(input.undoManager)
            try await settle(view)
            history.undo()
            XCTAssertEqual(input.string, initial)
            history.redo()
            XCTAssertEqual(input.string, "Retain the opening\nMeasured in immersive view")
            writing.switchPage(task.key)
            try await settle(view)
            XCTAssertTrue(writing.input === input && window.firstResponder === input)
            XCTAssertEqual(input.selectedRange().location, input.string.utf16.count)
            writing.switchPage(task.key)
            try await settle(view)
            XCTAssertTrue(writing.input === input && window.firstResponder === input)
            window.setContentSize(CGSize(width: 400, height: 400))
            try await settle(view)
            XCTAssertFalse(presentation.hidden)
            XCTAssertTrue(writing.input === input && window.firstResponder === input)
            XCTAssertFalse(model.savingDetail)
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
            input.insertText(" after resize", replacementRange: input.selectedRange())
            XCTAssertEqual(input.string, edited)
            input.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            try await settle(view)
            XCTAssertNil(writing.immersive)
            XCTAssertEqual(model.detailDraft?.text.content, edited)
            XCTAssertTrue(writing.input === input && window.firstResponder === input)
            XCTAssertEqual(input.selectedRange().location, edited.utf16.count)
            try capture(view, name: "views-narrow", width: 400)
            window.setContentSize(CGSize(width: 1140, height: 780))
            try await settle(view)
            model.openTaskWindow(task)
            try await waitForIdle(model)
            let first = try XCTUnwrap(model.taskWindows[task.key])
            XCTAssertEqual(first.text.content, edited)
            XCTAssertEqual(first.window.level, .floating)
            XCTAssertEqual(first.window.frame.size, CGSize(width: 406, height: 320))
            model.openTaskWindow(task)
            XCTAssertTrue(first === model.taskWindows[task.key])
            let second = try XCTUnwrap(first.window.contentView)
            try await settle(second)
            first.edit { $0.title = "" }
            first.window.performClose(nil)
            try await wait(first)
            XCTAssertNotNil(first.error)
            XCTAssertTrue(first.window.isVisible)
            XCTAssertTrue(first.dirty)
            XCTAssertEqual(model.workspace?.state.records[task.key]?.title, task.title)
            try await settle(second)
            try capture(second, name: "views-refused", width: 406)
            var allowQuit: Bool?
            model.saveAllEditors { allowQuit = $0 }
            try await wait(first)
            XCTAssertEqual(allowQuit, false)
            XCTAssertTrue(model.hasWindowDraft)
            first.cancel()
            XCTAssertEqual(first.text.title, task.title)
            let body = try XCTUnwrap(first.writing.input)
            XCTAssertTrue(first.window.makeFirstResponder(body))
            body.setSelectedRange(NSRange(location: edited.utf16.count, length: 0))
            body.insertText(" drop this", replacementRange: body.selectedRange())
            body.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            XCTAssertEqual(body.string, edited)
            XCTAssertFalse(first.dirty)
            first.window.setFrame(CGRect(origin: first.window.frame.origin, size: size), display: true)
            model.selection = other.key
            try await settle(second)
            XCTAssertEqual(model.selection, other.key)
            body.setSelectedRange(NSRange(location: edited.utf16.count, length: 0))
            body.insertText("\nConfirmed in separate detail", replacementRange: body.selectedRange())
            XCTAssertEqual(first.text.content, final)
            try await settle(second)
            try capture(second, name: "views-separate", width: 526)
            try await close(first)
            XCTAssertEqual(model.workspace?.state.records[task.key]?.content, final)
            XCTAssertEqual(model.selection, other.key)
            XCTAssertEqual(model.navigation?.taskFrames?[task.key.id]?.size, size)
            model.selection = task.key
            try await settle(view)
        }

        model.selection = tide.key
        presentation.show()
        try await render(panel.environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "views-bottom", widths: [400], dark: true) { view, width in
            // The host starts docked. Shrinking it intentionally hides detail until the row reopens.
            presentation.show()
            try await settle(view)
            let input = try XCTUnwrap(writing.input)
            XCTAssertTrue(input.window === view.window)
            XCTAssertEqual(input.owner, tide.key)
            let window = try XCTUnwrap(view.window)
            model.openTaskWindow(tide)
            let stale = try XCTUnwrap(model.taskWindows[tide.key])
            stale.edit { $0.content += " losing edit" }
            XCTAssertTrue(window.makeFirstResponder(input))
            input.moveToEndOfDocument(nil)
            writing.toggle(tide.key)
            writing.switchPage(tide.key)
            try await settle(view)
            XCTAssertEqual(writing.immersive, tide.key)
            XCTAssertTrue(window.firstResponder === input)
            XCTAssertEqual(input.selectedRange().location, long.utf16.count)
            input.insertText(" verified", replacementRange: input.selectedRange())
            try await settle(view)
            XCTAssertEqual(input.string, long + " verified")
            XCTAssertGreaterThan(input.visibleRect.minY, 0)
            let end = input.firstRect(forCharacterRange: input.selectedRange(), actualRange: nil)
            let viewport = window.convertToScreen(input.convert(input.visibleRect, to: nil))
            XCTAssertTrue(viewport.insetBy(dx: -1, dy: -1).contains(end), "\(end) outside \(viewport)")
            try capture(view, name: "views-last-line", width: width)
            writing.switchPage(tide.key)
            try await settle(view)
            XCTAssertTrue(writing.input === input)
            XCTAssertEqual(input.selectedRange().location, (long + " verified").utf16.count)
            let returned = input.firstRect(forCharacterRange: input.selectedRange(), actualRange: nil)
            let compact = window.convertToScreen(input.convert(input.visibleRect, to: nil))
            XCTAssertTrue(compact.insetBy(dx: -1, dy: -1).contains(returned), "\(returned) outside \(compact)")
            model.saveDetail()
            try await waitForIdle(model)
            XCTAssertTrue(stale.changed)
            try await close(stale)
            XCTAssertEqual(model.workspace?.state.records[tide.key]?.content, long + " verified")
            let drafts = try await model.client.parkedDrafts(session: try XCTUnwrap(model.workspace?.session))
            XCTAssertEqual(drafts.map(\.content), [long + " losing edit"])
            XCTAssertEqual(drafts.map(\.reason), ["editor_base_changed"])
        }
        XCTAssertEqual(Set(try XCTUnwrap(model.workspace?.state.pending)), [task.key, tide.key])
        let next = SearchReplayTransport(origin: origin)
        let restored = try await launch(next)
        try await settleOfflineRefresh(restored, transport: next)
        restored.openTaskWindow(task)
        let opened = try XCTUnwrap(restored.taskWindows[task.key])
        XCTAssertEqual(opened.window.frame.size, size)
        XCTAssertEqual(opened.text.content, final)
        XCTAssertEqual(restored.workspace?.state.drafts, 1)
        opened.window.performClose(nil)
        await next.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await next.changes
        let retry = SearchReplayTransport(origin: origin)
        await retry.connect(dropping: false)
        let synced = try await launch(retry)
        synced.syncNow()
        try await waitForIdle(synced)
        let replayed = await retry.changes
        XCTAssertFalse(lost.isEmpty)
        XCTAssertEqual(lost.last, replayed.first)
        XCTAssertTrue(synced.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(synced.workspace?.state.drafts, 1)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, fresh, clean) = try await populatedAccount(layout: .writingViews)
        XCTAssertEqual(clean.state.records[task.key]?.content, final)
        XCTAssertEqual(clean.state.records[tide.key]?.content, long + " verified")
        XCTAssertNil(fresh.navigation?.taskFrames)
        fresh.openTaskWindow(task)
        fresh.signOut()
        try await waitForIdle(fresh)
        XCTAssertTrue(fresh.taskWindows.isEmpty)
    }
}
