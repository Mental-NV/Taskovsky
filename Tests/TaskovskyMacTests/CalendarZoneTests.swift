import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    private func focusedSearch(in window: NSWindow) async throws -> NSTextView {
        for _ in 0..<80 {
            if let field = window.firstResponder as? NSTextView { return field }
            try await Task.sleep(for: .milliseconds(25))
        }
        return try XCTUnwrap(window.firstResponder as? NSTextView, "Time zone search did not receive keyboard focus")
    }

    func testCalendarZoneKeyboardCanAddMoveAndHide() async throws {
        _ = NSApplication.shared
        let east = "America/New_York"
        let initial = AccountCalendarZones(ids: [east], device: .gmt)
        var saved: AccountCalendarZones?
        let sheet = AccountCalendarZoneEditor(draft: .init(id: UUID(), device: .gmt, saved: initial), ru: false) {
            saved = $0
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 410, height: 430), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: sheet)
        window.makeKeyAndOrderFront(nil)
        let field = try await focusedSearch(in: window)
        for (code, letter) in [(15, "r"), (31, "o"), (46, "m"), (14, "e")] {
            try await key(window, UInt16(code), letter)
        }
        XCTAssertEqual(field.string, "rome")
        try await key(window, 48, "\t")
        let choices = try XCTUnwrap(window.firstResponder as? AccountChoiceField.Control)
        XCTAssertEqual(choices.titleOfSelectedItem, "Europe/Rome")
        window.selectNextKeyView(nil)
        try await Task.sleep(for: .milliseconds(180))
        try await key(window, 49, " ")
        let reset = try XCTUnwrap(window.firstResponder as? NSTextView)
        XCTAssertEqual(reset.string, "")
        func table(_ view: NSView) -> NSTableView? {
            if let order = view as? NSTableView { return order }
            return view.subviews.lazy.compactMap(table).first
        }
        let order = try XCTUnwrap(table(XCTUnwrap(window.contentView)))
        XCTAssertEqual(order.selectedRow, 1)
        // Native controls consume raw Tab events differently from the
        // running application. Traverse their actual key loop in this host.
        XCTAssertTrue(window.makeFirstResponder(order))
        window.selectNextKeyView(nil)
        try await Task.sleep(for: .milliseconds(180))
        try await key(window, 49, " ")
        XCTAssertEqual(order.selectedRow, 0)
        XCTAssertTrue(window.makeFirstResponder(order))
        window.selectPreviousKeyView(nil)
        try await Task.sleep(for: .milliseconds(180))
        try await key(window, 49, " ")
        XCTAssertNil(saved)
        try await key(window, 36, "\r")
        XCTAssertEqual(saved?.ids, ["Europe/Rome", east])
        XCTAssertEqual(saved?.visible, false)
    }

    func testCalendarZoneClockSettingsAreProfileLocal() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .calendarClocks)
        let launch = try filterLauncher(root, owner)
        let offline = SearchReplayTransport(origin: owner.profile.origin)
        var model = try await launch(offline)
        let session = try XCTUnwrap(model.workspace?.session)
        let sunday = try XCTUnwrap(AccountDay("2026-11-29"))
        let ids = ["America/New_York", "America/Los_Angeles", "Asia/Tokyo", "Australia/Eucla", "Europe/Paris"]
            .filter { $0 != TimeZone.current.identifier }
        let saved = AccountCalendarZones(ids: [ids[0]])
        model.setCalendarZones(saved, session: session)
        XCTAssertEqual(model.navigation?.timelineZones, .init())
        model.showCalendar(on: sunday, timeline: .init(.week))
        model.setCalendarSidebar(false)
        model.saveCalendarOffset(308, session: session)
        model.setCalendarZones(saved, session: UUID())
        XCTAssertEqual(model.navigation?.timelineZones, .init())
        model.setCalendarZones(saved, session: session)
        XCTAssertEqual(model.navigation?.hourOffset, 308)
        XCTAssertEqual(model.navigation?.timelineZones, saved)
        let page = AccountCalendarPage(owner, containing: sunday, clock: .init(zone: .current))
        XCTAssertEqual(page.days.first, sunday)
        XCTAssertEqual(page.entries.count, 4)
        let host = try await CalendarWindow(model, prefix: "clocks", wait: waitForIdle)
        defer { host.parent.close() }
        func filters(_ view: NSView) -> AccountMenuButton? {
            if let button = view as? AccountMenuButton, button.commands["CalendarTimeZones"] != nil {
                return button
            }
            return view.subviews.lazy.compactMap(filters).first
        }
        let button = try XCTUnwrap(filters(host.view))
        host.parent.makeFirstResponder(button)
        try XCTUnwrap(button.commands["CalendarTimeZones"])()
        for _ in 0..<80 where host.parent.attachedSheet == nil { try await Task.sleep(for: .milliseconds(15)) }
        let sheet = try XCTUnwrap(host.parent.attachedSheet)
        let field = try await focusedSearch(in: sheet)
        try await key(sheet, 46, "m")
        try await key(sheet, 13, "w")
        try await key(sheet, 23, "5")
        XCTAssertEqual(field.string, "mw5")
        try await key(sheet, 53, "\u{1b}")
        XCTAssertNil(host.parent.attachedSheet)
        XCTAssertEqual(model.navigation?.timeline, .init(.week))
        XCTAssertEqual(model.navigation?.timelineZones, saved)
        XCTAssertEqual(model.navigation?.hourOffset, 308)
        for (name, size) in [("week", NSSize(width: 1440, height: 900)), ("small", NSSize(width: 510, height: 600))] {
            host.parent.setContentSize(size)
            try await Task.sleep(for: .milliseconds(280))
            try host.capture(name)
            XCTAssertEqual(host.view.bounds.width, size.width, accuracy: 1)
        }
        let full = AccountCalendarZones(ids: ids)
        model.setCalendarZones(full, session: session)
        try await Task.sleep(for: .milliseconds(280))
        try host.capture("four")
        host.parent.setContentSize(NSSize(width: 400, height: 600))
        var arrange = AccountArrange.Options()
        arrange.visible = true
        model.setArrange(arrange)
        try await Task.sleep(for: .milliseconds(350))
        try host.capture("narrow")
        XCTAssertEqual(AccountWeekView.pinnedGutter(280, in: 202), 56)
        // A width change must not cancel the first drag after saving.
        func pixels() throws -> Data {
            let rep = try XCTUnwrap(host.view.bitmapImageRepForCachingDisplay(in: host.view.bounds))
            host.view.cacheDisplay(in: host.view.bounds, to: rep)
            return try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        }
        let idle = try pixels()
        try await host.mouse(.leftMouseDown, CGPoint(x: 140, y: 299))
        try await host.mouse(.leftMouseDragged, CGPoint(x: 152, y: 299))
        try await host.mouse(.leftMouseDragged, CGPoint(x: 140, y: 350))
        try host.capture("narrow-hover")
        XCTAssertTrue(try pixels() != idle, "The first drag must draw a placement guide")
        try await host.escape()
        try await host.mouse(.leftMouseUp, CGPoint(x: 140, y: 350))
        try await waitForIdle(model)
        XCTAssertTrue(try XCTUnwrap(model.navigation).arrange.visible)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        arrange.visible = false
        model.setArrange(arrange)
        model.setCalendarZones(saved, session: session)
        host.parent.setContentSize(NSSize(width: 1440, height: 900))
        model.setCalendarSidebar(true)
        try await Task.sleep(for: .milliseconds(280))
        try host.capture("sidebar")
        func hours(_ view: NSView) -> NSScrollView? {
            if view is AccountHoursViewport.Observer { return view.enclosingScrollView }
            for child in view.subviews {
                if let scroll = hours(child) { return scroll }
            }
            return nil
        }
        if let scroll = hours(host.view) {
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
            try await Task.sleep(for: .milliseconds(300))
            try host.capture("midnight")
            XCTAssertEqual(model.navigation?.hourOffset, 0)
        } else { XCTFail("Missing clock viewport") }
        host.parent.orderOut(nil)
        model = try await launch(offline)
        XCTAssertEqual(model.navigation?.timelineZones, saved)
        let current = try XCTUnwrap(model.workspace)
        model.setCalendarZones(full, session: session)
        XCTAssertEqual(model.navigation?.timelineZones, saved)
        let pageView = AccountPanel(model: model, openLocal: {})
            .environment(\.locale, Locale(identifier: "ru_RU"))
            .transaction { $0.disablesAnimations = true }
        try await render(pageView, name: "clocks-ru", widths: [1280, 510], dark: true)
        let editor = AccountCalendarZoneEditor(draft: .init(id: current.session, device: .current, saved: full),
                                              ru: true) { _ in XCTFail("No save on presentation") }
        try await render(editor, name: "clocks-editor-ru", widths: [410], fittingHeight: 340...500, dark: true)
        let url = current.profileDirectory.appending(path: "mac-navigation.json")
        let previous = try Data(contentsOf: url)
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        model.setCalendarZones(full, session: current.session)
        XCTAssertTrue(model.navigationError)
        try await render(pageView, name: "clocks-unsaved", widths: [510])
        try FileManager.default.removeItem(at: url)
        try previous.write(to: url, options: .atomic)
        model = try await launch(offline)
        XCTAssertEqual(model.navigation?.timelineZones, saved)
        XCTAssertEqual(model.workspace?.state.records.mapValues(\.payload), owner.state.records.mapValues(\.payload))
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        let writes = await offline.changes
        XCTAssertTrue(writes.isEmpty)
        let fresh = try await populatedAccount(layout: .calendarClocks).2
        XCTAssertEqual(AccountNavigation.restore(fresh).timelineZones, .init())
        XCTAssertEqual(fresh.state.records.mapValues(\.payload), owner.state.records.mapValues(\.payload))
    }

    func testCalendarZoneOfflineDragAcrossDSTAndLostReply() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .calendarZones)
        let launch = try filterLauncher(root, owner)
        let offline = SearchReplayTransport(origin: owner.profile.origin)
        let model = try await launch(offline)
        let session = try XCTUnwrap(model.workspace?.session)
        let east = "America/New_York"
        let zones = AccountCalendarZones(ids: ["America/Los_Angeles", east, "Asia/Tokyo"]
            .filter { $0 != TimeZone.current.identifier }.prefix(2).map { $0 })
        let first = try XCTUnwrap(AccountDay("2026-03-07"))
        let second = try XCTUnwrap(first.adding(days: 1))
        let task = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "Z-handover" })
        let key = task.key
        let clock = AccountClock(zone: .current)
        XCTAssertEqual(task.calendarEditingZone?.id, east)
        XCTAssertEqual(task.schedule(clock: clock)?.start.day, first)
        XCTAssertEqual(task.schedule(clock: clock)?.start.second, 11 * 3600)
        model.showCalendar(on: first, timeline: .init(.week))
        model.setCalendarSidebar(false)
        model.setCalendarZones(zones, session: session)
        let host = try await CalendarWindow(model, prefix: "handover", wait: waitForIdle)
        defer { host.parent.close() }
        try host.capture("week")
        model.showCalendar(on: first, timeline: .init(.multiDay))
        try await Task.sleep(for: .milliseconds(320))
        try host.capture("before")
        let start = CGPoint(x: 372, y: 338)
        let end = CGPoint(x: 679, y: 338)
        try await host.drag(start, end, "cancel", cancel: true)
        XCTAssertEqual(model.workspace?.state.records[key]?.payload, task.payload)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        try await host.drag(start, end, "drag")
        try host.capture("after")
        let placed = try XCTUnwrap(model.workspace?.state.records[key])
        let schedule = try XCTUnwrap(placed.schedule(clock: clock))
        XCTAssertEqual(schedule.start.day, second)
        XCTAssertEqual(schedule.start.second, 11 * 3600)
        XCTAssertEqual(schedule.due?.day, second)
        XCTAssertEqual(schedule.due?.second, 12 * 3600)
        XCTAssertEqual(placed.calendarEditingZone?.id, east)
        var original = try XCTUnwrap(task.payload.object)
        original["schedule"] = placed.payload["schedule"]
        XCTAssertEqual(placed.payload, .object(original))
        XCTAssertEqual(model.workspace?.state.pending, [key])
        model.showCalendar(on: first.adding(days: 2), timeline: .init(.day))
        try await Task.sleep(for: .milliseconds(260))
        try host.capture("monday")
        var hidden = zones
        hidden.visible = false
        model.setCalendarZones(hidden, session: session)
        host.parent.orderOut(nil)
        let retry = SearchReplayTransport(origin: owner.profile.origin)
        let restored = try await launch(retry)
        XCTAssertEqual(restored.navigation?.timelineZones, hidden)
        let pending = try XCTUnwrap(restored.workspace)
        XCTAssertEqual(pending.state.pending, [key])
        XCTAssertEqual(pending.state.records[key]?.payload, placed.payload)
        var visible = hidden
        visible.visible = true
        XCTAssertEqual(visible.remove(zones.ids[0]), zones.ids[1])
        restored.setCalendarZones(visible, session: pending.session)
        XCTAssertEqual(restored.navigation?.timelineZones, visible)
        XCTAssertEqual(restored.workspace?.state.pending, [key])
        try await settleOfflineRefresh(restored, transport: retry)
        await retry.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await retry.changes
        let replies = await retry.replies
        XCTAssertEqual(replies.count, 1)
        XCTAssertEqual(restored.workspace?.state.pending, [key])
        let http = SearchReplayTransport(origin: owner.profile.origin)
        await http.connect(dropping: false)
        let synced = try await launch(http)
        synced.syncNow()
        try await waitForIdle(synced)
        let writes = await http.changes
        XCTAssertEqual(try XCTUnwrap(lost.first), try XCTUnwrap(writes.first))
        let puts = try writes.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(puts.compactMap { $0["entityId"]?.string }, [key.id])
        XCTAssertEqual(synced.navigation?.timelineZones, visible)
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        let fresh = try await populatedAccount(layout: .calendarZones).2
        XCTAssertEqual(fresh.state.records[key]?.version, task.version + 1)
        XCTAssertEqual(fresh.state.records[key]?.payload, placed.payload)
        XCTAssertEqual(fresh.state.records.filter { $0.key != key }.mapValues(\.payload),
                       owner.state.records.filter { $0.key != key }.mapValues(\.payload))
    }
}
