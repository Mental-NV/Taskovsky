import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testProjectTimelineDisplayHeadingAndWeekStripDropBoundaries() throws {
        let day = try XCTUnwrap(AccountDay("2026-03-02"))
        var grid = AccountTimelineDrop.Grid(frame: CGRect(x: 0, y: 0, width: 290, height: 220), offset: .zero, step: 48,
                                            days: [day], rows: 4, header: 49, headings: [0, 2])
        func top(_ y: CGFloat) -> CGFloat? { grid.target(at: CGPoint(x: 172, y: y))?.top }
        XCTAssertEqual(top(48), 0)
        XCTAssertNil(top(49))
        XCTAssertEqual(top(83), 83)
        XCTAssertNil(top(117))
        XCTAssertEqual(top(151), 151)
        XCTAssertNil(top(185))
        grid = .init(frame: grid.frame, offset: CGPoint(x: 0, y: 34), step: 48, days: [day], rows: 4, header: 49, headings: [0, 2])
        XCTAssertEqual(top(48), 0)
        XCTAssertEqual(top(49), 49)
        XCTAssertNil(top(83))
    }

    func testProjectTimelineDisplayAppliesImmediatelyAndRestoresLocalChoices() async throws {
        let (root, model, owner) = try await populatedAccount(layout: .timelineDisplay)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        let clock = try XCTUnwrap(Calendar(identifier: .gregorian).date(from:
            DateComponents(timeZone: .current, year: 2026, month: 3, day: 2, hour: 9)))
        model.localNow = { clock }
        let list = try XCTUnwrap(owner.state.records.values.first(where: \.isInbox))
        model.chooseLayout(.timeline, for: list)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        let baseline = try XCTUnwrap(model.workspace).state
        XCTAssertTrue(baseline.pending.isEmpty)
        let timeline = try XCTUnwrap(model.lists?.timelines[owner.inbox])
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
        func choice(_ id: String, in host: NSView) -> AccountChoiceField.Control? {
            if let field = host as? AccountChoiceField.Control, field.accessibilityIdentifier() == id { return field }
            return host.subviews.lazy.compactMap { choice(id, in: $0) }.first
        }
        func frame(_ name: String, _ host: NSView? = nil) throws {
            let panel = host ?? view
            panel.layoutSubtreeIfNeeded()
            try capture(panel, name: "display-" + name, width: Int(panel.bounds.width))
        }
        func settings() throws -> AccountTimelineDisplay { try XCTUnwrap(model.navigation?.timelineDisplay) }
        func page() throws -> PersonalProjectTimeline.Page { try XCTUnwrap(model.navigation).timelinePage(timeline) }
        func colors() throws -> [String] {
            let current = try settings()
            return try page().scheduled.map { current.hex($0, list: timeline.color) }
        }
        func group(_ option: PersonalProjectTimeline.Group, _ code: UInt16, _ value: String) async throws {
            let field = try XCTUnwrap(choice("TimelineGroup", in: view))
            XCTAssertTrue(parent.makeFirstResponder(field))
            try await key(parent, code, value)
            XCTAssertEqual(try settings().group, option)
        }
        XCTAssertEqual(try settings(), AccountTimelineDisplay())
        XCTAssertEqual(try page().scheduled.map(\.id), ["T-map", "T-tide", "T-done"])
        XCTAssertEqual(try colors(), Array(repeating: timeline.color, count: 3))
        try frame("initial")
        let scroll = try XCTUnwrap(model.timelineDrop.scroll)
        scroll.contentView.scroll(to: CGPoint(x: 96, y: 0))
        scroll.reflectScrolledClipView(scroll.contentView)
        try await Task.sleep(for: .milliseconds(220))
        try await group(.priority, 125, "\u{f701}")
        XCTAssertEqual(scroll.contentView.bounds.minX, 96, accuracy: 1)
        XCTAssertEqual(try page().sections.map(\.id), [.priority(.high), .priority(.low), .priority(.medium), .priority(.none)])
        try frame("priority")
        try await group(.ungrouped, 115, "\u{f729}")
        XCTAssertEqual(scroll.contentView.bounds.minX, 96, accuracy: 1)
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
        try await Task.sleep(for: .milliseconds(220))
        try await click(405, 12, parent)
        let options = try XCTUnwrap(popup())
        XCTAssertTrue(parent.attachedSheet === options)
        let color = try XCTUnwrap(choice("TimelineColor", in: XCTUnwrap(options.contentView)))
        try await Task.sleep(for: .milliseconds(120))
        try frame("choices", options.contentView)
        XCTAssertTrue(options.firstResponder === color)
        try await key(options, 125, "\u{f701}")
        XCTAssertEqual(try colors(), ["#E13E39", "#4772FA", "#9CA5B1"])
        try frame("priority-color")
        try await key(options, 119, "\u{f72b}")
        XCTAssertEqual(try colors(), Array(repeating: "#6A7482", count: 3))
        try await key(options, 126, "\u{f700}")
        XCTAssertEqual(try colors(), ["#169872", "#4CA1FF", "#9CA5B1"])
        try await click(24, 117, options)
        XCTAssertTrue(try settings().weeks)
        try await key(options, 49, " ")
        XCTAssertFalse(try settings().weeks)
        try await key(options, 49, " ")
        try await click(70, 145, options)
        XCTAssertTrue(try settings().weeks)
        XCTAssertTrue(try settings().checklist)
        try frame("settings", options.contentView)
        try await key(options, 53, "\u{1b}")
        XCTAssertFalse(options.isVisible)
        try frame("closed")
        try await key(parent, 49, " ")
        let reopened = try XCTUnwrap(popup())
        try await key(reopened, 48, "\t")
        XCTAssertTrue(parent.attachedSheet === reopened)
        try await key(reopened, 53, "\u{1b}")
        XCTAssertFalse(reopened.isVisible)
        try await group(.section, 119, "\u{f72b}")
        let grouped = try page()
        XCTAssertEqual(grouped.sections.map(\.id), [.section(id: nil, name: nil), .section(id: "T-desk", name: "Desk"),
                                                    .section(id: "T-empty", name: "On deck")])
        XCTAssertEqual(grouped.sections.map(\.blocks.count), [2, 3, 0])
        XCTAssertEqual(grouped.rows.count, 4)
        XCTAssertEqual(grouped.unscheduled.map(\.id), ["T-loose"])
        try frame("section")
        try await group(.tag, 126, "\u{f700}")
        XCTAssertEqual(try page().sections.map(\.id), [.tag("Dock"), .tag(nil), .tag("Sea")])
        XCTAssertEqual(try colors(), ["#4CA1FF", "#9CA5B1", "#169872", "#169872", "#169872"])
        try frame("tag")
        XCTAssertNotEqual(model.selection?.id, "T-map")
        try await click(273, 303, parent)
        XCTAssertEqual(model.selection?.id, "T-map")
        model.changeCompletedView(.toggleVisibility)
        try await waitForIdle(model)
        XCTAssertEqual(try page().scheduled.map(\.id), ["T-tide", "T-map", "checklist:T-map:T-fix"])
        XCTAssertEqual(model.visibleRows.count, 3)
        try await Task.sleep(for: .milliseconds(200))
        try frame("completed")
        let applied = try settings()
        model.setTimelineDisplay(.init(), project: owner.inbox, session: UUID())
        model.setTimelineDisplay(.init(), project: "other-project", session: owner.session)
        XCTAssertEqual(try settings(), applied)
        let final = try XCTUnwrap(model.workspace)
        XCTAssertEqual(final.state.sequence, baseline.sequence)
        XCTAssertTrue(final.state.pending.isEmpty)
        for (key, record) in baseline.records {
            XCTAssertEqual(final.state.records[key]?.version, record.version)
            XCTAssertEqual(try final.state.records[key]?.payload.encoded(), try record.payload.encoded())
        }
        var restored = AccountNavigation.restore(final)
        XCTAssertEqual(restored.timelineDisplay, applied)
        XCTAssertFalse(restored.showsCompleted)
        restored.open("other")
        XCTAssertEqual(restored.timelineDisplay, .init())
        restored.open(owner.inbox)
        XCTAssertEqual(restored.timelineDisplay, applied)
        parent.setContentSize(CGSize(width: 400, height: 440))
        parent.appearance = NSAppearance(named: .darkAqua)
        view.rootView = ProjectTimelineHost(model: model)
            .environment(\.locale, Locale(identifier: "ru_RU")).background(Color(nsColor: .windowBackgroundColor))
        try await Task.sleep(for: .milliseconds(250))
        try frame("compact")
        parent.orderOut(nil)
        let relaunched = MacAccount(client: AccountClient(root: root))
        relaunched.localNow = { clock }
        relaunched.restore()
        try await waitForIdle(relaunched)
        let nav = try XCTUnwrap(relaunched.navigation)
        XCTAssertEqual(nav.timelineDisplay, applied)
        XCTAssertFalse(nav.showsCompleted)
        let loaded = try XCTUnwrap(relaunched.lists?.timelines[nav.project])
        XCTAssertEqual(nav.timelinePage(loaded).scheduled.map(\.id), ["T-tide", "T-map", "checklist:T-map:T-fix"])
        XCTAssertTrue(try XCTUnwrap(relaunched.workspace).state.pending.isEmpty)
        parent.setContentSize(CGSize(width: 1024, height: 768))
        parent.appearance = NSAppearance(named: .aqua)
        view.rootView = ProjectTimelineHost(model: relaunched)
            .environment(\.locale, Locale(identifier: "en_US")).background(Color(nsColor: .windowBackgroundColor))
        parent.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(280))
        try frame("restored")
        let start = try XCTUnwrap(AccountDay("2026-03-02"))
        let partial = try XCTUnwrap((0..<7).compactMap { start.adding(days: $0) }.first {
            $0.adding(days: 1)?.weekday == owner.firstWeekday - 1
        })
        let session = try XCTUnwrap(relaunched.workspace).session
        for scale in [PersonalProjectTimeline.Scale.months, .years] {
            relaunched.setProjectViewport(.init(partial, scale: scale), project: owner.inbox, session: session)
            try await waitForIdle(relaunched)
            try await Task.sleep(for: .milliseconds(240))
            try frame(scale.rawValue + "-weeks")
        }
        parent.orderOut(nil)
        relaunched.signOut()
        try await waitForIdle(relaunched)
        let (_, clean, _) = try await populatedAccount(layout: .timelineDisplay)
        XCTAssertEqual(clean.navigation?.timelineDisplay, AccountTimelineDisplay())
        clean.signOut()
        try await waitForIdle(clean)
    }
}
