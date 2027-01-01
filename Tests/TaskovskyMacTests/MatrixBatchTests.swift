import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testMatrixBatchRetainsSelectionGeometryAndOriginalImagesAfterRejectionAndEscape() async throws {
        let (root, _, original) = try await populatedAccount(layout: .matrixBatch)
        let launch = try filterLauncher(root, original)
        let origin = original.profile.origin
        let transport = SearchReplayTransport(origin: origin)
        let account = try await launch(transport)
        account.showMatrix()
        let initial = try XCTUnwrap(account.matrix)
        let rows = initial.quadrants[3].rows
        XCTAssertEqual(rows.map(\.id.id), ["D-logs", "D-radio"])
        let task = try XCTUnwrap(rows.first?.id)
        let note = try XCTUnwrap(rows.last?.id)
        let both: Set<RecordKey> = [task, note]
        XCTAssertThrowsError(try initial.transfer(from: 4, to: 1, moving: both, before: nil)) {
            XCTAssertEqual($0 as? PersonalMatrix.TransferIssue, .notePriority)
        }
        let today = try initial.transfer(from: 4, to: 2, moving: both, before: nil)
        XCTAssertEqual(Set(today.selection.map(\.key)), both)
        XCTAssertEqual(today.transfer?.edits.count, 2)
        XCTAssertFalse(today.showsInsertion)

        func unchanged(_ model: MacAccount) throws {
            let current = try XCTUnwrap(model.workspace)
            XCTAssertEqual(current.state.sequence, original.state.sequence)
            XCTAssertTrue(current.state.pending.isEmpty)
            XCTAssertEqual(current.state.drafts, 0)
            XCTAssertEqual(current.state.records.count, original.state.records.count)
            for (key, before) in original.state.records {
                let after = try XCTUnwrap(current.state.records[key])
                XCTAssertEqual(before.version, after.version)
                XCTAssertEqual(try before.payload.encoded(), try after.payload.encoded())
            }
            let matrix = try XCTUnwrap(model.matrix)
            XCTAssertTrue(matrix.quadrants.dropLast().allSatisfy { $0.rows.isEmpty })
            XCTAssertEqual(matrix.quadrants[3].rows.map(\.id), [task, note])
            XCTAssertNil(model.matrixError)
        }

        let window = filterWindow()
        defer { window.close() }
        func display(_ model: MacAccount, ru: Bool = false) async throws {
            let panel = AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            window.contentView = NSHostingView(rootView: panel)
            window.setContentSize(CGSize(width: 1024, height: 768))
            window.appearance = NSAppearance(named: ru ? .darkAqua : .aqua)
            window.center()
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(360))
            try await waitForIdle(model)
        }
        func frame(_ name: String, width: Int = 1024) throws {
            let view = try XCTUnwrap(window.contentView)
            XCTAssertEqual(view.bounds.size, CGSize(width: width, height: 768))
            try capture(view, name: "matrix-batch-" + name, width: width)
        }
        func dragState(_ view: NSView) -> AccountMatrixDrop? {
            if let input = view as? MatrixDragInput.Target { return input.owner?.drop }
            return view.subviews.lazy.compactMap(dragState).first
        }
        try await display(account)
        var drop = try XCTUnwrap(dragState(XCTUnwrap(window.contentView)))
        func area(_ level: Int, row: RecordKey? = nil) throws -> CGRect {
            let site = try XCTUnwrap(drop.sites.allObjects.first {
                $0.window === window && $0.level == level && $0.key == row &&
                    !$0.isHiddenOrHasHiddenAncestor && !$0.clippedBounds.isEmpty
            })
            return site.convert(site.clippedBounds, to: nil)
        }
        func geometry() throws -> [CGRect] {
            try (1...4).map { try area($0) }
        }
        func mouse(_ type: NSEvent.EventType, _ point: CGPoint, flags: NSEvent.ModifierFlags = []) async throws {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(115))
        }
        func center(_ box: CGRect) -> CGPoint { CGPoint(x: box.midX, y: box.midY) }
        func select(_ item: RecordKey, _ flags: NSEvent.ModifierFlags = []) async throws {
            let point = try center(area(4, row: item))
            try await mouse(.leftMouseDown, point, flags: flags)
            try await mouse(.leftMouseUp, point, flags: flags)
        }
        func extend(down: Bool) async throws {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let text = down ? "\u{f701}" : "\u{f700}"
                let event = try XCTUnwrap(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [.shift, .function, .numericPad],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: down ? 125 : 126))
                window.sendEvent(event)
            }
            try await Task.sleep(for: .milliseconds(180))
        }
        enum Finish { case reject, escape, outside, interrupt }
        func drag(_ finish: Finish, at width: Int = 1024, on model: MacAccount) async throws {
            let suffix = model === account ? "" : "-ru"
            let target = finish == .reject ? 1 : 2
            let bounds = try geometry()
            let start = try center(area(4, row: task))
            var point = center(bounds[target - 1])
            try await mouse(.leftMouseDown, start)
            try await mouse(.leftMouseDragged, CGPoint(x: start.x + 9, y: start.y))
            try await mouse(.leftMouseDragged, point)
            XCTAssertEqual(drop.active?.keys, both)
            XCTAssertEqual(drop.selection.keys, both)
            XCTAssertEqual(drop.destination, target)
            XCTAssertEqual(drop.issue, target == 1 ? .notePriority : nil)
            XCTAssertEqual(drop.available, target == 2)
            XCTAssertNil(drop.target)
            XCTAssertEqual(try geometry(), bounds)
            try unchanged(model)
            switch finish {
            case .reject:
                try frame("incompatible" + suffix, width: width)
            case .escape:
                try frame("available" + suffix, width: width)
                try await key(window, 53, "\u{1b}")
                XCTAssertNil(drop.active)
                try await mouse(.leftMouseDragged, point)
                XCTAssertFalse(drop.available)
            case .outside:
                point = CGPoint(x: 10, y: 10)
                try await mouse(.leftMouseDragged, point)
                XCTAssertNil(drop.destination)
            case .interrupt:
                window.resignKey()
                try await Task.sleep(for: .milliseconds(130))
                XCTAssertNil(drop.active)
                window.makeKeyAndOrderFront(nil)
            }
            try await mouse(.leftMouseUp, point)
            try await waitForIdle(model)
            XCTAssertNil(drop.active)
            XCTAssertNil(drop.destination)
            XCTAssertFalse(drop.available)
            XCTAssertEqual(drop.issue, target == 1 ? .notePriority : nil)
            XCTAssertEqual(try geometry(), bounds)
            XCTAssertEqual(drop.selection.keys, both)
            try unchanged(model)
            try frame(String(describing: finish) + suffix, width: width)
        }

        let startingBounds = try geometry()
        try frame("initial")
        try await select(task)
        XCTAssertEqual(drop.selection.keys, [task])
        try frame("single")
        try await extend(down: true)
        XCTAssertEqual(drop.selection.keys, both)
        XCTAssertEqual(try geometry(), startingBounds)
        try frame("range")
        try await extend(down: false)
        XCTAssertEqual(drop.selection.keys, [task])
        try await select(note, .shift)
        XCTAssertEqual(drop.selection.keys, both)
        try await select(note, .command)
        XCTAssertEqual(drop.selection.keys, [task])
        try await select(note, .command)
        XCTAssertEqual(drop.selection.keys, both)
        try frame("pointer")
        try await drag(.reject, on: account)
        try await drag(.escape, on: account)
        try await drag(.outside, on: account)
        try await drag(.interrupt, on: account)
        try await key(window, 53, "\u{1b}")
        XCTAssertTrue(drop.selection.keys.isEmpty)
        try frame("cleared")
        window.setContentSize(CGSize(width: 400, height: 768))
        try await Task.sleep(for: .milliseconds(240))
        try await select(task)
        try await extend(down: true)
        try await drag(.reject, at: 400, on: account)
        try await drag(.escape, at: 400, on: account)
        try unchanged(account)
        window.orderOut(nil)
        window.contentView = nil
        let reopened = try await launch(transport)
        reopened.showMatrix()
        try unchanged(reopened)
        try await display(reopened, ru: true)
        try frame("reopened", width: 400)
        drop = try XCTUnwrap(dragState(XCTUnwrap(window.contentView)))
        XCTAssertTrue(drop.selection.keys.isEmpty)
        XCTAssertNil(drop.issue)
        let compactBounds = try geometry()
        try await select(task)
        try await extend(down: true)
        XCTAssertEqual(try geometry(), compactBounds)
        try await drag(.reject, at: 400, on: reopened)
        try await drag(.escape, at: 400, on: reopened)
        await transport.connect(dropping: false)
        reopened.syncNow()
        try await waitForIdle(reopened)
        let changes = await transport.changes
        XCTAssertTrue(changes.isEmpty)
        try unchanged(reopened)
        reopened.signOut()
        try await waitForIdle(reopened)
        let (_, clean, _) = try await populatedAccount(layout: .matrixBatch)
        clean.showMatrix()
        try unchanged(clean)
        clean.signOut()
        try await waitForIdle(clean)
    }
}
