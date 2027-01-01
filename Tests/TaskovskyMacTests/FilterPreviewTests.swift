import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func filterWindow() -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 510, height: 408),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    func showFilterSheet(_ window: NSWindow, model: MacAccount, editor: AccountFilterEditor, owner: AccountWorkspace,
                         russian: Bool = false) async throws {
        let size = CGSize(width: russian ? 368 : 510, height: 408)
        let sheet = AccountSavedFilterSheet(model: model, editor: editor, owner: owner, width: size.width, height: size.height)
        window.contentView = NSHostingView(rootView: sheet.environment(\.locale, Locale(identifier: russian ? "ru_RU" : "en_US"))
            .background(Color(nsColor: .windowBackgroundColor)))
        window.setContentSize(size)
        window.center()
        window.appearance = NSAppearance(named: russian ? .darkAqua : .aqua)
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(300))
    }

    func filterFrame(_ window: NSWindow, _ name: String) throws {
        let view = try XCTUnwrap(window.contentView)
        view.layoutSubtreeIfNeeded()
        try capture(view, name: "preview-filter-" + name, width: Int(view.bounds.width))
    }

    func testFilterPreviewGroupingFocusCancellationAndConfirmedSave() async throws {
        let (_, model, owner) = try await populatedAccount(layout: .previewFilter)
        let window = filterWindow()
        defer { window.close() }
        model.newFilter()
        let editor = try XCTUnwrap(model.filterEditor)
        editor.switchMode(advanced: true)
        model.previewFilter(editor)
        XCTAssertFalse(editor.previewing)
        editor.switchMode(advanced: false)
        model.previewFilter(editor)
        XCTAssertTrue(editor.previewing)
        model.saveFilter(editor)
        XCTAssertFalse(editor.previewing)
        XCTAssertTrue(editor.touched)
        XCTAssertEqual(editor.draft.issue, .empty)
        editor.rename("On site")
        model.previewFilter(editor)
        XCTAssertTrue(editor.previewing)
        model.saveFilter(editor)
        XCTAssertFalse(editor.previewing)
        XCTAssertEqual(editor.draft.issue, .duplicate)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        editor.rename("Harbor review")
        let id = editor.draft.key
        model.previewFilter(editor)
        try await showFilterSheet(window, model: model, editor: editor, owner: owner)
        let groups = model.filterPreview(editor)
        let ids = Set(groups.flatMap(\.rows).map(\.id))
        let rows = try XCTUnwrap(groups.first { $0.id == "A-board" })
        XCTAssertTrue(ids.contains { $0.id == "A-abandoned" })
        XCTAssertFalse(ids.contains { $0.id == "A-trash" })
        XCTAssertEqual(rows.rows.map(\.id.id), ["A-root", "A-level1", "A-level2", "A-level3", "A-level4", "A-note"])
        XCTAssertEqual(rows.rows.map(\.depth), [0, 1, 2, 3, 4, 0])
        XCTAssertEqual(rows.rows.map(\.hasChildren), [true, true, true, true, false, false])
        XCTAssertEqual(rows.visibleRows(folded: [rows.rows[1].id]).map(\.id.id), ["A-root", "A-level1", "A-note"])
        XCTAssertEqual(rows.visibleRows(folded: [rows.rows[0].id, rows.rows[1].id]).map(\.id.id), ["A-root", "A-note"])
        let first = try XCTUnwrap(groups.first)
        XCTAssertEqual(first.id, "R-north")
        try filterFrame(window, "all")
        try await key(window, 49, " ")
        XCTAssertEqual(editor.foldedProjects, [first.id])
        XCTAssertTrue(editor.previewing)
        try filterFrame(window, "fold")
        try await key(window, 36, "\r")
        XCTAssertTrue(editor.foldedProjects.isEmpty)
        XCTAssertTrue(editor.previewing)
        try await key(window, 53, "\u{1b}")
        XCTAssertFalse(editor.previewing)
        XCTAssertTrue(model.filterEditor === editor)
        XCTAssertEqual(try XCTUnwrap(window.firstResponder as? NSTextView).string, "Harbor review")
        editor.draft.rule.words = "Unlisted antenna model"
        model.previewFilter(editor)
        XCTAssertTrue(model.filterPreview(editor).isEmpty)
        try await showFilterSheet(window, model: model, editor: editor, owner: owner, russian: true)
        try filterFrame(window, "empty")
        try await key(window, 53, "\u{1b}")
        XCTAssertFalse(editor.previewing)
        XCTAssertTrue(window.firstResponder is NSTextView)
        XCTAssertEqual(editor.draft.rule.words, "Unlisted antenna model")
        editor.draft.rule.words = ""
        editor.switchMode(advanced: true)
        XCTAssertEqual(editor.draft.rule.advanced?.issue, .incomplete)
        editor.draft.rule.advanced?.replace(0, with: .group(.all, [
            .choice(.project("A-board")), .not(.choice(.status("abandoned")))
        ]))
        let cards = editor.draft.rule.advanced
        try await Task.sleep(for: .milliseconds(200))
        model.previewFilter(editor)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(model.filterPreview(editor).map(\.id), ["A-board"])
        try filterFrame(window, "branch")
        try await key(window, 125, "\u{f701}")
        try await key(window, 49, " ")
        XCTAssertEqual(editor.foldedTasks, [rows.rows[0].id])
        XCTAssertEqual(model.filterPreview(editor).first?.rows.count, 6)
        try await key(window, 53, "\u{1b}")
        XCTAssertFalse(editor.previewing)
        XCTAssertEqual(editor.draft.rule.advanced, cards)
        XCTAssertTrue(window.firstResponder is NSTextView)
        XCTAssertNil(model.workspace?.state.records[id])
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        editor.switchMode(advanced: false)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(editor.draft.rule.empty)
        model.previewFilter(editor)
        XCTAssertTrue(editor.foldedTasks.isEmpty)
        XCTAssertTrue(editor.previewing)
        model.saveFilter(editor)
        try await waitForIdle(model)
        XCTAssertNil(model.filterEditor)
        model.syncNow()
        try await waitForIdle(model)
        func verify(_ account: MacAccount) throws {
            let current = try XCTUnwrap(account.workspace)
            let navigation = try XCTUnwrap(account.navigation)
            XCTAssertEqual(navigation.filterID, id.id)
            XCTAssertEqual(current.state.records[id]?.version, 1)
            XCTAssertEqual(current.state.records[id]?.payload["conditions"], .array([]))
            XCTAssertTrue(current.state.pending.isEmpty)
            XCTAssertEqual(Set(navigation.results(AccountSearch(current)).map(\.id)), ids)
            for (key, row) in owner.state.records { XCTAssertEqual(current.state.records[key]?.payload, row.payload) }
        }
        try verify(model)
        window.contentView = nil
        model.signOut()
        try await waitForIdle(model)
        let (_, fresh, _) = try await populatedAccount(layout: .previewFilter)
        fresh.showFilter(id.id)
        try verify(fresh)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
