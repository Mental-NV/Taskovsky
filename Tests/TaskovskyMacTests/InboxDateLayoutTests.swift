import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testFoldedInboxDateGeometryAndEscape() async throws {
        let (_, model, owner) = try await populatedAccount(layout: .datePilot)
        defer { if model.workspace != nil { model.signOut() } }
        let ids = ["harbor-birch", "harbor-cedar"]
        XCTAssertEqual(model.visibleRows.map(\.id), ids)
        let birch = try XCTUnwrap(model.visibleRows.first?.record)
        model.selection = birch.key
        if model.navigation?.sidebarFolded == false { model.adjustPanels(toggle: true) }
        XCTAssertTrue(model.navigation?.sidebarFolded == true)
        let panel = AccountPanel(model: model, openLocal: {})
            .environment(\.locale, Locale(identifier: "en_US"))
        let view = NSHostingView(rootView: panel)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentView = view
        window.appearance = NSAppearance(named: .aqua)
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        func control(_ id: String, in node: NSView) -> NSView? {
            if node.accessibilityIdentifier() == id { return node }
            for child in node.subviews {
                if let result = control(id, in: child) { return result }
            }
            return nil
        }
        func center(_ id: String) throws -> CGPoint {
            let node = try XCTUnwrap(control(id, in: view), id)
            let frame = node.convert(node.bounds, to: nil)
            return CGPoint(x: frame.midX, y: window.frame.height - frame.midY)
        }
        func verify() async throws {
            try await Task.sleep(for: .milliseconds(200))
            view.layoutSubtreeIfNeeded()
            let field = try center("QuickAdd")
            let first = try center("complete-" + ids[0])
            let second = try center("complete-" + ids[1])
            let detail = try center("DetailComplete")
            XCTAssertEqual(field.y, 77, accuracy: 2)
            XCTAssertEqual(first.y, 124, accuracy: 2)
            XCTAssertEqual(first.x, 102, accuracy: 2)
            XCTAssertEqual(second.x, first.x, accuracy: 1)
            XCTAssertEqual(second.y - first.y, 40, accuracy: 1)
            XCTAssertEqual(detail.y, 32, accuracy: 2)
            XCTAssertGreaterThan(field.x, 90)
            XCTAssertGreaterThan(detail.x, field.x)
            XCTAssertEqual(model.selection, birch.key)
            XCTAssertEqual(model.visibleRows.map(\.id), ids)
        }
        try await verify()
        window.setContentSize(NSSize(width: 1024, height: 768))
        try await verify()
        let visible = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        model.chooseTaskDate(birch)
        let editor = try XCTUnwrap(model.taskDateEditor)
        func popup() -> NSWindow? {
            NSApp.windows.first { $0.isVisible && !visible.contains(ObjectIdentifier($0))
                && $0.frame.width >= 330 && $0.frame.height >= 340 }
        }
        for _ in 0..<70 where popup() == nil { try await Task.sleep(for: .milliseconds(15)) }
        let child = try XCTUnwrap(popup())
        try await Task.sleep(for: .milliseconds(260))
        editor.select(try XCTUnwrap(AccountDay("2026-03-03")))
        XCTAssertEqual(editor.draft.current.day.value, "2026-03-03")
        let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                     timestamp: ProcessInfo.processInfo.systemUptime,
                                                     windowNumber: child.windowNumber, context: nil, characters: "\u{1b}",
                                                     charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        child.sendEvent(escape)
        for _ in 0..<50 where child.isVisible { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertFalse(child.isVisible)
        XCTAssertNil(model.taskDateEditor)
        try await verify()
        let current = try XCTUnwrap(model.workspace)
        XCTAssertEqual(current.state.pending, owner.state.pending)
        XCTAssertEqual(current.state.sequence, owner.state.sequence)
        for (key, item) in owner.state.records {
            XCTAssertEqual(try current.state.records[key]?.payload.encoded(), try item.payload.encoded())
        }
        model.signOut()
        try await waitForIdle(model)
    }

    func testInboxHeaderStaysBelowAnActiveReminder() async throws {
        let (_, model, owner) = try await populatedAccount(dates: true)
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2029-01-03T08:45:00Z"))
        let view = NSHostingView(rootView: AccountPanel(model: model, openLocal: {}))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 581, height: 660),
                              styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentView = view
        window.appearance = NSAppearance(named: .darkAqua)
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        func fieldY() async throws -> CGFloat {
            try await Task.sleep(for: .milliseconds(200))
            view.layoutSubtreeIfNeeded()
            let input = try XCTUnwrap(editableFields(in: view).first { $0.accessibilityIdentifier() == "QuickAdd" })
            return window.frame.height - input.convert(input.bounds, to: nil).midY
        }
        let initial = try await fieldY()
        XCTAssertEqual(initial, 77, accuracy: 2)
        let alarms = model.taskAlarms
        await alarms.tick(at: now, zone: .gmt, background: false)
        let alert = try XCTUnwrap(alarms.visible)
        XCTAssertEqual(alert.key.id, "R-bell")
        let lowered = try await fieldY()
        XCTAssertGreaterThan(lowered, initial + 36)
        await alarms.dismiss(alert)
        XCTAssertNil(alarms.visible)
        let returned = try await fieldY()
        XCTAssertEqual(returned, initial, accuracy: 1)
        XCTAssertEqual(model.workspace?.state.pending, owner.state.pending)
        model.signOut()
        try await waitForIdle(model)
    }
}
