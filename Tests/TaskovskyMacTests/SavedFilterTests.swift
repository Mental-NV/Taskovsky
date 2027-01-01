import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    func testNormalScopedFilterFolderPickerMidnightRestartAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .scopedFilter)
        XCTAssertTrue(owner.supportsFilterEditor)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 510, height: 408),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.center()
        defer { window.close() }
        func show<V: View>(_ body: V, width: Int = 510, height: Int = 408, russian: Bool = false) async throws {
            window.contentView = NSHostingView(rootView: body.environment(\.locale, Locale(identifier: russian ? "ru_RU" : "en_US"))
                .frame(width: CGFloat(width), height: CGFloat(height)).background(Color(nsColor: .windowBackgroundColor)))
            window.setContentSize(NSSize(width: width, height: height))
            window.appearance = NSAppearance(named: russian ? .darkAqua : .aqua)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(320))
        }
        func frame(_ name: String) throws {
            let view = try XCTUnwrap(window.contentView)
            view.layoutSubtreeIfNeeded()
            try capture(view, name: "scoped-filter-" + name, width: Int(view.bounds.width))
        }
        let choices = FilterChoices(owner)
        let folder = PersonalFilterRule.Choice.folder("R-folder")
        let north = PersonalFilterRule.Choice.project("R-north")
        let south = PersonalFilterRule.Choice.project("R-south")
        model.newFilter()
        let editor = try XCTUnwrap(model.filterEditor)
        editor.rename("Station review")
        let listPicker = FilterSelectionDraft([])
        var cancellations = 0
        func picker(_ field: PersonalFilterRule.Field, _ draft: FilterSelectionDraft) -> some View {
            NormalFilterPicker(category: field, options: choices, firstWeekday: owner.firstWeekday, draft: draft) { values in
                if let values { editor.draft.rule[field] = values }
                else { cancellations += 1 }
            }
        }
        try await show(picker(.lists, listPicker), width: 300, height: 410)
        choices.toggle(folder, in: &listPicker.chosen)
        XCTAssertEqual(choices.state(of: north, in: listPicker.chosen), .checked)
        XCTAssertEqual(choices.state(of: south, in: listPicker.chosen), .checked)
        try await Task.sleep(for: .milliseconds(120))
        try frame("folder")
        choices.toggle(north, in: &listPicker.chosen)
        choices.toggle(.project(owner.inbox), in: &listPicker.chosen)
        XCTAssertEqual(listPicker.chosen, [south, .project(owner.inbox)])
        XCTAssertEqual(choices.state(of: folder, in: listPicker.chosen), .mixed)
        try await show(picker(.lists, listPicker), width: 300, height: 410, russian: true)
        try frame("mixed-ru")
        try await key(window, 53, "\u{1b}")
        XCTAssertEqual(cancellations, 1)
        XCTAssertTrue(editor.draft.rule.empty)
        model.cancelFilter(editor)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        model.newFilter()
        let save = try XCTUnwrap(model.filterEditor)
        save.rename("Station review")
        let duration = FilterSelectionDraft([])
        duration.from = 10
        duration.duration(true)
        XCTAssertEqual(duration.to, 10)
        duration.from = nil
        duration.duration(true)
        XCTAssertEqual(duration.chosen, [.relative(nil, 10)])
        duration.start = "2026-03-05"
        duration.through = "2026-03-04"
        duration.span(true)
        XCTAssertTrue(duration.invalid)
        duration.span(false)
        XCTAssertFalse(duration.invalid)
        for (field, values) in [(PersonalFilterRule.Field.lists, [folder]), (.tags, [.tagged(false)]), (.dates, [.relative(0, 7)])] {
            let draft = FilterSelectionDraft(values)
            let popup = NormalFilterPicker(category: field, options: choices, firstWeekday: owner.firstWeekday, draft: draft) {
                if let result = $0 { save.draft.rule[field] = result }
            }
            try await show(popup, width: field == .dates ? 354 : 300, height: 410)
            try await key(window, 36, "\r")
            XCTAssertEqual(save.draft.rule[field], values)
        }
        let first = save.draft.key
        XCTAssertNil(save.draft.issue)
        try await show(AccountSavedFilterSheet(model: model, editor: save, owner: owner, width: 368, height: 384),
                       width: 368, height: 384)
        try frame("rule")
        try await key(window, 36, "\r")
        try await waitForIdle(model)
        XCTAssertNil(model.filterEditor)
        let before = owner.state.records
        let expected: Set<String> = ["R-start", "R-inside", "R-end"]
        func check(_ account: MacAccount, ids: Set<String> = expected) throws {
            let current = try XCTUnwrap(account.workspace)
            let navigation = try XCTUnwrap(account.navigation)
            XCTAssertEqual(navigation.filterID, first.id)
            XCTAssertEqual(account.savedFilters.first { $0.id == first.id }?.rule, save.draft.rule)
            XCTAssertEqual(Set(navigation.results(AccountSearch(current), now: account.localNow()).map(\.id.id)), ids)
            for (key, original) in before {
                XCTAssertEqual(current.state.records[key]?.payload, original.payload)
            }
        }
        try check(model)
        model.showFilter(first.id, selected: "R-start")
        XCTAssertEqual(model.navigation?.searchSelection, "R-start")
        let today = Date()
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: today))
        model.localNow = { tomorrow }
        model.refreshHistoryClock()
        XCTAssertNil(model.navigation?.searchSelection)
        try check(model, ids: ["R-inside", "R-end", "R-next"])
        XCTAssertEqual(model.workspace?.state.pending, [first])
        model.localNow = { today }
        model.refreshHistoryClock()
        try check(model)
        try await show(AccountResultsView(model: model, workspace: XCTUnwrap(model.workspace),
                                         navigation: XCTUnwrap(model.navigation)), width: 1024, height: 768)
        try frame("results")
        window.orderOut(nil)
        window.contentView = nil
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        XCTAssertEqual(restored.workspace?.state.pending, [first])
        try check(restored)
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
        let writes = await http.changes
        XCTAssertEqual(try XCTUnwrap(lost.first), try XCTUnwrap(writes.first))
        let puts = try writes.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(puts.compactMap { $0["entityId"]?.string }, [first.id])
        XCTAssertEqual(puts.compactMap { $0["kind"]?.string }, ["savedFilter"])
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        try check(synced)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, fresh) = try await populatedAccount(layout: .scopedFilter)
        XCTAssertEqual(fresh.state.records.count, before.count + 1)
        XCTAssertEqual(fresh.state.records[first]?.version, 1)
        clean.showFilter(first.id)
        try check(clean)
        clean.signOut()
        try await waitForIdle(clean)
    }

    func testNormalSavedFilterSearchSidebarOfflineRestartAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .savedFilter)
        XCTAssertTrue(owner.supportsFilterEditor)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        let current = try XCTUnwrap(model.workspace)
        XCTAssertTrue(model.canAddFilter)
        XCTAssertTrue(current.supportsFilterEditor)
        let old = try XCTUnwrap(model.savedFilters.first { $0.id == "A-filter" })
        let before = owner.state.records
        XCTAssertEqual(model.savedFilters.count, 1)
        model.toggleFilters()
        XCTAssertEqual(model.navigation?.filtersFolded, true)
        model.toggleFilters()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 510, height: 408),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.center()
        defer { window.close() }
        func show<V: View>(_ body: V, width: Int = 510, height: Int = 408, russian: Bool = false) async throws {
            window.contentView = NSHostingView(rootView: body.environment(\.locale, Locale(identifier: russian ? "ru_RU" : "en_US"))
                .frame(width: CGFloat(width), height: CGFloat(height)).background(Color(nsColor: .windowBackgroundColor)))
            window.setContentSize(NSSize(width: width, height: height))
            window.appearance = NSAppearance(named: russian ? .darkAqua : .aqua)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(320))
        }
        func frame(_ name: String) throws {
            let view = try XCTUnwrap(window.contentView)
            view.layoutSubtreeIfNeeded()
            try capture(view, name: "saved-filter-" + name, width: Int(view.bounds.width))
        }
        func input(_ field: NSTextView, _ value: String) async throws {
            field.selectAll(nil)
            field.insertText(value, replacementRange: field.selectedRange())
            try await Task.sleep(for: .milliseconds(160))
        }
        func focused() throws -> NSTextView {
            let panel = try XCTUnwrap(window.contentView)
            return try XCTUnwrap(editableFields(in: panel).compactMap { $0.currentEditor() as? NSTextView }.first)
        }
        func checkResults(_ account: MacAccount, id: String, completed: Bool = true) throws {
            let workspace = try XCTUnwrap(account.workspace)
            let navigation = try XCTUnwrap(account.navigation)
            XCTAssertEqual(navigation.filterID, id)
            XCTAssertTrue(try XCTUnwrap(account.savedFilters.first { $0.id == id }?.rule).empty)
            let hits = navigation.results(AccountSearch(workspace))
            let ids = Set(hits.map { $0.id.id })
            XCTAssertTrue(ids.isSuperset(of: ["F-note", "F-b", "F-a", "A-abandoned"]))
            XCTAssertEqual(ids.contains("A-completed"), completed)
            XCTAssertFalse(ids.contains("A-trash"))
            XCTAssertFalse(hits.contains { $0.project == "A-archive" })
            let live = before.values.filter { $0.key.kind == "task" && $0.payload["lifecycle"] == .string("active")
                && (completed || $0.payload["status"] != .string("completed")) && $0.projectID != "A-archive" }
            XCTAssertTrue(Set(live.map { $0.key.id }).isSubset(of: ids))
        }

        model.showResults(" ")
        model.newFilter(fromSearch: true)
        XCTAssertNil(model.filterEditor)
        model.navigate(to: current.inbox)
        model.newFilter()
        let cancelled = try XCTUnwrap(model.filterEditor)
        try await show(AccountSavedFilterSheet(model: model, editor: cancelled, owner: current, width: 510, height: 408))
        XCTAssertNil(cancelled.message(false))
        try frame("new")
        let firstField = try focused()
        XCTAssertEqual(firstField.string, "")
        try await input(firstField, "   ")
        XCTAssertEqual(cancelled.draft.issue, .empty)
        XCTAssertNotNil(cancelled.message(false))
        model.saveFilter(cancelled)
        XCTAssertTrue(model.filterEditor === cancelled)
        try await input(firstField, old.name)
        XCTAssertEqual(cancelled.draft.issue, .duplicate)
        try frame("duplicate")
        model.saveFilter(cancelled)
        try await key(window, 53, "\u{1b}")
        XCTAssertNil(model.filterEditor)
        model.saveFilter(cancelled)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        window.contentView = nil
        model.newFilter()
        let draft = try XCTUnwrap(model.filterEditor)
        try await show(AccountSavedFilterSheet(model: model, editor: draft, owner: current, width: 368, height: 384),
                       width: 368, height: 384, russian: true)
        try await input(focused(), "Harbor review")
        draft.pick("💼")
        XCTAssertNil(draft.draft.issue)
        try frame("named-ru")
        let first = draft.draft.key
        try await key(window, 36, "\r")
        try await waitForIdle(model)
        XCTAssertNil(model.filterEditor)
        window.contentView = nil
        try checkResults(model, id: first.id)
        XCTAssertEqual(model.savedFilters.first { $0.key == first }?.name, "💼Harbor review")
        model.showFilter(first.id, selected: "A-completed")
        XCTAssertEqual(model.navigation?.searchSelection, "A-completed")
        model.changeCompletedView(.toggleVisibility)
        try checkResults(model, id: first.id, completed: false)
        XCTAssertNil(model.navigation?.searchSelection)
        model.changeCompletedView(.toggleVisibility)
        model.showResults("Desk")
        model.newFilter(fromSearch: true)
        let seed = try XCTUnwrap(model.filterEditor)
        XCTAssertEqual(seed.draft.name, "Desk")
        XCTAssertEqual(seed.draft.rule.words, "Desk")
        try await show(AccountSavedFilterSheet(model: model, editor: seed, owner: current, width: 510, height: 408))
        XCTAssertEqual(try focused().string, "Desk")
        try frame("search")
        model.cancelFilter(seed)
        XCTAssertEqual(model.navigation?.searchQuery, "Desk")
        XCTAssertEqual(model.workspace?.state.pending, [first])
        model.newFilter(fromSearch: true)
        let watch = try XCTUnwrap(model.filterEditor)
        watch.draft.rule.words = ""
        XCTAssertEqual(watch.draft.name, "Desk")
        watch.rename("Watch")
        let second = watch.draft.key
        XCTAssertNotEqual(first, second)
        model.saveFilter(watch)
        try await waitForIdle(model)
        try checkResults(model, id: second.id)
        try await show(AccountResultsView(model: model, workspace: XCTUnwrap(model.workspace),
                                         navigation: XCTUnwrap(model.navigation)), width: 1024, height: 768)
        try frame("results")
        window.orderOut(nil)
        window.contentView = nil
        for (key, row) in before {
            XCTAssertEqual(try model.workspace?.state.records[key]?.payload.encoded(), try row.payload.encoded())
        }
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        XCTAssertEqual(restored.workspace?.state.pending, [first, second])
        try checkResults(restored, id: second.id)
        for mode in [AccountPicker.Mode.search, .commands] {
            restored.present(mode)
            let picker = try XCTUnwrap(restored.picker)
            picker.change("Harbor review")
            XCTAssertTrue(picker.rows.contains { $0.id == .filter(first.id) })
            restored.choose(.filter(first.id), from: picker)
            try checkResults(restored, id: first.id)
        }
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
        let writes = await http.changes
        XCTAssertEqual(try XCTUnwrap(lost.first), try XCTUnwrap(writes.first))
        let puts = try writes.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(puts.compactMap { $0["entityId"]?.string }, [first.id, second.id])
        XCTAssertEqual(puts.compactMap { $0["kind"]?.string }, ["savedFilter", "savedFilter"])
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        try checkResults(synced, id: first.id)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, fresh) = try await populatedAccount(layout: .savedFilter)
        XCTAssertEqual(fresh.state.records.count, before.count + 2)
        for key in [first, second] {
            clean.showFilter(key.id)
            try checkResults(clean, id: key.id)
            XCTAssertEqual(fresh.state.records[key]?.payload, model.workspace?.state.records[key]?.payload)
            XCTAssertEqual(fresh.state.records[key]?.version, 1)
        }
        clean.signOut()
        try await waitForIdle(clean)
    }
}
