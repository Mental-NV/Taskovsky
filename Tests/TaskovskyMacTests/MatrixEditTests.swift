import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testMatrixEditNameChoicesRestoreOfflineReplayAndCleanDevice() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .matrixEditor)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        model.showMatrix()
        let window = filterWindow()
        defer { window.close() }
        typealias Selection = PersonalMatrixChoices.Selection
        let original = try XCTUnwrap(PersonalMatrixRules(owner))
        let name = "Later at the dock"
        let normal = "Not Urgent & Unimportant"

        func open(_ level: Int = 4, ru: Bool = false) throws -> AccountMatrixEditor {
            model.editQuadrant(level, rules: try XCTUnwrap(model.matrix?.rules), ru: ru)
            let editor = try XCTUnwrap(model.matrixEditor)
            XCTAssertEqual(editor.draft.level, level)
            XCTAssertFalse(model.canChangeMatrix)
            return editor
        }
        func show(_ editor: AccountMatrixEditor, compact: Bool = false) async throws {
            let size = CGSize(width: compact ? 368 : 510, height: 420)
            let sheet = AccountMatrixEditSheet(model: model, editor: editor, width: size.width, height: size.height)
            window.contentView = NSHostingView(rootView: sheet.environment(\.locale, Locale(identifier: editor.ru ? "ru_RU" : "en_US"))
                .background(Color(nsColor: .windowBackgroundColor)))
            window.setContentSize(size)
            window.center()
            window.appearance = NSAppearance(named: editor.ru ? .darkAqua : .aqua)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(310))
            let text = try field()
            XCTAssertEqual(text.string, editor.draft.name)
            XCTAssertEqual(text.selectedRange(), NSRange(location: text.string.utf16.count, length: 0))
            XCTAssertEqual(window.contentView?.bounds.size, size)
        }
        func frame(_ name: String) async throws {
            try await Task.sleep(for: .milliseconds(150))
            let view = try XCTUnwrap(window.contentView)
            try capture(view, name: "matrix-edit-" + name, width: Int(view.bounds.width))
        }
        func field() throws -> NSTextView { try XCTUnwrap(window.firstResponder as? NSTextView) }
        func type(_ name: String) throws {
            let text = try field()
            text.insertText(name, replacementRange: NSRange(location: 0, length: text.string.utf16.count))
        }
        func choose(_ field: PersonalMatrixChoices.Field, _ ids: [String], _ editor: AccountMatrixEditor,
                    range: PersonalMatrixEdit.Span? = nil) throws {
            var change = Selection(field, draft: editor.draft, options: editor.options)
            change.clear()
            for id in ids { change.set(try XCTUnwrap(change.choices.first { $0.id == id }), true) }
            if let range { change.offsets = range; change.duration = true }
            change.apply(to: &editor.draft)
        }
        func check(_ account: MacAccount, expected: Set<String>, pending: Bool) throws {
            XCTAssertNil(account.matrixError)
            let grid = try XCTUnwrap(account.matrix)
            let card = try XCTUnwrap(grid.quadrants.first { $0.id == 4 })
            XCTAssertEqual(Set(card.rows.map(\.id.id)), expected)
            XCTAssertEqual(grid.rules.quadrants[3]["presentation"], original.quadrants[3]["presentation"])
            XCTAssertEqual(grid.rules.quadrants.prefix(3), original.quadrants.prefix(3))
            XCTAssertEqual(grid.rules.quadrants.map { $0["level"] }, original.quadrants.map { $0["level"] })
            let state = try XCTUnwrap(account.workspace?.state)
            for (key, item) in owner.state.records where key.kind != "matrixSettings" {
                XCTAssertEqual(try state.records[key]?.payload.encoded(), try item.payload.encoded())
            }
            XCTAssertEqual(state.drafts, 0)
            XCTAssertEqual(state.pending, pending ? [grid.rules.key] : [])
        }

        let first = try open(1)
        try await show(first)
        XCTAssertFalse(first.draft.canRestore)
        try await frame("first")
        try await key(window, 53, "\u{1b}")
        XCTAssertNil(model.matrixEditor)
        let edit = try open()
        try await show(edit, compact: true)
        XCTAssertEqual(edit.draft.name, normal)
        try type("")
        XCTAssertEqual(edit.draft.nameIssue, .empty)
        try await frame("empty")
        try await key(window, 36, "\r")
        XCTAssertTrue(edit === model.matrixEditor)
        try type("Dock/4")
        XCTAssertEqual(edit.draft.nameIssue, .invalid)
        try await frame("invalid")
        try type("  \(name) ")
        model.pickQuadrantIcon("⚓", in: edit, remember: true)
        XCTAssertEqual(model.navigation?.listIcons.first, "⚓")
        XCTAssertNil(edit.draft.nameIssue)
        try await frame("named")
        try await key(window, 36, "\r")
        try await waitForIdle(model)
        XCTAssertNil(model.matrixEditor)
        let normalIDs: Set<String> = ["Q-desk", "Q-call"]
        try check(model, expected: normalIDs, pending: true)
        let saved = try XCTUnwrap(model.matrix?.rules.original)
        let discard = try open()
        XCTAssertEqual(discard.draft.name, name)
        XCTAssertEqual(discard.draft.emoji, "⚓")
        // The test host can be inactive. Use pointer selection here, then
        // send Return and Escape to the mounted popup, separate from Save.
        func dates(cancel: Bool) async throws {
            var closes = 0
            let content = MatrixEditChoices(editor: discard, field: .dates) { closes += 1 }
            let host = NSHostingView(rootView: content.background(Color(nsColor: .windowBackgroundColor)))
            window.contentView = host
            window.setContentSize(host.fittingSize)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(320))
            // Select Today or clear it with All in the fixed-width popover.
            try await click(25, cancel ? 23 : 139, window)
            try await frame(cancel ? "popup-clear" : "popup-today")
            try await key(window, cancel ? 53 : 36, cancel ? "\u{1b}" : "\r")
            XCTAssertEqual(closes, 1)
            XCTAssertTrue(model.matrixEditor === discard)
            XCTAssertEqual(discard.draft.dates, [.today])
        }
        try await dates(cancel: false)
        try await dates(cancel: true)
        try await show(discard)
        XCTAssertEqual(discard.caption(.dates), "Today")
        try await frame("today")
        try choose(.dates, [], discard)
        XCTAssertEqual(discard.caption(.dates), "All")
        try choose(.lists, ["folder-Q-folder", "project-Q-list"], discard)
        try choose(.tags, ["tags-tagged", "tag-Q-tag", "tags-untagged"], discard)
        XCTAssertEqual(discard.caption(.tags), "With tags, Waterfront, Without tags")
        XCTAssertEqual(discard.caption(.lists), "Harbor, Dock rounds")
        try type("Discarded quadrant edit")
        model.pickQuadrantIcon("📅", in: discard, remember: true)
        try await frame("discard")
        discard.restore()
        try await frame("restore")
        XCTAssertEqual(try field().string, normal)
        XCTAssertFalse(discard.draft.canRestore)
        try await key(window, 53, "\u{1b}")
        XCTAssertNil(model.matrixEditor)
        XCTAssertEqual(model.matrix?.rules.original, saved)
        XCTAssertEqual(model.navigation?.listIcons.prefix(2), ["📅", "⚓"])
        let scoped = try open(ru: true)
        XCTAssertEqual(scoped.draft.name, name)
        try await show(scoped)
        try choose(.lists, ["folder-Q-folder"], scoped)
        try choose(.tags, ["tag-Q-tag"], scoped)
        try choose(.dates, ["date-thisWeek", "date-today", "date-undated"], scoped, range: .init(from: -1, to: 7))
        scoped.draft.toggleType("task")
        try await frame("scoped-ru")
        model.saveQuadrant(scoped)
        try await waitForIdle(model)
        window.orderOut(nil)
        window.contentView = nil
        try check(model, expected: ["Q-dock"], pending: true)

        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        try check(restored, expected: ["Q-dock"], pending: true)
        XCTAssertEqual(restored.navigation?.listIcons.prefix(2), ["📅", "⚓"])
        restored.editQuadrant(4, rules: try XCTUnwrap(restored.matrix?.rules), ru: false)
        let reopened = try XCTUnwrap(restored.matrixEditor)
        XCTAssertEqual(reopened.draft.name, name)
        XCTAssertEqual(reopened.draft.emoji, "⚓")
        XCTAssertEqual(reopened.draft.span, .init(from: -1, to: 7))
        XCTAssertEqual(reopened.draft.dates, [.undated, .today, .thisWeek])
        restored.cancelQuadrant(reopened)
        restored.saveQuadrant(reopened)
        try check(restored, expected: ["Q-dock"], pending: true)
        try await waitForIdle(restored)
        await retry.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await retry.changes
        let replies = await retry.replies
        XCTAssertEqual(replies.count, 1)
        XCTAssertEqual(replies.first?["results"]?.array?.first?["status"], .string("accepted"))
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let synced = try await launch(http)
        synced.syncNow()
        try await waitForIdle(synced)
        let writes = await http.changes
        XCTAssertEqual(writes.first, lost.last)
        XCTAssertEqual(writes.count, 2)
        for (i, data) in writes.enumerated() {
            let commands = try XCTUnwrap(WireValue.parse(data)["mutations"]?.array)
            XCTAssertEqual(commands.count, 1)
            XCTAssertEqual(commands.first?["kind"], .string("matrixSettings"))
            XCTAssertEqual(commands.first?["baseVersion"], .string(String(i + 1)))
        }
        try check(synced, expected: ["Q-dock"], pending: false)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, _) = try await populatedAccount(layout: .matrixEditor)
        clean.showMatrix()
        try check(clean, expected: ["Q-dock"], pending: false)
        XCTAssertEqual(clean.navigation?.listIcons, [])
        clean.editQuadrant(4, rules: try XCTUnwrap(clean.matrix?.rules), ru: true)
        let reset = try XCTUnwrap(clean.matrixEditor)
        XCTAssertEqual(reset.draft.name, name)
        reset.restore()
        clean.saveQuadrant(reset)
        try await waitForIdle(clean)
        clean.syncNow()
        try await waitForIdle(clean)
        try check(clean, expected: normalIDs, pending: false)
        XCTAssertEqual(clean.matrix?.rules.quadrants[3]["name"], .string(""))
        XCTAssertEqual(clean.matrix?.rules.quadrants[3]["emoji"], .string(""))
        XCTAssertEqual(clean.matrix?.rules.quadrants[3]["scope"]?["folderIds"], .array([]))
        clean.signOut()
        try await waitForIdle(clean)
    }
}
