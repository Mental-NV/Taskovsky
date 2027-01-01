import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testMatrixPresetsSelectionOfflineReopenLostReplyAndExactReadback() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .matrix)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        let simple = [["M-gate", "M-crane"], ["M-pump"], ["M-line"], ["M-key", "M-signs"]]
        let complex = [["M-gate"], ["M-crane", "M-pump"], ["M-key", "M-line"], ["M-signs"]]
        let window = filterWindow()
        defer { window.close() }
        func check(_ account: MacAccount, _ ids: [[String]], _ completed: Bool = true) throws {
            let matrix = try XCTUnwrap(account.matrix)
            XCTAssertEqual(matrix.quadrants.map(\.id), [1, 2, 3, 4])
            XCTAssertEqual(matrix.quadrants.map { $0.rows.map(\.id.id) }, ids)
            XCTAssertEqual(matrix.rules.showCompleted, completed)
            let current = try XCTUnwrap(account.workspace)
            XCTAssertTrue(current.supportsMatrixFilters && current.supportsMatrixPresentation)
            for (key, image) in owner.state.records {
                XCTAssertEqual(current.state.records[key]?.payload, image.payload)
                XCTAssertEqual(current.state.records[key]?.version, image.version)
            }
            XCTAssertEqual(current.state.drafts, 0)
        }
        func show(_ account: MacAccount, _ name: String, compact: Bool = false) async throws {
            let size = CGSize(width: compact ? 500 : 884, height: compact ? 368 : 546)
            let grid = AccountMatrixView(model: account, matrix: try XCTUnwrap(account.matrix),
                                         navigation: try XCTUnwrap(account.navigation), workspace: try XCTUnwrap(account.workspace))
            let view = NSHostingView(rootView: grid.environment(\.locale, Locale(identifier: compact ? "ru_RU" : "en_US")))
            window.contentView = view
            window.setContentSize(size)
            window.center()
            window.appearance = NSAppearance(named: compact ? .darkAqua : .aqua)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertEqual(view.bounds.size, size)
            try capture(view, name: "matrix-" + name, width: Int(size.width))
        }
        XCTAssertNil(model.matrix)
        model.showMatrix()
        try check(model, simple)
        XCTAssertTrue(model.visibleRows.isEmpty)
        try await show(model, "simple")
        try await click(82, 119, window)
        XCTAssertNil(model.selection)
        try await key(window, 125, "\u{f701}")
        try capture(XCTUnwrap(window.contentView), name: "matrix-selection", width: 884)
        try await key(window, 36, "\r")
        XCTAssertEqual(model.selection?.id, "M-crane")
        model.selection = nil
        XCTAssertNil(model.matrixTask)
        try await Task.sleep(for: .milliseconds(150))
        try await click(82, 119, window)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: CGPoint(x: 82, y: 546 - 119),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 2, pressure: 1))
            window.sendEvent(event)
        }
        XCTAssertEqual(model.selection?.id, "M-gate")
        model.selection = nil
        try await show(model, "simple-ru", compact: true)
        window.orderOut(nil)
        window.contentView = nil
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        let initial = try XCTUnwrap(model.matrix?.rules)
        model.showMatrix(preset: .complex)
        try await waitForIdle(model)
        try check(model, complex)
        model.changeMatrix(.simple, rules: initial)
        try await waitForIdle(model)
        XCTAssertNotNil(model.matrixError)
        try check(model, complex)
        model.showMatrix(preset: .simple)
        try await waitForIdle(model)
        try check(model, simple)
        model.showMatrix(preset: .complex)
        try await waitForIdle(model)
        try check(model, complex)
        model.changeMatrix(.toggleCompleted, rules: try XCTUnwrap(model.matrix?.rules))
        try await waitForIdle(model)
        try check(model, complex, false)
        model.changeMatrix(.toggleCompleted, rules: try XCTUnwrap(model.matrix?.rules))
        try await waitForIdle(model)
        try check(model, complex)
        model.showMatrix(preset: .complex)
        try await waitForIdle(model)
        try check(model, complex)
        XCTAssertFalse(try XCTUnwrap(model.workspace).state.pending.isEmpty)

        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        try check(restored, complex)
        try await show(restored, "complex")
        try await show(restored, "complex-ru", compact: true)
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
        synced.syncNow()
        try await waitForIdle(synced)
        let writes = await http.changes
        XCTAssertEqual(writes.first, lost.last)
        XCTAssertEqual(writes.count, 5)
        for (i, data) in writes.enumerated() {
            let commands = try XCTUnwrap(WireValue.parse(data)["mutations"]?.array)
            XCTAssertEqual(commands.count, 1)
            XCTAssertEqual(commands.first?["kind"], .string("matrixSettings"))
            XCTAssertEqual(commands.first?["entityId"], .string("matrix"))
            XCTAssertEqual(commands.first?["baseVersion"], i == 0 ? .null : .string(String(i)))
            XCTAssertEqual(commands.first?["operation"], .string("put"))
        }
        try check(synced, complex)
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        synced.navigate(to: owner.inbox)
        XCTAssertNil(synced.matrix)
        XCTAssertEqual(Set(synced.visibleRows.map(\.id)), Set(simple.flatMap { $0 }))
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, _) = try await populatedAccount(layout: .matrix)
        clean.showMatrix()
        try check(clean, complex)
        clean.signOut()
        try await waitForIdle(clean)
    }
}
