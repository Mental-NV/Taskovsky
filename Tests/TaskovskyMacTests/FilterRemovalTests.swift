import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testFilterRemovalKeyboardCancelOfflineRestartLostReplyAndReadback() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .deleteFilter)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        let station = try XCTUnwrap(model.savedFilters.first { $0.id == "R-review" })
        let notes = try XCTUnwrap(model.savedFilters.first { $0.id == "R-notes" })
        let sort = try XCTUnwrap(owner.state.records.keys.first { $0.id == digest("filter/R-review") })
        let window = filterWindow()
        defer { window.close() }
        func present(_ item: PersonalSavedFilter, russian: Bool) async throws -> AccountFilterRemoval {
            model.requestFilterRemoval(item)
            let prompt = try XCTUnwrap(model.filterRemoval)
            XCTAssertTrue(model.editingLists)
            XCTAssertFalse(model.canAddFilter)
            XCTAssertEqual(prompt.draft.item.key, item.key)
            let width: CGFloat = russian ? 332 : 404
            let sheet = AccountFilterRemovalSheet(model: model, prompt: prompt, width: width)
            let view = NSHostingView(rootView: sheet.environment(\.locale, Locale(identifier: russian ? "ru_RU" : "en_US"))
                .background(Color(nsColor: .windowBackgroundColor)))
            window.contentView = view
            window.setContentSize(view.fittingSize)
            window.appearance = NSAppearance(named: russian ? .darkAqua : .aqua)
            window.center()
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(250))
            XCTAssertEqual(view.bounds.width, width)
            XCTAssertLessThan(view.bounds.height, 280)
            try capture(view, name: "filter-delete-" + item.id, width: Int(width))
            return prompt
        }
        func check(_ account: MacAccount, pending: Bool) throws {
            let current = try XCTUnwrap(account.workspace)
            let nav = try XCTUnwrap(account.navigation)
            XCTAssertTrue(nav.isProject)
            XCTAssertEqual(nav.project, owner.inbox)
            XCTAssertNil(nav.filterID)
            XCTAssertNil(nav.searchSelection)
            XCTAssertFalse(account.savedFilters.contains { $0.key == station.key })
            XCTAssertEqual(current.state.pending, pending ? [station.key] : [])
            XCTAssertEqual(current.state.drafts, 0)
            for (key, original) in owner.state.records {
                if key == station.key || key == sort {
                    XCTAssertTrue(current.state.records[key]?.deleted ?? !pending)
                } else {
                    XCTAssertEqual(current.state.records[key]?.payload, original.payload)
                    XCTAssertEqual(current.state.records[key]?.version, original.version)
                }
            }
        }

        model.showFilter(notes.id)
        XCTAssertEqual(model.navigation?.results(AccountSearch(owner)).map(\.id.id), ["A-note"])
        let first = try await present(notes, russian: false)
        try await key(window, 53, "\u{1b}")
        XCTAssertNil(model.filterRemoval)
        XCTAssertEqual(model.navigation?.filterID, notes.id)
        model.showFilter(station.id, selected: "R-inside")
        let selection = model.navigation
        XCTAssertEqual(selection?.results(AccountSearch(owner)).map(\.id.id), ["R-inside"])
        XCTAssertEqual(selection?.searchSelection, "R-inside")
        let cancel = try await present(station, russian: true)
        model.confirmFilterRemoval(first)
        XCTAssertTrue(model.filterRemoval === cancel)
        try await key(window, 53, "\u{1b}")
        XCTAssertNil(model.filterRemoval)
        model.confirmFilterRemoval(cancel)
        XCTAssertEqual(model.navigation, selection)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        for (key, row) in owner.state.records { XCTAssertEqual(model.workspace?.state.records[key]?.payload, row.payload) }

        let prompt = try await present(station, russian: false)
        try await key(window, 36, "\r")
        try await waitForIdle(model)
        XCTAssertNil(model.filterRemoval)
        model.confirmFilterRemoval(prompt)
        try check(model, pending: true)
        window.orderOut(nil)
        window.contentView = nil
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        try check(restored, pending: true)
        await retry.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await retry.changes
        let replies = await retry.replies
        XCTAssertEqual(replies.count, 1)
        XCTAssertEqual(replies.first?["results"]?.array?.first?["status"], .string("accepted"))
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let synced = try await launch(http)
        synced.syncNow()
        try await waitForIdle(synced)
        let writes = await http.changes
        XCTAssertEqual(writes.count, 1)
        XCTAssertEqual(lost, writes)
        let commands = try XCTUnwrap(WireValue.parse(XCTUnwrap(writes.first))["mutations"]?.array)
        XCTAssertEqual(commands.count, 1)
        XCTAssertEqual(commands.first?["kind"], .string("savedFilter"))
        XCTAssertEqual(commands.first?["entityId"], .string(station.id))
        XCTAssertEqual(commands.first?["baseVersion"], .string("1"))
        XCTAssertEqual(commands.first?["operation"], .string("delete"))
        XCTAssertEqual(commands.first?["payload"], .null)
        try check(synced, pending: false)
        synced.signOut()
        try await waitForIdle(synced)
        let (otherRoot, clean, fresh) = try await populatedAccount(layout: .deleteFilter)
        try check(clean, pending: false)
        clean.showFilter("R-all")
        XCTAssertTrue(try XCTUnwrap(clean.navigation).results(AccountSearch(fresh)).contains { $0.id.id == "R-inside" })
        // Exercise the two alternate destinations in a disconnected copy.
        // These extra local actions must never enter the original change feed.
        let secondLaunch = try filterLauncher(otherRoot, fresh)
        let local = try await secondLaunch(SearchReplayTransport(origin: origin))
        local.showFilter("R-all", selected: "R-inside")
        let alternate = try XCTUnwrap(local.savedFilters.first { $0.id == notes.id })
        local.requestFilterRemoval(alternate)
        local.confirmFilterRemoval(try XCTUnwrap(local.filterRemoval))
        try await waitForIdle(local)
        XCTAssertEqual(local.navigation?.filterID, "R-all")
        XCTAssertEqual(local.navigation?.searchSelection, "R-inside")
        local.navigate(to: fresh.inbox)
        local.displayInbox(.hide)
        let replacement = try XCTUnwrap(local.inboxReplacement)
        replacement.choice = "R-north"
        local.acceptInboxReplacement(replacement)
        try await waitForIdle(local)
        XCTAssertTrue(local.hidesInbox)
        let all = try XCTUnwrap(local.savedFilters.first { $0.id == "R-all" })
        local.showFilter(all.id)
        local.requestFilterRemoval(all)
        local.confirmFilterRemoval(try XCTUnwrap(local.filterRemoval))
        try await waitForIdle(local)
        XCTAssertTrue(try XCTUnwrap(local.navigation).isProject)
        XCTAssertEqual(local.navigation?.project, "R-north")
        XCTAssertTrue(try XCTUnwrap(local.workspace).state.pending.isSuperset(of: [all.key, alternate.key]))
        local.signOut()
        try await waitForIdle(local)
    }
}
