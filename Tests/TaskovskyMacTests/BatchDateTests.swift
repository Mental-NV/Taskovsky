import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testBatchDatePickerKeyboardAndPointer() async throws {
        _ = NSApplication.shared
        let today = try XCTUnwrap(AccountDay("2026-03-08"))
        let calendar = AccountCaptureDate(day: today, rule: nil, firstWeekday: 1, additional: .none)
        var writes = [AccountDay?]()
        var cancelled = 0
        let panel = AccountBatchDatePanel(draft: calendar, today: today, ru: false, cancel: { cancelled += 1 }) {
            writes.append($0)
        }.environment(\.locale, Locale(identifier: "en_US"))
        let host = NSHostingView(rootView: panel)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 320), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(250))
        func key(_ text: String, _ code: UInt16) async throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(100))
        }
        func click(_ x: CGFloat, _ y: CGFloat) async throws {
            let point = NSPoint(x: x, y: host.bounds.height - y)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(65))
            }
        }
        try await key("\u{f703}", 124)
        XCTAssertEqual(calendar.day, today.adding(days: 1))
        try await key("\u{1b}", 53)
        XCTAssertEqual(cancelled, 1)
        XCTAssertTrue(writes.isEmpty)
        try await click(110, 141) // Tuesday, March 10 in the second week.
        XCTAssertEqual(calendar.day, today.adding(days: 2))
        XCTAssertTrue(writes.isEmpty)
        try await key("\r", 36)
        XCTAssertEqual(writes, [today.adding(days: 2)])
        try await click(55, 27)
        try await click(150, 27)
        try await click(245, 27)
        XCTAssertEqual(writes, [today.adding(days: 2), today, today.adding(days: 1), today.adding(days: 7)])
        try await click(42, host.bounds.height - 24)
        XCTAssertEqual(writes.count, 5)
        XCTAssertNil(try XCTUnwrap(writes.last))
    }

    func checkBatchDateAnchor(_ model: MacAccount, direct: Bool = false) async throws {
        let host = NSHostingView(rootView: AccountBatchDateButton(model: model, compact: false, direct: direct)
            .frame(width: 300, height: 44))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 44), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(200))
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: 220, y: 22), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(65))
        }
        func press(_ text: String, _ code: UInt16, in target: NSWindow, flags: NSEvent.ModifierFlags = []) async throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: target.windowNumber,
                context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code))
            if !target.performKeyEquivalent(with: event) { target.sendEvent(event) }
            try await Task.sleep(for: .milliseconds(320))
        }
        try await Task.sleep(for: .milliseconds(320))
        let editor = try XCTUnwrap(model.batchDateEditor)
        let popover = try XCTUnwrap(window.childWindows?.first { $0.isVisible && $0.canBecomeKey })
        if NSApp.isActive { XCTAssertTrue(popover.isKeyWindow) }
        XCTAssertEqual(editor.direct, direct)
        if direct {
            XCTAssertEqual(editor.shift?.count, 2)
            try await press("\u{f72b}", 119, in: popover)
            let container = try XCTUnwrap(popover.contentView)
            let amount = try XCTUnwrap(editableFields(in: container).first)
            XCTAssertEqual(amount.stringValue, "1")
            XCTAssertNotNil(amount.currentEditor())
            try capture(container, name: "shift-custom", width: Int(container.bounds.width))
            try await press("\t", 48, in: popover)
            XCTAssertNil(amount.currentEditor())
            try await press("\u{19}", 48, in: popover, flags: .shift)
            XCTAssertNotNil(amount.currentEditor())
        } else {
            try await press("\u{f703}", 124, in: popover)
            XCTAssertEqual(editor.calendar.day, editor.today.adding(days: 1))
        }
        try await press("\u{1b}", 53, in: popover)
        XCTAssertNil(model.batchDateEditor)
        XCTAssertFalse(popover.isVisible)
        if NSApp.isActive { XCTAssertTrue(window.isKeyWindow) }
        try await press(" ", 49, in: window)
        let reopened = try XCTUnwrap(model.batchDateEditor)
        XCTAssertFalse(reopened === editor)
        XCTAssertEqual(reopened.direct, direct)
        XCTAssertEqual(reopened.calendar.day, editor.today)
        let next = try XCTUnwrap(window.childWindows?.first { $0.isVisible && $0.canBecomeKey })
        try await press("\u{1b}", 53, in: next)
        XCTAssertNil(model.batchDateEditor)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
    }

    func testBatchDateCancelStaleClearAndLostReply() async throws {
        let (root, first, owner) = try await populatedAccount(layout: .batchDate)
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
        XCTAssertTrue(first.workspace?.state.pending.isEmpty == true)
        let model = try await launch(SearchReplayTransport(origin: origin))
        let today = try XCTUnwrap(AccountDay("2026-03-08"))
        let next = try XCTUnwrap(today.adding(days: 1))
        let noon = try XCTUnwrap(AccountClock(zone: .current).resolve(today, second: 12 * 3600))
        model.localNow = { noon }
        func item(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(owner.state.records.values.first { $0.key.id == id })
        }
        let task = try item("B-channel"), note = try item("B-calls"), closed = try item("B-done")
        XCTAssertFalse(task.supportsDescriptionEdit)
        XCTAssertTrue(note.isNote)
        XCTAssertTrue(closed.isCompleted)
        XCTAssertEqual(model.visibleRows.prefix(2).map(\.id), [task.key.id, note.key.id])
        model.selection = task.key
        model.extendSelection(to: note.key, range: true)
        let batch = try XCTUnwrap(model.batchSelection)
        XCTAssertEqual(batch.dateKeys, [task.key, note.key])
        XCTAssertEqual(batch.priorityKeys, [task.key])
        XCTAssertNil(batch.commonSchedule(clock: AccountClock(zone: .gmt)))
        try await checkBatchDateAnchor(model)
        model.chooseGroupDate(batch)
        let draft = try XCTUnwrap(model.batchDateEditor)
        XCTAssertEqual(draft.today, today)
        draft.calendar.choose(next)
        model.cancelGroupDate(draft)
        model.applyGroupDate(next, from: draft)
        XCTAssertNil(model.batchDateEditor)
        XCTAssertEqual(model.selectionGroup?.keys, batch.keys)
        model.chooseGroupDate(batch)
        let interrupted = try XCTUnwrap(model.batchDateEditor)
        model.selection = task.key
        XCTAssertNil(model.batchDateEditor)
        model.extendSelection(to: note.key, range: false)
        model.applyGroupDate(today, from: interrupted)
        model.setGroupDate(nil, for: batch)
        try await waitForIdle(model)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)

        model.chooseGroupDate(batch)
        let picker = try XCTUnwrap(model.batchDateEditor)
        XCTAssertEqual(picker.calendar.day, today)
        picker.calendar.choose(next)
        func panel(_ ru: Bool) -> some View {
            AccountBatchDatePanel(draft: picker.calendar, today: picker.today, ru: ru, cancel: { model.cancelGroupDate(picker) }) {
                model.applyGroupDate($0, from: picker)
            }.environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
        }
        try await render(panel(false), name: "batch-date-picker", widths: [300], fittingHeight: 292...380)
        try await render(panel(true), name: "batch-date-picker-ru", widths: [300], fittingHeight: 292...380, dark: true)
        model.applyGroupDate(picker.calendar.day, from: picker)
        try await waitForIdle(model)
        XCTAssertNil(model.batchDateEditor)
        let edited = try XCTUnwrap(model.batchSelection)
        XCTAssertEqual(edited.keys, batch.keys)
        XCTAssertEqual(edited.commonSchedule(clock: AccountClock(zone: .gmt))?.start.day, next)
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "en_US")),
                         name: "batch-date-saved", widths: [1440, 581])
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU"))
            .transaction { $0.disablesAnimations = true }, name: "batch-date-ru", widths: [1024, 400], dark: true)
        model.syncNow()
        try await waitForIdle(model)
        model.setGroupDate(today, for: batch)
        try await waitForIdle(model)
        XCTAssertEqual(model.status, "The selection changed. Review it and try again.")
        let expected = try XCTUnwrap(model.workspace).state
        XCTAssertEqual(expected.pending, batch.dateKeys)
        for (key, record) in owner.state.records {
            var wanted = try XCTUnwrap(record.payload.object)
            if batch.keys.contains(key) {
                wanted["schedule"] = .object(["mode": .string("allDay"), "start": .string(next.value),
                                              "timeZone": .null, "due": .null])
            }
            XCTAssertEqual(try expected.records[key]?.payload.encoded(), try WireValue.object(wanted).encoded(), key.id)
        }

        let drop = SearchReplayTransport(origin: origin)
        let restored = try await launch(drop)
        try await settleOfflineRefresh(restored, transport: drop)
        XCTAssertEqual(restored.workspace?.state.pending, expected.pending)
        for key in batch.keys {
            XCTAssertEqual(restored.workspace?.state.records[key]?.payload, expected.records[key]?.payload)
        }
        await drop.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await drop.changes, replies = await drop.replies
        XCTAssertEqual(replies.count, 1)
        XCTAssertFalse(lost.isEmpty)
        let retry = SearchReplayTransport(origin: origin)
        await retry.connect(dropping: false)
        let saved = try await launch(retry)
        saved.syncNow()
        try await waitForIdle(saved)
        let replayed = await retry.changes
        XCTAssertEqual(lost.last, replayed.first)
        XCTAssertTrue(try XCTUnwrap(saved.workspace).state.pending.isEmpty)
        if !saved.visibleRows.contains(where: { $0.record.key == closed.key }) {
            saved.changeCompletedView(.toggleVisibility)
        }
        saved.selection = task.key
        saved.extendSelection(to: note.key, range: false)
        saved.extendSelection(to: closed.key, range: false)
        let group = try XCTUnwrap(saved.batchSelection)
        XCTAssertNil(group.commonSchedule(clock: AccountClock(zone: .gmt)))
        XCTAssertEqual(group.dateKeys, [task.key, note.key, closed.key])
        saved.setGroupDate(nil, for: group)
        try await waitForIdle(saved)
        saved.syncNow()
        try await waitForIdle(saved)
        XCTAssertTrue(try XCTUnwrap(saved.workspace).state.pending.isEmpty)
        XCTAssertEqual(saved.selectionGroup?.keys, group.keys)
        saved.signOut()
        try await waitForIdle(saved)
        let (_, clean, fresh) = try await populatedAccount(layout: .batchDate)
        XCTAssertEqual(fresh.state.records.keys, owner.state.records.keys)
        for (key, record) in owner.state.records {
            var wanted = try XCTUnwrap(record.payload.object)
            if group.keys.contains(key) {
                wanted["schedule"] = .null
                wanted["reminders"] = .array([])
            }
            XCTAssertEqual(try fresh.state.records[key]?.payload.encoded(), try WireValue.object(wanted).encoded(), key.id)
        }
        clean.signOut()
        try await waitForIdle(clean)
    }
}
