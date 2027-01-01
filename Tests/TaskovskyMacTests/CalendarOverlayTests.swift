import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testCalendarCountdownVisibilityDetailAndOfflineRelaunch() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .calendarLayers)
        let launch = try filterLauncher(root, owner)
        let offline = SearchReplayTransport(origin: owner.profile.origin)
        var model = try await launch(offline)
        let day = try XCTUnwrap(AccountDay("2026-11-29"))
        let original = owner.state.records.mapValues(\.payload)
        let clock = AccountClock(zone: .gmt)
        func page() throws -> AccountCalendarPage {
            let current = try XCTUnwrap(model.workspace)
            let nav = try XCTUnwrap(model.navigation)
            return AccountCalendarPage(current, containing: day, clock: clock, timeline: nav.timeline,
                                       hidden: nav.hiddenCalendars, showCountdowns: nav.showCountdowns)
        }
        func show(_ visible: Bool) throws {
            let current = try XCTUnwrap(model.workspace)
            model.showCalendarCountdowns(visible, session: current.session)
            XCTAssertEqual(model.navigation?.showCountdowns, visible)
            XCTAssertFalse(model.navigationError)
            XCTAssertEqual(model.workspace?.state.records.mapValues(\.payload), original)
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        }
        func panel(_ name: String) async throws {
            try await render(AccountPanel(model: model, openLocal: {}), name: "countdown-" + name,
                             widths: [1440, 1024, 510]) { view, _ in
                @MainActor func find(_ root: NSView) -> AccountMenuButton? {
                    if let button = root as? AccountMenuButton, button.accessibilityIdentifier() == "CalendarFilters" {
                        return button
                    }
                    return root.subviews.lazy.compactMap(find).first
                }
                let button = try XCTUnwrap(find(view))
                XCTAssertTrue(button.acceptsFirstResponder)
                XCTAssertTrue(button.canBecomeKeyView)
                let rows = try XCTUnwrap(button.menu?.items)
                let option = try XCTUnwrap(rows.first { $0.identifier?.rawValue == "CalendarShowCountdowns" })
                XCTAssertEqual(option.state, name == "hidden" ? .off : .on)
                XCTAssertTrue(rows.contains { $0.identifier?.rawValue == "CalendarDisplayOptions" })
                XCTAssertTrue(rows.contains { $0.identifier?.rawValue == "CalendarArchive" })
            }
        }
        model.showCalendar(on: day, timeline: .init(.month))
        let live = try XCTUnwrap(model.workspace)
        let visible = try page()
        let id = "countdown:C-lamp:" + day.value
        XCTAssertEqual(Set(visible.entries.map(\.record.calendarID)), [id, "C-lamp"])
        let item = try XCTUnwrap(visible.entries.first { $0.id.kind == "countdown" })
        XCTAssertEqual(item.record.calendarTitle, "Harbor light test")
        XCTAssertTrue(item.schedule.allDay)
        XCTAssertFalse(live.canEditTitle(item.record))
        XCTAssertThrowsError(try AccountArrange.Move(item.record, in: live, fromTray: false))
        let targets = visible.monthRows(capacity: 3).flatMap(\.visible).map(\.entry.record.calendarID)
        XCTAssertEqual(targets, ["C-lamp", id])
        try await panel("month")
        let list = try XCTUnwrap(live.state.records.values.first { $0.key.kind == "project" })
        func markers(_ visible: Bool) -> Set<AccountDay> {
            AccountMiniCalendar(live, at: day, clock: clock, showFuture: false,
                                hidden: [list.key.id], showCountdowns: visible).scheduled
        }
        XCTAssertEqual(markers(true), [day])
        XCTAssertTrue(markers(false).isEmpty)
        model.showCalendarCountdowns(false, session: UUID())
        XCTAssertTrue(model.navigation?.showCountdowns == true)
        try show(false)
        XCTAssertEqual(try page().entries.map(\.record.calendarID), ["C-lamp"])
        model.openCalendarTask(item.record)
        XCTAssertNil(model.countdownDetail)
        try await panel("hidden")
        model = try await launch(offline)
        XCTAssertEqual(model.navigation?.timeline.mode, .month)
        XCTAssertEqual(model.navigation?.calendarDay, day)
        XCTAssertFalse(try XCTUnwrap(model.navigation?.showCountdowns))
        XCTAssertEqual(try page().entries.map(\.record.calendarID), ["C-lamp"])
        try show(true)
        model.openCalendarTask(item.record.onCalendarDay(try XCTUnwrap(day.adding(days: 1))))
        XCTAssertNil(model.countdownDetail)
        model.openCalendarTask(try XCTUnwrap(live.state.records[item.id]))
        XCTAssertNil(model.countdownDetail)
        let current = try XCTUnwrap(page().entries.first { $0.id.kind == "countdown" })
        model.openCalendarTask(current.record)
        let selection = try XCTUnwrap(model.countdownDetail)
        XCTAssertEqual(selection.id, id)
        XCTAssertNil(model.calendarTask)
        XCTAssertNil(model.eventEditor)
        XCTAssertEqual(AccountCountdownPanel.summary(selection.item.display(at: day.utcMidnight), ru: false), "Today")
        for ru in [false, true] {
            let panel = AccountCountdownPanel(item: selection.item, size: .init(width: 400, height: 600),
                                              now: { day.utcMidnight }, close: {})
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            try await render(panel, name: "countdown-detail" + (ru ? "-ru" : ""), widths: [370],
                             fittingHeight: 241...247, dark: ru)
        }
        var fields = try XCTUnwrap(current.record.payload.object)
        var details = try XCTUnwrap(fields["details"]?.object)
        details["remark"] = .string(String(repeating: "Проверить красный и зелёный сигналы. 🌊\n", count: 15))
        fields["name"] = .string("Проверка сигнального фонаря на дальнем волнорезе")
        fields["details"] = .object(details)
        let changed = try AccountRecord(image: .object(["kind": .string("countdown"), "entityId": .string("C-lamp"),
            "version": .string("2"), "deleted": .bool(false), "schemaVersion": .integer(3), "payload": .object(fields)]),
            profile: live.profile, contract: Contract.load(3))
        XCTAssertNil(live.countdown(for: changed.onCalendarDay(day)))
        let long = try XCTUnwrap(AccountCountdown(changed))
        let remark = AccountCountdownPanel(item: long, size: .init(width: 400, height: 600),
                                           now: { day.utcMidnight }, close: {})
        try await render(remark.environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "countdown-long-ru", widths: [370], fittingHeight: 335...341, dark: true)
        model.countdownDetail = nil
        XCTAssertNil(model.countdownDetail)
        try await panel("restored")
        let options = AccountCalendarVisibility(showFuture: .constant(false), showCountdowns: .constant(true),
                                                activity: .constant(.init()), display: .constant(.init()), close: {})
        try await render(options.environment(\.locale, Locale(identifier: "ru_RU")), name: "countdown-options-ru",
                         widths: [344], fittingHeight: 391...393, dark: true)
        let other = try await populatedAccount(layout: .calendarActivity).2
        let otherKey = try XCTUnwrap(other.state.records.keys.first { $0.kind == "countdown" })
        let otherRow = try XCTUnwrap(other.state.records[otherKey])
        XCTAssertNil(other.countdown(for: item.record))
        model.openCalendarTask(otherRow.onCalendarDay(day))
        XCTAssertNil(model.countdownDetail)
        try show(false)
        XCTAssertTrue(AccountNavigation.restore(other).showCountdowns)
        let url = try XCTUnwrap(model.workspace).profileDirectory.appending(path: "mac-navigation.json")
        // Simulate an interrupted write on this throwaway profile only.
        let saved = try Data(contentsOf: url)
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        model.showCalendarCountdowns(true, session: try XCTUnwrap(model.workspace?.session))
        XCTAssertTrue(model.navigationError)
        try FileManager.default.removeItem(at: url)
        try saved.write(to: url, options: .atomic)
        model = try await launch(offline)
        XCTAssertEqual(model.navigation?.showCountdowns, false)
        try show(true)
        let writes = await offline.changes
        XCTAssertTrue(writes.isEmpty)
        let downloaded = try await populatedAccount(layout: .calendarLayers).2
        XCTAssertEqual(downloaded.state.records.mapValues(\.payload), original)
        XCTAssertTrue(AccountNavigation.restore(downloaded).showCountdowns)
    }
}
