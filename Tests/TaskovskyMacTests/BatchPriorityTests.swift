import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

private actor BatchOfflineTransport: ServerTransport {
    private var hold = false
    private(set) var waiting = false
    func holdRefresh(_ value: Bool) { hold = value }

    func send(_ method: String, path: String, body: Data?, access: String?, expected: Int) async throws -> Data {
        if hold && path == "/v1/sessions/refresh" {
            waiting = true
            defer { waiting = false }
            for _ in 0..<500 where hold { try await Task.sleep(for: .milliseconds(10)) }
        }
        throw URLError(.notConnectedToInternet)
    }
}

extension MacAccountTests {
    func testBatchHighlightStopsAtHeadingsGapsAndScopeChanges() throws {
        let owner = try ProfileID(origin: ServerOrigin("https://qa.example.invalid"), account: UUID())
        let rows = try (0..<8).map { try RecordKey(profile: owner, scope: .personal, kind: "task", id: "item-\($0)") }
        let shared = try RecordKey(profile: owner, scope: .shared(list: UUID()), kind: "task", id: rows[1].id)
        let slots: [RecordKey?] = [rows[0], rows[1], rows[2], nil, rows[3], rows[4], rows[5], shared, rows[6], rows[7]]
        let selected = Set(rows).subtracting([rows[4]])
        let corners = AccountTaskList.selectionCorners(in: slots, selected: selected)
        XCTAssertEqual(Set(corners.keys), selected)
        for (index, row) in rows.enumerated() where selected.contains(row) {
            let value = try XCTUnwrap(corners[row])
            XCTAssertEqual(value.topLeading, [1, 2, 7].contains(index) ? 0 : 8)
            XCTAssertEqual(value.bottomLeading, [0, 1, 6].contains(index) ? 0 : 8)
            XCTAssertEqual(value.topTrailing, value.topLeading)
            XCTAssertEqual(value.bottomTrailing, value.bottomLeading)
        }
        XCTAssertTrue(AccountTaskList.selectionCorners(in: slots, selected: []).isEmpty)
    }

    func testBatchPrioritySelectionCancelClosedRowsAndLostReceipt() async throws {
        let (root, first, owner) = try await populatedAccount(layout: .batchPriority)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: any ServerTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.restore()
            try await waitForIdle(model)
            return model
        }

        XCTAssertTrue(first.workspace?.state.pending.isEmpty == true)
        let offline = BatchOfflineTransport()
        let model = try await launch(offline)
        model.syncNow()
        try await waitForIdle(model)
        model.navigate(to: "B-watch")
        func item(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(model.workspace?.state.records.values.first { $0.key.id == id }, id)
        }
        let task = try item("B-channel"), note = try item("B-calls"), closed = try item("B-done")
        if !model.visibleRows.contains(where: { $0.record.key == closed.key }) {
            model.changeCompletedView(.toggleVisibility)
        }
        XCTAssertTrue(closed.isCompleted)
        XCTAssertFalse(task.supportsDescriptionEdit)
        XCTAssertTrue(note.isNote)
        XCTAssertEqual(model.visibleRows.prefix(4).map(\.id), ["B-tide", "B-channel", "B-calls", "B-log"])
        model.selection = task.key
        model.changeTitle("   ", of: task)
        model.extendSelection(to: note.key, range: true)
        try await waitForIdle(model)
        XCTAssertNil(model.batchSelection)
        XCTAssertNotNil(model.detailDraft?.error)
        model.cancelDetail()
        model.extendSelection(to: note.key, range: true)
        let pair = try XCTUnwrap(model.batchSelection)
        XCTAssertEqual(pair.keys, [task.key, note.key])
        XCTAssertEqual(pair.priorityKeys, [task.key])
        XCTAssertNil(model.groupConversion)
        XCTAssertEqual(pair.commonPriority, CapturePriority.none)
        model.selection = nil
        model.setGroupPriority(.high, for: pair)
        XCTAssertFalse(model.canSetGroupPriority)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)

        model.selection = task.key
        model.extendSelection(to: note.key, range: false)
        model.setGroupPriority(.none, for: try XCTUnwrap(model.batchSelection))
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "en_US")),
                         name: "mixed-priority", widths: [1440, 1024, 581, 400])
        model.extendSelection(to: closed.key, range: false)
        let group = try XCTUnwrap(model.batchSelection)
        XCTAssertNil(group.commonPriority)
        XCTAssertEqual(group.priorityKeys, [task.key, closed.key])
        model.setGroupPriority(.low, for: pair)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.setGroupPriority(.medium, for: group)
        try await waitForIdle(model)
        XCTAssertEqual(model.selectionGroup?.anchor, task.key)
        XCTAssertEqual(model.selectionGroup?.keys, group.keys)
        XCTAssertEqual(model.batchSelection?.commonPriority, .medium)
        XCTAssertNil(model.conversionNotice)
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU"))
                            .transaction { $0.disablesAnimations = true },
                         name: "closed-priority", widths: [1440, 1024, 400], dark: true)
        // Finish the refresh triggered by rendering. Hold the next response
        // until the stale edit has produced its own status.
        model.syncNow()
        try await waitForIdle(model)
        await offline.holdRefresh(true)
        model.syncNow()
        for _ in 0..<200 {
            if await offline.waiting { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        let waiting = await offline.waiting
        XCTAssertTrue(waiting)
        model.setGroupPriority(.high, for: group)
        for _ in 0..<200 where model.operation != nil { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(model.status, "The selection changed. Review it and try again.")
        await offline.holdRefresh(false)
        try await waitForIdle(model)
        XCTAssertEqual(model.status, "The selection changed. Review it and try again.")
        model.selection = nil
        let expected = try XCTUnwrap(model.workspace).state
        XCTAssertEqual(expected.pending, group.priorityKeys)
        XCTAssertEqual(expected.drafts, 0)
        for (key, row) in owner.state.records {
            var wanted = row.payload
            if group.priorityKeys.contains(key) {
                var fields = try XCTUnwrap(row.payload.object)
                fields["priority"] = .integer(3)
                wanted = .object(fields)
            }
            XCTAssertEqual(try expected.records[key]?.payload.encoded(), try wanted.encoded(), key.id)
        }

        let transport = SearchReplayTransport(origin: origin)
        let restored = try await launch(transport)
        try await settleOfflineRefresh(restored, transport: transport)
        XCTAssertEqual(restored.workspace?.state.pending, group.priorityKeys)
        for key in group.keys {
            XCTAssertEqual(restored.workspace?.state.records[key]?.payload, expected.records[key]?.payload)
        }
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
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, fresh) = try await populatedAccount(layout: .batchPriority)
        XCTAssertEqual(fresh.state.records.keys, expected.records.keys)
        for (key, record) in expected.records {
            XCTAssertEqual(try fresh.state.records[key]?.payload.encoded(), try record.payload.encoded(), key.id)
        }
        clean.signOut()
        try await waitForIdle(clean)
    }
}
