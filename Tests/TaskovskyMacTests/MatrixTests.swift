import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testMatrixCaptureCancelFocusDetailCompletionAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .matrixCapture)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        model.showMatrix()
        let window = filterWindow()
        defer { window.close() }
        func display(_ account: MacAccount, russian: Bool = false) async throws {
            let grid = AccountPanel(model: account, openLocal: {}).environment(\.locale, Locale(identifier: russian ? "ru_RU" : "en_US"))
            window.contentView = NSHostingView(rootView: grid)
            window.setContentSize(CGSize(width: 700, height: 464))
            window.center()
            window.appearance = NSAppearance(named: russian ? .darkAqua : .aqua)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(330))
        }
        func frame(_ name: String) throws {
            XCTAssertEqual(window.contentView?.bounds.size, CGSize(width: 700, height: 464), name)
            try capture(XCTUnwrap(window.contentView), name: "matrix-capture-" + name, width: 700)
        }
        func field() throws -> NSTextView {
            try XCTUnwrap(window.firstResponder as? NSTextView)
        }
        func tasks(_ account: MacAccount) throws -> [AccountRecord] {
            try XCTUnwrap(account.matrix?.quadrants.last).rows.map(\.record)
        }
        try await display(model)
        XCTAssertEqual(try tasks(model).map(\.key.id), ["M-seed"])
        try frame("start")
        func findAdd(_ view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.accessibilityIdentifier() == "matrix-add-4" { return button }
            return view.subviews.lazy.compactMap(findAdd).first
        }
        let add = try XCTUnwrap(findAdd(XCTUnwrap(window.contentView)))
        let box = add.convert(add.bounds, to: nil)
        try await click(box.midX, 464 - box.midY, window)
        try frame("field")
        try field().insertText("Discarded harbour draft", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await key(window, 53, "\u{1b}")
        try frame("cancel")
        XCTAssertEqual((window.firstResponder as? NSButton)?.accessibilityIdentifier(), "matrix-add-4")
        try await key(window, 49, " ")
        XCTAssertEqual(try field().string, "")
        try field().insertText("  ", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await key(window, 36, "\r")
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        XCTAssertEqual(try tasks(model).count, 1)
        let invalid = String(repeating: "x", count: 1025)
        try field().insertText(invalid, replacementRange: NSRange(location: 0, length: 2))
        try await key(window, 36, "\r")
        try await waitForIdle(model)
        try frame("invalid")
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        XCTAssertEqual(try field().string, invalid)
        try field().insertText("  Call harbormaster  ", replacementRange: NSRange(location: 0, length: invalid.count))
        try await key(window, 36, "\r")
        try await waitForIdle(model)
        let created = try XCTUnwrap(tasks(model).first { $0.title == "Call harbormaster" })
        XCTAssertEqual(created.projectID, owner.inbox)
        XCTAssertEqual(created.payload["priority"], .integer(0))
        XCTAssertEqual(created.payload["schedule"], .null)
        XCTAssertEqual(try tasks(model).count, 2)
        try frame("created")
        XCTAssertEqual((window.firstResponder as? NSButton)?.accessibilityIdentifier(), "matrix-add-4")
        try await key(window, 49, " ")
        XCTAssertEqual(try field().string, "")
        try await key(window, 53, "\u{1b}")
        model.selection = created.key
        let detail = try XCTUnwrap(model.matrixTask)
        try await Task.sleep(for: .milliseconds(270))
        try frame("detail")
        model.changeTitle("Call harbor control", of: detail)
        model.saveDetail()
        try await waitForIdle(model)
        model.selection = nil
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(try tasks(model).first?.title, "Call harbor control")
        model.completeMatrixTask(created)
        try await waitForIdle(model)
        XCTAssertFalse(try XCTUnwrap(tasks(model).first).isCompleted)
        func button(_ view: NSView) -> NSButton? {
            if let control = view as? NSButton,
               control.accessibilityIdentifier() == "matrix-complete-" + created.key.id { return control }
            return view.subviews.lazy.compactMap(button).first
        }
        let control = try XCTUnwrap(button(XCTUnwrap(window.contentView)))
        XCTAssertTrue(window.makeFirstResponder(control))
        try await key(window, 49, " ")
        try await waitForIdle(model)
        let completed = try XCTUnwrap(tasks(model).last)
        XCTAssertEqual(completed.key, created.key)
        XCTAssertTrue(completed.isCompleted)
        model.changeMatrix(.toggleCompleted, rules: try XCTUnwrap(model.matrix?.rules))
        try await waitForIdle(model)
        XCTAssertEqual(try tasks(model).map(\.key.id), ["M-seed"])
        try await Task.sleep(for: .milliseconds(260))
        try frame("hidden")
        model.changeMatrix(.toggleCompleted, rules: try XCTUnwrap(model.matrix?.rules))
        try await waitForIdle(model)
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        XCTAssertEqual(try tasks(restored).last?.payload, completed.payload)
        try await display(restored, russian: true)
        try frame("completed")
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
        let commands = try writes.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(commands.count, 5)
        let edits = commands.filter { $0["kind"] == .string("task") }
        XCTAssertEqual(edits.map { $0["entityId"] }, Array(repeating: .string(created.key.id), count: 3))
        XCTAssertEqual(edits.map { $0["baseVersion"] }, [.null, .string("1"), .string("2")])
        XCTAssertEqual(try tasks(synced).last?.payload, completed.payload)
        let saved = try XCTUnwrap(synced.workspace)
        XCTAssertTrue(saved.state.pending.isEmpty)
        XCTAssertEqual(saved.state.drafts, 0)
        synced.navigate(to: owner.inbox)
        if !synced.visibleRows.contains(where: { $0.id == created.key.id }) { synced.changeCompletedView(.toggleVisibility) }
        XCTAssertEqual(synced.visibleRows.first { $0.id == created.key.id }?.record.payload, completed.payload)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, _) = try await populatedAccount(layout: .matrixCapture)
        clean.showMatrix()
        XCTAssertEqual(try tasks(clean).last?.payload, completed.payload)
        clean.signOut()
        try await waitForIdle(clean)
    }

    func testMatrixReservedIDRejectsUpgradeKeepsLocalRulesAndDrainsV1Task() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .reservedMatrix)
        let launch = try filterLauncher(root, owner)
        let http = SearchReplayTransport(origin: owner.profile.origin)
        let local = try await launch(http)
        local.title = "Drain before upgrade"
        local.add()
        try await waitForIdle(local)
        let pending = try XCTUnwrap(local.workspace?.state.pending.first)
        await http.connect(dropping: false)
        local.upgrade()
        try await waitForIdle(local)
        XCTAssertEqual(local.workspace?.state.schema, 2)
        XCTAssertTrue(try XCTUnwrap(local.workspace).state.pending.isEmpty)
        XCTAssertEqual(local.workspace?.state.records[pending]?.title, "Drain before upgrade")
        local.showMatrix(preset: .complex)
        try await waitForIdle(local)
        let saved = try XCTUnwrap(local.workspace?.state.localMatrix)
        local.upgrade()
        try await waitForIdle(local)
        XCTAssertTrue(local.status.contains("occ_"), local.status)
        XCTAssertEqual(local.workspace?.state.schema, 2)
        XCTAssertEqual(local.matrix?.rules.original, saved)
        let reboot = try await launch(SearchReplayTransport(origin: owner.profile.origin))
        XCTAssertEqual(reboot.matrix?.rules.original, saved)
        XCTAssertTrue(try XCTUnwrap(reboot.workspace).state.pending.isEmpty)
        let (_, other, clean) = try await populatedAccount(layout: .reservedMatrix)
        XCTAssertEqual(clean.state.schema, 2)
        XCTAssertNil(clean.state.localMatrix)
        XCTAssertEqual(clean.state.records[pending]?.title, "Drain before upgrade")
        XCTAssertTrue(clean.inboxTasks.contains { $0.key.id == "occ_5" })
        other.signOut()
        try await waitForIdle(other)
        local.signOut()
        try await waitForIdle(local)
    }

    func testMatrixLegacyReadOnlyDevicePresetsAndInterruptedUpgrade() async throws {
        let (root, first, v1) = try await populatedAccount(layout: .legacyMatrix)
        let origin = v1.profile.origin
        let simple = [["L-5"], ["L-3"], ["L-1"], ["L-0"]]
        let complex = [[], ["L-5", "L-3"], [], ["L-1", "L-0"]]
        let window = filterWindow()
        defer { window.close() }
        func check(_ account: MacAccount, _ schema: Int64, _ expected: [[String]], _ completed: Bool) throws {
            let owner = try XCTUnwrap(account.workspace)
            let grid = try XCTUnwrap(account.matrix)
            XCTAssertEqual(owner.state.schema, schema)
            XCTAssertEqual(grid.quadrants.map { $0.rows.map(\.id.id) }, expected)
            XCTAssertEqual(grid.rules.showCompleted, completed)
            XCTAssertEqual(grid.rules.canEdit(in: owner), schema >= 2)
            XCTAssertTrue(owner.state.pending.isEmpty)
            XCTAssertEqual(owner.state.drafts, 0)
            for original in v1.inboxTasks {
                let item = try XCTUnwrap(owner.state.records[original.key])
                XCTAssertEqual(item.title, original.title)
                XCTAssertEqual(item.content, original.content)
                XCTAssertEqual(item.version, original.version)
            }
        }
        func show(_ account: MacAccount, _ name: String, russian: Bool) async throws {
            let size = CGSize(width: russian ? 500 : 884, height: russian ? 368 : 546)
            let grid = AccountMatrixView(model: account, matrix: try XCTUnwrap(account.matrix),
                                         navigation: try XCTUnwrap(account.navigation), workspace: try XCTUnwrap(account.workspace))
            let view = NSHostingView(rootView: grid.environment(\.locale, Locale(identifier: russian ? "ru_RU" : "en_US")))
            window.contentView = view
            window.setContentSize(size)
            window.appearance = NSAppearance(named: russian ? .darkAqua : .aqua)
            window.center()
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertEqual(view.bounds.size, size)
            try capture(view, name: "matrix-legacy-" + name, width: Int(size.width))
            window.orderOut(nil)
            window.contentView = nil
        }
        first.showMatrix()
        try check(first, 1, simple, true)
        first.changeMatrix(.complex, rules: try XCTUnwrap(first.matrix?.rules))
        try check(first, 1, simple, true)
        try await show(first, "readonly", russian: false)
        first.upgrade()
        try await waitForIdle(first)
        first.showMatrix()
        try check(first, 2, simple, true)
        let launch = try filterLauncher(root, v1)
        let offline = try await launch(SearchReplayTransport(origin: origin))
        try check(offline, 2, simple, true)
        offline.changeMatrix(.complex, rules: try XCTUnwrap(offline.matrix?.rules))
        try await waitForIdle(offline)
        offline.changeMatrix(.toggleCompleted, rules: try XCTUnwrap(offline.matrix?.rules))
        try await waitForIdle(offline)
        try check(offline, 2, complex, false)
        let saved = try XCTUnwrap(offline.workspace?.state.localMatrix)
        let drop = SearchReplayTransport(origin: origin)
        let restored = try await launch(drop)
        try check(restored, 2, complex, false)
        try await show(restored, "local", russian: true)
        let (_, other, _) = try await populatedAccount(layout: .legacyMatrix)
        other.showMatrix()
        try check(other, 2, simple, true)
        other.signOut()
        try await waitForIdle(other)
        await drop.interruptUpgrade()
        restored.upgrade()
        try await waitForIdle(restored)
        try check(restored, 2, complex, false)
        let dropped = await drop.droppedUpgrade
        XCTAssertTrue(dropped)
        let server = SearchReplayTransport(origin: origin)
        let resumed = try await launch(server)
        try check(resumed, 2, complex, false)
        await server.connect(dropping: false)
        resumed.syncNow()
        try await waitForIdle(resumed)
        resumed.showMatrix()
        try check(resumed, 3, complex, false)
        XCTAssertEqual(resumed.matrix?.rules.original, saved)
        XCTAssertNil(resumed.workspace?.state.localMatrix)
        let changes = await server.changes
        let commands = try XCTUnwrap(WireValue.parse(XCTUnwrap(changes.last))["mutations"]?.array)
        XCTAssertEqual(changes.count, 1)
        XCTAssertEqual(commands.count, 1)
        XCTAssertEqual(commands.first?["entityId"], .string("matrix"))
        XCTAssertEqual(commands.first?["baseVersion"], .null)
        XCTAssertEqual(commands.first?["payload"], saved)
        try await show(resumed, "upgraded", russian: false)
        resumed.signOut()
        try await waitForIdle(resumed)
        let (_, clean, _) = try await populatedAccount(layout: .legacyMatrix)
        clean.showMatrix()
        try check(clean, 3, complex, false)
        XCTAssertEqual(clean.matrix?.rules.original, saved)
        clean.signOut()
        try await waitForIdle(clean)
    }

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
