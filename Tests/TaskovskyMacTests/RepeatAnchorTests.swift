import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    private func anchorImage(_ draft: AccountRepeatEditor, _ name: String, ru: Bool = false) async throws {
        try await render(AccountRepeatPanel(editor: draft, ru: ru, cancel: {}, accept: { _ in })
            .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US")),
            name: "anchor-" + name, widths: [314], fittingHeight: 145...556, dark: ru)
    }

    func testRepeatAnchorChoicesAndValidation() async throws {
        let start = try XCTUnwrap(AccountDay("2027-01-01"))
        let editor = AccountRepeatEditor(nil, start: start, firstWeekday: 2)
        var staged: PersonalTaskRepeat?
        func apply() { editor.apply { staged = $0 } }
        editor.frequency = .daily
        editor.counted = true
        editor.count = "0"
        apply()
        XCTAssertEqual(editor.invalid, .count)
        editor.end = .never
        editor.anchor = .completion
        editor.end = .date
        for invalid in ["", "not a date", "2027-02-29", "2026-12-31"] {
            editor.date = "2027-01-10"
            editor.date = invalid
            apply()
            XCTAssertEqual(editor.invalid, .ending)
            XCTAssertNil(staged)
        }
        try await anchorImage(editor, "invalid")
        editor.date = "2027-01-01"
        apply()
        XCTAssertEqual(staged?.until, start)
        XCTAssertEqual(staged?.anchor, .completion)
        editor.end = .never
        editor.interval = "2"
        editor.frequency = .monthly
        editor.mode = .workday
        editor.skipWeekends = true
        XCTAssertFalse(editor.showsChoices)
        XCTAssertTrue(editor.showsSkip)
        apply()
        XCTAssertEqual(staged?.skipWeekends, true)
        XCTAssertNil(staged?.workday)
        XCTAssertNil(staged?.until)
        editor.anchor = .scheduled
        XCTAssertFalse(editor.showsSkip)
        apply()
        XCTAssertEqual(staged?.workday, .first)
        XCTAssertEqual(staged?.skipWeekends, false)
        editor.unit = .weekends
        XCTAssertFalse(editor.allowsAnchor || editor.showsChoices || editor.showsSkip)
        try await anchorImage(editor, "weekends")
        apply()
        XCTAssertEqual(staged?.anchor, .scheduled)
        XCTAssertEqual(staged?.weeklyDays, [6, 7])
        editor.unit = .weekdays
        try await anchorImage(editor, "weekdays-ru", ru: true)
        apply()
        XCTAssertEqual(staged?.weeklyDays, [1, 2, 3, 4, 5])
        let weekly = AccountRepeatEditor(staged, start: start, firstWeekday: 1)
        XCTAssertEqual(weekly.firstWeekday, 2)
        XCTAssertEqual(weekly.weekdays, [1, 2, 3, 4, 5])
        weekly.weekdays = []
        weekly.apply { _ in XCTFail("Missing weekly selection") }
        XCTAssertEqual(weekly.invalid, .weekdays)
        try await anchorImage(weekly, "empty-week")
        weekly.weekdays = [5]
        weekly.apply { staged = $0 }
        XCTAssertEqual(staged, try PersonalTaskRepeat(.weekly, interval: 2, count: nil))
        weekly.anchor = .completion
        weekly.end = .count
        weekly.count = "3"
        weekly.apply { staged = $0 }
        let ending = AccountRepeatEnding(try XCTUnwrap(staged), from: start, firstWeekday: 1)
        ending.choice = .date
        ending.date = "2027-02-03"
        ending.apply { staged = $0 }
        XCTAssertNil(staged?.count)
        XCTAssertEqual(staged?.anchor, .completion)
        XCTAssertEqual(staged?.until?.value, ending.date)
        XCTAssertEqual(staged?.weekStart, 2)
        XCTAssertEqual(staged?.weeklyDays, [])
        XCTAssertEqual(staged?.interval, 2)
    }

    func testRepeatAnchorLinkedReplaySkipAndTerminalCompletion() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .repeatAnchors)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        let now = Date()
        let today = AccountClock(zone: .current).local(now).day
        let tomorrow = try XCTUnwrap(today.adding(days: 1))
        func task(_ view: MacAccount, _ id: String) throws -> AccountRecord {
            try XCTUnwrap(view.workspace?.inboxTasks.first { $0.key.id == id }, view.status)
        }
        let original = try task(model, "R-linked")
        let lights = try task(model, "R-count")
        let control = try task(model, "R-control")
        func open(_ row: AccountRecord) throws -> AccountTaskDateEditor {
            model.selection = row.key
            model.chooseTaskDate(row, now: now, zone: .current)
            let parent = try XCTUnwrap(model.taskDateEditor)
            parent.chooseRepeat()
            return parent
        }
        let cancelled = try open(original)
        let child = try XCTUnwrap(cancelled.repeatEditor)
        child.frequency = .daily
        child.anchor = .completion
        cancelled.closeRepeat(child)
        XCTAssertNil(cancelled.repetition)
        XCTAssertTrue(cancelled.returnToRepeat)
        cancelled.chooseRepeat()
        let retained = try XCTUnwrap(cancelled.repeatEditor)
        retained.frequency = .weekly
        retained.apply { cancelled.applyRepeat($0, from: retained) }
        cancelled.chooseRepeat()
        let abandoned = try XCTUnwrap(cancelled.repeatEditor)
        abandoned.anchor = .completion
        cancelled.closeRepeat(abandoned)
        XCTAssertEqual(cancelled.repetition?.anchor, .scheduled)
        model.cancelTaskDate(cancelled)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(try task(model, "R-linked").payload, original.payload)

        let edit = try open(original)
        XCTAssertTrue(edit.draft.duration)
        let rule = try XCTUnwrap(edit.repeatEditor)
        rule.frequency = .daily
        rule.anchor = .completion
        rule.end = .date
        rule.date = tomorrow.value
        try await anchorImage(rule, "until")
        try await anchorImage(rule, "until-ru", ru: true)
        rule.apply { edit.applyRepeat($0, from: rule) }
        XCTAssertEqual(edit.repetition?.until, tomorrow)
        XCTAssertTrue(edit.previews.isEmpty)
        try await render(AccountTaskDatePanel(model: model, editor: edit), name: "anchor-duration",
                         widths: [336], fittingHeight: 225...430)
        let before = try XCTUnwrap(edit.repetition)
        let end = AccountRepeatEnding(before, from: rule.start, firstWeekday: rule.firstWeekday)
        XCTAssertEqual(end.date, tomorrow.value)
        XCTAssertEqual(end.choice, .date)
        edit.chooseRepeat()
        let same = try XCTUnwrap(edit.repeatEditor)
        XCTAssertEqual(same.anchor, .completion)
        XCTAssertEqual(same.date, tomorrow.value)
        same.apply { edit.applyRepeat($0, from: same) }
        XCTAssertEqual(edit.repetition, before)
        model.saveTaskDate(edit)
        try await waitForIdle(model)
        XCTAssertNil(model.taskDateEditor, edit.error ?? model.status)

        let fixed = try open(lights)
        let count = try XCTUnwrap(fixed.repeatEditor)
        count.frequency = .daily
        count.interval = "2"
        count.anchor = .completion
        count.counted = true
        count.count = "2"
        count.apply { fixed.applyRepeat($0, from: count) }
        model.saveTaskDate(fixed)
        try await waitForIdle(model)
        XCTAssertNil(model.taskDateEditor, fixed.error ?? model.status)

        let editor = AccountCaptureEditor()
        let window = filterWindow()
        defer { window.close() }
        let field = HStack {
            AccountCaptureField(model: model, editor: editor)
            CaptureDateButton(editor: editor, day: nil, firstWeekday: owner.firstWeekday)
        }.padding(8)
        window.contentView = NSHostingView(rootView: field)
        window.setContentSize(CGSize(width: 510, height: 600))
        window.makeKeyAndOrderFront(nil)
        let start = try XCTUnwrap(AccountDay("2027-01-01"))
        model.capture = CaptureDraft("Tide chart review").settingDay(start)
        try await Task.sleep(for: .milliseconds(260))
        editor.openRepeat()
        let weekly = try XCTUnwrap(editor.repeatEditor)
        weekly.frequency = .weekly
        weekly.weekdays = [1, 5, 7]
        weekly.interval = "2"
        weekly.skipWeekends = true
        weekly.counted = true
        weekly.count = "4"
        try await anchorImage(weekly, "multiple")
        try await anchorImage(weekly, "multiple-ru", ru: true)
        let panel = try XCTUnwrap(window.attachedSheet)
        XCTAssertLessThan(panel.frame.height, 600)
        try await key(panel, 36, "\r")
        XCTAssertNil(editor.repeatEditor)
        XCTAssertEqual(model.capture.title, "Tide chart review")
        let weeklyRule = try XCTUnwrap(model.capture.repetition)
        XCTAssertEqual(weeklyRule.weeklyDays, [1, 5, 7])
        XCTAssertEqual(weeklyRule.previewDates(start: start, first: start, last: try XCTUnwrap(AccountDay("2027-01-31")))
            .sorted().map(\.value), ["2027-01-11", "2027-01-15", "2027-01-25"])
        model.add()
        try await waitForIdle(model)
        window.orderOut(nil)
        XCTAssertEqual(model.workspace?.state.pending.count, 3)
        let online = SearchReplayTransport(origin: origin)
        await online.connect(dropping: false)
        let saved = try await launch(online)
        saved.syncNow()
        try await waitForIdle(saved)
        XCTAssertTrue(saved.workspace?.state.pending.isEmpty == true, saved.status)
        let offline = try await launch(SearchReplayTransport(origin: origin))
        let head = try task(offline, "R-linked")
        let series = try XCTUnwrap(head.occurrence?.series)
        XCTAssertEqual(head.occurrence?.rule, before)
        XCTAssertTrue(head.occurrence?.linked == true)
        XCTAssertEqual(head.payload, original.payload)
        offline.selection = head.key
        offline.toggleCompletion(head)
        try await waitForIdle(offline)
        let advanced = try task(offline, "R-linked")
        XCTAssertEqual(advanced.payload["schedule"]?["start"], .string(tomorrow.value + "T09:00:00"))
        XCTAssertEqual(advanced.payload["schedule"]?["due"], .string(tomorrow.value + "T10:00:00"))
        XCTAssertEqual(advanced.occurrence?.number, 2)
        XCTAssertEqual(advanced.content, original.content)
        XCTAssertEqual(advanced.payload["reminders"], original.payload["reminders"])
        let restart = try await launch(SearchReplayTransport(origin: origin))
        XCTAssertEqual(restart.workspace?.state.pending, [series])
        XCTAssertEqual(try task(restart, "R-linked").payload, advanced.payload)
        try await render(AccountPanel(model: restart, openLocal: {}), name: "anchor-offline", widths: [1024, 510])
        try await waitForIdle(restart)
        let retry = SearchReplayTransport(origin: origin)
        await retry.connect(dropping: true)
        let sending = try await launch(retry)
        // Restore schedules an immediate sync. Do not press Sync again
        // while the dropped response has put this transport offline.
        for _ in 0..<250 {
            if await !retry.replies.isEmpty { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        try await waitForIdle(sending)
        let lost = await retry.changes
        let replies = await retry.replies
        XCTAssertEqual(lost.count, 1)
        XCTAssertEqual(replies.count, 1)
        XCTAssertEqual(replies.first?["results"]?.array?.count, 1)
        XCTAssertEqual(replies.first?["results"]?.array?.first?["status"], .string("accepted"), sending.status)
        XCTAssertEqual(sending.workspace?.state.pending, [series])
        let service = SearchReplayTransport(origin: origin)
        await service.connect(dropping: false)
        let restored = try await launch(service)
        restored.syncNow()
        try await waitForIdle(restored)
        let writes = await service.changes
        let results = await service.replies
        XCTAssertEqual(writes.count, 1)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(try XCTUnwrap(lost.first), try XCTUnwrap(writes.first))
        XCTAssertEqual(replies.first?["results"], results.first?["results"])
        XCTAssertTrue(restored.workspace?.state.pending.isEmpty == true, restored.status)
        let state = try XCTUnwrap(restored.workspace)
        let skip = try XCTUnwrap(PersonalOccurrenceSkip(task(restored, "R-count"), in: state))
        restored.selection = lights.key
        restored.skipOccurrence(skip)
        try await waitForIdle(restored)
        let last = try task(restored, "R-count")
        XCTAssertEqual(last.payload["schedule"]?["start"]?.string, today.adding(days: 2)?.value)
        XCTAssertEqual(last.occurrence?.number, 2)
        XCTAssertEqual(last.occurrence?.remaining, 1)
        restored.toggleCompletion(last)
        try await waitForIdle(restored)
        restored.syncNow()
        try await waitForIdle(restored)
        XCTAssertTrue(restored.workspace?.state.pending.isEmpty == true, restored.status)
        let (_, fresh, server) = try await populatedAccount(layout: .repeatAnchors)
        XCTAssertEqual(server.state.records[control.key]?.payload, control.payload)
        XCTAssertEqual(try task(fresh, "R-linked").payload, advanced.payload)
        XCTAssertEqual(try task(fresh, "R-linked").occurrence?.series, series)
        XCTAssertEqual(server.state.records[lights.key]?.isCompleted, true)
        XCTAssertEqual(server.state.records[skip.series]?.payload["finished"], .bool(true))
        XCTAssertEqual(server.state.records[skip.series]?.payload["nextIndex"], .integer(2))
        XCTAssertEqual(server.state.records[skip.series]?.payload["cursorStart"], .null)
        XCTAssertNil(server.state.records[skip.series]?.payload["linkedTaskId"])
        XCTAssertEqual(server.state.records.values.filter { $0.isCompleted }.count, 2)
        XCTAssertEqual(server.inboxTasks.first { $0.title == "Tide chart review" }?.occurrence?.rule, weeklyRule)
        fresh.selection = original.key
        try await render(AccountPanel(model: fresh, openLocal: {}), name: "anchor-recovered", widths: [1024, 510])
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
