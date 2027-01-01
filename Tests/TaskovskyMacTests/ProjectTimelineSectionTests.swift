import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testProjectTimelineSectionChangesCancelMoveTrashAndReplay() async throws {
        let (root, initial, owner) = try await populatedAccount(layout: .timelineSections)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        let clock = try XCTUnwrap(Calendar(identifier: .gregorian).date(from:
            DateComponents(timeZone: .current, year: 2026, month: 3, day: 2, hour: 9)))
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let account = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            account.localNow = { clock }
            account.restore()
            try await waitForIdle(account)
            return account
        }
        let list = try XCTUnwrap(owner.state.records.values.first(where: \.isInbox))
        initial.chooseLayout(.timeline, for: list)
        try await waitForIdle(initial)
        initial.syncNow()
        try await waitForIdle(initial)
        let model = try await launch(SearchReplayTransport(origin: origin))
        let session = try XCTUnwrap(model.workspace).session
        let baseline = try XCTUnwrap(model.workspace).state
        XCTAssertTrue(baseline.pending.isEmpty)
        func order(_ account: MacAccount) throws -> PersonalListOrder {
            try XCTUnwrap(account.lists?.timelines[owner.inbox]?.sectionOrder)
        }
        func titles(_ account: MacAccount) throws -> [String] {
            try order(account).columns.compactMap { $0.payload["name"]?.string }
        }
        let source = try order(model)
        let desk = try XCTUnwrap(source.columns.first { $0.key.id == "T-desk" })
        let empty = try XCTUnwrap(source.columns.first { $0.key.id == "T-empty" })
        let dispatch = try XCTUnwrap(source.columns.first { $0.key.id == "T-source" })
        let watch = try XCTUnwrap(source.columns.first { $0.key.id == "T-fog" })
        model.editTimelineSection(source, session: session, editing: desk.key.id)
        model.removeTimelineSection(empty.key, session: session)
        XCTAssertNil(model.sectionEditor)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        model.setTimelineDisplay(.init(group: .section), project: owner.inbox, session: session)
        try await waitForIdle(model)
        model.editTimelineSection(source, session: owner.session, editing: desk.key.id)
        model.editTimelineSection(source, session: session, beside: "missing")
        model.removeTimelineSection(dispatch.key, session: owner.session)
        model.requestSectionRemoval(dispatch.key, fromList: false)
        XCTAssertNil(model.sectionEditor)
        XCTAssertNil(model.sectionRemoval)
        let host = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1024, height: 768),
                            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: ProjectTimelineHost(model: model)
            .modifier(SectionRemovalPresentation(model: model))
            .environment(\.locale, Locale(identifier: "en_US")).background(Color(nsColor: .windowBackgroundColor)))
        host.contentView = view
        host.appearance = NSAppearance(named: .aqua)
        host.center()
        host.makeKeyAndOrderFront(nil)
        defer { host.close() }
        func settle() async throws {
            try await waitForIdle(model)
            try await Task.sleep(for: .milliseconds(220))
            view.layoutSubtreeIfNeeded()
        }
        func frame(_ name: String, _ sheet: NSView? = nil) throws {
            let panel = sheet ?? view
            try capture(panel, name: "line-section-" + name, width: Int(panel.bounds.width))
        }
        func input(_ value: String) async throws {
            try await settle()
            let field = try XCTUnwrap(editableFields(in: view).first { $0.currentEditor() != nil })
            let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
            editor.selectAll(nil)
            editor.insertText(value, replacementRange: editor.selectedRange())
            try await settle()
            XCTAssertEqual(model.sectionEditor?.draft.name, value)
        }
        func commit(_ value: String) async throws {
            try await input(value)
            try await key(host, 36, "\r")
            try await settle()
        }
        func caption(_ host: NSView) -> BoardHeadingInput.Caption? {
            if let label = host as? BoardHeadingInput.Caption, label.toolTip == "Desk" { return label }
            return host.subviews.lazy.compactMap(caption).first
        }
        try await settle()
        try frame("before")
        let target = try XCTUnwrap(caption(view))
        let center = target.convert(CGPoint(x: target.bounds.midX, y: target.bounds.midY), to: nil)
        for count in 1...2 {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: center, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: host.windowNumber, context: nil,
                    eventNumber: count, clickCount: count, pressure: 1))
                host.sendEvent(event)
                try await Task.sleep(for: .milliseconds(35))
            }
        }
        try await settle()
        XCTAssertEqual(model.sectionEditor?.draft.key, desk.key)
        try await input("Cancelled")
        try frame("rename")
        try await key(host, 53, "\u{1b}")
        XCTAssertNil(model.sectionEditor)
        try await settle()
        let menu = try XCTUnwrap(host.firstResponder as? TimelineSectionMenu.Control)
        XCTAssertEqual(menu.accessibilityIdentifier(), "timeline-more-T-desk")
        let commands = try XCTUnwrap(menu.menu)
        XCTAssertEqual(commands.items.compactMap { $0.identifier?.rawValue },
                       ["SectionRename", "SectionAbove", "SectionBelow", "SectionDelete"])
        commands.performActionForItem(at: 0)
        try await commit("  ")
        XCTAssertEqual(model.sectionEditor?.issue, .empty)
        try await commit("On deck")
        XCTAssertEqual(model.sectionEditor?.issue, .duplicate)
        try frame("duplicate")
        try await commit("Wrong/name")
        XCTAssertEqual(model.sectionEditor?.issue, .invalidName)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        try await commit(" Bridge ")
        XCTAssertNil(model.sectionEditor)
        XCTAssertEqual(try titles(model), ["Bridge", "On deck", "Dispatch", "Watch"])
        for (title, neighbor, after) in [("Port", "T-desk", false), ("Starboard", "T-desk", true), ("Offshore", nil, true)] {
            model.editTimelineSection(try order(model), session: session, beside: neighbor, after: after)
            try await commit(title)
            XCTAssertNil(model.sectionEditor)
        }
        XCTAssertEqual(try titles(model), ["Port", "Bridge", "Starboard", "On deck", "Dispatch", "Watch", "Offshore"])
        try frame("added")
        let beforeCancel = try XCTUnwrap(model.workspace).state.pending
        model.removeTimelineSection(dispatch.key, session: session)
        try await Task.sleep(for: .milliseconds(400))
        let cancel = try XCTUnwrap(model.sectionRemoval)
        XCTAssertEqual(cancel.draft.choices, [.trashBoard, .move])
        let sheet = try XCTUnwrap(host.attachedSheet)
        try frame("remove", sheet.contentView)
        try await key(sheet, 53, "\u{1b}")
        XCTAssertNil(model.sectionRemoval)
        XCTAssertEqual(model.workspace?.state.pending, beforeCancel)
        model.removeTimelineSection(empty.key, session: session)
        try await settle()
        XCTAssertNil(model.sectionRemoval)
        model.removeTimelineSection(dispatch.key, session: session)
        let move = try XCTUnwrap(model.sectionRemoval)
        move.draft.choice = .move
        move.draft.target = desk.key.id
        try await Task.sleep(for: .milliseconds(390))
        try frame("move", XCTUnwrap(host.attachedSheet?.contentView))
        model.confirmSectionRemoval(move)
        try await settle()
        model.removeTimelineSection(watch.key, session: session)
        let trash = try XCTUnwrap(model.sectionRemoval)
        XCTAssertEqual(trash.draft.choice, .trashBoard)
        try await Task.sleep(for: .milliseconds(390))
        model.confirmSectionRemoval(trash)
        try await settle()
        func verify(_ account: MacAccount) throws {
            XCTAssertEqual(try titles(account), ["Port", "Bridge", "Starboard", "Offshore"])
            let records = try XCTUnwrap(account.workspace).state.records
            for (key, row) in baseline.records {
                if [dispatch.key, watch.key, empty.key].contains(key) {
                    XCTAssertTrue(records[key] == nil || records[key]?.deleted == true)
                    continue
                }
                var fields = try XCTUnwrap(row.payload.object)
                switch key.id {
                case "T-desk": fields["name"] = .string("Bridge")
                case "T-done": fields["columnId"] = .string("T-desk")
                case "T-tide", "T-returned":
                    fields["columnId"] = .null
                    fields["lifecycle"] = .string("trash")
                default: break
                }
                XCTAssertEqual(try records[key]?.payload.encoded(), try WireValue.object(fields).encoded(), key.id)
            }
        }
        try verify(model)
        try frame("final")
        host.setContentSize(CGSize(width: 400, height: 520))
        host.appearance = NSAppearance(named: .darkAqua)
        view.rootView = ProjectTimelineHost(model: model).modifier(SectionRemovalPresentation(model: model))
            .environment(\.locale, Locale(identifier: "ru_RU")).background(Color(nsColor: .windowBackgroundColor))
        try await settle()
        try frame("compact")
        host.orderOut(nil)
        let retry = SearchReplayTransport(origin: origin)
        let restarted = try await launch(retry)
        try verify(restarted)
        XCTAssertEqual(restarted.navigation?.timelineDisplay.group, .section)
        await retry.connect(dropping: true)
        restarted.syncNow()
        try await waitForIdle(restarted)
        let sent = await retry.changes
        let replies = await retry.replies
        XCTAssertEqual(replies.count, 1)
        let reader = SearchReplayTransport(origin: origin)
        await reader.connect(dropping: false)
        let synced = try await launch(reader)
        synced.syncNow()
        try await waitForIdle(synced)
        let replay = await reader.changes
        XCTAssertFalse(replay.isEmpty)
        XCTAssertEqual(replay.first, sent.last)
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        try verify(synced)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, _) = try await populatedAccount(layout: .timelineSections)
        try verify(clean)
        clean.signOut()
        try await waitForIdle(clean)
    }
}
