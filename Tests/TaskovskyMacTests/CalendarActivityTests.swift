import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    private func activityDay(_ owner: AccountWorkspace) throws -> AccountDay {
        let row = try XCTUnwrap(owner.state.records.values.first { $0.key.kind == "countdown" })
        return try XCTUnwrap(row.payload["target"]?.string.flatMap(AccountDay.init))
    }

    func testCalendarAgendaScopesVisibilityIdentityAndRestart() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .calendarActivity)
        let launch = try filterLauncher(root, owner)
        let offline = SearchReplayTransport(origin: owner.profile.origin)
        var model = try await launch(offline)
        let today = try activityDay(owner)
        let previous = try XCTUnwrap(today.adding(days: -1))
        let countdown = "countdown:C-lamp:" + today.value
        let reminder = "habit:C-lamp:" + today.value
        let check = "habit:C-lamp:" + previous.value
        let focus = "focusRecord:C-lamp"
        let original = owner.state.records.mapValues(\.payload)
        func rows() throws -> [String: AccountCalendarPage.Entry] {
            let workspace = try XCTUnwrap(model.workspace)
            let nav = try XCTUnwrap(model.navigation)
            let page = AccountCalendarPage(workspace, containing: today, clock: .init(zone: .current),
                                           timeline: nav.timeline, showCountdowns: nav.showCountdowns,
                                           activity: nav.activityLayers, now: model.localNow())
            let entries = page.agenda(selected: today).flatMap(\.entries)
            XCTAssertEqual(Set(entries.map(\.record.calendarID)).count, entries.count)
            return Dictionary(entries.map { ($0.record.calendarID, $0) }, uniquingKeysWith: { a, _ in a })
        }
        func set(_ value: AccountCalendarActivity, _ ids: Set<String>) throws {
            let current = try XCTUnwrap(model.workspace)
            model.setCalendarActivity(value, session: current.session)
            XCTAssertEqual(model.navigation?.activityLayers, value)
            XCTAssertEqual(Set(try rows().keys), ids)
            XCTAssertFalse(model.navigationError)
            XCTAssertEqual(current.state.records.mapValues(\.payload), original)
            XCTAssertTrue(current.state.pending.isEmpty)
        }
        model.showCalendar(on: today, timeline: .init(.agenda))
        let initial = try rows()
        XCTAssertEqual(Set(initial.keys), [countdown, reminder])
        let item = try XCTUnwrap(initial[reminder])
        XCTAssertEqual(item.schedule.start.second, 8 * 3600 + 35 * 60)
        XCTAssertFalse(item.schedule.allDay)
        XCTAssertThrowsError(try AccountArrange.Move(item.record, in: owner, fromTray: false))
        let both = AccountCalendarActivity(completed: true, focus: true)
        model.setCalendarActivity(both, session: UUID())
        XCTAssertEqual(model.navigation?.activityLayers, AccountCalendarActivity())
        // Keep the same compact view mounted across a section insertion.
        // A fresh render alone misses lazy rows stuck on the old day index.
        do {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 620),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            let view = NSHostingView(rootView: AccountPanel(model: model, openLocal: {}))
            window.contentView = view
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(220))
            try set(.init(completed: true), [countdown, reminder, check])
            try await Task.sleep(for: .milliseconds(220))
            try set(both, [focus, reminder, check, countdown])
            try await Task.sleep(for: .milliseconds(260))
            try capture(view, name: "activity-inserted-day", width: 400)
            // Compact content starts below the toolbar. Each additional
            // entry occupies 36 pt with a 12 pt gap. A month break adds 34 pt.
            let page = AccountCalendarPage(owner, containing: today, clock: .init(zone: .current),
                                           timeline: .init(.agenda), activity: both, now: model.localNow())
            let days = page.agenda(selected: today)
            let group = try XCTUnwrap(days.firstIndex { $0.entries.contains { $0.record.calendarID == focus } })
            let index = try XCTUnwrap(days[group].entries.firstIndex { $0.record.calendarID == focus })
            let heading: CGFloat = previous.monthStart == today.monthStart ? 0 : 34
            let firstRow: CGFloat = group == 0 ? 140 : 243 + heading
            try await click(235, firstRow + CGFloat(index) * 48, window)
            XCTAssertEqual(model.activityDetail?.id, focus)
            model.activityDetail = nil
        }
        try set(.init(completed: true), [countdown, reminder, check])
        let done = try XCTUnwrap(rows()[check])
        XCTAssertTrue(done.schedule.allDay)
        XCTAssertTrue(done.record.activityDone)
        model.showCalendarCountdowns(false, session: try XCTUnwrap(model.workspace?.session))
        XCTAssertEqual(Set(try rows().keys), [check, reminder])
        model.showCalendarCountdowns(true, session: try XCTUnwrap(model.workspace?.session))
        try set(.init(habits: false, completed: true), [countdown])
        model.openCalendarTask(done.record)
        XCTAssertNil(model.activityDetail)
        try set(both, [focus, reminder, check, countdown])
        let timed = try XCTUnwrap(rows()[focus])
        let mini = AccountMiniCalendar(owner, at: today, clock: .init(zone: .current),
                                       showFuture: false, hidden: [], showCountdowns: false, showCompleted: true)
        XCTAssertTrue(mini.scheduled.isEmpty)
        XCTAssertEqual(timed.record.calendarTitle, "Check the harbor lamp")
        XCTAssertThrowsError(try AccountArrange.Move(timed.record, in: owner, fromTray: false))
        try set(.init(completed: true), [reminder, check, countdown])
        model.openCalendarTask(timed.record)
        XCTAssertNil(model.activityDetail)
        try set(both, [focus, reminder, check, countdown])
        model.openCalendarTask(item.record.onCalendarDay(previous))
        XCTAssertNil(model.activityDetail)
        try await render(AccountPanel(model: model, openLocal: {}), name: "activity-agenda", widths: [1440, 1024, 400])
        model = try await launch(offline)
        XCTAssertEqual(model.navigation?.timeline.mode, .agenda)
        XCTAssertEqual(model.navigation?.calendarDay, today)
        XCTAssertEqual(model.navigation?.activityLayers, both)
        XCTAssertEqual(Set(try rows().keys), [countdown, reminder, check, focus])
        for id in [focus, check, reminder] {
            let row = try XCTUnwrap(rows()[id])
            model.openCalendarTask(row.record)
            let detail = try XCTUnwrap(model.activityDetail)
            XCTAssertEqual(detail.id, id)
            XCTAssertNil(model.calendarTask)
            XCTAssertNil(model.countdownDetail)
            XCTAssertNil(model.eventEditor)
            if id == focus {
                XCTAssertNil(detail.habit)
                XCTAssertEqual(detail.focus?.seconds, 60)
                XCTAssertEqual(detail.focus?.name, row.record.calendarTitle)
            } else {
                XCTAssertNil(detail.focus)
                XCTAssertEqual(detail.habit?.day, id == check ? previous : today)
                XCTAssertEqual(detail.habit?.completed, id == check)
                XCTAssertEqual(detail.habit?.canRecord, true)
            }
            let panel = AccountActivityPanel(model: model, detail: detail, size: .init(width: 400, height: 600))
            for ru in [false, true] {
                try await render(panel.environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US")),
                                 name: "activity-" + (id == focus ? "focus" : id == check ? "done" : "due") + (ru ? "-ru" : ""),
                                 widths: [370], fittingHeight: 340...350, dark: ru)
            }
            if id == reminder {
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 370, height: 402),
                                      styleMask: [.titled, .closable], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                defer { window.close() }
                window.contentView = NSHostingView(rootView: panel)
                window.makeKeyAndOrderFront(nil)
                try await Task.sleep(for: .milliseconds(200))
                detail.begin(quick: false, separator: ".")
                for _ in 0..<50 where !(window.firstResponder is NSTextView) {
                    try await Task.sleep(for: .milliseconds(20))
                }
                let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
                XCTAssertFalse(editor.isFieldEditor)
                editor.insertText("Cancel without changing the day", replacementRange: editor.selectedRange())
                try await Task.sleep(for: .milliseconds(100))
                XCTAssertEqual(detail.log, "Cancel without changing the day")
                try await render(panel, name: "activity-log", widths: [370], fittingHeight: 400...405)
                detail.cancelEntry()
                XCTAssertTrue(detail.log.isEmpty)
            }
            model.activityDetail = nil
            model.recordHabit(detail, action: .quick)
            XCTAssertNil(model.operation)
            XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        }
        let active = try XCTUnwrap(model.workspace)
        let settings = active.profileDirectory.appending(path: "mac-navigation.json")
        let originalSettings = try Data(contentsOf: settings)
        try FileManager.default.removeItem(at: settings)
        try FileManager.default.createDirectory(at: settings, withIntermediateDirectories: false)
        model.setCalendarActivity(.init(), session: active.session)
        XCTAssertTrue(model.navigationError)
        try FileManager.default.removeItem(at: settings)
        try originalSettings.write(to: settings, options: .atomic)
        model = try await launch(offline)
        XCTAssertEqual(model.navigation?.activityLayers, both)
        let requests = await offline.changes
        XCTAssertTrue(requests.isEmpty)
        let clean = try await populatedAccount(layout: .calendarActivity).2
        XCTAssertEqual(clean.state.records.mapValues(\.payload), original)
        XCTAssertEqual(AccountNavigation.restore(clean).activityLayers, AccountCalendarActivity())
    }

    func testCalendarHabitCheckInUndoAndLostReceipt() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .calendarCheckIn)
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: owner.profile.origin))
        let today = try activityDay(owner)
        model.showCalendar(on: today, timeline: .init(.agenda))
        let page = AccountCalendarPage(owner, containing: today, clock: .init(zone: .current), timeline: .init(.agenda))
        let due = try XCTUnwrap(page.entries.first { $0.id.kind == "habit" })
        model.openCalendarTask(due.record)
        let detail = try XCTUnwrap(model.activityDetail)
        let day = try XCTUnwrap(detail.habit)
        let key = day.key
        XCTAssertEqual(key.id, digest("C-lamp/" + today.value))
        model.recordHabit(detail, action: .record(amount: "", log: String(repeating: "x", count: 8193), decimalSeparator: "."))
        try await waitForIdle(model)
        XCTAssertNotNil(detail.error)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        model.recordHabit(detail, action: .quick)
        try await waitForIdle(model)
        XCTAssertNil(detail.error)
        XCTAssertEqual(detail.habit?.completed, true)
        let recorded = try XCTUnwrap(model.workspace)
        XCTAssertThrowsError(try day.payload(.quick, records: recorded.state.records, now: Date()))
        XCTAssertNil(PersonalHabitDay(due.record, in: recorded, now: Date()))
        XCTAssertEqual(recorded.state.records[key]?.payload["value"], .integer(1))
        model.recordHabit(detail, action: .quick)
        try await waitForIdle(model)
        XCTAssertNil(detail.error)
        XCTAssertEqual(detail.habit?.completed, false)
        model.activityDetail = nil
        let retry = SearchReplayTransport(origin: owner.profile.origin)
        let restored = try await launch(retry)
        let pending = try XCTUnwrap(restored.workspace)
        XCTAssertEqual(pending.state.pending, [key])
        XCTAssertEqual(pending.state.records[key]?.payload["value"], .integer(0))
        await retry.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await retry.changes
        let replies = await retry.replies
        XCTAssertEqual(replies.count, 1)
        let http = SearchReplayTransport(origin: owner.profile.origin)
        await http.connect(dropping: false)
        let synced = try await launch(http)
        synced.syncNow()
        try await waitForIdle(synced)
        let writes = await http.changes
        XCTAssertEqual(try XCTUnwrap(lost.first), try XCTUnwrap(writes.first))
        let puts = try writes.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(puts.compactMap { $0["entityId"]?.string }, [key.id, key.id])
        XCTAssertEqual(puts.map { $0["baseVersion"] }, [.null, .string("1")])
        XCTAssertEqual(puts.map { $0["payload"]?["value"] }, [.integer(1), .integer(0)])
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        let fresh = try await populatedAccount(layout: .calendarCheckIn).2
        XCTAssertEqual(fresh.state.records[key]?.version, 2)
        XCTAssertEqual(fresh.state.records[key]?.payload, pending.state.records[key]?.payload)
        XCTAssertEqual(fresh.state.records.filter { $0.key != key }.mapValues(\.payload), owner.state.records.mapValues(\.payload))
    }
}
