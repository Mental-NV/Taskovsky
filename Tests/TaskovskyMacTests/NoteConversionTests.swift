import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testConvertTaskFromDetailBatchUndoAndReplay() async throws {
        let (root, first, owner) = try await populatedAccount(layout: .noteConversion)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        XCTAssertTrue(first.workspace?.state.pending.isEmpty == true)
        let offline = SearchReplayTransport(origin: origin)
        let model = try await launch(offline)
        model.syncNow()
        try await waitForIdle(model)
        model.navigate(to: "N-mixed")
        func item(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(model.workspace?.state.records.values.first { $0.key.id == id })
        }
        let done = try item("N-done"), old = try item("N-old")
        let due = try item("N-due"), radio = try item("N-radio")
        let note = try item("N-station"), parent = try item("N-parent")
        XCTAssertTrue(done.isCompleted)
        XCTAssertFalse(done.supportsDescriptionEdit)
        XCTAssertNil(PersonalTaskConversion(owner, selection: [old]))
        model.convertTask(old)
        if !model.visibleRows.contains(where: { $0.record.key == done.key }) { model.changeCompletedView(.toggleVisibility) }
        model.selection = done.key
        XCTAssertEqual(model.selection, done.key)
        model.changeTitle("  ", of: done)
        model.convertTask(done)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertNil(model.conversionNotice)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.cancelDetail()
        model.changeTitle("Sample report", of: done)
        func menu(_ node: NSView) -> NSMenu? {
            if let button = node as? AccountTaskMenu.Control, button.accessibilityIdentifier() == "TaskMore" {
                return button.menu
            }
            return node.subviews.lazy.compactMap(menu).first
        }
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "en_US")),
                         name: "convert-detail", widths: [1140]) { view, _ in
            let actions = try XCTUnwrap(menu(view))
            let action = try XCTUnwrap(actions.items.firstIndex { $0.accessibilityIdentifier() == "ReadingConvert" })
            XCTAssertEqual(actions.items[action].title, "Convert to Note")
            actions.performActionForItem(at: action)
        }
        try await waitForIdle(model)
        let converted = try item("N-done")
        XCTAssertTrue(converted.isNote, model.status)
        XCTAssertEqual(converted.title, "Sample report")
        XCTAssertEqual(converted.payload["content"]?.string, try XCTUnwrap(done.payload["content"]?.string) + "\r\n  \r\nFill vial\r\nLog results")
        XCTAssertEqual(converted.payload["schedule"]?["start"], done.payload["schedule"]?["start"])
        XCTAssertEqual(converted.payload["schedule"]?["due"], .null)
        XCTAssertEqual(converted.payload["reminders"]?.array?.count, 1)
        XCTAssertFalse(try XCTUnwrap(model.workspace).canToggleCompletion(converted))
        let notice = try XCTUnwrap(model.conversionNotice)
        try await render(AccountPanel(model: model, openLocal: {}), name: "converted-note", widths: [1140])
        model.undoConversion(notice)
        try await waitForIdle(model)
        var saved = try XCTUnwrap(done.payload.object)
        saved["title"] = .string("Sample report")
        XCTAssertEqual(try item("N-done").payload.encoded(), try WireValue.object(saved).encoded())
        model.convertTask(try item("N-done"))
        try await waitForIdle(model)
        XCTAssertEqual(try item("N-done").payload, converted.payload)
        model.undoConversion(notice)
        XCTAssertTrue(try item("N-done").isNote)
        model.convertTask(converted)
        try await waitForIdle(model)
        var reversed = try XCTUnwrap(converted.payload.object)
        reversed["itemType"] = .string("task")
        XCTAssertEqual(try item("N-done").payload.encoded(), try WireValue.object(reversed).encoded())
        model.selection = due.key
        for other in [note, parent] {
            model.extendSelection(to: other.key, range: false)
            XCTAssertNotNil(model.selectionGroup)
            XCTAssertNil(model.groupConversion)
            model.selection = due.key
        }
        model.extendSelection(to: radio.key, range: false)
        let group = try XCTUnwrap(model.groupConversion)
        model.selection = nil
        model.convertSelection(group)
        XCTAssertEqual(try item("N-due").payload, due.payload)
        model.selection = due.key
        model.extendSelection(to: radio.key, range: false)
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU"))
                            .transaction { $0.disablesAnimations = true },
                         name: "convert-batch", widths: [1140, 581, 400])
        model.convertSelection(try XCTUnwrap(model.groupConversion))
        try await waitForIdle(model)
        XCTAssertTrue(try item("N-due").isNote)
        XCTAssertTrue(try item("N-radio").isNote)
        XCTAssertFalse(try XCTUnwrap(model.groupConversion).toNote)
        try await render(AccountPanel(model: model, openLocal: {}), name: "convert-undo", widths: [1140, 400])
        model.undoConversion(try XCTUnwrap(model.conversionNotice))
        try await waitForIdle(model)
        for record in [due, radio] {
            XCTAssertEqual(try item(record.key.id).payload.encoded(), try record.payload.encoded())
        }
        XCTAssertEqual(model.selectionGroup?.keys, [due.key, radio.key])
        let expected = try XCTUnwrap(model.workspace).state
        XCTAssertEqual(expected.pending, [done.key, due.key, radio.key])
        let transport = SearchReplayTransport(origin: origin)
        let restored = try await launch(transport)
        try await settleOfflineRefresh(restored, transport: transport)
        XCTAssertNil(restored.conversionNotice)
        XCTAssertEqual(restored.workspace?.state.pending, expected.pending)
        XCTAssertEqual(restored.workspace?.state.records[done.key]?.payload, .object(reversed))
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
        XCTAssertTrue(synced.workspace?.state.pending.isEmpty == true, synced.status)
        XCTAssertEqual(synced.workspace?.state.drafts, 0)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, fresh) = try await populatedAccount(layout: .noteConversion)
        XCTAssertEqual(fresh.state.records.keys, expected.records.keys)
        for (key, record) in expected.records {
            XCTAssertEqual(try fresh.state.records[key]?.payload.encoded(), try record.payload.encoded(), key.id)
        }
        clean.signOut()
        try await waitForIdle(clean)
    }
}
