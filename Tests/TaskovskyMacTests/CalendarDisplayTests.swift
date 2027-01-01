import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testCalendarDisplaySourcesStepTargetsAndOfflineRestart() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .calendarDisplay)
        let launch = try filterLauncher(root, owner)
        let offline = SearchReplayTransport(origin: owner.profile.origin)
        var model = try await launch(offline)
        let session = try XCTUnwrap(model.workspace?.session)
        let original = owner.state.records.mapValues(\.payload)
        let clock = AccountClock(zone: .current)
        let parent = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "C-parent" })
        let thursday = try XCTUnwrap(parent.schedule(clock: clock)?.start.day)
        let sunday = thursday.weekStart(1)
        let stepID = "checklist:C-parent:C-tide"
        let logID = "checklist:C-log:C-tide"
        let closedID = "checklist:C-log:C-closed"
        let head = PersonalTaskRepeat.id(owner.profile.account, "C-gauge", 0)
        let future = PersonalTaskRepeat.id(owner.profile.account, "C-gauge", 1)
        func page() throws -> AccountCalendarPage {
            let nav = try XCTUnwrap(model.navigation)
            return try AccountCalendarPage(XCTUnwrap(model.workspace), containing: thursday, clock: clock,
                                           showFuture: nav.showFuture, timeline: nav.timeline, hidden: nav.hiddenCalendars,
                                           showCountdowns: nav.showCountdowns, activity: nav.activityLayers,
                                           display: nav.calendarOptions)
        }
        func ids() throws -> Set<String> { Set(try page().entries.map(\.record.calendarID)) }
        func row(_ id: String) throws -> AccountCalendarPage.Entry {
            try XCTUnwrap(page().entries.first { $0.record.calendarID == id })
        }
        func renderPage(_ name: String, dark: Bool = false) async throws {
            try await render(AccountPanel(model: model, openLocal: {})
                .environment(\.locale, Locale(identifier: dark ? "ru_RU" : "en_US"))
                .transaction { $0.disablesAnimations = true },
                name: "display-" + name, widths: [1280, 510, 400], dark: dark)
        }
        var options = AccountCalendarDisplay()
        XCTAssertEqual(model.navigation?.calendarOptions, options)
        XCTAssertEqual(options.icons, [.countdown])
        options.checklist = true
        model.setCalendarDisplay(options, session: session)
        XCTAssertFalse(try XCTUnwrap(model.navigation).calendarOptions.checklist)
        model.showCalendar(on: thursday, timeline: .init(.week))
        model.setCalendarDisplay(options, session: UUID())
        XCTAssertEqual(try page().days.count, 7)
        let initial = try ids()
        XCTAssertTrue(initial.isSuperset(of: ["C-parent", "C-child", "C-notes", "event:C-weekend"]))
        XCTAssertTrue(initial.isDisjoint(with: ["C-done", stepID, logID, closedID, future]))
        XCTAssertEqual(try row("C-parent").color, "#FF7070")
        XCTAssertEqual(try row("C-page").record.calendarKind, .note)
        XCTAssertEqual(try row("event:C-course").record.calendarKind, .course)
        XCTAssertEqual(try row("event:C-course").color, "#4772FA")
        model.openCalendarTask(try row(head).record)
        XCTAssertEqual(model.calendarTask?.occurrence?.index, 0)
        model.selection = nil
        try await renderPage("week")

        model.setCalendarDisplay(options, session: session)
        XCTAssertEqual(try ids().subtracting(initial), [stepID, logID])
        let step = try row(stepID).record
        XCTAssertEqual(step.calendarTitle, "Check the tide recorder")
        XCTAssertFalse(owner.canEditTitle(step))
        XCTAssertThrowsError(try AccountArrange.Move(step, in: owner, fromTray: false))
        model.openCalendarTask(try row(logID).record)
        XCTAssertEqual(model.calendarStepID, logID)
        XCTAssertEqual(model.calendarTask?.title, "Undated tide log")
        XCTAssertNil(model.calendarTask?.calendarStep)
        model.selection = nil
        XCTAssertNil(model.calendarStepID)
        model.toggleCalendarList("C-harbor")
        XCTAssertTrue(try ids().isDisjoint(with: ["C-parent", "C-child", stepID]))
        model.openCalendarTask(step)
        XCTAssertNil(model.selection)
        model.toggleCalendarList("C-harbor")
        model.toggleCalendarList("C-pilot")
        model.setCalendarActivity(.init(habits: true, completed: true, focus: true), session: session)
        model.showCalendarFuture(true)
        options.weekends = false
        options.subtasks = false
        options.icons = Set(AccountCalendarDisplay.Kind.allCases)
        options.colors = .tag
        model.setCalendarDisplay(options, session: session)
        XCTAssertEqual(try row(stepID).color, "#349872")
        XCTAssertEqual(try row("C-done").color, "#FF7070")
        XCTAssertTrue(try row(closedID).record.calendarDone)
        model.openCalendarTask(try row(closedID).record)
        XCTAssertEqual(model.calendarStepID, closedID)
        model.setCalendarActivity(.init(), session: session)
        XCTAssertNil(model.calendarTask)
        model.setCalendarActivity(.init(habits: true, completed: true, focus: true), session: session)
        model.openCalendarTask(step)
        XCTAssertEqual(model.calendarStepID, stepID)
        XCTAssertEqual(model.calendarTask?.payload, parent.payload)
        XCTAssertEqual(model.calendarTask?.calendarTitle, "Verify the forecast")
        model.selection = nil
        options.checklist = false
        model.setCalendarDisplay(options, session: session)
        model.openCalendarTask(step)
        XCTAssertNil(model.selection)
        options.checklist = true
        options.modern = true
        options.colors = .priority
        model.setCalendarDisplay(options, session: session)
        func filtered() throws {
            XCTAssertFalse(model.navigationError)
            XCTAssertEqual(model.navigation?.calendarOptions, options)
            XCTAssertEqual(try page().days.map(\.weekday), [1, 2, 3, 4, 5])
            XCTAssertEqual(try row("C-parent").color, "#E13E39")
            XCTAssertEqual(try row(stepID).color, "#E13E39")
            XCTAssertEqual(try row("C-done").color, "#FF7070")
            XCTAssertTrue(try ids().isSuperset(of: ["C-parent", "C-done", stepID, closedID, logID, future]))
            XCTAssertTrue(try ids().isDisjoint(with: ["C-child", "C-notes", "event:C-weekend", "checklist:C-log:C-blank"]))
            XCTAssertEqual(try page().spans.first { $0.entry.record.calendarID == stepID }?.columns, 4...4)
            XCTAssertEqual(model.workspace?.state.records.mapValues(\.payload), original)
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        }
        try filtered()
        try await renderPage("modern", dark: true)
        model = try await launch(offline)
        try filtered()
        let saved = try ids()
        model.toggleCalendarList("C-pilot")
        XCTAssertEqual(try ids(), saved.union(["C-notes"]))
        options = .init()
        model.setCalendarDisplay(options, session: session)
        XCTAssertNotEqual(model.navigation?.calendarOptions, options)
        let current = try XCTUnwrap(model.workspace)
        let mini = AccountMiniCalendar(current, at: thursday, clock: clock, showFuture: false,
                                       hidden: ["C-harbor", "C-pilot"], showCountdowns: false, showCompleted: true,
                                       display: try XCTUnwrap(model.navigation?.calendarOptions))
        XCTAssertTrue(mini.scheduled.contains(sunday))
        XCTAssertTrue(mini.scheduled.contains(try XCTUnwrap(sunday.adding(days: 1))))
        // Tuesday has only a checked step. Visibility in Week must not add a sidebar dot.
        XCTAssertTrue(try ids().contains(closedID))
        XCTAssertFalse(mini.scheduled.contains(try XCTUnwrap(sunday.adding(days: 2))))
        model.showCalendar(on: thursday, timeline: .init(.month))
        XCTAssertTrue(try page().monthRows(capacity: 1).allSatisfy { $0.days.count == 5 })
        XCTAssertTrue(try page().monthRows(capacity: 1).flatMap { $0.items.values.flatMap { $0 } }
            .contains { $0.record.calendarID == stepID })
        try await renderPage("month")
        model.showCalendar(on: thursday, timeline: .init(.year))
        try await renderPage("heatmap")
        options = try XCTUnwrap(model.navigation?.calendarOptions)
        options.standardYear = true
        model.setCalendarDisplay(options, session: current.session)
        try await renderPage("standard")
        model.showCalendar(on: thursday, timeline: .init(.agenda))
        XCTAssertTrue(try ids().contains("event:C-weekend"))
        try await renderPage("agenda", dark: true)
        let url = current.profileDirectory.appending(path: "mac-navigation.json")
        let previous = try Data(contentsOf: url)
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        model.setCalendarDisplay(.init(), session: current.session)
        XCTAssertTrue(model.navigationError)
        try await renderPage("write-error")
        let warning = AccountCalendarVisibility(showFuture: .constant(true), showCountdowns: .constant(true),
            activity: .constant(.init()), display: .constant(.init()), saveFailed: model.navigationError, close: {})
        try await render(warning.environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "display-unsaved-ru", widths: [344], fittingHeight: 391...393, dark: true)
        try FileManager.default.removeItem(at: url)
        try previous.write(to: url, options: .atomic)
        model = try await launch(offline)
        XCTAssertEqual(model.navigation?.calendarOptions, options)
        let writes = await offline.changes
        XCTAssertTrue(writes.isEmpty)
        let downloaded = try await populatedAccount(layout: .calendarDisplay).2
        XCTAssertEqual(downloaded.state.records.mapValues(\.payload), original)
        XCTAssertEqual(AccountNavigation.restore(downloaded).calendarOptions, .init())
    }

    func testCalendarDisplayKeyboardChangesTheSelectedControlOnly() async throws {
        _ = NSApplication.shared
        var settings = AccountCalendarDisplay()
        let binding = Binding(get: { settings }, set: { settings = $0 })
        let view = AccountCalendarVisibility(showFuture: .constant(false), showCountdowns: .constant(true),
                                             activity: .constant(.init()), display: binding, close: {})
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 344, height: 392),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: view)
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(300))
        try await key(window, 124, "\u{f703}")
        try await key(window, 48, "\t")
        func picker() -> String? { (window.firstResponder as? AccountChoiceField.Control)?.accessibilityIdentifier() }
        XCTAssertEqual(picker(), "CalendarItemStyle")
        try await key(window, 125, "\u{f701}")
        XCTAssertTrue(settings.modern)
        try await key(window, 48, "\t")
        XCTAssertEqual(picker(), "CalendarYearStyle")
        try await key(window, 126, "\u{f700}")
        XCTAssertTrue(settings.standardYear)
        try await key(window, 48, "\t")
        XCTAssertEqual(picker(), "CalendarTaskColors")
        try await key(window, 125, "\u{f701}")
        XCTAssertEqual(settings.colors, .tag)
        XCTAssertTrue(settings.weekends)
        XCTAssertEqual(settings.icons, [.countdown])
        XCTAssertEqual(CalendarCountdownGlyph.symbols.count, 105)
        XCTAssertEqual(Set(CalendarCountdownGlyph.symbols.values).count, 105)
        XCTAssertTrue(CalendarCountdownGlyph.symbols.values.allSatisfy { $0.count == 1 })
    }

    func testCalendarDisplayMonthIconsAndCompactTabs() async throws {
        let (_, model, owner) = try await populatedAccount(layout: .calendarLayers)
        let day = try XCTUnwrap(AccountDay("2026-11-29"))
        model.showCalendar(on: day, timeline: .init(.month))
        var options = AccountCalendarDisplay()
        for kind in AccountCalendarDisplay.Kind.allCases where kind != .course {
            options.icons.insert(kind)
            model.setCalendarDisplay(options, session: owner.session)
            XCTAssertEqual(model.navigation?.calendarOptions.icons, options.icons)
        }
        for ru in [false, true] {
            for tab in AccountCalendarVisibility.Tab.allCases {
                let sheet = AccountCalendarVisibility(showFuture: .constant(false), showCountdowns: .constant(true),
                    activity: .constant(.init()), display: .constant(options), close: {}, tab: tab)
                try await render(sheet.environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US")),
                    name: "display-" + tab.rawValue + (ru ? "-ru" : "-en"), widths: [344], fittingHeight: 391...393, dark: ru)
            }
        }
        try await render(AccountPanel(model: model, openLocal: {}), name: "display-lamp", widths: [1140, 510])
        let page = AccountCalendarPage(owner, containing: day, clock: .init(zone: .current), timeline: .init(.month))
        let lamp = try XCTUnwrap(page.entries.first { $0.id.kind == "countdown" })
        XCTAssertEqual(lamp.record.countdownIcon, "countdown_countdown")
        model.openCalendarTask(lamp.record)
        XCTAssertEqual(model.countdownDetail?.item.name, "Harbor light test")
        model.countdownDetail = nil
        model.showCalendarCountdowns(false, session: owner.session)
        model.openCalendarTask(lamp.record)
        XCTAssertNil(model.countdownDetail)
        model.showCalendarCountdowns(true, session: owner.session)
        model.openCalendarTask(lamp.record)
        XCTAssertEqual(model.countdownDetail?.id, lamp.record.calendarID)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
    }
}
