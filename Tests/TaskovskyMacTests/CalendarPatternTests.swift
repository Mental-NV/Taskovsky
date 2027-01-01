import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testCalendarPatternValidationAndEndingEdits() async throws {
        let start = try XCTUnwrap(AccountDay("2027-01-28"))
        let editor = AccountRepeatEditor(nil, start: start, firstWeekday: 7)
        XCTAssertEqual(editor.firstISO, 6)
        XCTAssertEqual(editor.weekdays, [4])
        XCTAssertEqual(editor.monthDays, [28])
        editor.frequency = .monthly
        editor.monthDays = []
        editor.apply { _ in XCTFail("Empty month selection") }
        XCTAssertEqual(editor.invalid, .monthDays)
        editor.mode = .weekday
        editor.weekdays = []
        editor.apply { _ in XCTFail("Empty weekday selection") }
        XCTAssertEqual(editor.invalid, .weekdays)
        editor.mode = .workday
        editor.frequency = .yearly
        XCTAssertEqual(editor.mode, .dates)
        editor.mode = .weekday
        editor.weekdays = [5, 1]
        editor.ordinal = -3
        editor.month = 3
        var value: PersonalTaskRepeat?
        editor.apply { value = $0 }
        let saved = try XCTUnwrap(value)
        XCTAssertEqual(saved.selection, .ordinal(-3, weekdays: [1, 5], month: 3))
        let end = AccountRepeatEnding(saved, from: start, firstWeekday: 1)
        end.choice = .date
        end.date = "2032-03-31"
        end.apply { value = $0 }
        let reopened = AccountRepeatEditor(value, start: start, firstWeekday: 7)
        XCTAssertEqual(reopened.ordinal, -3)
        XCTAssertEqual(reopened.mode, .weekday)
        XCTAssertEqual(reopened.priorUntil?.value, "2032-03-31")
        XCTAssertEqual(reopened.weekdays, [1, 5])
        try await patternImage(reopened, "year-ordinal", ru: true)
        reopened.frequency = .custom
        reopened.toggle(start)
        XCTAssertTrue(reopened.dates.isEmpty)
        reopened.apply { _ in XCTFail("No additional dates") }
        XCTAssertEqual(reopened.invalid, .dates)
        try await patternImage(reopened, "empty-dates")
        reopened.dates = Set((1...1001).compactMap { start.adding(days: $0) })
        reopened.apply { _ in XCTFail("Too many additional dates") }
        XCTAssertEqual(reopened.invalid, .dates)
        let next = try XCTUnwrap(start.adding(days: 1))
        reopened.dates = [next]
        reopened.apply { value = $0 }
        let outer = AccountCaptureDate(day: start, rule: value, firstWeekday: 7, additional: .none)
        XCTAssertEqual(outer.previews, [next])
        outer.choose(next)
        XCTAssertTrue(outer.invalid)
        XCTAssertTrue(outer.previews.isEmpty)
        outer.choose(start)
        XCTAssertFalse(outer.invalid)
        let old = try XCTUnwrap(value)
        let change = AccountRepeatEditor(old, start: start, firstWeekday: 7)
        change.toggle(next)
        XCTAssertTrue(change.dates.isEmpty)
        XCTAssertEqual(outer.rule, old)
        change.frequency = nil
        change.apply { value = $0 }
        XCTAssertNil(value)
    }

    private func patternImage(_ draft: AccountRepeatEditor, _ name: String, ru: Bool = false) async throws {
        try await render(AccountRepeatPanel(editor: draft, ru: ru, cancel: {}, accept: { _ in })
            .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US")),
            name: "pattern-" + name, widths: [314], fittingHeight: 145...556, dark: ru)
    }

    func testCalendarPatternCaptureLinkSkipCompleteAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .repeatPatterns)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        let control = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "R-control" })
        let original = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "R-linked" })
        func date(_ text: String) throws -> AccountDay { try XCTUnwrap(AccountDay(text)) }
        let day = try date("2027-01-28")
        let selected = try ["2027-01-29", "2027-02-26", "2027-03-01"].map(date)
        func open() throws -> AccountTaskDateEditor {
            model.selection = original.key
            model.chooseTaskDate(original, now: day.utcMidnight, zone: .gmt)
            let edit = try XCTUnwrap(model.taskDateEditor)
            edit.select(day)
            edit.chooseRepeat()
            return edit
        }
        let cancelled = try open()
        let child = try XCTUnwrap(cancelled.repeatEditor)
        XCTAssertEqual(child.start, day)
        child.frequency = .custom
        child.toggle(selected[0])
        cancelled.closeRepeat(child)
        XCTAssertNil(cancelled.repetition)
        XCTAssertTrue(cancelled.returnToRepeat)
        model.cancelTaskDate(cancelled)
        XCTAssertEqual(model.workspace?.state.records[original.key]?.payload, original.payload)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let outer = try open()
        let custom = try XCTUnwrap(outer.repeatEditor)
        custom.frequency = .custom
        for value in selected.reversed() { custom.toggle(value) }
        custom.toggle(selected[1])
        XCTAssertFalse(custom.dates.contains(selected[1]))
        custom.toggle(selected[1])
        custom.pivot = selected[1]
        try await patternImage(custom, "dates")
        try await patternImage(custom, "dates-ru", ru: true)
        custom.apply { outer.applyRepeat($0, from: custom) }
        XCTAssertEqual(outer.repetition?.selection, .dates(selected))
        outer.select(selected[0])
        model.saveTaskDate(outer)
        XCTAssertNotNil(outer.error)
        XCTAssertTrue(model.taskDateEditor === outer)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        outer.select(day)
        XCTAssertTrue(outer.previews.contains(selected[0]))
        model.saveTaskDate(outer)
        try await waitForIdle(model)
        XCTAssertNil(model.taskDateEditor, outer.error ?? model.status)
        func current(_ account: MacAccount, _ title: String) throws -> AccountRecord {
            try XCTUnwrap(account.workspace?.inboxTasks.first { $0.title == title }, account.status)
        }
        let linked = try current(model, "Harbor calendar")
        XCTAssertEqual(linked.key, original.key)
        XCTAssertEqual(linked.occurrence?.linked, true)
        XCTAssertEqual(linked.content, original.content)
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
        try await Task.sleep(for: .milliseconds(240))
        func sheet() async throws -> NSWindow {
            for _ in 0..<80 where window.attachedSheet == nil { try await Task.sleep(for: .milliseconds(20)) }
            try await Task.sleep(for: .milliseconds(260))
            return try XCTUnwrap(window.attachedSheet)
        }
        let cases = [
            ("Month end inventory", "2027-01-31", "2027-02-28"),
            ("Fifth Monday audit", "2027-01-01", "2027-03-29"),
            ("Last Friday checks", "2027-01-01", "2027-01-29"),
            ("Leap day maintenance", "2028-02-29", "2032-02-29")
        ]
        for (i, item) in cases.enumerated() {
            let start = try date(item.1)
            model.capture = CaptureDraft(item.0).settingDay(start)
            try await Task.sleep(for: .milliseconds(120))
            editor.openRepeat()
            let draft = try XCTUnwrap(editor.repeatEditor)
            XCTAssertEqual(draft.start, start)
            draft.frequency = i == 3 ? .yearly : .monthly
            draft.counted = true
            draft.count = "4"
            if i == 0 {
                draft.monthDays = []
                draft.apply { _ in XCTFail("Missing days") }
                try await patternImage(draft, "empty-days")
                draft.monthDays = [-1, 30, 31]
            } else if i == 1 || i == 2 {
                draft.mode = .weekday
                draft.ordinal = i == 1 ? 5 : -1
                draft.weekdays = [i == 1 ? 1 : 5]
            }
            try await patternImage(draft, "choice-\(i)")
            if i == 3 { try await patternImage(draft, "leap-ru", ru: true) }
            let win = try await sheet()
            XCTAssertLessThan(win.frame.height, 600)
            try await key(win, 36, "\r")
            XCTAssertNil(editor.repeatEditor)
            XCTAssertEqual(model.capture.title, item.0)
            let rule = try XCTUnwrap(model.capture.repetition)
            let candidate = try date(item.2)
            XCTAssertEqual(rule.previewDates(start: start, first: start, last: candidate), [candidate])
            model.add()
            try await waitForIdle(model)
            XCTAssertEqual(try current(model, item.0).occurrence?.rule, rule)
        }
        window.orderOut(nil)
        let pending = try XCTUnwrap(model.workspace)
        XCTAssertEqual(pending.state.pending.count, 5)
        let restarted = try await launch(SearchReplayTransport(origin: origin))
        XCTAssertEqual(restarted.workspace?.state.pending, pending.state.pending)
        try await render(AccountPanel(model: restarted, openLocal: {}), name: "pattern-offline", widths: [1024, 510])
        try await waitForIdle(restarted)
        // An offline reachability check can still be running as the view
        // appears. Arm the dropped reply before the next client restores.
        let retry = SearchReplayTransport(origin: origin)
        await retry.connect(dropping: true)
        let sending = try await launch(retry)
        sending.syncNow()
        try await waitForIdle(sending)
        XCTAssertEqual(sending.workspace?.state.pending, pending.state.pending)
        let lost = await retry.changes
        let replies = await retry.replies
        XCTAssertEqual(replies.count, 1, sending.status)
        let accepted = try XCTUnwrap(replies.first?["results"]?.array, sending.status)
        XCTAssertEqual(accepted.count, 5)
        XCTAssertTrue(accepted.allSatisfy { $0["status"] == .string("accepted") })
        let service = SearchReplayTransport(origin: origin)
        await service.connect(dropping: false)
        let restored = try await launch(service)
        restored.syncNow()
        try await waitForIdle(restored)
        let writes = await service.changes
        let results = await service.replies
        XCTAssertEqual(try XCTUnwrap(lost.first), try XCTUnwrap(writes.first))
        XCTAssertEqual(replies.first?["results"], results.first?["results"])
        XCTAssertTrue(restored.workspace?.state.pending.isEmpty == true, restored.status)
        func skip(_ title: String, expected: String) async throws {
            let item = try current(restored, title)
            restored.selection = item.key
            let choice = try XCTUnwrap(PersonalOccurrenceSkip(item, in: XCTUnwrap(restored.workspace)))
            restored.skipOccurrence(choice)
            try await waitForIdle(restored)
            XCTAssertEqual(try current(restored, title).payload["schedule"]?["start"], .string(expected))
        }
        for item in cases { try await skip(item.0, expected: item.2) }
        let frame = try XCTUnwrap(restored.workspace)
        restored.showCalendar(on: selected[1])
        restored.showCalendarFuture(true)
        let calendar = AccountWeek(frame, containing: selected[1], clock: .init(zone: .gmt), showFuture: true)
        let future = try XCTUnwrap(calendar.entries.first { $0.preview?.series == linked.occurrence?.series && $0.preview?.index == 2 })
        restored.skipOccurrence(try XCTUnwrap(PersonalOccurrenceSkip(future, in: frame)))
        try await waitForIdle(restored)
        restored.navigate(to: owner.inbox)
        try await skip("Harbor calendar", expected: selected[0].value)
        try await skip("Harbor calendar", expected: selected[2].value)
        restored.syncNow()
        try await waitForIdle(restored)
        let state = try XCTUnwrap(restored.workspace?.state)
        XCTAssertTrue(state.pending.isEmpty, restored.status)
        XCTAssertEqual(state.drafts, 0)
        XCTAssertFalse(state.records.values.contains { $0.isCompleted })
        XCTAssertNil(state.records[try XCTUnwrap(linked.occurrence?.series)]?.payload["excludedIndexes"])
        restored.signOut()
        try await waitForIdle(restored)
        let (_, fresh, server) = try await populatedAccount(layout: .repeatPatterns)
        let last = try current(fresh, "Harbor calendar")
        XCTAssertEqual(last.key, original.key)
        XCTAssertEqual(last.content, original.content)
        XCTAssertEqual(last.payload["reminders"], original.payload["reminders"])
        XCTAssertEqual(last.occurrence?.number, 4)
        XCTAssertEqual(last.occurrence?.rule.selection, .dates(selected))
        XCTAssertEqual(server.state.records[control.key]?.payload, control.payload)
        for item in cases { XCTAssertEqual(try current(fresh, item.0).payload["schedule"]?["start"], .string(item.2)) }
        fresh.selection = last.key
        try await render(AccountPanel(model: fresh, openLocal: {}), name: "pattern-recovered", widths: [1024, 510])
        let month = try current(fresh, cases[0].0)
        fresh.toggleCompletion(month)
        try await waitForIdle(fresh)
        fresh.syncNow()
        try await waitForIdle(fresh)
        XCTAssertEqual(try current(fresh, cases[0].0).payload["schedule"]?["start"], .string("2027-03-30"))
        XCTAssertEqual(fresh.workspace?.state.records.values.filter { $0.isCompleted }.map(\.key), [month.key])
        XCTAssertTrue(fresh.workspace?.state.pending.isEmpty == true, fresh.status)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
