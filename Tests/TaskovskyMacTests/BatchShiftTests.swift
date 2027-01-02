import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testBatchShiftUndoMixedOverflowAndReplay() async throws {
        let (root, first, owner) = try await populatedAccount(layout: .batchShift)
        XCTAssertTrue(first.workspace?.state.pending.isEmpty == true)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ transport: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in transport })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        func item(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(owner.state.records.values.first { $0.key.id == id })
        }
        let check = try item("W-check"), change = try item("W-change")
        let east = try item("W-east"), west = try item("W-west")
        let limit = try item("W-limit"), empty = try item("W-empty")
        let offline = SearchReplayTransport(origin: origin)
        let model = try await launch(offline)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.navigate(to: "W-inspect")
        model.selection = check.key
        model.extendSelection(to: change.key, range: true)
        let pair = try XCTUnwrap(model.batchSelection)
        XCTAssertTrue(pair.showsShiftButton)
        XCTAssertEqual(pair.keys, [check.key, change.key])
        func expect(_ state: ReplicaSnapshot, delayed: Bool, advanced: Bool) throws {
            for (key, original) in owner.state.records {
                var fields = try XCTUnwrap(original.payload.object)
                if delayed && pair.keys.contains(key) {
                    var schedule = try XCTUnwrap(fields["schedule"]?.object)
                    for name in ["start", "due"] {
                        let before = try XCTUnwrap(schedule[name]?.string)
                        schedule[name] = .string(before.replacingOccurrences(of: "11-29", with: "11-30"))
                    }
                    fields["schedule"] = .object(schedule)
                    if key == change.key {
                        fields["reminders"] = .array([.object(["id": .string("ring"), "anchor": .string("start"),
                                                              "offsetMinutes": .integer(-15)])])
                    }
                }
                if advanced, var schedule = fields["schedule"]?.object {
                    switch key {
                    case east.key:
                        schedule["start"] = .string("2026-03-07T15:00:00Z")
                        schedule["due"] = .string("2026-03-07T15:45:00Z")
                    case west.key: schedule["start"] = .string("2026-03-07T14:00:00Z")
                    case limit.key:
                        schedule["start"] = .string("9999-12-29")
                        schedule["due"] = .string("9999-12-30")
                    default: break
                    }
                    fields["schedule"] = .object(schedule)
                }
                XCTAssertEqual(try state.records[key]?.payload.encoded(), try WireValue.object(fields).encoded(), key.id)
            }
        }
        func renderList(_ name: String, widths: [Int], dark: Bool) async throws {
            try await render(AccountPanel(model: model, openLocal: {})
                .environment(\.locale, Locale(identifier: dark ? "ru_RU" : "en_US"))
                .transaction { $0.disablesAnimations = true }, name: name, widths: widths, dark: dark)
            try await waitForIdle(model)
        }
        try await renderList("shift-pair", widths: [1440, 581], dark: false)
        try await renderList("shift-pair-ru", widths: [1024, 400], dark: true)
        try await checkBatchDateAnchor(model, direct: true)
        model.chooseGroupDate(pair, shift: true, direct: true)
        let cancelled = try XCTUnwrap(model.batchDateEditor)
        let draft = try XCTUnwrap(cancelled.shift)
        XCTAssertEqual(draft.commonZone, "America/New_York")
        XCTAssertEqual(try AccountBatchShiftPanel.describe(draft.preview(draft.initial), ru: false),
                       "Delay 2 dated tasks by 1 day.")
        try await render(AccountBatchDateContent(model: model, editor: cancelled, ru: false),
                         name: "shift-default", widths: [300], fittingHeight: 175...360)
        model.cancelGroupDate(cancelled)
        model.applyGroupShift(try draft.prepare(draft.initial), from: cancelled)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        try expect(try XCTUnwrap(model.workspace).state, delayed: false, advanced: false)
        model.chooseGroupDate(pair)
        let picker = try XCTUnwrap(model.batchDateEditor)
        try await render(AccountBatchDateContent(model: model, editor: picker, ru: false),
                         name: "shift-menu", widths: [300], fittingHeight: 310...400)
        let content = AccountBatchDateContent(model: model, editor: picker, ru: false)
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 354), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(200))
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: 91, y: 65), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(120))
        }
        _ = try XCTUnwrap(picker.shift)
        model.applyGroupDate(nil, from: picker)
        XCTAssertTrue(model.batchDateEditor === picker)
        let apply = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        window.sendEvent(apply)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertNil(model.batchDateEditor)
        window.orderOut(nil)
        try await waitForIdle(model)
        try expect(try XCTUnwrap(model.workspace).state, delayed: true, advanced: false)
        XCTAssertEqual(model.workspace?.state.pending, pair.keys)
        XCTAssertEqual(model.selectionGroup?.keys, pair.keys)
        let notice = try XCTUnwrap(model.batchNotice)
        try await renderList("shift-undo", widths: [1024], dark: false)
        model.undoBatch(notice)
        try await waitForIdle(model)
        XCTAssertNil(model.batchNotice)
        try expect(try XCTUnwrap(model.workspace).state, delayed: false, advanced: false)
        XCTAssertEqual(model.selectionGroup?.keys, pair.keys)
        model.chooseGroupDate(try XCTUnwrap(model.batchSelection), shift: true, direct: true)
        let retry = try XCTUnwrap(model.batchDateEditor)
        let second = try XCTUnwrap(retry.shift)
        var custom = second.initial
        custom.preset = nil
        model.applyGroupShift(try second.prepare(custom), from: retry)
        try await waitForIdle(model)
        model.undoBatch(notice)
        XCTAssertNotEqual(model.batchNotice?.id, notice.id)
        try expect(try XCTUnwrap(model.workspace).state, delayed: true, advanced: false)

        model.navigate(to: owner.inbox)
        model.selection = east.key
        model.extendSelection(to: empty.key, range: true)
        let mixed = try XCTUnwrap(model.batchSelection)
        XCTAssertEqual(mixed.keys, [east.key, west.key, limit.key, empty.key])
        model.chooseGroupDate(mixed, shift: true)
        let open = try XCTUnwrap(model.batchDateEditor)
        let shift = try XCTUnwrap(open.shift)
        XCTAssertEqual(shift.count, 3)
        XCTAssertTrue(shift.includesAllDay)
        XCTAssertNil(shift.commonZone)
        XCTAssertEqual(try AccountBatchShiftPanel.describe(shift.preview(custom), ru: false),
                       "Delay 3 dated tasks by 1 day.")
        XCTAssertThrowsError(try shift.prepare(custom)) { error in
            XCTAssertEqual(error as? PersonalTaskDate.Issue, .outsideRange)
        }
        let invalid = NSHostingView(rootView: AccountBatchDateContent(model: model, editor: open, ru: true)
            .environment(\.locale, Locale(identifier: "ru_RU")).background(Color(nsColor: .windowBackgroundColor)))
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = invalid
        window.setContentSize(invalid.fittingSize)
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(200))
        let initialHeight = invalid.fittingSize.height
        if !window.performKeyEquivalent(with: apply) { window.sendEvent(apply) }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertGreaterThan(invalid.fittingSize.height, initialHeight)
        window.setContentSize(invalid.fittingSize)
        invalid.layoutSubtreeIfNeeded()
        try capture(invalid, name: "shift-outside-ru", width: Int(invalid.bounds.width))
        window.orderOut(nil)
        XCTAssertTrue(model.batchDateEditor === open)
        XCTAssertEqual(model.workspace?.state.pending, pair.keys)
        try expect(try XCTUnwrap(model.workspace).state, delayed: true, advanced: false)
        custom.advance = true
        XCTAssertEqual(try AccountBatchShiftPanel.describe(shift.preview(custom), ru: false),
                       "Advance 3 dated tasks by 1 day.")
        model.applyGroupShift(try shift.prepare(custom), from: open)
        try await waitForIdle(model)
        let all = pair.keys.union([east.key, west.key, limit.key])
        XCTAssertEqual(model.workspace?.state.pending, all)
        try expect(try XCTUnwrap(model.workspace).state, delayed: true, advanced: true)
        let last = try XCTUnwrap(model.batchNotice)
        try await Task.sleep(for: .milliseconds(8300))
        XCTAssertNil(model.batchNotice)
        model.undoBatch(last)
        try expect(try XCTUnwrap(model.workspace).state, delayed: true, advanced: true)
        let drop = SearchReplayTransport(origin: origin)
        let restored = try await launch(drop)
        try await settleOfflineRefresh(restored, transport: drop)
        XCTAssertNil(restored.batchNotice)
        XCTAssertEqual(restored.workspace?.state.pending, all)
        try expect(try XCTUnwrap(restored.workspace).state, delayed: true, advanced: true)
        await drop.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let requests = await drop.changes, replies = await drop.replies
        XCTAssertEqual(replies.count, 1)
        let lost = try XCTUnwrap(requests.last)
        let replay = SearchReplayTransport(origin: origin)
        await replay.connect(dropping: false)
        let saved = try await launch(replay)
        saved.syncNow()
        try await waitForIdle(saved)
        let retried = await replay.changes
        XCTAssertEqual(retried.first, lost)
        XCTAssertTrue(saved.workspace?.state.pending.isEmpty == true)
        saved.signOut()
        try await waitForIdle(saved)
        let (_, fresh, downloaded) = try await populatedAccount(layout: .batchShift)
        try expect(downloaded.state, delayed: true, advanced: true)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
