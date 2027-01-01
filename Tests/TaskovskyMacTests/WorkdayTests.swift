import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testWorkdayTaskCreationSkipFutureAndCurrentAndRecoverLostResponse() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .repeatSkip)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let offline = SearchReplayTransport(origin: origin)
        let model = try await launch(offline)
        let day = try XCTUnwrap(AccountDay("2027-01-28"))
        let watch = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "R-linked" })
        let harbor = try XCTUnwrap(owner.inboxTasks.first { $0.occurrence?.series.id == "R-harbor" })
        let series = try XCTUnwrap(harbor.occurrence?.series)
        let linked = try XCTUnwrap(watch.occurrence?.series)
        let control = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "R-control" })
        let title = "Last workday harbor audit"
        func workspace(_ account: MacAccount) throws -> AccountWorkspace {
            try XCTUnwrap(account.workspace, account.status)
        }
        func current(_ account: MacAccount, _ id: String) throws -> AccountRecord {
            try XCTUnwrap(workspace(account).inboxTasks.first { $0.occurrence?.series.id == id })
        }
        func skipCurrent(_ account: MacAccount, _ item: AccountRecord) async throws {
            account.selection = item.key
            let choice = try XCTUnwrap(PersonalOccurrenceSkip(item, in: workspace(account)))
            XCTAssertFalse(choice.future)
            account.skipOccurrence(choice)
            try await waitForIdle(account)
            XCTAssertNil(account.selection)
        }
        func week() throws -> AccountWeek {
            AccountWeek(try workspace(model), containing: day, clock: .init(zone: .gmt), showFuture: true)
        }
        func panel(_ account: MacAccount, _ name: String, ru: Bool = false) async throws {
            try await render(AccountPanel(model: account, openLocal: {})
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US")),
                name: "workday-" + name, widths: [1024, 510], dark: ru)
        }
        model.showCalendar(on: day)
        model.showCalendarFuture(true)
        let entry = try XCTUnwrap(week().entries.first { $0.preview?.series == series })
        XCTAssertFalse(model.canComplete(entry.record))
        XCTAssertEqual(entry.preview?.index, 1)
        XCTAssertEqual(entry.record.payload["schedule"]?["start"], .string("2027-01-29"))
        let preview = try XCTUnwrap(entry.preview)
        let skip = try XCTUnwrap(PersonalOccurrenceSkip(entry, in: workspace(model)))
        XCTAssertTrue(skip.future)
        try await panel(model, "before")
        for ru in [false, true] {
            try await render(AccountFutureDetail(entry: entry, preview: preview, today: day,
                                   close: {}, skip: { model.skipOccurrence(skip) })
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US")),
                name: ru ? "workday-preview-ru" : "workday-preview", widths: [322], fittingHeight: 140...410, dark: ru)
        }
        // The action is not valid once the filter is turned off.
        model.showCalendarFuture(false)
        model.skipOccurrence(skip)
        XCTAssertTrue(try workspace(model).state.pending.isEmpty)
        model.showCalendarFuture(true)
        model.skipOccurrence(skip)
        try await waitForIdle(model)
        let excluded = try workspace(model)
        XCTAssertEqual(excluded.state.pending, [series])
        XCTAssertEqual(excluded.state.records[series]?.payload["excludedIndexes"], .array([.integer(1)]))
        XCTAssertEqual(try current(model, series.id).key, harbor.key)
        XCTAssertFalse(try week().entries.contains { $0.id == entry.id })
        XCTAssertTrue(try week().entries.contains { $0.preview?.series == linked })
        XCTAssertNil(PersonalOccurrenceSkip(harbor, in: excluded))
        // Finish the scheduled offline attempt before presenting the stale
        // action. Its connectivity notice must not race the rejection frame.
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertEqual(try workspace(model).state.pending, [series])
        try await panel(model, "excluded")
        model.skipOccurrence(skip)
        try await waitForIdle(model)
        let rejection = model.status
        XCTAssertTrue(rejection.contains("occurrence") || rejection.contains("Повтор"), rejection)
        XCTAssertEqual(try workspace(model).state.records[series]?.payload, excluded.state.records[series]?.payload)
        model.navigate(to: owner.inbox)
        let first = try current(model, series.id)
        model.selection = first.key
        try await panel(model, "current")
        XCTAssertEqual(model.status, rejection)
        try await skipCurrent(model, first)
        XCTAssertEqual(try current(model, series.id).occurrence?.number, 3)
        XCTAssertNil(try workspace(model).state.records[series]?.payload["excludedIndexes"])
        XCTAssertEqual(try workspace(model).state.records[series]?.payload["cursorStart"], .string("2027-02-26"))
        try await skipCurrent(model, watch)
        let last = try current(model, linked.id)
        XCTAssertEqual(last.key, watch.key)
        XCTAssertEqual(last.payload["schedule"]?["start"], .string("2027-01-29"))
        XCTAssertEqual(last.content, watch.content)
        try await skipCurrent(model, last)
        func check(_ account: MacAccount) throws {
            let ws = try workspace(account)
            XCTAssertEqual(ws.state.records[control.key]?.payload, control.payload)
            XCTAssertEqual(ws.state.records[linked]?.payload["finished"], .bool(true))
            XCTAssertNil(ws.state.records[linked]?.payload["linkedTaskId"])
            let abandoned = try XCTUnwrap(ws.state.records[watch.key])
            XCTAssertEqual(abandoned.payload["completedAt"], .null)
            XCTAssertEqual(abandoned.payload["status"], .string("abandoned"))
            XCTAssertEqual(abandoned.content, watch.content)
            XCTAssertEqual(try current(account, series.id).payload["schedule"]?["start"], .string("2027-02-26"))
            XCTAssertEqual(ws.state.records[series]?.payload["template"], owner.state.records[series]?.payload["template"])
            XCTAssertNil(ws.state.records[entry.id])
            XCTAssertNil(ws.state.records[harbor.key])
            XCTAssertEqual(ws.state.drafts, 0)
        }
        try check(model)
        XCTAssertEqual(try workspace(model).state.records.count, owner.state.records.count)
        try await panel(model, "advanced", ru: true)

        model.capture = CaptureDraft(title).settingDay(day)
        let editor = AccountCaptureEditor()
        let window = filterWindow()
        defer { window.close() }
        let field = HStack {
            AccountCaptureField(model: model, editor: editor)
            CaptureDateButton(editor: editor, day: day, firstWeekday: owner.firstWeekday)
        }.padding(8)
        window.contentView = NSHostingView(rootView: field)
        window.setContentSize(CGSize(width: 510, height: 600))
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(240))
        func sheetWindow() async throws -> NSWindow {
            for _ in 0..<60 where window.attachedSheet == nil { try await Task.sleep(for: .milliseconds(20)) }
            try await Task.sleep(for: .milliseconds(250))
            return try XCTUnwrap(window.attachedSheet)
        }
        editor.openRepeat()
        let cancelled = try XCTUnwrap(editor.repeatEditor)
        cancelled.frequency = .monthly
        cancelled.mode = .workday
        cancelled.workday = .last
        try await key(sheetWindow(), 53, "\u{1b}")
        XCTAssertNil(editor.repeatEditor)
        XCTAssertNil(model.capture.repetition)
        XCTAssertEqual(model.capture.title, title)
        XCTAssertTrue(window.firstResponder is NSTextView)
        editor.openRepeat()
        let draft = try XCTUnwrap(editor.repeatEditor)
        draft.frequency = .monthly
        draft.mode = .weekday
        draft.ordinal = -1
        draft.interval = "2"
        XCTAssertEqual(draft.weekdays, [4])
        draft.mode = .workday
        draft.workday = .last
        draft.counted = true
        draft.count = "3"
        func sheet(_ name: String, ru: Bool = false) async throws {
            try await render(AccountRepeatPanel(editor: draft, ru: ru, cancel: {}, accept: { _ in }),
                             name: "workday-" + name, widths: [314], fittingHeight: 150...395, dark: ru)
        }
        draft.interval = "366"
        draft.apply { _ in XCTFail("Invalid interval") }
        XCTAssertEqual(draft.invalid, .interval)
        try await sheet("invalid")
        draft.interval = "1"
        draft.count = "0"
        draft.apply { _ in XCTFail("Invalid count") }
        XCTAssertEqual(draft.invalid, .count)
        draft.count = "3"
        try await sheet("rule")
        try await sheet("rule-ru", ru: true)
        XCTAssertNil(model.capture.repetition)
        try await key(sheetWindow(), 36, "\r")
        window.orderOut(nil)
        let saved = try XCTUnwrap(model.capture.repetition)
        XCTAssertEqual(saved.workday, .last)
        XCTAssertEqual(saved.count, 3)
        XCTAssertEqual(model.capture.title, title)
        model.add()
        try await waitForIdle(model)
        let added = try XCTUnwrap(workspace(model).inboxTasks.first { $0.title == title }, model.status)
        let created = try XCTUnwrap(added.occurrence?.series)
        XCTAssertEqual(added.occurrence?.rule, saved)
        try await skipCurrent(model, added)
        let queue = try workspace(model)
        XCTAssertEqual(queue.state.pending, [series, linked, created])
        XCTAssertFalse(queue.state.records.values.contains { $0.isCompleted })
        XCTAssertEqual(queue.state.records[created]?.payload["cursorStart"], .string("2027-01-29"))
        let retry = SearchReplayTransport(origin: origin)
        let restarted = try await launch(retry)
        try check(restarted)
        let next = try current(restarted, created.id)
        XCTAssertEqual(next.occurrence?.number, 2)
        XCTAssertNotEqual(next.key, added.key)
        XCTAssertEqual(try workspace(restarted).state.pending, queue.state.pending)
        XCTAssertFalse(try workspace(restarted).state.records.values.contains { $0.isCompleted })
        restarted.selection = next.key
        try await panel(restarted, "restart", ru: true)
        await retry.connect(dropping: true)
        restarted.syncNow()
        try await waitForIdle(restarted)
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
        let sent = try writes.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(sent.count, 6)
        XCTAssertEqual(sent.filter { $0["operation"] == .string("skipOccurrence") }.count, 5)
        for key in [series, linked, created] {
            let group = sent.filter { $0["entityId"] == .string(key.id) }
            XCTAssertEqual(group.count, 2)
            XCTAssertEqual(group.map { $0["baseVersion"] }, key == created ? [.null, .string("1")] : [.string("1"), .string("2")])
            if key == created { XCTAssertEqual(group.first?["operation"], .string("put")) }
        }
        try check(synced)
        XCTAssertTrue(try workspace(synced).state.pending.isEmpty)
        XCTAssertFalse(try workspace(synced).state.records.values.contains { $0.isCompleted })
        synced.signOut()
        try await waitForIdle(synced)
        let (_, fresh, server) = try await populatedAccount(layout: .repeatSkip)
        try check(fresh)
        XCTAssertEqual(server.inboxTasks.first { $0.title == title }?.key, next.key)
        XCTAssertNil(server.state.records[added.key])
        XCTAssertFalse(server.state.records.values.contains { $0.isCompleted })
        let restored = try current(fresh, created.id)
        fresh.selection = restored.key
        try await panel(fresh, "readback")
        fresh.toggleCompletion(restored)
        try await waitForIdle(fresh)
        fresh.syncNow()
        try await waitForIdle(fresh)
        let final = try workspace(fresh)
        XCTAssertEqual(final.state.records.values.filter { $0.isCompleted }.map(\.key), [restored.key])
        XCTAssertNil(final.state.records[added.key])
        XCTAssertTrue(final.state.pending.isEmpty)
        XCTAssertEqual(try current(fresh, created.id).payload["schedule"]?["start"], .string("2027-02-26"))
        try check(fresh)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
