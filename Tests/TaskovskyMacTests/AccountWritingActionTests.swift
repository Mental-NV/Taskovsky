import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {

    func testWritingWordBoundariesAndCatalog() throws {
        let value = "🧭\r\ne\u{301}te’s don't было\nwind"
        for token in ["e\u{301}te’s", "don't", "было", "wind"] {
            let range = (value as NSString).range(of: token)
            for i in range.location...NSMaxRange(range) {
                let word = try XCTUnwrap(WritingWord(value, at: i))
                XCTAssertEqual(word.range, range)
                XCTAssertEqual(word.value, token)
                XCTAssertTrue(word.stillPresent(in: value))
                XCTAssertFalse(word.stillPresent(in: ""))
            }
        }
        XCTAssertNil(WritingWord(value, at: 1))
        XCTAssertNil(WritingWord(value, at: -1))
        XCTAssertNil(WritingWord(value, at: NSNotFound))
        XCTAssertNil(WritingWord("123 #", at: 1))
        XCTAssertNil(WritingWord("wind\n", at: 5))
        let glyph = "👩🏽‍🏫"
        for i in 1..<glyph.utf16.count {
            XCTAssertFalse(WritingWord.aligned(NSRange(location: i, length: 0), in: glyph))
        }
        XCTAssertFalse(WritingWord.aligned(NSRange(location: 1, length: 0), in: "e\u{301}"))
        XCTAssertFalse(WritingWord.aligned(NSRange(location: NSNotFound, length: 0), in: ""))
        XCTAssertEqual(ListIconCatalog.shared?.search(glyph).first?.glyph, glyph)
    }

    func testWritingActionsCancelCheckIgnoreUndoAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .writingActions)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func find(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(owner.state.records.values.first { $0.key.id == id })
        }
        let task = try find("W-log"), other = try find("W-spell"), styled = try find("W-styled")
        let original = "An incorect reading", glyph = "👩🏽‍🏫", final = "An incorrect reading" + glyph
        XCTAssertEqual(task.content, original)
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


        @MainActor func select(_ title: String, in menu: NSMenu) throws {
            let item = try XCTUnwrap(menu.item(withTitle: title))
            XCTAssertTrue(item.isEnabled)
            menu.performActionForItem(at: menu.index(of: item))
        }
        model.selection = styled.key
        try await render(panel, name: "actions-styled", widths: [1140]) { view, _ in
            let editor = try await input(in: view)
            XCTAssertTrue(view.window?.makeFirstResponder(editor) == true)
            let range = NSRange(location: 2, length: 4)
            editor.setSelectedRange(range)
            let insertion = try XCTUnwrap(editor.actions.insertion())
            editor.actions.finish(insertion, with: nil)
            XCTAssertEqual(editor.selectedRange(), range)
            XCTAssertEqual(editor.string, styled.content)
            XCTAssertTrue(model.navigation?.listIcons.isEmpty == true)
            editor.actions.finish(insertion, with: "not in catalog")
            XCTAssertNil(model.detailDraft)
            editor.actions.finish(insertion, with: glyph)
            XCTAssertEqual(Array(editor.string.utf8), Array("**👩🏽‍🏫** e\u{301}\r\nAn incorect reading".utf8))
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 2 + glyph.utf16.count, length: 0))
            try await settle()
            editor.actions.finish(insertion, with: "💼")
            XCTAssertEqual(model.navigation?.listIcons, [glyph])
            editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            XCTAssertNil(model.detailDraft)
            try await settle()
            XCTAssertEqual(editor.string, styled.content)
            editor.setSelectedRange(range)
            editor.actions.finish(try XCTUnwrap(editor.actions.insertion()), with: "")
            XCTAssertEqual(editor.string, "**** e\u{301}\r\nAn incorect reading")
            editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            XCTAssertNil(model.detailDraft)
            try await settle()
            XCTAssertEqual(editor.string, styled.content)
        }
        model.selection = other.key
        try await render(panel, name: "actions-ignore", widths: [1140]) { view, _ in
            let editor = try await input(in: view)
            XCTAssertTrue(view.window?.makeFirstResponder(editor) == true)
            XCTAssertTrue(model.navigation?.checksSpelling == true)
            editor.actions.lookup = { _ in [] }
            let empty = editor.writingMenu(at: 4)
            XCTAssertFalse(try XCTUnwrap(empty.item(withTitle: "No spelling suggestions")).isEnabled)
            editor.actions.lookup = { _ in ["a", "a", "b", "c", "d", "e", "f", "g", "h", "i"] }
            let limited = editor.writingMenu(at: 3)
            XCTAssertEqual(limited.items.prefix(9).map(\.title), ["a", "b", "c", "d", "e", "f", "g", "h", "Ignore Spelling"])
            try select("Ignore Spelling", in: empty)
            XCTAssertNil(editor.writingMenu(at: 4).item(withTitle: "Ignore Spelling"))
            XCTAssertTrue(view.window?.firstResponder === editor)
            XCTAssertNil(model.detailDraft)
            editor.replaceSource(NSRange(location: 3, length: 8), with: "INCORECT")
            try await settle()
            XCTAssertNil(editor.writingMenu(at: 4).item(withTitle: "Ignore Spelling"))
            try select("a", in: limited)
            XCTAssertEqual(editor.string, "An INCORECT reading")
            editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            XCTAssertNil(model.detailDraft)
        }
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.selection = task.key
        try await render(panel, name: "actions-saved", widths: [1140]) { view, width in
            let editor = try await input(in: view)
            let window = try XCTUnwrap(view.window)
            XCTAssertTrue(window.makeFirstResponder(editor))
            try capture(view, name: "actions-original", width: width)
            let history = try XCTUnwrap(editor.undoManager)
            editor.actions.lookup = { $0 == "incorect" ? ["incorrect"] : nil }
            editor.setSelectedRange(NSRange(location: original.utf16.count, length: 0))
            let stale = editor.writingMenu(at: 5)
            XCTAssertEqual(stale.items.first?.title, "incorrect")
            XCTAssertNotNil(stale.item(withTitle: "Insert Emoji…"))
            XCTAssertNil(editor.writingMenu(at: 15).item(withTitle: "incorrect"))
            let insert = try XCTUnwrap(editor.actions.insertion())
            editor.isEditable = false
            editor.actions.finish(insert, with: glyph)
            try select("incorrect", in: stale)
            XCTAssertTrue(editor.writingMenu(at: 5).items.isEmpty)
            XCTAssertEqual(editor.string, original)
            editor.isEditable = true
            editor.replaceSource(NSRange(location: 3, length: 8), with: "changed")
            try await settle()
            try select("incorrect", in: stale)
            XCTAssertEqual(editor.string, "An changed reading")
            editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            XCTAssertNil(model.detailDraft)
            try await settle()
            XCTAssertEqual(editor.string, original)
            editor.setSelectedRange(NSRange(location: original.utf16.count, length: 0))
            let current = try XCTUnwrap(editor.actions.insertion())
            editor.actions.finish(current, with: nil)
            XCTAssertNil(model.detailDraft)
            editor.actions.finish(current, with: glyph)
            XCTAssertEqual(editor.string, original + glyph)
            XCTAssertTrue(window.firstResponder === editor)
            try await settle()
            try select("incorrect", in: editor.writingMenu(at: 11))
            XCTAssertEqual(editor.string, final)
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 12, length: 0))
            try await settle()
            history.undo()
            XCTAssertEqual(editor.string, original + glyph)
            try await settle()
            try select("incorrect", in: editor.writingMenu(at: 3))
            XCTAssertEqual(editor.string, final)
            XCTAssertEqual(model.detailDraft?.text.content, final)
            try await settle()
            let toggle = try XCTUnwrap(editor.writingMenu(at: 4).item(withTitle: "Spelling")?.submenu)
            try select("Turn off spelling check", in: toggle)
            XCTAssertTrue(model.navigation?.checksSpelling == false)
            editor.actions.lookup = { _ in XCTFail("disabled dictionary"); return nil }
            XCTAssertNil(editor.writingMenu(at: 5).item(withTitle: "Ignore Spelling"))
            try capture(view, name: "actions-corrected", width: width)
            model.saveDetail()
            try await waitForIdle(model)
            XCTAssertEqual(model.workspace?.state.pending, [task.key])
            XCTAssertEqual(model.workspace?.state.records[task.key]?.content, final)
        }
        let next = SearchReplayTransport(origin: origin)
        let restored = try await launch(next)
        try await settleOfflineRefresh(restored, transport: next)
        XCTAssertEqual(restored.selection, task.key)
        XCTAssertEqual(restored.navigation?.listIcons, [glyph])
        XCTAssertTrue(restored.navigation?.checksSpelling == false)
        let compact = AccountPanel(model: restored, presentation: presentation, writing: writing, openLocal: {})
        try await render(compact.environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "actions-compact", widths: [581, 400], dark: true) { view, width in
            let editor = try await input(in: view)
            XCTAssertEqual(editor.string, final)
            XCTAssertFalse(try XCTUnwrap(editor.undoManager).canUndo)
            if width == 400 {
                let toggle = try XCTUnwrap(editor.writingMenu(at: 4).item(withTitle: "Правописание")?.submenu)
                try select("Включить проверку", in: toggle)
                XCTAssertTrue(restored.navigation?.checksSpelling == true)
            }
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
        let (_, fresh, clean) = try await populatedAccount(layout: .writingActions)
        XCTAssertEqual(clean.state.records[task.key]?.content, final)
        XCTAssertTrue(fresh.navigation?.checksSpelling == true)
        XCTAssertTrue(fresh.navigation?.listIcons.isEmpty == true)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
