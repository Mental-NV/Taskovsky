import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testMatrixSwapHeaderAndTransientSectionWithLostReceipt() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .matrixSwap)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        model.showMatrix()
        let window = filterWindow()
        defer { window.close() }
        let original = try XCTUnwrap(model.matrix?.rules)
        let settings = original.key

        func check(_ account: MacAccount, swapped: Bool) throws {
            let current = try XCTUnwrap(account.workspace)
            let grid = try XCTUnwrap(account.matrix)
            var expected = original.quadrants
            if swapped { expected.swapAt(0, 3) }
            XCTAssertEqual(grid.rules.quadrants, expected)
            XCTAssertEqual(grid.quadrants.map(\.id), swapped ? [4, 2, 3, 1] : [1, 2, 3, 4])
            let card = try XCTUnwrap(grid.quadrants.first { $0.id == 4 })
            XCTAssertEqual(card.rows.map(\.id.id), ["Q-desk", "Q-call"])
            XCTAssertEqual(card.arrangement.ids, ["Q-call", "Q-desk"])
            for (id, record) in owner.state.records where id != settings {
                XCTAssertEqual(try current.state.records[id]?.payload.encoded(), try record.payload.encoded())
            }
            XCTAssertEqual(current.state.drafts, 0)
            XCTAssertTrue(current.state.pending.allSatisfy { $0 == settings })
        }

        func show(_ account: MacAccount, ru: Bool = false) async throws {
            let view = AccountPanel(model: account, openLocal: {}).environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            window.contentView = NSHostingView(rootView: view)
            window.setContentSize(CGSize(width: 1024, height: 768))
            window.appearance = NSAppearance(named: ru ? .darkAqua : .aqua)
            window.center()
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(360))
            try await waitForIdle(account)
        }

        func frame(_ name: String, width: Int = 1024) throws {
            let view = try XCTUnwrap(window.contentView)
            XCTAssertEqual(view.bounds.size, CGSize(width: width, height: 768))
            try capture(view, name: "matrix-swap-" + name, width: width)
        }

        func find<T: NSView>(_ type: T.Type, _ match: (T) -> Bool) -> T? {
            func visit(_ view: NSView) -> T? {
                if let item = view as? T, match(item), !item.isHiddenOrHasHiddenAncestor { return item }
                for child in view.subviews {
                    if let found = visit(child) { return found }
                }
                return nil
            }
            return window.contentView.flatMap(visit)
        }

        func section(_ expanded: Bool) throws -> MatrixSectionDisclosure.Disclosure {
            let control = try XCTUnwrap(find(MatrixSectionDisclosure.Disclosure.self) {
                $0.owner?.level == 4 && $0.owner?.section == .undated
            })
            XCTAssertGreaterThanOrEqual(control.bounds.width, 80)
            XCTAssertGreaterThanOrEqual(control.bounds.height, 24)
            XCTAssertEqual(control.owner?.expanded, expanded)
            XCTAssertEqual(control.owner?.count, 1)
            func visible(_ id: String) -> Bool {
                find(MatrixDropSite.Area.self) { $0.key?.id == id && !$0.clippedBounds.isEmpty } != nil
            }
            XCTAssertEqual(visible("Q-desk"), expanded)
            XCTAssertTrue(visible("Q-call"))
            return control
        }

        func collapse() async throws {
            let button = try section(true)
            button.performClick(nil)
            try await Task.sleep(for: .milliseconds(170))
            XCTAssertTrue(try section(false) === button)
            XCTAssertTrue(window.firstResponder === button)
        }

        func header(_ level: Int) throws -> MatrixDragInput.Target {
            try XCTUnwrap(find(MatrixDragInput.Target.self) { $0.owner?.header == level })
        }
        func center(_ view: NSView) -> CGPoint {
            let bounds = view.convert(view.bounds, to: nil)
            return CGPoint(x: bounds.midX, y: bounds.midY)
        }

        enum End { case escape, outside, same, swap, restore }
        func drag(_ account: MacAccount, _ end: End) async throws {
            let start = try header(1)
            let drop = try XCTUnwrap(start.owner?.drop)
            let a = center(start), b = try center(header(4))
            let goingBack = end == .restore
            XCTAssertEqual(a.x > b.x, goingBack)
            XCTAssertEqual(a.y < b.y, goingBack)
            func mouse(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    eventNumber: 1, clickCount: 1, pressure: 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(100))
            }
            try await mouse(.leftMouseDown, a)
            let nearby = CGPoint(x: a.x + 8, y: a.y)
            try await mouse(.leftMouseDragged, nearby)
            XCTAssertEqual(drop.active?.header, true)
            XCTAssertEqual(drop.destination, 1)
            XCTAssertFalse(drop.available)
            var destination = nearby
            if end == .same {
                try frame("same")
            } else {
                try await mouse(.leftMouseDragged, b)
                destination = b
                XCTAssertTrue(drop.available)
                XCTAssertEqual(drop.destination, 4)
                XCTAssertNil(drop.target)
                if end == .escape {
                    try frame("held")
                    try await key(window, 53, "\u{1b}")
                    XCTAssertNil(drop.active)
                    try await mouse(.leftMouseDragged, b)
                    XCTAssertFalse(drop.available)
                } else if end == .outside {
                    destination = CGPoint(x: 10, y: 10)
                    try await mouse(.leftMouseDragged, destination)
                    XCTAssertNil(drop.destination)
                    XCTAssertFalse(drop.available)
                }
            }
            try await mouse(.leftMouseUp, destination)
            XCTAssertNil(drop.active)
            try await waitForIdle(account)
            try await Task.sleep(for: .milliseconds(160))
            XCTAssertNil(account.matrixError)
            try check(account, swapped: end == .swap)
        }

        try await show(model)
        try check(model, swapped: false)
        try frame("expanded")
        try await collapse()
        try frame("collapsed")
        try await key(window, 49, " ")
        XCTAssertTrue(try section(true) === window.firstResponder)
        try frame("space")
        try await collapse()
        try await drag(model, .same)
        try await drag(model, .outside)
        try frame("outside")
        try await drag(model, .escape)
        try frame("cancel")
        _ = try section(false)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        try await drag(model, .swap)
        XCTAssertEqual(try XCTUnwrap(model.workspace).state.pending, [settings])
        try frame("swapped")
        try await collapse()
        try frame("swapped-closed")
        model.changeMatrix(.swap(1, 2), rules: original)
        try await waitForIdle(model)
        XCTAssertNotNil(model.matrixError)
        try check(model, swapped: true)
        try await Task.sleep(for: .milliseconds(130))
        try frame("stale")

        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        restored.showMatrix()
        try check(restored, swapped: true)
        try await show(restored, ru: true)
        _ = try section(true)
        try frame("reopened")
        window.setContentSize(CGSize(width: 400, height: 768))
        try await Task.sleep(for: .milliseconds(240))
        try await collapse()
        try frame("narrow", width: 400)
        try await key(window, 49, " ")
        _ = try section(true)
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
        synced.showMatrix()
        synced.syncNow()
        try await waitForIdle(synced)
        let writes = await http.changes
        XCTAssertEqual(writes.first, lost.last)
        let sent = try writes.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(sent.compactMap { $0["entityId"]?.string }, ["matrix"])
        XCTAssertEqual(sent.compactMap { $0["baseVersion"]?.string }, ["1"])
        try check(synced, swapped: true)
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, fresh, _) = try await populatedAccount(layout: .matrixSwap)
        fresh.showMatrix()
        try check(fresh, swapped: true)
        try await show(fresh)
        _ = try section(true)
        try await drag(fresh, .restore)
        try frame("original")
        fresh.syncNow()
        try await waitForIdle(fresh)
        try check(fresh, swapped: false)
        XCTAssertTrue(try XCTUnwrap(fresh.workspace).state.pending.isEmpty)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
