import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testMixedListNoteFilterKeepsIdentityThroughPreviewEscapeAndReplay() async throws {
        let (root, first, owner) = try await populatedAccount(layout: .noteFilter)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        first.navigate(to: "N-mixed")
        let task = try XCTUnwrap(first.visibleRows.first { $0.id == "N-radio" }?.record)
        let note = try XCTUnwrap(first.visibleRows.first { $0.id == "N-station" }?.record)
        XCTAssertEqual(task.title, note.title)
        XCTAssertEqual(task.itemTypeLabel(ru: false), "Task")
        XCTAssertEqual(note.itemTypeLabel(ru: true), "Заметка")
        XCTAssertEqual(note.titleFieldLabel(ru: false), "Note title")
        XCTAssertEqual(task.titleFieldLabel(ru: true), "Название задачи")
        XCTAssertFalse(owner.canToggleCompletion(note))
        XCTAssertTrue(owner.canToggleCompletion(task))
        for layout in [PersonalListDraft.Layout.board, .list] {
            first.chooseLayout(layout, for: try XCTUnwrap(first.lists?.projectsByID["N-mixed"]))
            try await waitForIdle(first)
            first.syncNow()
            try await waitForIdle(first)
            XCTAssertEqual(first.currentBoard, layout == .board ? "N-mixed" : nil)
            XCTAssertEqual(Set(first.visibleRows.map(\.record.key)), [task.key, note.key])
            XCTAssertTrue(first.workspace?.state.pending.isEmpty == true, first.status)
            try await render(AccountPanel(model: first, openLocal: {}), name: "mixed-\(layout.rawValue)", widths: [1140])
        }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let offline = SearchReplayTransport(origin: origin)
        let model = try await launch(offline)
        model.syncNow()
        try await waitForIdle(model)
        let offlineAttempts = await offline.offlineRefreshes
        XCTAssertGreaterThan(offlineAttempts, 0)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let current = try XCTUnwrap(model.workspace)
        let options = FilterChoices(current)
        let window = filterWindow()
        defer { window.close() }
        model.newFilter()
        let abandoned = try XCTUnwrap(model.filterEditor)
        abandoned.rename("Invalid/name")
        model.saveFilter(abandoned)
        XCTAssertNotNil(abandoned.draft.issue)
        abandoned.rename("Unused")
        try await showFilterSheet(window, model: model, editor: abandoned, owner: current)
        try await key(window, 53, "\u{1b}")
        XCTAssertNil(model.filterEditor)
        model.newFilter()
        model.saveFilter(abandoned)
        let editor = try XCTUnwrap(model.filterEditor)
        let id = editor.draft.key
        editor.rename("Harbor notes")
        options.toggle(.project("N-mixed"), in: &editor.draft.rule[.lists])
        func preview(_ expected: Set<RecordKey>, name: String, russian: Bool = false) async throws {
            model.previewFilter(editor)
            XCTAssertTrue(editor.previewing)
            try await showFilterSheet(window, model: model, editor: editor, owner: current, russian: russian)
            let groups = model.filterPreview(editor)
            XCTAssertEqual(groups.map(\.id), ["N-mixed"])
            XCTAssertEqual(Set(groups.flatMap(\.rows).map(\.id)), expected)
            try filterFrame(window, name)
            try await key(window, 53, "\u{1b}")
            XCTAssertFalse(editor.previewing)
            XCTAssertTrue(model.filterEditor === editor)
            XCTAssertTrue(window.firstResponder is NSTextView)
        }
        options.toggle(.type("task"), in: &editor.draft.rule[.type])
        try await preview([task.key], name: "only-task")
        options.toggle(.type("note"), in: &editor.draft.rule[.type])
        XCTAssertTrue(editor.draft.rule[.type].isEmpty)
        try await preview([task.key, note.key], name: "same-title", russian: true)
        options.toggle(.type("note"), in: &editor.draft.rule[.type])
        try await preview([note.key], name: "only-note")
        XCTAssertEqual(editor.draft.rule[.lists], [.project("N-mixed")])
        XCTAssertEqual(editor.draft.rule[.type], [.type("note")])
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        try filterFrame(window, "note-after-escape")
        model.previewFilter(editor)
        model.saveFilter(editor)
        try await waitForIdle(model)
        XCTAssertNil(model.filterEditor)
        window.contentView = nil
        window.orderOut(nil)

        func check(_ account: MacAccount) throws {
            let state = try XCTUnwrap(account.workspace)
            let nav = try XCTUnwrap(account.navigation)
            XCTAssertEqual(nav.filterID, id.id)
            XCTAssertEqual(nav.results(AccountSearch(state)).map(\.id), [note.key])
            XCTAssertEqual(state.state.records[id]?.payload["conditions"],
                           .array([.object(["projectId": .string("N-mixed")]), .object(["itemType": .string("note")])]))
            for (key, original) in current.state.records {
                XCTAssertEqual(try state.state.records[key]?.payload.encoded(), try original.payload.encoded(), key.id)
            }
        }
        try check(model)
        model.showFilter(id.id, selected: task.key.searchID)
        XCTAssertNil(model.navigation?.searchSelection)
        model.showFilter(id.id, selected: note.key.searchID)
        XCTAssertEqual(model.navigation?.searchSelection, note.key.searchID)
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU"))
                            .transaction { $0.disablesAnimations = true }, name: "note-filter", widths: [1140, 581, 400])
        let saved = try XCTUnwrap(model.savedFilters.first { $0.key == id })
        model.editFilter(saved)
        let edit = try XCTUnwrap(model.filterEditor)
        XCTAssertEqual(edit.draft.rule[.type], [.type("note")])
        edit.draft.rule[.type] = [.type("task")]
        model.cancelFilter(edit)
        model.saveFilter(edit)
        model.requestFilterRemoval(saved)
        let prompt = try XCTUnwrap(model.filterRemoval)
        model.cancelFilterRemoval(prompt)
        model.confirmFilterRemoval(prompt)
        XCTAssertEqual(model.workspace?.state.pending, [id])
        try check(model)
        let transport = SearchReplayTransport(origin: origin)
        let restored = try await launch(transport)
        try await settleOfflineRefresh(restored, transport: transport)
        try check(restored)
        XCTAssertEqual(restored.workspace?.state.pending, [id])
        await transport.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await transport.changes
        let replies = await transport.replies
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
        try check(synced)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, _) = try await populatedAccount(layout: .noteFilter)
        clean.showFilter(id.id)
        try check(clean)
        clean.signOut()
        try await waitForIdle(clean)
    }
}
