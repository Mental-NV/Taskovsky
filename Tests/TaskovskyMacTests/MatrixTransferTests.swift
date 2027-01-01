import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testMatrixTransferFoldedBranchHiddenListReplayAndMergedTag() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .matrixTransfer)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-02T14:00:00Z"))
        func enter(_ account: MacAccount) {
            account.localNow = { instant }
            account.showMatrix()
        }
        enter(model)
        let window = filterWindow()
        defer { window.close() }
        let parent = "B-ladder", child = "B-rungs", grandchild = "B-serial", note = "B-note"
        let parentKey = try XCTUnwrap(owner.state.records.keys.first { $0.id == parent })

        func card(_ account: MacAccount, _ level: Int) throws -> PersonalMatrix.Quadrant {
            try XCTUnwrap(account.matrix?.quadrants.first { $0.id == level })
        }
        func check(_ account: MacAccount, tag: String = "B-tide", folded: Bool = false) throws {
            let state = try XCTUnwrap(account.workspace?.state)
            let matrix = try XCTUnwrap(account.matrix)
            let first = try card(account, 1)
            XCTAssertEqual(first.rows.map(\.id.id), folded ? [parent] : [parent, child])
            XCTAssertEqual(first.arrangement.ids, [parent, child])
            XCTAssertEqual(first.rows.first?.hasChildren, true)
            XCTAssertTrue(try card(account, 2).rows.isEmpty)
            XCTAssertTrue(try card(account, 4).rows.isEmpty)
            XCTAssertEqual(try card(account, 3).rows.map(\.id.id), [note])
            XCTAssertEqual(matrix.rules.quadrants[0]["scope"]?["tagIds"], .array([.string(tag)]))
            for (id, record) in owner.state.records where id.kind == "task" {
                var fields = try XCTUnwrap(record.payload.object)
                fields["projectId"] = .string("B-list")
                if id.id == parent || id.id == child {
                    fields["priority"] = .integer(5)
                    fields["tagIds"] = .array((id.id == child ? [.string("B-extra")] : []) + [.string(tag)])
                    fields["schedule"] = .object(["mode": .string("allDay"), "start": .string("2026-03-08"),
                                                  "due": .null, "timeZone": .null])
                } else if id.id == note { fields["tagIds"] = .array([.string(tag)]) }
                XCTAssertEqual(try state.records[id]?.payload.encoded(), try WireValue.object(fields).encoded(), id.id)
            }
            XCTAssertEqual(state.drafts, 0)
        }
        func display(_ account: MacAccount, ru: Bool = false) async throws {
            let panel = AccountPanel(model: account, openLocal: {}).environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            window.contentView = NSHostingView(rootView: panel)
            window.setContentSize(CGSize(width: 1024, height: 768))
            window.center()
            window.appearance = NSAppearance(named: ru ? .darkAqua : .aqua)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(315))
            if ru {
                // The account first restores the saved window asynchronously.
                try frame("narrow-ru", width: 400)
                window.setContentSize(CGSize(width: 710, height: 768))
                try await Task.sleep(for: .milliseconds(200))
            }
        }
        func frame(_ name: String, width: Int = 1024) throws {
            let view = try XCTUnwrap(window.contentView)
            XCTAssertEqual(view.bounds.size, CGSize(width: width, height: 768))
            try capture(view, name: "matrix-transfer-" + name, width: width)
        }
        func position(_ name: String?, in level: Int) throws -> CGPoint {
            func find(_ view: NSView) -> MatrixDropSite.Area? {
                if let area = view as? MatrixDropSite.Area, area.level == level, area.key?.id == name,
                   !area.clippedBounds.isEmpty { return area }
                return view.subviews.lazy.compactMap(find).first
            }
            let site = try XCTUnwrap(find(XCTUnwrap(window.contentView)))
            let box = site.convert(site.clippedBounds, to: nil)
            return CGPoint(x: box.midX, y: box.midY)
        }
        func drag(_ source: String, to level: Int, _ name: String, cancel: Bool = false) async throws {
            let first = try position(source, in: 4), last = try position(nil, in: level)
            XCTAssertNotEqual(first, last)
            func input(_ view: NSView) -> MatrixDragInput.Target? {
                if let field = view as? MatrixDragInput.Target { return field }
                return view.subviews.lazy.compactMap(input).first
            }
            let drop = try XCTUnwrap(input(XCTUnwrap(window.contentView))?.owner?.drop)
            func send(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    eventNumber: 1, clickCount: 1, pressure: 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(110))
            }
            try await send(.leftMouseDown, first)
            try await send(.leftMouseDragged, CGPoint(x: first.x + 8, y: first.y))
            try await send(.leftMouseDragged, last)
            XCTAssertEqual(drop.active?.keys.first?.id, source)
            XCTAssertEqual(drop.destination, level)
            XCTAssertEqual(drop.available, level == 1)
            XCTAssertEqual(drop.issue, level == 3 ? .noteConversion : nil)
            try frame(name)
            if cancel {
                try await key(window, 53, "\u{1b}")
                XCTAssertNil(drop.active)
                try await send(.leftMouseDragged, last)
            }
            try await send(.leftMouseUp, last)
            XCTAssertNil(drop.active)
            try await waitForIdle(model)
            try await Task.sleep(for: .milliseconds(160))
            XCTAssertNil(model.matrixError)
        }
        func edit(_ level: Int) throws -> AccountMatrixEditor {
            model.editQuadrant(level, rules: try XCTUnwrap(model.matrix?.rules), ru: false)
            return try XCTUnwrap(model.matrixEditor)
        }
        XCTAssertEqual(try card(model, 4).rows.map(\.id.id), [parent, child])
        XCTAssertEqual(try card(model, 2).rows.map(\.id.id), [grandchild])
        XCTAssertTrue(try card(model, 3).rows.isEmpty)
        let discarded = try edit(1)
        discarded.draft.folders = ["B-folder"]
        model.cancelQuadrant(discarded)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        let high = try edit(1)
        high.draft.folders = ["B-folder"]
        high.draft.tags = ["B-tide"]
        high.draft.dates = [.nextWeek]
        high.draft.types = ["task"]
        model.saveQuadrant(high)
        try await waitForIdle(model)
        let notes = try edit(3)
        notes.draft.togglePriority(nil)
        notes.draft.types = ["note"]
        notes.draft.projects = ["B-list"]
        model.saveQuadrant(notes)
        try await waitForIdle(model)
        XCTAssertEqual(try card(model, 3).rows.map(\.id.id), [note])
        model.foldMatrixTask(parentKey, in: 4, folded: true)
        XCTAssertEqual(try card(model, 4).rows.map(\.id.id), [parent])
        let before = try XCTUnwrap(model.workspace)
        try await display(model)
        try frame("folded")
        try await drag(parent, to: 3, "rejected")
        try await drag(parent, to: 1, "held", cancel: true)
        try frame("cancelled")
        for (key, record) in before.state.records {
            XCTAssertEqual(try model.workspace?.state.records[key]?.payload.encoded(), try record.payload.encoded())
        }
        XCTAssertEqual(model.workspace?.state.pending, before.state.pending)
        try await drag(parent, to: 1, "valid")
        try check(model, folded: true)
        model.foldMatrixTask(parentKey, in: 1, folded: false)
        try await Task.sleep(for: .milliseconds(240))
        try check(model)
        try frame("dropped")
        window.setContentSize(CGSize(width: 400, height: 768))
        try await Task.sleep(for: .milliseconds(300))
        try frame("narrow", width: 400)
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        enter(restored)
        try check(restored)
        try await display(restored, ru: true)
        try frame("restored", width: 710)
        window.orderOut(nil)
        window.contentView = nil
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
        enter(synced)
        synced.syncNow()
        try await waitForIdle(synced)
        let writes = await http.changes
        XCTAssertEqual(writes.first, lost.last)
        let sent = try writes.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(sent.compactMap { $0["entityId"]?.string }, ["matrix", "matrix", parent, child, "matrix"])
        XCTAssertEqual(sent.compactMap { $0["baseVersion"]?.string }, ["1", "2", "1", "2", "3"])
        try check(synced)
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, _) = try await populatedAccount(layout: .matrixTransfer)
        enter(clean)
        try check(clean)
        let source = try XCTUnwrap(clean.lists?.tags.first { $0.key.id == "B-tide" })
        clean.showTag(source.key)
        clean.chooseTagMerge(source)
        let prompt = try XCTUnwrap(clean.tagMerge)
        prompt.draft.target = "B-merged"
        clean.confirmTagMerge(prompt)
        try await waitForIdle(clean)
        enter(clean)
        try check(clean, tag: "B-merged")
        clean.syncNow()
        try await waitForIdle(clean)
        XCTAssertTrue(try XCTUnwrap(clean.workspace).state.pending.isEmpty)
        try check(clean, tag: "B-merged")
        try await display(clean)
        try frame("merged")
        clean.signOut()
        try await waitForIdle(clean)
    }
}
