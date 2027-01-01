import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testMatrixOrderPointerCancellationScopedRanksAndFreshReset() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .matrixOrder)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        model.showMatrix()
        let window = filterWindow()
        defer { window.close() }
        let gate = "R-gate", child = "R-hinge", pier = "R-pier", plain = "R-plain"
        let initial = [gate, child, pier, plain]
        let ranked = [pier, gate, child, plain]
        func card(_ account: MacAccount) throws -> PersonalMatrix.Quadrant {
            try XCTUnwrap(account.matrix?.quadrants.first { $0.id == 4 })
        }
        func check(_ account: MacAccount, _ expected: [String]) throws {
            let matrix = try XCTUnwrap(account.matrix)
            let quadrant = try card(account)
            XCTAssertTrue(matrix.rules.presentationEnabled)
            XCTAssertEqual(quadrant.rows.map(\.id.id), expected)
            XCTAssertEqual(quadrant.rows.first { $0.id.id == child }?.depth, 1)
            XCTAssertTrue(matrix.quadrants.dropLast().allSatisfy { $0.rows.isEmpty })
            let current = try XCTUnwrap(account.workspace)
            for (key, record) in owner.state.records {
                XCTAssertEqual(try record.payload.encoded(), try current.state.records[key]?.payload.encoded())
            }
            XCTAssertEqual(current.state.drafts, 0)
            XCTAssertTrue(current.state.pending.allSatisfy { $0.kind == "matrixSettings" })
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
                XCTAssertEqual(window.contentView?.bounds.size, CGSize(width: 1024, height: 768))
                window.setContentSize(CGSize(width: 710, height: 768))
                try await Task.sleep(for: .milliseconds(200))
            }
        }
        func frame(_ name: String, width: Int = 1024) throws {
            let view = try XCTUnwrap(window.contentView)
            XCTAssertEqual(view.bounds.size, CGSize(width: width, height: 768))
            try capture(view, name: "matrix-order-" + name, width: width)
        }
        func arrange(_ action: PersonalMatrixRules.ArrangementChange, in account: MacAccount) async throws {
            account.changeMatrix(.arrange(4, action), rules: try XCTUnwrap(account.matrix?.rules))
            try await waitForIdle(account)
            XCTAssertNil(account.matrixError)
            try await Task.sleep(for: .milliseconds(155))
        }
        func position(_ name: String) throws -> CGPoint {
            func find(_ view: NSView) -> MatrixDropSite.Area? {
                if let area = view as? MatrixDropSite.Area, area.level == 4, area.key?.id == name,
                   !area.clippedBounds.isEmpty { return area }
                return view.subviews.lazy.compactMap(find).first
            }
            let site = try XCTUnwrap(find(XCTUnwrap(window.contentView)))
            let box = site.convert(site.clippedBounds, to: nil)
            return CGPoint(x: box.midX, y: box.midY)
        }
        func drag(_ source: String, before target: String, _ name: String, cancel: Bool = false) async throws {
            let first = try position(source), last = try position(target)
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
            XCTAssertEqual(drop.target?.id, target)
            XCTAssertEqual(drop.available, ["held", "valid", "another"].contains(name))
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
        try await display(model)
        try check(model, [plain, gate, child, pier])
        try frame("start")
        try await arrange(.group(.date), in: model)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        try await arrange(.group(.tag), in: model)
        try await arrange(.sort(.tag), in: model)
        try check(model, initial)
        let tagged = try card(model).rows
        XCTAssertEqual(tagged.first?.section, .tag("R-primary", "Harbor rounds"))
        XCTAssertEqual(tagged[1].section, tagged.first?.section)
        XCTAssertEqual(tagged.last?.section, .untagged)
        try frame("tags")
        for width in [400, 559, 560, 1024] {
            window.setContentSize(CGSize(width: width, height: 768))
            try await Task.sleep(for: .milliseconds(210))
            if width != 1024 { try frame("header", width: width) }
            if width < 560 {
                func addHeight(_ level: Int) throws -> CGFloat {
                    func button(_ view: NSView) -> NSButton? {
                        if let add = view as? NSButton, add.accessibilityIdentifier() == "matrix-add-\(level)" { return add }
                        return view.subviews.lazy.compactMap(button).first
                    }
                    let add = try XCTUnwrap(button(XCTUnwrap(window.contentView)))
                    return add.convert(add.bounds, to: nil).midY
                }
                XCTAssertEqual(try addHeight(1), try addHeight(2), accuracy: 1)
                XCTAssertEqual(try addHeight(3), try addHeight(4), accuracy: 1)
            }
            try check(model, initial)
        }
        try await drag(pier, before: gate, "held", cancel: true)
        try check(model, initial)
        XCTAssertFalse(try card(model).arrangement.hasOrder)
        try frame("cancel")
        try await drag(plain, before: gate, "wrong-tag")
        try await drag(pier, before: child, "wrong-parent")
        XCTAssertFalse(try card(model).arrangement.hasOrder)
        try await drag(pier, before: gate, "valid")
        try check(model, ranked)
        try frame("moved")
        XCTAssertEqual(try card(model).arrangement.ids, ranked)
        let saved = try XCTUnwrap(model.matrix?.rules.quadrants.last?["presentation"]?["orders"])
        try await arrange(.sort(.title), in: model)
        try await drag(gate, before: pier, "title")
        for group in [PersonalMatrixRules.Grouping.date, .project, .priority, .none] {
            try await arrange(.group(group), in: model)
            try check(model, ranked)
            XCTAssertEqual(try card(model).arrangement.group, group)
            XCTAssertEqual(model.matrix?.rules.quadrants.last?["presentation"]?["orders"], saved)
            try frame(group.rawValue)
        }
        XCTAssertFalse(try card(model).showSections)
        try await arrange(.sort(.date), in: model)
        try await drag(gate, before: plain, "another")
        XCTAssertEqual(try card(model).arrangement.ids, [gate, plain, child, pier])
        try await arrange(.reset, in: model)
        XCTAssertEqual(model.matrix?.rules.quadrants.last?["presentation"]?["orders"], saved)
        try await arrange(.group(.tag), in: model)
        try await arrange(.sort(.tag), in: model)
        try check(model, ranked)
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        try check(restored, ranked)
        try await display(restored, ru: true)
        try frame("restored", width: 710)
        window.setContentSize(CGSize(width: 400, height: 768))
        try await Task.sleep(for: .milliseconds(210))
        try frame("dark-header", width: 400)
        window.orderOut(nil)
        window.contentView = nil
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
        XCTAssertEqual(writes.count, 13)
        for (i, data) in writes.enumerated() {
            let commands = try XCTUnwrap(WireValue.parse(data)["mutations"]?.array)
            XCTAssertEqual(commands.count, 1)
            XCTAssertEqual(commands.first?["kind"], .string("matrixSettings"))
            XCTAssertEqual(commands.first?["entityId"], .string("matrix"))
            XCTAssertEqual(commands.first?["baseVersion"], i == 0 ? .null : .string(String(i)))
        }
        try check(synced, ranked)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, _) = try await populatedAccount(layout: .matrixOrder)
        clean.showMatrix()
        try check(clean, ranked)
        try await arrange(.reset, in: clean)
        try check(clean, initial)
        XCTAssertFalse(try card(clean).arrangement.hasOrder)
        clean.syncNow()
        try await waitForIdle(clean)
        XCTAssertTrue(try XCTUnwrap(clean.workspace).state.pending.isEmpty)
        try await display(clean)
        try frame("reset")
        clean.signOut()
        try await waitForIdle(clean)
    }
}
