import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    private func overflowItems(_ workspace: AccountWorkspace, day: AccountDay,
                               capacity: Int = 3) throws -> [AccountWeek.Entry] {
        let page = AccountCalendarPage(workspace, containing: day, clock: .init(zone: .current),
                                       timeline: .init(.month))
        let week = try XCTUnwrap(page.monthRows(capacity: capacity).first { $0.days.contains(day) })
        let column = try XCTUnwrap(week.days.firstIndex(of: day))
        return week.items[column] ?? []
    }

    func testMonthOverflowArchivesOnlySelectedBriefingAndReplaysBeforeRestore() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .calendarOverflow)
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: owner.profile.origin))
        let day = try XCTUnwrap(AccountDay("2026-11-29"))
        model.showCalendar(on: day, timeline: .init(.month))
        model.setCalendarSidebar(false)
        let rows = try overflowItems(owner, day: day)
        let ids = (0..<12).map { "M-event-\($0)" }
        XCTAssertEqual(rows.map(\.record.key.id), ids)
        XCTAssertEqual(try overflowItems(owner, day: day, capacity: 1).map(\.record.key.id), ids)
        XCTAssertTrue(try overflowItems(owner, day: day, capacity: 12).isEmpty)
        XCTAssertEqual(rows.prefix(2).map(\.record.calendarTitle), ["Daily briefing", "Daily briefing"])
        let event = rows[1].record
        let key = event.key
        let state = owner.state
        let paused = AccountWorkspace(session: owner.session, profile: owner.profile, email: owner.email, inbox: owner.inbox,
                                      state: ReplicaSnapshot(generation: state.generation, sequence: state.sequence,
                                                             schema: state.schema, paused: true, records: state.records,
                                                             pending: [], drafts: 0), profileDirectory: owner.profileDirectory)
        XCTAssertThrowsError(try PersonalCalendarEvent(in: paused, day: day, existing: event))
        XCTAssertFalse(try XCTUnwrap(model.navigation).calendarOptions.icons.contains(.event))
        model.openCalendarTask(event)
        let abandoned = try XCTUnwrap(model.eventEditor)
        abandoned.value.title = "Discard this change"
        model.cancelCalendarEvent(abandoned)
        model.archiveEvent(abandoned)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        let (host, initial) = try await compactMonth(model)
        let window = host.parent
        defer { window.close() }
        try await click(95, host.view.bounds.height - 38, window)
        let popup = try await overflowMenu(excluding: initial)
        try await click(100, 78, popup)
        try await Task.sleep(for: .milliseconds(350))
        let editor = try XCTUnwrap(model.eventEditor)
        XCTAssertEqual(editor.value.key, key)
        XCTAssertEqual(editor.value.title, "Daily briefing")
        editor.value.title = "Ignore unsaved title on archive"
        model.archiveEvent(editor)
        try await waitForIdle(model)
        XCTAssertNil(model.eventEditor, editor.error ?? "")
        try await Task.sleep(for: .milliseconds(430))
        XCTAssertNil(window.attachedSheet)
        try await self.key(window, 36, "\r")
        let remaining = try await overflowMenu(excluding: initial)
        try captureOverflow(remaining, "archived")
        try await self.key(remaining, 53, "\u{1b}")
        window.orderOut(nil)
        let archived = try XCTUnwrap(model.workspace)
        XCTAssertEqual(archived.state.pending, [key])
        let hidden = try XCTUnwrap(archived.state.records[key])
        XCTAssertEqual(hidden.payload["details"]?["archived"], .bool(true))
        XCTAssertEqual(hidden.payload["title"], event.payload["title"])
        XCTAssertEqual(hidden.payload["schedule"], event.payload["schedule"])
        XCTAssertEqual(try overflowItems(archived, day: day).map(\.record.key.id), ids.filter { $0 != key.id })
        XCTAssertThrowsError(try PersonalCalendarEvent(in: archived, day: day, existing: event))
        XCTAssertThrowsError(try PersonalCalendarEvent(in: owner, day: day, existing: hidden))
        let retry = SearchReplayTransport(origin: owner.profile.origin)
        let reopened = try await launch(retry)
        let saved = try XCTUnwrap(reopened.workspace)
        XCTAssertEqual(saved.state.records[key]?.payload, hidden.payload)
        XCTAssertEqual(PersonalCalendarEvent.archived(in: saved).map(\.key), [key])
        try await settleOfflineRefresh(reopened, transport: retry)
        await retry.connect(dropping: true)
        reopened.syncNow()
        try await waitForIdle(reopened)
        let lost = await retry.changes
        let replies = await retry.replies
        XCTAssertEqual(lost.count, 1)
        XCTAssertEqual(replies.count, 1)
        XCTAssertEqual(reopened.workspace?.state.pending, [key])
        let transport = SearchReplayTransport(origin: owner.profile.origin)
        await transport.connect(dropping: false)
        let synced = try await launch(transport)
        synced.syncNow()
        try await waitForIdle(synced)
        let writes = await transport.changes
        XCTAssertEqual(writes, lost)
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)

        let (_, fresh, snapshot) = try await populatedAccount(layout: .calendarOverflow)
        XCTAssertEqual(snapshot.state.records[key]?.version, event.version + 1)
        XCTAssertEqual(snapshot.state.records[key]?.payload, hidden.payload)
        fresh.showCalendar(on: day, timeline: .init(.month))
        let restore = try XCTUnwrap(PersonalCalendarEvent.archived(in: snapshot).first)
        fresh.eventArchive = true
        fresh.eventArchive = false
        fresh.restoreEvent(restore)
        XCTAssertTrue(try XCTUnwrap(fresh.workspace).state.pending.isEmpty)
        let restoreHost = try await CalendarWindow(fresh, prefix: "restored", wait: waitForIdle)
        defer { restoreHost.parent.close() }
        fresh.eventArchive = true
        try await Task.sleep(for: .milliseconds(530))
        let sheet = try XCTUnwrap(restoreHost.parent.attachedSheet)
        try captureOverflow(sheet, "restore")
        try await self.key(sheet, 36, "\r")
        try await waitForIdle(fresh)
        let local = try XCTUnwrap(fresh.workspace)
        XCTAssertEqual(try overflowItems(local, day: day).map(\.record.key.id), ids)
        XCTAssertTrue(PersonalCalendarEvent.archived(in: local).isEmpty)
        try await self.key(sheet, 53, "\u{1b}")
        XCTAssertFalse(fresh.eventArchive)
        fresh.syncNow()
        try await waitForIdle(fresh)
        XCTAssertTrue(try XCTUnwrap(fresh.workspace).state.pending.isEmpty, fresh.status)
        let server = try await populatedAccount(layout: .calendarOverflow).2
        let restored = try XCTUnwrap(server.state.records[key])
        XCTAssertEqual(restored.version, event.version + 2)
        XCTAssertEqual(restored.payload["details"]?["archived"], .bool(false))
        var fields = try XCTUnwrap(restored.payload.object)
        fields.removeValue(forKey: "details")
        XCTAssertEqual(.object(fields), event.payload)
        XCTAssertEqual(server.state.records.filter { $0.key != key }.mapValues(\.payload),
                       owner.state.records.filter { $0.key != key }.mapValues(\.payload))
    }

    private func compactMonth(_ model: MacAccount) async throws -> (CalendarWindow, Set<ObjectIdentifier>) {
        let host = try await CalendarWindow(model, prefix: "overflow", wait: waitForIdle)
        let window = host.parent
        let frame = try XCTUnwrap(NSScreen.main).visibleFrame
        window.setFrame(.init(x: frame.maxX - 510, y: frame.minY, width: 510, height: 600), display: true)
        try await Task.sleep(for: .milliseconds(320))
        let initial = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        return (host, initial)
    }

    private func overflowMenu(excluding initial: Set<ObjectIdentifier>) async throws -> NSWindow {
        var popup: NSWindow?
        for _ in 0..<70 {
            popup = NSApp.windows.first { $0.isVisible && !initial.contains(ObjectIdentifier($0)) }
            if popup != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let window = try XCTUnwrap(popup, "Overflow did not open")
        try await Task.sleep(for: .milliseconds(290))
        return window
    }

    private func captureOverflow(_ window: NSWindow, _ name: String) throws {
        guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
        let view = try XCTUnwrap(window.contentView)
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let bytes = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try bytes.write(to: URL(filePath: path).appending(path: "overflow-" + name + ".png"), options: .withoutOverwriting)
    }

    func testMonthOverflowKeyboardScrollCloseAndReturnToDay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .calendarOverflow)
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: owner.profile.origin))
        let day = try XCTUnwrap(AccountDay("2026-11-29"))
        model.showCalendar(on: day, timeline: .init(.month))
        model.setCalendarSidebar(false)
        let (host, initial) = try await compactMonth(model)
        let window = host.parent
        defer { window.close() }
        func dismiss(_ expected: String) async throws {
            let editor = try XCTUnwrap(model.eventEditor)
            XCTAssertEqual(editor.value.key.id, expected)
            let sheet = try XCTUnwrap(window.attachedSheet)
            editor.value.title = "Cancel this change"
            try await key(sheet, 53, "\u{1b}")
            XCTAssertNil(model.eventEditor)
            XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        }
        // At 510 × 600 the fifth week is scrolled to the bottom, with the
        // selected Sunday in the first 96 pt column above the status bar.
        try host.capture("month")
        try await click(95, host.view.bounds.height - 38, window)
        let first = try await overflowMenu(excluding: initial)
        XCTAssertTrue(try XCTUnwrap(window.screen).visibleFrame.insetBy(dx: -1, dy: -1).contains(first.frame))
        try captureOverflow(first, "default")
        try await key(first, 53, "\u{1b}")
        XCTAssertFalse(first.isVisible)
        XCTAssertNil(model.eventEditor)
        var display = try XCTUnwrap(model.navigation).calendarOptions
        display.icons.insert(.event)
        model.setCalendarDisplay(display, session: try XCTUnwrap(model.workspace).session)
        try await Task.sleep(for: .milliseconds(220))
        // Every Return here relies on focus restoring to More, without
        // clicking or programmatically selecting the original button.
        try await self.key(window, 36, "\r")
        let start = try await overflowMenu(excluding: initial)
        try captureOverflow(start, "first")
        try await key(start, 36, "\r")
        try await dismiss("M-event-0")
        try await self.key(window, 36, "\r")
        let list = try await overflowMenu(excluding: initial)
        for _ in 1...11 { try await key(list, 125, "\u{f701}") }
        try captureOverflow(list, "last")
        try await key(list, 36, "\r")
        try await dismiss("M-event-11")
        try await self.key(window, 36, "\r")
        let again = try await overflowMenu(excluding: initial)
        try await click(100, 78, again)
        try await Task.sleep(for: .milliseconds(350))
        try await dismiss("M-event-1")
        try await self.key(window, 36, "\r")
        let end = try await overflowMenu(excluding: initial)
        try await key(end, 53, "\u{1b}")
        let screen = NSScreen.screens.first { $0.visibleFrame.width >= 1440 && $0.visibleFrame.height >= 1000 }
        let bounds = try XCTUnwrap(screen ?? window.screen).visibleFrame
        let size = NSSize(width: min(1440, bounds.width), height: min(1000, bounds.height))
        window.setFrame(.init(origin: .init(x: bounds.maxX - size.width, y: bounds.minY), size: size), display: true)
        window.appearance = NSAppearance(named: .darkAqua)
        try await Task.sleep(for: .milliseconds(400))
        try host.capture("wide")
        try await click(100, host.view.bounds.height - 38, window)
        let wide = try await overflowMenu(excluding: initial)
        XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(wide.frame))
        try captureOverflow(wide, "wide-list")
        try await key(wide, 53, "\u{1b}")
        XCTAssertEqual(model.navigation?.calendarDay, day)
        XCTAssertEqual(model.workspace?.state.records.mapValues(\.payload), owner.state.records.mapValues(\.payload))
    }
}
