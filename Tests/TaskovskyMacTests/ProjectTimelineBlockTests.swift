import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testProjectTimelineBlockDragResizeAndRecover() async throws {
        let (root, first, owner) = try await populatedAccount(layout: .timelineBlocks)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        let inbox = try XCTUnwrap(owner.state.records.values.first(where: \.isInbox))
        let day = try XCTUnwrap(AccountDay("2026-03-02"))
        let now = try XCTUnwrap(Calendar(identifier: .gregorian).date(from:
            DateComponents(timeZone: .current, year: 2026, month: 3, day: 2, hour: 9)))
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.localNow = { now }
            model.restore()
            try await waitForIdle(model)
            return model
        }
        first.chooseLayout(.timeline, for: inbox)
        try await waitForIdle(first)
        first.syncNow()
        try await waitForIdle(first)
        let before = try XCTUnwrap(first.workspace).state
        XCTAssertTrue(before.pending.isEmpty)
        let model = try await launch(SearchReplayTransport(origin: origin))
        let drop = model.timelineDrop
        let map = try XCTUnwrap(before.records.values.first { $0.key.id == "T-map" })
        let tide = try XCTUnwrap(before.records.values.first { $0.key.id == "T-tide" })
        let session = try XCTUnwrap(model.workspace).session
        model.setTimelineDisplay(.init(group: .section, color: .priority, checklist: true),
                                 project: owner.inbox, session: session)
        try await waitForIdle(model)
        func check(_ account: MacAccount, writes: Int) throws {
            let snapshot = try XCTUnwrap(account.workspace)
            let state = snapshot.state
            XCTAssertEqual(state.records.keys, before.records.keys)
            for (key, row) in before.records {
                var fields = try XCTUnwrap(row.payload.object)
                if key == map.key && writes > 0 {
                    fields["schedule"] = .object(["mode": .string("floating"), "timeZone": .null,
                        "start": .string("2026-03-06T08:00:00"),
                        "due": .string(writes == 1 ? "2026-03-08T16:00:00" : "2026-03-12T16:00:00")])
                } else if key == tide.key && writes >= 3 {
                    fields["schedule"] = .object(["mode": .string("allDay"), "timeZone": .null,
                        "start": .string("2026-03-05"), "due": writes == 4 ? .string("2026-03-06") : .null])
                }
                XCTAssertEqual(try state.records[key]?.payload.encoded(), try WireValue.object(fields).encoded(), key.id)
            }
        }
        func page() throws -> PersonalProjectTimeline.Page {
            let timeline = try XCTUnwrap(model.lists?.timelines[owner.inbox])
            return try XCTUnwrap(model.navigation).timelinePage(timeline)
        }
        let workspace = try XCTUnwrap(model.workspace)
        typealias Placement = PersonalProjectTimeline.Placement
        let block = try XCTUnwrap(page().scheduled.first { $0.id == map.key.id })
        let entry = try XCTUnwrap(page().scheduled.first { $0.entry != nil })
        XCTAssertNil(Placement(entry, in: workspace, resizing: true))
        XCTAssertNil(Placement(entry, in: workspace, resizing: false))
        let old = try XCTUnwrap(Placement(block, in: workspace, resizing: false))
        let firstVisible = try XCTUnwrap(day.adding(days: 2))
        let cropped = try XCTUnwrap(model.lists?.timelines[owner.inbox]).page(.init(firstVisible), includingCompleted: true)
        let clipped = try XCTUnwrap(cropped.scheduled.first { $0.id == map.key.id })
        let grid = AccountTimelineDrop.Grid(frame: CGRect(x: 10, y: 20, width: 500, height: 300),
            offset: CGPoint(x: 20, y: 0), step: 48, days: cropped.days, rows: 4)
        let grip = try XCTUnwrap(grid.grab(clipped, at: CGPoint(x: 179, y: 80)))
        XCTAssertEqual(grip.grip, 1)
        XCTAssertFalse(grip.resizing)
        XCTAssertEqual(grid.grab(clipped, at: CGPoint(x: 236, y: 80))?.resizing, true)
        let proposal = try XCTUnwrap(grid.target(at: CGPoint(x: 175, y: 80), source: old, grip: grip.grip))
        XCTAssertEqual(proposal.day.value, "2026-03-03")
        XCTAssertEqual(proposal.width, 96)
        XCTAssertEqual(proposal.left, -20)
        let viewport = PersonalProjectTimeline.Viewport(day)
        model.placeOnTimeline(old, at: try XCTUnwrap(day.adding(days: 29)), grip: 0, viewport: viewport) {
            XCTFail("Drop beyond page")
        }
        model.placeOnTimeline(old, at: day, grip: 0, viewport: .init(day, scale: .weeks)) {
            XCTFail("Stale viewport")
        }
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        do {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 480),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let panel = ProjectTimelineHost(model: model).environment(\.locale, Locale(identifier: "en_US"))
            let view = NSHostingView(rootView: panel.background(Color(nsColor: .windowBackgroundColor)))
            window.contentView = view
            window.appearance = NSAppearance(named: .aqua)
            window.center()
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            func settle() async throws {
                try await waitForIdle(model)
                try await Task.sleep(for: .milliseconds(240))
                view.layoutSubtreeIfNeeded()
            }
            try await settle()
            let scroll = try XCTUnwrap(drop.scroll)
            func frame(_ name: String) throws {
                view.layoutSubtreeIfNeeded()
                try capture(view, name: "line-block-" + name, width: Int(view.bounds.width))
            }
            func mouse(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(100))
            }
            var step: CGFloat { max(48, (scroll.bounds.width - 160) / 12) }
            func target(_ column: Int, _ row: Int) -> CGPoint {
                let rect = scroll.convert(scroll.bounds, to: nil)
                return CGPoint(x: rect.minX + 160 + step * CGFloat(column) + 18 - scroll.contentView.bounds.minX,
                               y: rect.maxY - 34 - 34 * CGFloat(row) - 17)
            }
            func begin(_ key: RecordKey, grip: Int = 0, resize: Bool = false, to point: CGPoint) async throws {
                let current = try page()
                let rows = current.sections.flatMap { section in [""] + section.blocks.map(\.id) }
                let row = try XCTUnwrap(rows.firstIndex(of: key.id))
                let bar = try XCTUnwrap(current.scheduled.first { $0.id == key.id })
                var start = target(bar.start + grip, row)
                if resize { start.x += CGFloat(bar.length) * step - 24 }
                try await mouse(.leftMouseDown, start)
                try await mouse(.leftMouseDragged, point)
                XCTAssertEqual(drop.source?.task.key, key)
                XCTAssertEqual(drop.source?.resizing, resize)
            }
            func cancel(_ point: CGPoint) async throws {
                try await key(window, 53, "\u{1b}")
                XCTAssertNil(drop.source)
                try await mouse(.leftMouseDragged, point)
                try await mouse(.leftMouseUp, point)
                XCTAssertNil(drop.preview)
                XCTAssertNil(model.selection)
            }
            func finish(_ point: CGPoint, _ writes: Int) async throws {
                try await mouse(.leftMouseUp, point)
                try await settle()
                XCTAssertNil(drop.source)
                XCTAssertNil(model.selection)
                XCTAssertEqual(model.workspace?.state.pending.count, writes == 0 ? 0 : writes > 2 ? 2 : 1)
                try check(model, writes: writes)
            }
            try frame("initial")
            // A release over the source bar must never double as a click.
            let within = target(2, 4)
            try await begin(map.key, to: within)
            try await cancel(within)
            let sameDay = CGPoint(x: within.x + 9, y: within.y)
            try await begin(map.key, grip: 1, to: sameDay)
            try await finish(sameDay, 0)
            let outside = CGPoint(x: 20, y: within.y)
            try await begin(map.key, resize: true, to: outside)
            XCTAssertNil(drop.preview)
            try await finish(outside, 0)
            let moved = target(5, 1)
            try await begin(map.key, to: moved)
            NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
            XCTAssertNil(drop.source)
            try await finish(moved, 0)
            try await begin(map.key, grip: 1, to: moved)
            XCTAssertEqual(drop.preview?.day.value, "2026-03-06")
            XCTAssertEqual(drop.preview?.width, 144)
            XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
            try frame("held-move")
            try await finish(moved, 1)
            try frame("moved")
            model.placeOnTimeline(old, at: day, grip: 0, viewport: viewport) { XCTFail("Stale source") }
            let earlier = target(2, 1)
            try await begin(map.key, to: earlier)
            try await cancel(earlier)
            try await begin(map.key, resize: true, to: earlier)
            XCTAssertEqual(drop.preview?.day.value, "2026-03-06")
            XCTAssertEqual(drop.preview?.width, 48)
            try frame("clamped")
            try await cancel(earlier)
            try frame("cancelled")
            let heading = target(2, 0)
            try await begin(map.key, to: heading)
            XCTAssertNil(drop.preview)
            try await finish(heading, 1)
            let bounds = scroll.convert(scroll.bounds, to: nil)
            let edge = CGPoint(x: bounds.maxX - 11, y: earlier.y)
            try await begin(map.key, resize: true, to: edge)
            let initial = try XCTUnwrap(drop.preview)
            for _ in 0..<45 {
                if scroll.contentView.bounds.minX >= 108 { break }
                try await Task.sleep(for: .milliseconds(80))
            }
            XCTAssertTrue((108...160).contains(scroll.contentView.bounds.minX))
            XCTAssertGreaterThan(try XCTUnwrap(drop.preview).day, initial.day)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: nil), bounds)
            XCTAssertEqual(model.workspace?.state.pending, [map.key])
            let end = target(10, 1)
            try await mouse(.leftMouseDragged, end)
            XCTAssertEqual(drop.preview?.day.value, "2026-03-12")
            XCTAssertEqual(drop.preview?.width, 336)
            try frame("extended")
            try await finish(end, 2)
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
            window.setContentSize(CGSize(width: 799, height: 520))
            window.appearance = NSAppearance(named: .darkAqua)
            view.rootView = ProjectTimelineHost(model: model).environment(\.locale, Locale(identifier: "ru_RU"))
                .background(Color(nsColor: .windowBackgroundColor))
            try await settle()
            let compactEdge = CGPoint(x: scroll.convert(scroll.bounds, to: nil).maxX - 12, y: target(1, 1).y)
            for resize in [false, true] {
                try await begin(tide.key, resize: resize, to: compactEdge)
                try await Task.sleep(for: .milliseconds(540))
                XCTAssertGreaterThan(scroll.contentView.bounds.minX, 0)
                XCTAssertEqual(drop.preview?.day, drop.preview?.cursor)
                try await cancel(compactEdge)
                scroll.contentView.scroll(to: .zero)
                scroll.reflectScrolledClipView(scroll.contentView)
                try await settle()
                try check(model, writes: 2)
            }
            let over = target(3, 1)
            try await begin(tide.key, to: over)
            try frame("all-day")
            try await finish(over, 3)
            let until = target(4, 1)
            try await begin(tide.key, resize: true, to: until)
            try frame("all-day-end")
            try await finish(until, 4)
            try frame("saved")
            let click = target(3, 1)
            try await mouse(.leftMouseDown, click)
            try await mouse(.leftMouseUp, click)
            try await settle()
            XCTAssertEqual(model.selection, tide.key)
        }
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        try check(restored, writes: 4)
        XCTAssertEqual(restored.workspace?.state.pending, [map.key, tide.key])
        await retry.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await retry.changes
        let replies = await retry.replies
        XCTAssertEqual(replies.count, 1)
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let synced = try await launch(http)
        synced.syncNow()
        try await waitForIdle(synced)
        let requests = await http.changes
        XCTAssertEqual(lost.first, requests.first)
        let writes = try requests.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(writes.compactMap { $0["entityId"]?.string }.sorted(), ["T-map", "T-map", "T-tide", "T-tide"])
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, fresh) = try await populatedAccount(layout: .timelineBlocks)
        try check(clean, writes: 4)
        for key in [map.key, tide.key] { XCTAssertEqual(fresh.state.records[key]?.version, 3) }
        clean.signOut()
        try await waitForIdle(clean)
    }
}
