import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testOccurrenceScopeKeyboardChangesSelectionAndReturnsToDate() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .repeatScope)
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: owner.profile.origin))
        let task = try XCTUnwrap(model.workspace?.inboxTasks.first { $0.occurrence?.series.id == "R-ferry" })
        model.selection = task.key
        let target = try XCTUnwrap(PersonalOccurrenceSkip(task, in: XCTUnwrap(model.workspace)))
        model.openOccurrence(target, date: true)
        let form = try XCTUnwrap(model.occurrenceEditor)
        let date = try XCTUnwrap(form.date)
        let next = try XCTUnwrap(AccountDay("2026-11-30"))
        date.select(next)
        let window = filterWindow()
        defer { window.close() }
        window.contentView = NSHostingView(rootView: AccountOccurrenceSheet(model: model, editor: form))
        window.setContentSize(CGSize(width: 400, height: 600))
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(270))
        model.saveTaskDate(date)
        try await Task.sleep(for: .milliseconds(320))
        XCTAssertEqual(form.selected, .this)
        try await key(window, 125, "\u{F701}")
        XCTAssertEqual(form.selected, .all)
        try await key(window, 126, "\u{F700}")
        XCTAssertEqual(form.selected, .this)
        try await key(window, 48, "\t")
        // Tab moves to Apply. Down there must leave the selection alone.
        try await key(window, 125, "\u{F701}")
        XCTAssertEqual(form.selected, .this)
        try await key(window, 53, "\u{1b}")
        XCTAssertNil(form.proposal)
        XCTAssertTrue(model.occurrenceEditor === form)
        XCTAssertEqual(date.draft.start?.day, next)
        // Space activates the focused date OK without relying on Return's
        // default action. A second Tab in the dialog must reach Cancel.
        try await key(window, 49, " ")
        XCTAssertNotNil(form.proposal)
        try await key(window, 48, "\t")
        try await key(window, 48, "\t")
        try await key(window, 49, " ")
        XCTAssertNil(form.proposal)
        XCTAssertTrue(model.occurrenceEditor === form)
        model.cancelTaskDate(date)
        XCTAssertNil(model.occurrenceEditor)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
    }

    func testOccurrenceScopeCalendarDetachSplitChangeUnfinishedAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .repeatScope)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        let day = try XCTUnwrap(AccountDay("2026-11-29"))
        let original = try XCTUnwrap(owner.inboxTasks.first { $0.occurrence?.series.id == "R-ferry" })
        let ferry = try XCTUnwrap(original.occurrence?.series)
        let lights = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "R-linked" })
        let watch = try XCTUnwrap(lights.occurrence?.series)
        let completed = try XCTUnwrap(owner.state.records.values.first { $0.isCompleted })
        func workspace() throws -> AccountWorkspace { try XCTUnwrap(model.workspace, model.status) }
        func agenda() throws -> AccountWeek {
            try AccountWeek(workspace(), containing: day, clock: .init(zone: .gmt), showFuture: true, timeline: .init(.agenda))
        }
        func preview(_ series: RecordKey, _ index: Int) throws -> PersonalOccurrenceSkip {
            let entry = try XCTUnwrap(agenda().entries.first { $0.preview?.series == series && $0.preview?.index == index })
            XCTAssertFalse(model.canComplete(entry.record))
            return try XCTUnwrap(PersonalOccurrenceSkip(entry, in: workspace()))
        }
        func open(_ target: PersonalOccurrenceSkip, date: Bool = false) throws -> AccountOccurrenceEditor {
            model.openOccurrence(target, date: date)
            return try XCTUnwrap(model.occurrenceEditor, model.status)
        }
        func picture(_ form: AccountOccurrenceEditor, _ name: String, ru: Bool = false) async throws {
            try await render(AccountOccurrenceSheet(model: model, editor: form)
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US")),
                name: "scope-" + name, widths: [form.date != nil && form.proposal == nil ? 336 : 354],
                fittingHeight: 105...580, dark: ru)
        }
        func panel(_ account: MacAccount, _ name: String) async throws {
            try await render(AccountPanel(model: account, openLocal: {}), name: "scope-" + name, widths: [1440, 510])
        }
        func apply(_ form: AccountOccurrenceEditor, _ scope: PersonalOccurrenceEdit.Scope) async throws {
            XCTAssertTrue(try XCTUnwrap(form.proposal).scopes.contains(scope))
            form.selected = scope
            model.applyOccurrence(form)
            model.applyOccurrence(form)
            try await waitForIdle(model)
            XCTAssertNil(model.occurrenceEditor, form.problem ?? model.status)
        }

        model.showCalendar(on: day, timeline: .init(.agenda))
        model.showCalendarFuture(true)
        let one = try preview(ferry, 1)
        model.showCalendarFuture(false)
        model.openOccurrence(one, date: false)
        XCTAssertNil(model.occurrenceEditor)
        model.showCalendarFuture(true)
        try await panel(model, "agenda")
        let dates = try open(one, date: true)
        let editor = try XCTUnwrap(dates.date)
        XCTAssertEqual(editor.repetition, original.occurrence?.rule)
        let newDay = try XCTUnwrap(AccountDay("2026-12-01"))
        editor.select(newDay)
        try await picture(dates, "date")
        model.saveTaskDate(editor)
        let proposed = try XCTUnwrap(dates.proposal)
        XCTAssertEqual(proposed.scopes, [.this, .future])
        XCTAssertEqual(proposed.before?.value, "2026-11-30")
        XCTAssertEqual(proposed.after, newDay)
        try await picture(dates, "prompt")
        dates.selected = .future
        try await picture(dates, "future-ru", ru: true)
        dates.cancelScope()
        XCTAssertEqual(editor.returnToClock, .apply)
        XCTAssertEqual(editor.draft.start?.day, newDay)
        model.cancelTaskDate(editor)
        XCTAssertNil(model.occurrenceEditor)
        XCTAssertTrue(try workspace().state.pending.isEmpty)
        XCTAssertEqual(try workspace().state.sequence, owner.state.sequence)

        let first = try open(one)
        first.text.title = "  "
        model.proposeOccurrence(first)
        XCTAssertNotNil(first.problem)
        XCTAssertNil(first.proposal)
        try await picture(first, "invalid")
        first.text.title = "Inspect only the Friday mooring"
        model.proposeOccurrence(first)
        XCTAssertEqual(first.proposal?.scopes, [.this, .future, .all])
        try await picture(first, "choices")
        first.cancelScope()
        XCTAssertTrue(first.returnToSave)
        XCTAssertEqual(first.text.title, "Inspect only the Friday mooring")
        XCTAssertTrue(try workspace().state.pending.isEmpty)
        model.proposeOccurrence(first)
        try await apply(first, .this)
        XCTAssertEqual(try workspace().state.records[one.task.key]?.title, first.text.title)
        XCTAssertEqual(try workspace().state.records[ferry]?.payload["excludedIndexes"], .array([.integer(1)]))
        XCTAssertEqual(try workspace().inboxTasks.first { $0.occurrence?.series == ferry }?.key, original.key)
        model.openOccurrence(one, date: true)
        XCTAssertNil(model.occurrenceEditor)
        let split = try open(preview(ferry, 2))
        split.text.title = "Inspect winter moorings"
        model.proposeOccurrence(split)
        try await apply(split, .future)
        let successor = try XCTUnwrap(workspace().state.records.values.first { $0.payload["template"]?["title"] == .string(split.text.title) })
        XCTAssertEqual(successor.payload["count"], .integer(2))
        XCTAssertEqual(successor.payload["originStart"], .string("2026-12-01"))
        XCTAssertEqual(try workspace().state.records[ferry]?.payload["endBeforeIndex"], .integer(2))
        try await panel(model, "split")

        let all = try open(preview(watch, 2))
        all.text.title = "Inspect winter lights"
        let markdown = all.text.content
        all.text.content = "Discarded overwrite"
        model.proposeOccurrence(all)
        XCTAssertNotNil(all.problem)
        XCTAssertNil(all.proposal)
        all.text.content = markdown
        model.proposeOccurrence(all)
        all.selected = .all
        try await picture(all, "unfinished-ru", ru: true)
        try await apply(all, .all)
        let changed = try XCTUnwrap(workspace().inboxTasks.first { $0.key == lights.key })
        XCTAssertEqual(changed.title, all.text.title)
        XCTAssertEqual(changed.payload["schedule"], lights.payload["schedule"])
        XCTAssertEqual(changed.payload["reminders"], lights.payload["reminders"])
        XCTAssertEqual(try workspace().state.records[watch]?.payload["excludedIndexes"], .array([.integer(3)]))
        XCTAssertEqual(try workspace().state.records[completed.key]?.payload, completed.payload)

        model.navigate(to: owner.inbox)
        model.selection = changed.key
        let current = try open(XCTUnwrap(PersonalOccurrenceSkip(changed, in: workspace())))
        try await picture(current, "protected")
        current.text.title = "One dock only"
        model.proposeOccurrence(current)
        XCTAssertEqual(current.proposal?.scopes, [.this, .all])
        try await apply(current, .this)
        let pending = try workspace().state
        XCTAssertEqual(pending.pending, [ferry, watch])
        XCTAssertEqual(pending.records[lights.key]?.title, current.text.title)
        XCTAssertEqual(pending.records[watch]?.payload["nextIndex"], .integer(2))
        XCTAssertNil(pending.records[watch]?.payload["linkedTaskId"])
        let restart = try await launch(SearchReplayTransport(origin: origin))
        XCTAssertEqual(restart.workspace?.state.pending, pending.pending)
        for (key, value) in pending.records {
            XCTAssertEqual(try restart.workspace?.state.records[key]?.payload.encoded(), try value.payload.encoded())
        }
        try await panel(restart, "offline")

        let dropping = SearchReplayTransport(origin: origin)
        await dropping.connect(dropping: true)
        let sending = try await launch(dropping)
        for _ in 0..<250 {
            if await !dropping.replies.isEmpty { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        try await waitForIdle(sending)
        let lost = await dropping.changes
        let accepted = await dropping.replies
        XCTAssertEqual(lost.count, 1)
        XCTAssertEqual(accepted.count, 1)
        XCTAssertEqual(accepted.first?["results"]?.array?.first?["status"], .string("accepted"))
        XCTAssertEqual(sending.workspace?.state.pending, pending.pending)
        let live = SearchReplayTransport(origin: origin)
        await live.connect(dropping: false)
        let restored = try await launch(live)
        restored.syncNow()
        try await waitForIdle(restored)
        XCTAssertTrue(restored.workspace?.state.pending.isEmpty == true, restored.status)
        let writes = await live.changes
        let replies = await live.replies
        XCTAssertEqual(try XCTUnwrap(lost.first), try XCTUnwrap(writes.first))
        XCTAssertEqual(accepted.first?["results"], replies.first?["results"])
        let mutations = try writes.flatMap { try WireValue.parse($0)["mutations"]?.array ?? [] }
        XCTAssertEqual(mutations.count, 4)
        XCTAssertTrue(mutations.allSatisfy { $0["operation"] == .string("editOccurrence") })
        let results = replies.flatMap { $0["results"]?.array ?? [] }
        XCTAssertEqual(results.count, 4)
        XCTAssertTrue(results.allSatisfy { $0["status"] == .string("accepted") })
        let (_, fresh, server) = try await populatedAccount(layout: .repeatScope)
        XCTAssertEqual(server.state.records.count, pending.records.count)
        for (key, value) in pending.records {
            XCTAssertEqual(try server.state.records[key]?.payload.encoded(), try value.payload.encoded(), key.id)
        }
        XCTAssertEqual(server.state.records[completed.key]?.version, completed.version)
        XCTAssertEqual(server.state.records[lights.key]?.content, lights.content)
        XCTAssertEqual(server.state.records[lights.key]?.payload["reminders"], lights.payload["reminders"])
        XCTAssertEqual(server.state.records[watch]?.payload["excludedIndexes"], .array([.integer(3)]))
        try await panel(fresh, "readback")
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
