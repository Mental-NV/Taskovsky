import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testOwnedEventGridCancelAndScopedMoveKeepsTheOriginalIndex() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .ownedEventDrag)
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: owner.profile.origin))
        let record = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "E-harbor" })
        let day = try XCTUnwrap(record.schedule(clock: .init(zone: .gmt))?.start.day)
        let timeline = AccountTimeline(.multiDay, days: 5)
        model.showCalendar(on: day, timeline: timeline)
        let second = try XCTUnwrap(record.eventOccurrence(1))
        let current = try XCTUnwrap(model.workspace)
        let move = try AccountArrange.Move(second, in: current, fromTray: false)
        XCTAssertThrowsError(try move.dropping(on: .tray, in: current, device: .gmt))
        let target = AccountArrange.Target.allDay(try XCTUnwrap(day.adding(days: 4)))
        model.arrange(move, on: target, device: .gmt)
        let editor = try XCTUnwrap(model.eventEditor, model.arrangeError ?? "")
        XCTAssertTrue(editor.fromGesture)
        XCTAssertEqual(editor.proposal?.before, day.adding(days: 1))
        XCTAssertEqual(editor.proposal?.after, day.adding(days: 4))
        XCTAssertEqual(editor.proposal?.scopes, [.this, .future])
        try await render(AccountEventPanel(model: model, editor: editor, size: CGSize(width: 510, height: 600)),
                         name: "owned-drop", widths: [354], fittingHeight: 130...360)
        model.cancelEventScope(editor)
        XCTAssertNil(model.eventEditor)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(model.workspace?.state.records[record.key]?.payload, record.payload)
        let resize = try AccountArrange.Move(second, in: current, fromTray: false, resize: true)
        model.arrange(resize, on: target, device: .gmt)
        let sizing = try XCTUnwrap(model.eventEditor)
        XCTAssertEqual(sizing.proposal?.scopes, [.this, .future, .all])
        model.cancelEventScope(sizing)
        model.arrange(move, on: target, device: .gmt)
        let applying = try XCTUnwrap(model.eventEditor)
        model.applyEventScope(applying)
        try await waitForIdle(model)
        XCTAssertNil(model.eventEditor, model.arrangeError ?? "")
        let changed = try XCTUnwrap(model.workspace)
        XCTAssertEqual(changed.state.pending, [record.key])
        let page = AccountCalendarPage(changed, containing: day, clock: .init(zone: .gmt), timeline: timeline)
        XCTAssertEqual(page.entries.compactMap(\.record.eventIndex), [0, 2, 3, 1])
        XCTAssertEqual(page.entries.last?.schedule.start.day, day.adding(days: 4))
        XCTAssertThrowsError(try move.dropping(on: target, in: changed, device: .gmt))
        let restart = try await launch(SearchReplayTransport(origin: owner.profile.origin))
        let restored = try XCTUnwrap(restart.workspace?.state.records[record.key])
        XCTAssertEqual(restored.payload, changed.state.records[record.key]?.payload)
        restart.showCalendar(on: day, timeline: timeline)
        restart.openCalendarTask(try XCTUnwrap(restored.eventOccurrence(2)))
        let stop = try XCTUnwrap(restart.eventEditor)
        stop.value.repetition = nil
        restart.saveCalendarEvent(stop)
        XCTAssertEqual(stop.proposal?.scopes, [.future, .all])
        stop.selected = .future
        restart.applyEventScope(stop)
        try await waitForIdle(restart)
        let stopped = try XCTUnwrap(restart.workspace?.state.records[record.key])
        XCTAssertNil(stopped.eventOccurrence(3))
        XCTAssertEqual(stopped.eventOccurrence(1)?.calendarID, second.calendarID)
        restart.openCalendarTask(try XCTUnwrap(stopped.eventOccurrence(1)))
        let remove = try XCTUnwrap(restart.eventEditor)
        remove.confirmRemoval = true
        remove.confirmRemoval = false
        restart.cancelCalendarEvent(remove)
        XCTAssertEqual(restart.workspace?.state.records[record.key]?.payload, stopped.payload)
        restart.openCalendarTask(try XCTUnwrap(stopped.eventOccurrence(1)))
        let confirmed = try XCTUnwrap(restart.eventEditor)
        confirmed.confirmRemoval = true
        restart.removeEventOccurrence(confirmed)
        try await waitForIdle(restart)
        let live = SearchReplayTransport(origin: owner.profile.origin)
        await live.connect(dropping: false)
        let final = try await launch(live)
        final.syncNow()
        try await waitForIdle(final)
        let saved = try XCTUnwrap(final.workspace?.state.records[record.key])
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true, final.status)
        XCTAssertEqual(saved.version, 4)
        XCTAssertNil(saved.eventOccurrence(1))
        XCTAssertNil(saved.eventOccurrence(3))
        XCTAssertEqual(saved.eventOccurrence(2)?.eventIndex, 2)
        XCTAssertEqual(saved.eventOccurrence(0)?.payload, record.eventOccurrence(0)?.payload)
        final.signOut()
        try await waitForIdle(final)
    }

    func testOwnedEventArchiveRestoreScopeOfflineRestartAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .ownedEvent)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        var model = try await launch(SearchReplayTransport(origin: origin))
        let record = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "E-harbor" })
        let key = record.key
        let day = try XCTUnwrap(record.schedule(clock: .init(zone: .gmt))?.start.day)
        func workspace() throws -> AccountWorkspace { try XCTUnwrap(model.workspace, model.status) }
        func rows() throws -> [AccountRecord] {
            try AccountWeek(workspace(), containing: day, clock: .init(zone: .gmt), timeline: .init(.agenda))
                .entries.map(\.record).filter { $0.key == key }
        }
        func row(_ index: Int) throws -> AccountRecord { try XCTUnwrap(rows().first { $0.eventIndex == index }) }
        func open(_ index: Int) throws -> AccountEventEditor {
            model.openCalendarTask(try row(index))
            return try XCTUnwrap(model.eventEditor, model.arrangeError ?? model.status)
        }
        func panel(_ name: String) async throws {
            try await render(AccountPanel(model: model, openLocal: {}), name: "owned-" + name, widths: [1440, 1024, 510])
        }
        func picture(_ editor: AccountEventEditor, _ name: String, ru: Bool = false) async throws {
            try await render(AccountEventPanel(model: model, editor: editor, size: CGSize(width: 510, height: 600))
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US")),
                name: "owned-" + name, widths: [editor.proposal == nil ? 430 : 354],
                fittingHeight: 105...600, dark: ru)
        }
        func apply(_ editor: AccountEventEditor, _ choice: PersonalCalendarEvent.Scope) async throws {
            XCTAssertTrue(try XCTUnwrap(editor.proposal).scopes.contains(choice))
            editor.selected = choice
            model.applyEventScope(editor)
            model.applyEventScope(editor)
            try await waitForIdle(model)
            XCTAssertNil(model.eventEditor, editor.error ?? model.status)
        }

        model.showCalendar(on: day, timeline: .init(.agenda))
        XCTAssertEqual(try rows().compactMap(\.eventIndex), [0, 1, 2, 3])
        XCTAssertEqual(Set(try rows().map(\.calendarID)).count, 4)
        try await panel("agenda")
        let stale = try row(1)
        model.archiveEvent(stale)
        try await waitForIdle(model)
        XCTAssertEqual(try rows().compactMap(\.eventIndex), [0, 2, 3])
        XCTAssertEqual(try workspace().state.records[key]?.payload["details"]?["archivedIndexes"], .array([.integer(1)]))
        model.openCalendarTask(stale)
        XCTAssertNil(model.eventEditor)
        XCTAssertNotNil(model.arrangeError)
        model.arrangeError = nil
        try await panel("archived")
        model = try await launch(SearchReplayTransport(origin: origin))
        model.showCalendar(on: day, timeline: .init(.agenda))
        XCTAssertEqual(try rows().compactMap(\.eventIndex), [0, 2, 3])
        let archived = try PersonalCalendarEvent.archived(in: workspace())
        XCTAssertEqual(archived.count, 1)
        let restore = try XCTUnwrap(archived.first)
        XCTAssertEqual(restore.original?.calendarID, stale.calendarID)
        XCTAssertEqual(restore.date.start?.day, day.adding(days: 1))
        model.eventArchive = true
        try await render(AccountEventArchive(model: model), name: "owned-restore", widths: [360], fittingHeight: 200...410)
        model.restoreEvent(restore)
        try await waitForIdle(model)
        XCTAssertTrue(try PersonalCalendarEvent.archived(in: workspace()).isEmpty)
        model.eventArchive = false
        XCTAssertEqual(try workspace().state.records[key]?.payload, record.payload)
        let before = try workspace().state
        let second = try open(1)
        XCTAssertEqual(second.value.repetition?.count, 4)
        second.value.title = " "
        model.saveCalendarEvent(second)
        XCTAssertNotNil(second.error)
        XCTAssertNil(second.proposal)
        try await picture(second, "invalid")
        model.cancelCalendarEvent(second)
        let cancel = try open(1)
        cancel.value.title = "Special harbor briefing"
        model.saveCalendarEvent(cancel)
        XCTAssertEqual(cancel.proposal?.scopes, [.this, .future, .all])
        XCTAssertEqual(cancel.selected, .this)
        try await picture(cancel, "this")
        cancel.cancelScope()
        XCTAssertTrue(cancel.returnToSave)
        XCTAssertEqual(cancel.value.title, "Special harbor briefing")
        try await picture(cancel, "cancel")
        model.cancelCalendarEvent(cancel)
        XCTAssertEqual(try workspace().state.records[key]?.payload, record.payload)
        XCTAssertEqual(try workspace().state.sequence, before.sequence)
        XCTAssertEqual(try workspace().state.pending, before.pending)
        let one = try open(1)
        one.value.title = "Special harbor briefing"
        model.saveCalendarEvent(one)
        one.cancelScope()
        model.saveCalendarEvent(one)
        try await apply(one, .this)
        XCTAssertEqual(try row(1).title, one.value.title)

        let later = try open(2)
        later.value.title = "Late harbor briefing"
        model.saveCalendarEvent(later)
        later.selected = .future
        try await picture(later, "future-ru", ru: true)
        try await apply(later, .future)
        let earlier = try open(0)
        earlier.value.title = "Opening harbor briefing"
        model.saveCalendarEvent(earlier)
        XCTAssertEqual(earlier.proposal?.scopes, [.this, .all])
        earlier.selected = .all
        try await picture(earlier, "part")
        try await apply(earlier, .all)
        let titles = [earlier.value.title, one.value.title, later.value.title, later.value.title]
        XCTAssertEqual(try rows().compactMap(\.title), titles)
        let state = try workspace().state
        XCTAssertEqual(state.pending, [key])
        XCTAssertEqual(state.records[key]?.payload["details"]?["segments"]?.array?.first?["rule"]?["count"], .integer(2))
        try await panel("edited")
        let stop = try open(3)
        stop.value.repetition = nil
        model.saveCalendarEvent(stop)
        XCTAssertEqual(stop.proposal?.scopes, [.future, .all])
        try await picture(stop, "stop")
        stop.cancelScope()
        model.cancelCalendarEvent(stop)
        XCTAssertEqual(try workspace().state.records[key]?.payload, state.records[key]?.payload)

        let dropping = SearchReplayTransport(origin: origin)
        await dropping.dropWhenSaving(title: earlier.value.title)
        model = try await launch(dropping)
        for _ in 0..<400 {
            if await dropping.replies.count == 5 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        try await waitForIdle(model)
        let requests = await dropping.changes
        let replies = await dropping.replies
        XCTAssertEqual(requests.count, 5)
        XCTAssertEqual(replies.count, 5)
        let mutations = try requests.flatMap { try WireValue.parse($0)["mutations"]?.array ?? [] }
        XCTAssertEqual(mutations.count, 5)
        XCTAssertTrue(mutations.allSatisfy { $0["operation"] == .string("put") && $0["entityId"] == .string(key.id) })
        XCTAssertEqual(mutations.compactMap { $0["baseVersion"]?.string }, ["1", "2", "3", "4", "5"])
        XCTAssertEqual(replies.compactMap { $0["results"]?.array?.first?["status"]?.string }, Array(repeating: "accepted", count: 5))
        XCTAssertEqual(try workspace().state.pending, [key])
        let live = SearchReplayTransport(origin: origin)
        await live.connect(dropping: false)
        model = try await launch(live)
        model.syncNow()
        try await waitForIdle(model)
        let retried = await live.changes
        let results = await live.replies
        XCTAssertEqual(retried, [try XCTUnwrap(requests.last)])
        XCTAssertEqual(results.first?["results"], replies.last?["results"])
        XCTAssertTrue(try workspace().state.pending.isEmpty)
        let (_, fresh, server) = try await populatedAccount(layout: .ownedEvent)
        model = fresh
        model.showCalendar(on: day, timeline: .init(.agenda))
        XCTAssertEqual(try rows().compactMap(\.title), titles)
        XCTAssertEqual(server.state.records.count, state.records.count)
        for (id, item) in state.records {
            XCTAssertEqual(try server.state.records[id]?.payload.encoded(), try item.payload.encoded())
            XCTAssertEqual(server.state.records[id]?.version, id == key ? 6 : owner.state.records[id]?.version)
        }
        try await panel("readback")
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
