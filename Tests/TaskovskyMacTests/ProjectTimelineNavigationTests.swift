import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testProjectTimelineNavigationClampsPagesAndMarksEveryAccountWeekStart() throws {
        typealias Scale = PersonalProjectTimeline.Scale
        let first = try XCTUnwrap(AccountDay("2026-03-25"))
        let days = (0..<28).compactMap { first.adding(days: $0) }
        for weekday in 1...7 {
            let marks = Scale.weeks.markerIndices(days, firstWeekday: weekday)
            XCTAssertEqual(marks.first, 0)
            XCTAssertEqual(Array(marks.dropFirst()), days.indices.filter { $0 > 0 && days[$0].weekday == weekday - 1 })
        }
        XCTAssertEqual(Scale.weeks.markerIndices(days, firstWeekday: 2), [0, 5, 12, 19, 26])
        XCTAssertEqual(Scale.days.markerIndices(days, firstWeekday: 1), Array(days.indices))
        XCTAssertEqual(Scale.months.markerIndices(days, firstWeekday: 1), [0, 7])
        XCTAssertEqual(Scale.years.markerIndices(days, firstWeekday: 1), [0, 7])
        for (scale, page) in zip(Scale.allCases, [14, 42, 90, 365]) {
            XCTAssertEqual(scale.page(from: first, forward: true), first.adding(days: page))
            XCTAssertEqual(scale.page(from: first, forward: false), first.adding(days: -page))
            XCTAssertEqual(scale.page(from: try XCTUnwrap(AccountDay("0001-01-02")), forward: false).value, "0001-01-01")
            XCTAssertEqual(scale.page(from: try XCTUnwrap(AccountDay("9999-12-30")), forward: true).value, "9999-12-31")
        }
    }

    func testProjectTimelineNavigationKeepsScrolledDatesAndLocalSettings() async throws {
        let (root, model, owner) = try await populatedAccount(layout: .navigation)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        let clock = try XCTUnwrap(Calendar(identifier: .gregorian).date(from:
            DateComponents(timeZone: .current, year: 2026, month: 3, day: 2, hour: 9)))
        model.localNow = { clock }
        let today = try XCTUnwrap(AccountDay("2026-03-02"))
        let list = try XCTUnwrap(owner.state.records.values.first(where: \.isInbox))
        model.chooseLayout(.timeline, for: list)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        let baseline = try XCTUnwrap(model.workspace).state
        XCTAssertTrue(baseline.pending.isEmpty)
        let timeline = try XCTUnwrap(model.lists?.timelines[owner.inbox])
        func viewport() throws -> PersonalProjectTimeline.Viewport {
            try XCTUnwrap(model.navigation?.projectViewport(timeline))
        }
        XCTAssertEqual(try viewport().anchor, today)
        let parent = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 480),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: ProjectTimelineHost(model: model)
            .environment(\.locale, Locale(identifier: "en_US")).background(Color(nsColor: .windowBackgroundColor)))
        parent.contentView = view
        parent.appearance = NSAppearance(named: .aqua)
        parent.center()
        parent.makeKeyAndOrderFront(nil)
        defer { parent.close() }
        try await Task.sleep(for: .milliseconds(280))
        let visible = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        func popup() -> NSWindow? {
            NSApp.windows.first { $0.isVisible && !visible.contains(ObjectIdentifier($0)) && $0.frame.width >= 110 && $0.frame.height >= 90 }
        }
        func field<T: NSView>(_ type: T.Type, in host: NSView) -> T? {
            if let input = host as? T { return input }
            return host.subviews.lazy.compactMap { field(type, in: $0) }.first
        }
        func frame(_ name: String, _ host: NSView? = nil) throws {
            let panel = host ?? view
            panel.layoutSubtreeIfNeeded()
            try capture(panel, name: "navigation-" + name, width: Int(panel.bounds.width))
        }
        func key(_ win: NSWindow, _ code: UInt16, _ value: String) async throws {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = try XCTUnwrap(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber, context: nil,
                    characters: value, charactersIgnoringModifiers: value, isARepeat: false, keyCode: code))
                win.sendEvent(event)
            }
            try await Task.sleep(for: .milliseconds(310))
        }
        func click(_ x: CGFloat, _ y: CGFloat, _ win: NSWindow) async throws {
            let bounds = try XCTUnwrap(win.contentView?.bounds)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: bounds.height - y),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                win.sendEvent(event)
                try await Task.sleep(for: .milliseconds(type == .leftMouseDown ? 45 : 310))
            }
        }
        func pick(_ day: AccountDay) async throws {
            try await click(295, 12, parent)
            let win = try XCTUnwrap(popup())
            let input = try XCTUnwrap(field(NSDatePicker.self, in: XCTUnwrap(win.contentView)))
            input.dateValue = day.utcMidnight
            XCTAssertTrue(input.sendAction(input.action, to: input.target))
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertFalse(win.isVisible)
            XCTAssertEqual(try viewport().anchor, day)
        }

        let scroll = try XCTUnwrap(model.timelineDrop.scroll)
        scroll.contentView.scroll(to: CGPoint(x: 5.25 * 48, y: 0))
        scroll.reflectScrolledClipView(scroll.contentView)
        try await Task.sleep(for: .milliseconds(200))
        try frame("scrolled")
        parent.setContentSize(CGSize(width: 1140, height: 480))
        try await Task.sleep(for: .milliseconds(260))
        XCTAssertEqual(scroll.contentView.bounds.minX, 5.25 * 64, accuracy: 1)
        try frame("resized")
        let start = try XCTUnwrap(today.adding(days: 5))
        try await click(295, 12, parent)
        let picker = try XCTUnwrap(popup())
        let calendar = try XCTUnwrap(field(NSDatePicker.self, in: XCTUnwrap(picker.contentView)))
        XCTAssertEqual(AccountClock(zone: .gmt).local(calendar.dateValue).day, start)
        try frame("picker", picker.contentView)
        try await key(picker, 53, "\u{1b}")
        XCTAssertFalse(picker.isVisible)
        XCTAssertEqual(try viewport().anchor, today)
        try frame("escaped")
        try await key(parent, 49, " ")
        let reopened = try XCTUnwrap(popup())
        try await key(reopened, 53, "\u{1b}")
        try await click(220, 12, parent)
        XCTAssertEqual(try viewport().anchor, start.adding(days: 14))
        try await key(parent, 49, " ")
        XCTAssertEqual(try viewport().anchor, start.adding(days: 28))
        try await click(110, 12, parent)
        try await key(parent, 49, " ")
        XCTAssertEqual(try viewport().anchor, start)
        try await click(162, 12, parent)
        XCTAssertEqual(try viewport().anchor, today)
        let active = try XCTUnwrap(model.timelineDrop.scroll)
        active.contentView.scroll(to: CGPoint(x: 5.25 * 64, y: 0))
        active.reflectScrolledClipView(active.contentView)
        try await Task.sleep(for: .milliseconds(170))
        let scale = try XCTUnwrap(field(AccountChoiceField.Control.self, in: view))
        XCTAssertTrue(parent.makeFirstResponder(scale))
        for value in [PersonalProjectTimeline.Scale.weeks, .months, .years, .days] {
            try await key(parent, value == .days ? 115 : 125, value == .days ? "\u{f729}" : "\u{f701}")
            XCTAssertEqual(try viewport(), .init(start, scale: value))
            try frame(value.rawValue)
        }
        parent.setContentSize(CGSize(width: 800, height: 480))
        try await Task.sleep(for: .milliseconds(260))
        try frame("before-display")
        try await click(405, 12, parent)
        let options = try XCTUnwrap(popup())
        try frame("display", options.contentView)
        try await click(37, 65, options)
        XCTAssertEqual(model.navigation?.timelineShowsWeekdays, false)
        try await key(options, 53, "\u{1b}")
        XCTAssertFalse(options.isVisible)
        for lead in [7, 2] {
            let day = try XCTUnwrap(AccountDay("2026-04-01")?.adding(days: -lead))
            try await pick(day)
            parent.setContentSize(lead == 7 ? CGSize(width: 1440, height: 900) : CGSize(width: 1024, height: 768))
            try await Task.sleep(for: .milliseconds(220))
            try frame("boundary-\(lead)")
        }
        model.setProjectViewport(.init(today), project: owner.inbox, session: UUID())
        model.setTimelineWeekdays(true, project: "other-project", session: owner.session)
        XCTAssertEqual(try viewport().anchor?.value, "2026-03-30")
        XCTAssertFalse(try XCTUnwrap(model.navigation).timelineShowsWeekdays)
        try await click(162, 12, parent)
        XCTAssertEqual(try viewport().anchor, today)
        try frame("today")
        let reset = try XCTUnwrap(model.timelineDrop.scroll)
        reset.contentView.scroll(to: CGPoint(x: 201, y: 0))
        reset.reflectScrolledClipView(reset.contentView)
        try await Task.sleep(for: .milliseconds(150))
        try await key(parent, 49, " ")
        XCTAssertEqual(try XCTUnwrap(model.timelineDrop.scroll).contentView.bounds.minX, 0, accuracy: 1)
        parent.setContentSize(CGSize(width: 400, height: 400))
        parent.appearance = NSAppearance(named: .darkAqua)
        view.rootView = ProjectTimelineHost(model: model)
            .environment(\.locale, Locale(identifier: "ru_RU")).background(Color(nsColor: .windowBackgroundColor))
        try await Task.sleep(for: .milliseconds(250))
        try frame("compact")
        let final = try XCTUnwrap(model.workspace)
        XCTAssertEqual(final.state.sequence, baseline.sequence)
        XCTAssertTrue(final.state.pending.isEmpty)
        for (key, record) in baseline.records {
            XCTAssertEqual(final.state.records[key]?.version, record.version)
            XCTAssertEqual(try final.state.records[key]?.payload.encoded(), try record.payload.encoded())
        }
        let restored = AccountNavigation.restore(final)
        XCTAssertFalse(restored.timelineShowsWeekdays)
        XCTAssertEqual(restored.projectViewport(timeline), .init(today))
        parent.orderOut(nil)
        model.signOut()
        try await waitForIdle(model)
        let (_, clean, _) = try await populatedAccount(layout: .navigation)
        XCTAssertTrue(try XCTUnwrap(clean.navigation).timelineShowsWeekdays)
        clean.signOut()
        try await waitForIdle(clean)
    }
}
