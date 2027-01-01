import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

extension MacAccountTests {
    private func filterLauncher(_ root: URL, _ owner: AccountWorkspace) throws -> @MainActor (SearchReplayTransport) async throws -> MacAccount {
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
        return launch
    }

    func testAdvancedFilterCardsCancelOfflineEditRestartAndReplay() async throws {
        typealias Term = AdvancedFilter.Expression
        let (root, _, owner) = try await populatedAccount(layout: .advancedFilter)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
        let model = try await launch(SearchReplayTransport(origin: origin))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 510, height: 408),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        func show(_ editor: AccountFilterEditor, _ name: String, russian: Bool = false) async throws {
            let width: CGFloat = russian ? 368 : 510
            let size = CGSize(width: width, height: 408)
            let sheet = AccountSavedFilterSheet(model: model, editor: editor, owner: owner, width: width, height: size.height)
            let view = NSHostingView(rootView: sheet.environment(\.locale, Locale(identifier: russian ? "ru_RU" : "en_US"))
                .background(Color(nsColor: .windowBackgroundColor)))
            window.contentView = view
            window.setContentSize(size)
            window.center()
            window.appearance = NSAppearance(named: russian ? .darkAqua : .aqua)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(320))
            XCTAssertTrue(window.firstResponder is NSTextView)
            XCTAssertEqual(view.bounds.size, size)
            try capture(view, name: "advanced-filter-" + name, width: Int(width))
        }
        model.newFilter()
        let editor = try XCTUnwrap(model.filterEditor)
        editor.rename("Station conditions")
        editor.switchMode(advanced: true)
        model.saveFilter(editor)
        XCTAssertNotNil(model.filterEditor)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        let keyword = Term.keyword("Check"), status = Term.choice(.status("open")), priority = Term.choice(.priority(0))
        editor.draft.rule.advanced?.replace(0, with: keyword)
        editor.draft.rule.advanced?.replace(1, with: status)
        XCTAssertEqual(editor.draft.issue, .invalid)
        try await show(editor, "incomplete", russian: true)
        editor.draft.rule.advanced?.connect(.all, before: 1)
        editor.draft.rule.advanced?.add()
        editor.draft.rule.advanced?.connect(.any, before: 2)
        editor.draft.rule.advanced?.replace(2, with: priority.toggled)
        let original = editor.draft.rule.advanced
        editor.switchMode(advanced: false)
        XCTAssertTrue(editor.draft.rule.empty)
        editor.draft.rule.words = "Separate"
        editor.switchMode(advanced: true)
        XCTAssertEqual(editor.draft.rule.advanced, original)
        XCTAssertNil(editor.draft.issue)
        let first = editor.draft.key
        try await show(editor, "before")
        try await key(window, 36, "\r")
        try await waitForIdle(model)
        XCTAssertNil(model.filterEditor)
        let expected: Set<String> = ["R-tagged", "R-inside", "R-start", "R-late", "R-end", "R-next"]
        func check(_ account: MacAccount, name: String = "Station audit") throws {
            let current = try XCTUnwrap(account.workspace)
            let navigation = try XCTUnwrap(account.navigation)
            XCTAssertEqual(navigation.filterID, first.id)
            let saved = try XCTUnwrap(account.savedFilters.first { $0.key == first })
            XCTAssertEqual(saved.name, name)
            XCTAssertEqual(saved.rule?.advanced?.cards, [.group(.all, [keyword, status]), priority.toggled])
            XCTAssertEqual(saved.rule?.advanced?.operators, [.any])
            let matches = navigation.results(AccountSearch(current), now: account.localNow()).map(\.id.id)
            XCTAssertEqual(Set(matches.filter { $0.hasPrefix("R-") }), expected)
            for (key, old) in owner.state.records {
                XCTAssertEqual(current.state.records[key]?.payload, old.payload)
            }
        }
        try check(model, name: "Station conditions")
        let item = try XCTUnwrap(model.savedFilters.first { $0.key == first })
        model.editFilter(item)
        let cancel = try XCTUnwrap(model.filterEditor)
        try await show(cancel, "reopen", russian: true)
        cancel.draft.rule.advanced?.replace(0, path: [0], with: nil)
        XCTAssertEqual(cancel.draft.rule.advanced?.cards.first, status)
        cancel.draft.rule.advanced?.replace(0, with: nil)
        XCTAssertEqual(cancel.draft.rule.advanced?.cards, [priority.toggled, nil])
        try await show(cancel, "removed")
        try await key(window, 53, "\u{1b}")
        XCTAssertNil(model.filterEditor)
        model.saveFilter(cancel)
        try check(model, name: "Station conditions")
        model.editFilter(item)
        let edit = try XCTUnwrap(model.filterEditor)
        XCTAssertEqual(edit.draft.key, first)
        edit.rename("On site")
        XCTAssertEqual(edit.draft.issue, .duplicate)
        model.saveFilter(edit)
        XCTAssertNotNil(model.filterEditor)
        edit.rename("Station audit")
        model.saveFilter(edit)
        try await waitForIdle(model)
        try check(model)
        window.orderOut(nil)
        window.contentView = nil
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        try check(restored)
        XCTAssertEqual(restored.workspace?.state.pending, [first])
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
        XCTAssertEqual(puts.compactMap { $0["entityId"]?.string }, [first.id, first.id])
        XCTAssertEqual(puts.compactMap { $0["payload"]?["name"]?.string }, ["Station conditions", "Station audit"])
        XCTAssertEqual(puts.map { $0["baseVersion"] }, [.null, .string("1")])
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        try check(synced)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, fresh) = try await populatedAccount(layout: .advancedFilter)
        XCTAssertEqual(fresh.state.records[first]?.version, 2)
        clean.showFilter(first.id)
        try check(clean)
        clean.signOut()
        try await waitForIdle(clean)
    }

    func testAdvancedFilterKeywordTakesFocusAfterCategorySelection() async throws {
        let (_, model, owner) = try await populatedAccount(layout: .memberFilter)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 320, height: 335),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        var result: AdvancedFilter.Expression?
        var cancelled = false
        let picker = FilterCardPicker(root: nil, labels: FilterLabels(options: FilterChoices(owner), ru: false),
                                      team: true, firstWeekday: owner.firstWeekday, cancel: { cancelled = true }) { _, value in
            result = value
        }
        window.contentView = NSHostingView(rootView: picker.frame(width: 320, height: 335)
            .background(Color(nsColor: .windowBackgroundColor)))
        window.center()
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(200))
        // The sixth category in this joined-capable workspace is Keyword.
        try await click(142, 211, window)
        try await Task.sleep(for: .milliseconds(280))
        try capture(XCTUnwrap(window.contentView), name: "advanced-keyword", width: 320)
        let field = try XCTUnwrap(window.firstResponder as? NSTextView)
        XCTAssertTrue(field.string.isEmpty)
        try await key(window, 36, "\r")
        XCTAssertNil(result)
        field.insertText("  Check  ", replacementRange: field.selectedRange())
        try await Task.sleep(for: .milliseconds(100))
        try await key(window, 36, "\r")
        XCTAssertEqual(result, .keyword("Check"))
        XCTAssertFalse(cancelled)
        model.signOut()
        try await waitForIdle(model)
    }

    func testAdvancedFilterJoinedAssigneeReopenRevokeAndRetain() async throws {
        let (_, model, member) = try await populatedAccount(layout: .memberFilter)
        XCTAssertTrue(member.supportsTeamFilters)
        let id = UUID().uuidString.lowercased(), route = "/v3/me/shared/" + id
        let me = member.profile.account.uuidString.lowercased()
        let folder = try XCTUnwrap(ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"])
        let config = try WireValue.parse(Data(contentsOf: URL(filePath: folder).appending(path: "member-filter/account.json")))
        guard member.profile.origin.value == "http://127.0.0.1:55433", config["email"]?.string == member.email,
              member.email.hasSuffix("@example.invalid") else { throw WireError.unsupported("disposable account") }
        let http = DirectTransport(origin: member.profile.origin)
        func post(_ path: String, _ fields: [String: WireValue], access: String? = nil, status: Int = 200) async throws -> WireValue {
            let data = try await http.send("POST", path: path, body: WireValue.object(fields).encoded(), access: access, expected: status)
            return data.isEmpty ? .null : try WireValue.parse(data)
        }
        func session(_ credentials: [String: WireValue]) async throws -> String {
            var body = credentials
            body["deviceId"] = .string(UUID().uuidString.lowercased())
            let response = try await post("/v1/sessions", body)
            return try XCTUnwrap(response["accessToken"]?.string)
        }
        let credentials: [String: WireValue] = ["email": .string(UUID().uuidString.lowercased() + "@example.invalid"),
                                               "password": .string(UUID().uuidString)]
        _ = try await post("/v1/accounts", credentials, status: 201)
        let owner = try await session(credentials)
        let reader = try await session(["email": .string(member.email), "password": XCTUnwrap(config["password"])])
        _ = try await post("/v2/me/upgrade", [:], access: owner)
        _ = try await post("/v3/me/upgrade", [:], access: owner)
        func send(_ token: String, _ action: String, _ fields: [String: WireValue]) async throws {
            _ = try await post(route, ["requestId": .string(UUID().uuidString.lowercased()), "action": .string(action),
                                       "data": .object(fields)], access: token)
        }
        try await send(owner, "create", ["name": .string("Station watch")])
        try await send(owner, "invite", ["email": .string(member.email), "permission": .string("read")])
        try await send(reader, "respond", ["accept": .bool(true)])
        let other = try XCTUnwrap(member.state.records.values.first { $0.key.id == "F-other" })
        var task = try XCTUnwrap(other.payload.object)
        task["projectId"] = .string(id)
        task["title"] = .string("Read chart")
        try await send(owner, "task", ["taskId": .string("gauge"), "baseVersion": .null, "payload": .object(task)])
        try await send(owner, "assign", ["taskId": .string("gauge"), "baseVersion": .string("1"), "accountId": .string(me)])
        model.syncNow()
        try await waitForIdle(model)
        let joined = try XCTUnwrap(model.workspace)
        let choices = FilterChoices(joined)
        let list = PersonalFilterRule.Choice.project("shared/" + id)
        XCTAssertTrue(choices.lists.contains { $0.choice == list })
        XCTAssertTrue(choices.people.contains { $0.choice == .assignee(me) })
        model.newFilter()
        let editor = try XCTUnwrap(model.filterEditor)
        editor.rename("My charts")
        editor.draft.rule[.lists] = [list]
        editor.draft.rule[.assignee] = [.assignee(me)]
        editor.switchMode(advanced: true)
        let key = editor.draft.key
        XCTAssertEqual(editor.draft.rule.advanced?.cards, [.choice(list), .choice(.assignee(me))])
        model.saveFilter(editor)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.records[key]?.version, 1)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        model.signOut()
        try await waitForIdle(model)
        let (_, reopened, current) = try await populatedAccount(layout: .memberFilter)
        reopened.showFilter(key.id)
        func results(_ workspace: AccountWorkspace) throws -> [String] {
            try XCTUnwrap(reopened.navigation).results(AccountSearch(workspace), now: Date()).map(\.id.searchID)
        }
        XCTAssertEqual(try results(current), ["shared/" + id + "/gauge"])
        let saved = try XCTUnwrap(reopened.savedFilters.first { $0.key == key })
        XCTAssertEqual(saved.rule?.advanced, editor.draft.rule.advanced)
        reopened.editFilter(saved)
        let rename = try XCTUnwrap(reopened.filterEditor)
        reopened.previewFilter(rename)
        let window = filterWindow()
        defer { window.close() }
        try await showFilterSheet(window, model: reopened, editor: rename, owner: current)
        XCTAssertEqual(reopened.filterPreview(rename).flatMap(\.rows).map(\.id.searchID), ["shared/" + id + "/gauge"])
        try filterFrame(window, "joined")
        try await send(owner, "remove", ["accountId": .string(me)])
        reopened.syncNow()
        try await waitForIdle(reopened)
        let revoked = try XCTUnwrap(reopened.workspace)
        XCTAssertEqual(try results(revoked), [])
        XCTAssertFalse(FilterChoices(revoked).lists.contains { $0.choice == list })
        XCTAssertTrue(FilterChoices(revoked).people.isEmpty)
        XCTAssertTrue(AccountSearch(revoked).results("Read chart").isEmpty)
        var rejected = try XCTUnwrap(PersonalFilterDraft(revoked, seed: editor.draft.rule))
        rejected.name = "New charts"
        XCTAssertThrowsError(try rejected.change(in: revoked.state)) {
            XCTAssertEqual($0 as? PersonalFilterDraft.Issue, .reference)
        }
        XCTAssertTrue(reopened.filterPreview(rename).isEmpty)
        try await Task.sleep(for: .milliseconds(200))
        try filterFrame(window, "revoked")
        try await self.key(window, 53, "\u{1b}")
        XCTAssertFalse(rename.previewing)
        XCTAssertTrue(reopened.filterEditor === rename)
        XCTAssertEqual(rename.draft.rule.advanced, saved.rule?.advanced)
        XCTAssertTrue(window.firstResponder is NSTextView)
        rename.rename("Past charts")
        reopened.previewFilter(rename)
        XCTAssertTrue(rename.previewing)
        reopened.saveFilter(rename)
        try await waitForIdle(reopened)
        reopened.syncNow()
        try await waitForIdle(reopened)
        let after = try XCTUnwrap(reopened.workspace)
        XCTAssertEqual(after.state.records[key]?.version, 2)
        XCTAssertEqual(after.state.records[key]?.payload["conditions"], current.state.records[key]?.payload["conditions"])
        XCTAssertEqual(after.state.records[key]?.payload["name"], .string("Past charts"))
        XCTAssertEqual(try results(after), [])
        XCTAssertTrue(after.state.pending.isEmpty)
        XCTAssertEqual(after.state.drafts, 0)
        for (key, original) in member.state.records { XCTAssertEqual(after.state.records[key]?.payload, original.payload) }
        reopened.signOut()
        try await waitForIdle(reopened)
        _ = try await http.send("DELETE", path: "/v1/sessions/current", access: reader, expected: 204)
        _ = try await post("/v1/me/delete", ["password": XCTUnwrap(credentials["password"])], access: owner, status: 204)
    }

    func testNormalScopedFilterFolderPickerMidnightRestartAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .scopedFilter)
        XCTAssertTrue(owner.supportsFilterEditor)
        let origin = owner.profile.origin
        let launch = try filterLauncher(root, owner)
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
        let launch = try filterLauncher(root, owner)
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
