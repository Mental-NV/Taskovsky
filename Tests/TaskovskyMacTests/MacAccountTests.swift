import AppKit
import SwiftUI
import TaskovskyCore
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

/// Only used with isolated disposable fixtures. A successful response is
/// discarded after the server commits, before the replica can apply it.
actor SearchReplayTransport: ServerTransport {
    private let http: DirectTransport
    private var offline = true
    private var loseReply = false
    private var dropTitle: String?
    private var loseUpgrade = false
    private(set) var droppedUpgrade = false
    private(set) var changes: [Data] = []
    private(set) var offlineRefreshes = 0
    private(set) var replies: [WireValue] = []

    init(origin: ServerOrigin) { http = DirectTransport(origin: origin) }

    func connect(dropping: Bool) { offline = false; loseReply = dropping }
    func dropWhenSaving(title: String) { offline = false; dropTitle = title }
    func interruptUpgrade() { offline = false; loseUpgrade = true }
    func disconnect() { offline = true }

    func send(_ method: String, path: String, body: Data?, access: String?, expected: Int) async throws -> Data {
        var writing = false
        if let body, path.hasSuffix("/sync"), try WireValue.parse(body)["mutations"]?.array?.isEmpty == false {
            changes.append(body)
            writing = true
        }
        if offline && path == "/v1/sessions/refresh" { offlineRefreshes += 1 }
        guard !offline else { throw URLError(.notConnectedToInternet) }
        let result = try await http.send(method, path: path, body: body, access: access, expected: expected)
        if writing { replies.append(try WireValue.parse(result)) }
        if loseUpgrade && path == "/v3/me/upgrade" {
            droppedUpgrade = true
            loseUpgrade = false
            offline = true
            throw URLError(.networkConnectionLost)
        }
        if writing, let dropTitle, let body,
           try WireValue.parse(body)["mutations"]?.array?.contains(where: {
               $0["kind"] == .string("event") && $0["payload"]?["title"] == .string(dropTitle)
           }) == true { loseReply = true }
        if writing && loseReply {
            offline = true
            throw URLError(.networkConnectionLost)
        }
        return result
    }
}

@MainActor private final class TestTaskNotifications: AccountReminderPosting {
    var access = MacReminderAuthorization.notDetermined
    var requests = 0
    var posts: [MacReminderNotification] = []
    var history: [String] = []
    var fail = false
    var attempts = 0
    func authorization() async -> MacReminderAuthorization { access }
    func requestAuthorization() async -> Bool {
        requests += 1
        access = .authorized
        return true
    }
    func delivered() async -> [String] { history }
    func remove(_ identifiers: [String]) { history.removeAll { identifiers.contains($0) } }
    func add(_ request: MacReminderNotification) async throws {
        attempts += 1
        if fail { throw CocoaError(.fileWriteUnknown) }
        posts.append(request)
        history.append(request.identifier)
    }
}

@MainActor
final class MacAccountTests: XCTestCase {
    private func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return url
    }

    func testFreshAccountAndLocalLaunchDoNotOpenLegacyOrRecoveryData() throws {
        let dir = try directory()
        let workspace = dir.appending(path: "workspace.json")
        let recovery = dir.appending(path: "workspace.json.recovery")
        let settings = dir.appending(path: "settings.json")
        let bytes = Data(#"{"unsupported":{"rich":[{"unknown":true}]},"opaque":"a🌳"}"#.utf8)
        func starts(isolated: Bool = false, args: [String] = []) -> Bool {
            MacWorkspaceMode.startsInAccount(workspace: workspace, root: dir, isolated: isolated, arguments: args)
        }
        XCTAssertTrue(starts())
        XCTAssertFalse(starts(isolated: true))
        for url in [workspace, settings, recovery] { try bytes.write(to: url) }
        XCTAssertFalse(starts())
        XCTAssertTrue(starts(isolated: true, args: ["--account"]))
        try Data("invalid".utf8).write(to: dir.appending(path: "active-account.json"))
        XCTAssertTrue(starts())
        for url in [workspace, settings, recovery] { XCTAssertEqual(try Data(contentsOf: url), bytes) }
    }

    func waitForIdle(_ m: MacAccount) async throws {
        for _ in 0..<500 {
            if m.operation == nil && !m.adding && !m.syncing && !m.savingDetail { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("Timed out waiting for account operation")
    }

    // A restored window can start its own refresh. syncNow coalesces with
    // an active worker, so drain that attempt while still offline. Require
    // a fresh transport and unchanged pending work before dropping a reply.
    func settleOfflineRefresh(_ model: MacAccount, transport: SearchReplayTransport) async throws {
        let pending = try XCTUnwrap(model.workspace).state.pending
        XCTAssertFalse(pending.isEmpty)
        model.syncNow()
        try await waitForIdle(model)
        let refreshes = await transport.offlineRefreshes
        let changes = await transport.changes
        XCTAssertGreaterThan(refreshes, 0, model.status)
        XCTAssertTrue(changes.isEmpty)
        XCTAssertEqual(model.workspace?.state.pending, pending)
    }

    func testFailedAndCancelledLoginClearPasswordAndDoNotOpenOtherData() async throws {
        let root = try directory()
        let m = MacAccount(client: AccountClient(root: root))
        m.restore()
        try await waitForIdle(m)
        for (address, email, password, message) in [
            ("http://example.invalid", "qa@example.invalid", UUID().uuidString, "server origin"),
            ("https://example.invalid", "broken", UUID().uuidString, "valid email"),
            ("https://example.invalid", "qa@example.invalid", "123", "15 to 128")
        ] {
            m.server = address
            m.email = email
            m.password = password
            m.authenticate(register: false)
            try await waitForIdle(m)
            XCTAssertNil(m.workspace)
            XCTAssertTrue(m.password.isEmpty)
            XCTAssertTrue(m.status.contains(message), m.status)
        }
        m.server = "http://127.0.0.1:55433"
        m.password = UUID().uuidString
        m.authenticate(register: false)
        m.cancel()
        try await waitForIdle(m)
        XCTAssertEqual(m.status, "Cancelled.")
        XCTAssertTrue(m.password.isEmpty)
        XCTAssertNil(m.workspace)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appending(path: "active-account.json").path))
    }

    func testAccountPanelHasUsableCompactAndWideBounds() async throws {
        let panel = AccountPanel(model: MacAccount(client: AccountClient(root: try directory())), openLocal: {})
        try await render(panel, name: "entry")
    }

    func testConnectionSheetNeedsValidOriginAndReopensSavedMode() async throws {
        let root = try directory()
        let model = MacAccount(client: AccountClient(root: root))
        model.server = "http://example.invalid"
        XCTAssertNil(model.beginConnection())
        XCTAssertTrue(model.status.contains("server origin"))
        XCTAssertNil(model.operation)
        model.server = " HTTPS://EXAMPLE.invalid:443/ "
        let target = try XCTUnwrap(model.beginConnection())
        XCTAssertEqual(target.origin.value, "https://example.invalid")
        XCTAssertNil(target.session)
        XCTAssertNil(model.beginConnection())
        model.authenticate(register: false)
        XCTAssertEqual(model.operation, .configuring)
        model.finishConnection(target, saved: false)
        XCTAssertEqual(model.server, " HTTPS://EXAMPLE.invalid:443/ ")
        let form = try XCTUnwrap(model.beginConnection())
        var settings = ConnectionSettings()
        settings.mode = .manual
        settings.address = "127.0.0.1"
        settings.port = "55438"
        try await model.client.applyConnection(settings, origin: form.origin, session: nil)
        defer { try? ConnectionStore(root: root, vault: DeviceKeychain(root: root)).save(ConnectionSettings(), for: form.origin) }
        model.finishConnection(form, saved: true)
        XCTAssertEqual(model.server, form.origin.value)
        XCTAssertEqual(model.status, "")
        let resumed = MacAccount(client: AccountClient(root: root))
        resumed.server = model.server
        let selection = try XCTUnwrap(resumed.beginConnection())
        let value = try await resumed.client.connectionSettings(origin: selection.origin, session: nil)
        XCTAssertEqual(value, settings)
        try await render(ConnectionSheet(model: resumed, target: selection), name: "proxy", widths: [460, 385])
    }

    func testSignInCaptureRestartAndLocalSignOut() async throws {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Only run with an isolated TaskovskyNet service")
        }
        let root = try directory()
        let m = MacAccount(client: AccountClient(root: root))
        let email = UUID().uuidString + "@example.invalid"
        let password = UUID().uuidString
        m.server = "http://127.0.0.1:55433"
        m.email = email
        m.password = password
        m.authenticate(register: true)
        try await waitForIdle(m)
        let first = try XCTUnwrap(m.workspace, m.status)
        XCTAssertTrue(m.password.isEmpty)
        XCTAssertEqual(first.state.schema, 3)
        XCTAssertTrue(first.inboxTasks.isEmpty)
        m.title = "    "
        m.add()
        XCTAssertEqual(m.title, "    ")
        XCTAssertTrue(m.status.contains("Enter a title"))
        m.title = "New 🌲"
        m.add()
        m.add()
        try await waitForIdle(m)
        XCTAssertTrue(m.title.isEmpty)
        let record = try XCTUnwrap(m.workspace?.inboxTasks.first)
        XCTAssertEqual(record.title, "New 🌲")
        XCTAssertEqual(record.projectID, first.inbox)
        XCTAssertEqual(m.workspace?.inboxTasks.count, 1)
        m.sync()
        try await waitForIdle(m)
        XCTAssertEqual(m.workspace?.state.pending.count, 0)
        let restarted = MacAccount(client: AccountClient(root: root))
        restarted.restore()
        try await waitForIdle(restarted)
        let restored = try XCTUnwrap(restarted.workspace)
        XCTAssertEqual(restored.profile, first.profile)
        XCTAssertNotEqual(restored.session, first.session)
        XCTAssertEqual(restored.inboxTasks.map(\.key), [record.key])
        restarted.selection = record.key
        try await render(AccountPanel(model: restarted, openLocal: {}), name: "detail")
        try await waitForIdle(restarted)
        restarted.signOut()
        try await waitForIdle(restarted)
        XCTAssertNil(restarted.workspace)
        XCTAssertNil(restarted.selection)
        let after = try await AccountClient(root: root).resume()
        XCTAssertNil(after)
    }

    func testAccountTaskPropertiesCancelValidateAndReopenAtOneHundred() async throws {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Only run with an isolated TaskovskyNet service")
        }
        let root = try directory()
        let model = MacAccount(client: AccountClient(root: root))
        model.restore()
        try await waitForIdle(model)
        model.server = "http://127.0.0.1:55433"
        model.email = UUID().uuidString + "@example.invalid"
        model.password = UUID().uuidString
        model.authenticate(register: true)
        try await waitForIdle(model)
        model.title = "Reading"
        model.add()
        try await waitForIdle(model)
        let item = try XCTUnwrap(model.workspace?.inboxTasks.first)
        model.selection = item.key
        func current() throws -> AccountRecord {
            try XCTUnwrap(model.visibleRows.first { $0.id == item.key.id }?.record)
        }
        model.changeTitle(" ", of: item)
        model.changeTask(item, .priority(.high))
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertEqual(try current().priority, CapturePriority.none)
        model.changeTitle("Reading notes", of: item)
        model.changeTask(item, .priority(.high))
        try await waitForIdle(model)
        XCTAssertEqual(try current().priority, .high)
        XCTAssertEqual(try current().title, "Reading notes")
        model.showTaskProperties(try current())
        let editor = try XCTUnwrap(model.propertiesEditor)
        XCTAssertFalse(model.canChangeLists)
        editor.pinned = true
        editor.progress = "101"
        model.saveTaskProperties(editor)
        try await waitForIdle(model)
        XCTAssertEqual(editor.issue, .invalidProgress)
        XCTAssertFalse(try current().taskPinned)
        XCTAssertNil(try current().visibleProgress)
        try await render(AccountTaskPropertiesSheet(model: model, editor: editor), name: "properties-invalid", widths: [330])
        editor.progress = "40"
        XCTAssertNil(editor.issue)
        model.saveTaskProperties(editor)
        try await waitForIdle(model)
        XCTAssertNil(model.propertiesEditor)
        XCTAssertTrue(try current().taskPinned)
        XCTAssertEqual(try current().visibleProgress, 40)
        let presentation = AccountDetailPresentation()
        let panel = AccountPanel(model: model, presentation: presentation, openLocal: {})
        try await render(panel, name: "progress", widths: [1140, 581, 400]) { view, _ in
            presentation.show()
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(model.selection, item.key)
        }
        try await render(AccountPriorityChoices(selected: .high, choose: { _ in }), name: "priority", widths: [177])
        model.showTaskProperties(try current())
        let cancel = try XCTUnwrap(model.propertiesEditor)
        cancel.pinned = false
        cancel.progress = "100"
        model.cancelTaskProperties(cancel)
        model.saveTaskProperties(cancel)
        XCTAssertNil(model.propertiesEditor)
        model.showTaskProperties(try current())
        let apply = try XCTUnwrap(model.propertiesEditor)
        XCTAssertTrue(apply.pinned)
        XCTAssertEqual(apply.progress, "40")
        apply.progress = "100"
        model.saveTaskProperties(apply)
        try await waitForIdle(model)
        model.changeTask(try current(), .pin(false))
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.selection, item.key)
        let saved = try XCTUnwrap(reopened.workspace?.state.records[item.key])
        XCTAssertEqual(saved.priority, .high)
        XCTAssertEqual(saved.visibleProgress, 100)
        XCTAssertFalse(saved.taskPinned)
        XCTAssertFalse(saved.isClosed)
        reopened.changeTask(saved, .properties(pinned: false, progress: "0"))
        try await waitForIdle(reopened)
        XCTAssertNil(reopened.workspace?.state.records[item.key]?.visibleProgress)
        reopened.syncNow()
        try await waitForIdle(reopened)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testTrashCancellationUndoRestoreAndPermanentAbsenceThroughRestart() async throws {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Only run with an isolated TaskovskyNet service")
        }
        let root = try directory()
        let model = MacAccount(client: AccountClient(root: root))
        model.restore()
        try await waitForIdle(model)
        model.server = "http://127.0.0.1:55433"
        model.email = UUID().uuidString + "@example.invalid"
        model.password = UUID().uuidString
        model.authenticate(register: true)
        try await waitForIdle(model)
        for title in ["Check the desk", "Принять вахту 🌿"] {
            model.title = title
            model.add()
            try await waitForIdle(model)
        }
        model.syncNow()
        try await waitForIdle(model)
        let session = try XCTUnwrap(model.workspace)
        let first = try XCTUnwrap(session.inboxTasks.first { $0.title == "Check the desk" })
        let second = try XCTUnwrap(session.inboxTasks.first { $0.title == "Принять вахту 🌿" })
        model.selection = first.key
        model.changeTitle(" ", of: first)
        model.trashTask(first)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertEqual(model.selection, first.key)
        model.cancelDetail()
        model.requestTaskTrash(first)
        let cancel = try XCTUnwrap(model.taskRemovalPrompt)
        try await render(AccountTaskTrashSheet(model: model, prompt: cancel), name: "trash-row", widths: [336])
        model.cancelTaskRemoval(cancel)
        model.confirmTaskRemoval(cancel)
        XCTAssertNil(model.trashNotice)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.requestTaskTrash(first)
        let prompt = try XCTUnwrap(model.taskRemovalPrompt)
        model.confirmTaskRemoval(prompt)
        model.confirmTaskRemoval(prompt)
        try await waitForIdle(model)
        XCTAssertNil(model.selection)
        let undo = try XCTUnwrap(model.trashNotice)
        model.undoTrash(undo)
        try await waitForIdle(model)
        XCTAssertEqual(model.selection, first.key)
        XCTAssertNil(model.trashNotice)
        model.changeDescription("Logbook **entry** 🌿", of: first)
        model.trashTask(first)
        try await waitForIdle(model)
        XCTAssertNil(model.trashNotice)
        XCTAssertNil(model.detailDraft)
        model.showHistory(.trash)
        let discarded = try XCTUnwrap(model.visibleRows.first?.record)
        XCTAssertEqual(discarded.key, first.key)
        XCTAssertEqual(discarded.content, "Logbook **entry** 🌿")
        model.selection = first.key
        model.requestTaskPurge(discarded)
        let keep = try XCTUnwrap(model.taskRemovalPrompt)
        try await render(AccountTaskTrashSheet(model: model, prompt: keep), name: "trash-confirm", widths: [336, 340])
        model.cancelTaskRemoval(keep)
        model.confirmTaskRemoval(keep)
        XCTAssertEqual(model.selection, first.key)
        model.restoreTask(discarded, to: session.inbox)
        try await waitForIdle(model)
        XCTAssertTrue(model.visibleRows.isEmpty)
        XCTAssertNil(model.selection)
        try await render(AccountPanel(model: model, openLocal: {}), name: "trash-empty", widths: [1140, 400])
        model.navigate(to: session.inbox)
        model.selection = second.key
        let long = (1...42).map { "Inspection item \($0)" }.joined(separator: "\n")
        model.changeTitle(long, of: second)
        model.trashTask(second)
        try await waitForIdle(model)
        model.showHistory(.trash)
        model.selection = second.key
        let remove = try XCTUnwrap(model.visibleRows.first?.record)
        XCTAssertEqual(remove.key, second.key)
        model.syncNow()
        try await waitForIdle(model)
        let settled = try XCTUnwrap(model.visibleRows.first?.record)
        XCTAssertEqual(settled.key, remove.key)
        XCTAssertEqual(try settled.payload.encoded(), try remove.payload.encoded())
        XCTAssertGreaterThan(settled.version, remove.version)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        try await render(AccountPanel(model: model, openLocal: {}), name: "trash-item", widths: [1140, 581, 400])
        // A control retained from before sync cannot authorize deletion
        // of a newer confirmed version, even with identical text.
        model.requestTaskPurge(remove)
        let stale = try XCTUnwrap(model.taskRemovalPrompt)
        model.confirmTaskRemoval(stale)
        try await waitForIdle(model)
        XCTAssertTrue(model.taskRemovalPrompt === stale)
        XCTAssertEqual(stale.error, MacAccount.describe(ReplicaError.staleRecord))
        XCTAssertEqual(model.selection, settled.key)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(model.workspace?.state.records[settled.key]?.version, settled.version)
        model.cancelTaskRemoval(stale)
        let displayed = try XCTUnwrap(model.visibleRows.first?.record)
        XCTAssertEqual(displayed.version, settled.version)
        model.requestTaskPurge(displayed)
        let purge = try XCTUnwrap(model.taskRemovalPrompt)
        XCTAssertEqual(purge.task.title, long)
        try await render(AccountTaskTrashSheet(model: model, prompt: purge), name: "trash-long", widths: [336, 340])
        model.confirmTaskRemoval(purge)
        model.confirmTaskRemoval(purge)
        try await waitForIdle(model)
        XCTAssertNil(model.taskRemovalPrompt, purge.error ?? model.status)
        XCTAssertNil(model.selection)
        XCTAssertTrue(model.visibleRows.isEmpty)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true, model.status)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.navigation?.closedView, .trash)
        XCTAssertTrue(reopened.visibleRows.isEmpty)
        let state = try XCTUnwrap(reopened.workspace?.state)
        XCTAssertEqual(state.drafts, 0)
        XCTAssertTrue(state.pending.isEmpty)
        XCTAssertTrue(state.records[second.key]?.deleted ?? true)
        XCTAssertEqual(state.records[first.key]?.content, "Logbook **entry** 🌿")
        XCTAssertFalse(try XCTUnwrap(state.records[first.key]).isTrashed)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testChecklistDateCancelStageStaleClearAndDeliveryReceipts() async throws {
        let (directory, model, session) = try await populatedAccount(board: true)
        model.navigate(to: "A-board")
        let task = try XCTUnwrap(model.visibleRows.first { $0.id == "B-next" }?.record)
        model.selection = task.key
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-03-17T15:00:00Z"))
        let alarm = try XCTUnwrap(ChecklistAlarm.plan(session.state, zone: .gmt).first { $0.id.task == task.key.id })
        XCTAssertEqual(alarm.id.instant, date)
        model.chooseChecklistDate("dated", in: task, zone: .gmt)
        let cancel = try XCTUnwrap(model.checklistDate)
        cancel.time(531)
        try await render(AccountChecklistDateSheet(model: model, editor: cancel), name: "check-date", widths: [336])
        model.cancelChecklistDate(cancel)
        model.saveChecklistDate(cancel, clear: true)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.chooseChecklistDate("checked", in: task, zone: .gmt)
        let silent = try XCTUnwrap(model.checklistDate)
        XCTAssertFalse(silent.eligible)
        model.cancelChecklistDate(silent)
        model.chooseChecklistDate("dated", in: task, zone: .gmt)
        let editor = try XCTUnwrap(model.checklistDate)
        XCTAssertTrue(editor.eligible)
        editor.time(nil)
        model.saveChecklistDate(editor)
        try await waitForIdle(model)
        let allDay = try XCTUnwrap(model.workspace?.state.records[task.key])
        XCTAssertEqual(allDay.payload["checklist"]?.array?.first?["schedule"]?["mode"], .string("allDay"))
        model.checklistAlarms.tick(at: date, zone: .gmt)
        XCTAssertNil(model.checklistAlarms.visible)
        model.chooseChecklistDate("dated", in: task, zone: .gmt)
        let stale = try XCTUnwrap(model.checklistDate)
        model.saveChecklistDate(stale, clear: true)
        try await waitForIdle(model)
        XCTAssertNotNil(stale.error)
        XCTAssertTrue(model.checklistDate === stale)
        model.cancelChecklistDate(stale)
        model.chooseChecklistDate("dated", in: allDay, zone: .gmt)
        model.saveChecklistDate(try XCTUnwrap(model.checklistDate), clear: true)
        try await waitForIdle(model)
        let cleared = try XCTUnwrap(model.workspace?.state.records[task.key])
        XCTAssertNil(cleared.payload["checklist"]?.array?.first?["schedule"])
        XCTAssertEqual(cleared.payload["checklist"]?.array?.last, task.payload["checklist"]?.array?.last)
        model.checklistAlarms.tick(at: date, zone: .gmt)
        XCTAssertNil(model.checklistAlarms.visible)
        model.chooseChecklistDate("dated", in: cleared, zone: .gmt, now: date)
        let timed = try XCTUnwrap(model.checklistDate)
        timed.time(900)
        model.saveChecklistDate(timed)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        let owner = try XCTUnwrap(model.workspace)
        XCTAssertTrue(owner.state.pending.isEmpty)
        XCTAssertEqual(try owner.state.records[task.key]?.payload.encoded(), try task.payload.encoded())
        let alerts = model.checklistAlarms
        alerts.tick(at: date.addingTimeInterval(-1), zone: .gmt)
        XCTAssertNil(alerts.visible)
        alerts.tick(at: date, zone: .gmt)
        XCTAssertEqual(alerts.visible, alarm)
        try await render(AccountPanel(model: model, openLocal: {}), name: "check-alarm", widths: [1140, 400])
        alerts.dismiss(alarm)
        alerts.tick(at: date.addingTimeInterval(1), zone: .gmt)
        XCTAssertNil(alerts.visible)
        XCTAssertFalse(alerts.failed)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.selection, task.key)
        reopened.checklistAlarms.tick(at: date.addingTimeInterval(2), zone: .gmt)
        XCTAssertNil(reopened.checklistAlarms.visible)
        XCTAssertFalse(reopened.checklistAlarms.failed)
        let alternate = try self.directory()
        let other = AccountWorkspace(session: UUID(), profile: owner.profile, email: owner.email, inbox: owner.inbox,
                                     state: owner.state, profileDirectory: alternate)
        let path = alternate.appending(path: "ChecklistAlarms")
        try Data().write(to: path)
        alerts.update(other, zone: .gmt)
        alerts.tick(at: date, zone: .gmt)
        XCTAssertTrue(alerts.failed)
        XCTAssertNil(alerts.visible)
        try FileManager.default.removeItem(at: path)
        alerts.tick(at: date, zone: .gmt)
        XCTAssertEqual(alerts.visible, alarm)
        XCTAssertFalse(alerts.failed)
        alerts.update(nil)
        XCTAssertNil(alerts.visible)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testChecklistDropUsesVisibleRowHalvesAndRejectsClippedAndMissingTargets() {
        let drop = AccountChecklistDrop()
        drop.viewport = CGRect(x: 60, y: 120, width: 300, height: 190)
        drop.rows = ["top": CGRect(x: 70, y: 100, width: 260, height: 90),
                     "bottom": CGRect(x: 70, y: 190, width: 260, height: 42)]
        func hit(_ x: CGFloat, _ y: CGFloat) -> AccountChecklistDrop.Spot? {
            drop.hit(CGPoint(x: x, y: y), ids: ["top", "bottom"])
        }
        XCTAssertNil(hit(100, 119))
        XCTAssertNil(hit(331, 140))
        XCTAssertNil(hit(130, 232))
        XCTAssertEqual(hit(129, 144), .init(id: "top", above: true))
        XCTAssertEqual(hit(129, 145), .init(id: "top", above: false))
        XCTAssertEqual(hit(129, 190), .init(id: "bottom", above: true))
        XCTAssertEqual(hit(129, 224), .init(id: "bottom", above: false))
        XCTAssertNil(drop.hit(CGPoint(x: 129, y: 145), ids: ["bottom"]))
    }

    func testChecklistDropVisibleGripUsesSharedCoordinatesAtBothWidths() async throws {
        let (_, model, owner) = try await populatedAccount(transfer: true)
        let root = try XCTUnwrap(model.visibleRows.first { $0.id == "A-due" }?.record)
        let target = try XCTUnwrap(model.visibleRows.first { $0.id == "T-target" }?.record)
        model.selection = target.key
        model.recordScroll(session: owner.session, project: owner.inbox, closedView: nil, id: root.key.id, offset: 0)
        let presentation = AccountDetailPresentation()
        try await render(AccountPanel(model: model, presentation: presentation, openLocal: {}),
                         name: "checklist-source-grip", widths: [400, 1140]) { view, width in
            presentation.show()
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            let tree = model.branchDrop
            let grip = try XCTUnwrap(tree.grips[root.key])
            XCTAssertTrue(tree.exposed.contains(CGPoint(x: grip.midX, y: grip.midY)))
            XCTAssertGreaterThanOrEqual(grip.minX, tree.exposed.minX)
            XCTAssertLessThanOrEqual(grip.maxX, tree.exposed.maxX)
            XCTAssertEqual(tree.exposed.maxX, width == 400 ? 40 : tree.viewport.maxX, accuracy: 0.5)
            XCTAssertFalse(tree.exposed.contains(CGPoint(x: model.checklistDrop.viewport.midX, y: grip.midY)))
        }
        model.signOut()
        try await waitForIdle(model)
    }

    func testChecklistDropConfirmsBothHalvesAndRetainsProjectedIDsThroughSyncAndRestart() async throws {
        let (directory, model, session) = try await populatedAccount(transfer: true)
        XCTAssertTrue(session.supportsChecklistTransfers)
        func task(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(model.workspace?.state.records.values.first { $0.key.kind == "task" && $0.key.id == id })
        }
        let target = try task("T-target")
        let root = try task("T-root")
        let last = try task("A-Inbox")
        model.selection = target.key
        let drop = model.checklistDrop
        drop.show(target.key)
        drop.viewport = CGRect(x: 100, y: 100, width: 300, height: 140)
        drop.rows = ["dated": CGRect(x: 110, y: 110, width: 270, height: 42),
                     "checked": CGRect(x: 110, y: 152, width: 270, height: 42)]
        for invalid in [target, try task("T-parent"), try task("T-child"), try task("A-journal")] {
            drop.begin(invalid, in: model)
            XCTAssertNil(drop.drag)
        }
        drop.begin(root, in: model)
        drop.update(CGPoint(x: 150, y: 120))
        XCTAssertEqual(drop.spot, .init(id: "dated", above: true))
        drop.cancel()
        drop.release(in: model)
        XCTAssertNil(model.checklistTransferPrompt)
        drop.begin(root, in: model)
        drop.step(1)
        drop.step(1)
        XCTAssertEqual(drop.spot, .init(id: "dated", above: false))
        drop.release(in: model)
        let cancel = try XCTUnwrap(model.checklistTransferPrompt)
        try await render(AccountChecklistTransferSheet(model: model, prompt: cancel),
                         name: "checklist-drop-confirmation", widths: [340])
        model.cancelChecklistTransfer(cancel)
        model.confirmChecklistTransfer(cancel)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        drop.begin(root, in: model)
        drop.update(CGPoint(x: 150, y: 125))
        drop.release(in: model)
        model.confirmChecklistTransfer(try XCTUnwrap(model.checklistTransferPrompt))
        try await waitForIdle(model)
        XCTAssertNil(model.checklistTransferPrompt)
        drop.begin(last, in: model)
        drop.update(CGPoint(x: 250, y: 190))
        drop.release(in: model)
        let below = try XCTUnwrap(model.checklistTransferPrompt)
        XCTAssertFalse(below.move.above)
        XCTAssertEqual(below.move.anchor, "checked")
        model.confirmChecklistTransfer(below)
        try await waitForIdle(model)
        let result = try task("T-target")
        let list = try XCTUnwrap(PersonalChecklist(result))
        XCTAssertEqual(list.entries.map(\.title), [
            "Check the desk", root.content ?? "", "Radio", "Spare radio", "Read temperature", "Read pressure",
            "Gauge 1", "Record reading", "Launch the survey", "Check the air pressure", "Survey route"
        ])
        XCTAssertEqual(list.checkedCount, 3)
        XCTAssertEqual(list.entries[8].id, "dated")
        XCTAssertEqual(list.entries[9].id, "checked")
        XCTAssertEqual(Set(list.entries.map(\.id)).count, 11)
        XCTAssertEqual(result.visibleProgress, 35)
        XCTAssertEqual(result.content, target.content)
        XCTAssertEqual(model.selection, target.key)
        for id in ["T-root", "T-first", "T-child", "T-level", "A-Inbox"] { XCTAssertTrue(try task(id).isTrashed) }
        XCTAssertFalse(try task("T-parent").isTrashed)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(model.workspace?.state.drafts, 0)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertTrue(reopened.workspace?.supportsChecklistTransfers == true)
        let saved = try XCTUnwrap(reopened.workspace?.state.records[target.key])
        XCTAssertEqual(saved.version, target.version + 2)
        XCTAssertEqual(PersonalChecklist(saved), list)
        XCTAssertEqual(reopened.selection, target.key)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "checklist-drop-result", widths: [1140, 945, 400])
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testChecklistInsertionUsesVariableRowBoundsAndRejectsCancelledOrStaleDrop() {
        let ids = ["first", "second", "third"]
        let frames = ["first": CGRect(x: 0, y: 0, width: 250, height: 85),
                      "second": CGRect(x: 0, y: 85, width: 250, height: 42),
                      "third": CGRect(x: 0, y: 127, width: 250, height: 42)]
        var drag = ChecklistReorder(source: "second", ids: ids)
        for point in [CGPoint(x: 249, y: 44), CGPoint(x: 250, y: 20), CGPoint(x: -1, y: 0),
                      CGPoint(x: 8, y: 171), CGPoint(x: 12, y: 90), CGPoint(x: 10, y: 138)] {
            drag.update(point, frames: frames)
            XCTAssertNil(drag.destination(in: ids))
        }
        drag.update(CGPoint(x: 10, y: 153), frames: frames)
        XCTAssertEqual(drag.destination(in: ids), 2)
        XCTAssertEqual(drag.line, 169)
        drag.update(CGPoint(x: 10, y: 30), frames: frames)
        XCTAssertEqual(drag.destination(in: ids), 0)
        XCTAssertEqual(drag.line, 0)
        XCTAssertNil(drag.destination(in: Array(ids.reversed())))
        drag.cancel()
        drag.update(CGPoint(x: 10, y: 30), frames: frames)
        XCTAssertNil(drag.destination(in: ids))
        XCTAssertNil(drag.slot)
    }

    func testChecklistConversionDateWarningProtectedDraftAndEmptyRestart() async throws {
        let (directory, model, _) = try await populatedAccount(board: true)
        model.navigate(to: "A-board")
        let dated = try XCTUnwrap(model.visibleRows.first { $0.id == "B-next" }?.record)
        model.selection = dated.key
        let rows = try XCTUnwrap(PersonalChecklist(dated))
        model.switchChecklist(dated)
        let cancel = try XCTUnwrap(model.checklistWarning)
        try await render(AccountChecklistWarning(model: model, change: cancel),
                         name: "checklist-switch-warning", widths: [320])
        model.cancelChecklistSwitch(cancel)
        model.confirmChecklistSwitch(cancel)
        XCTAssertNil(model.checklistWarning)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.switchChecklist(dated)
        let confirm = try XCTUnwrap(model.checklistWarning)
        model.confirmChecklistSwitch(confirm)
        try await waitForIdle(model)
        XCTAssertNil(model.checklistFailure)
        let text = try XCTUnwrap(model.workspace?.state.records[dated.key])
        XCTAssertFalse(try XCTUnwrap(PersonalChecklist(text)).isVisible)
        XCTAssertTrue(text.content?.contains("\r\n  \r\n") == true)
        XCTAssertFalse(text.supportsDescriptionEdit)
        try await render(AccountPanel(model: model, openLocal: {}), name: "checklist-switched", widths: [1140, 400])
        model.switchChecklist(text)
        try await waitForIdle(model)
        let restored = try XCTUnwrap(model.workspace?.state.records[dated.key])
        XCTAssertEqual(PersonalChecklist(restored), rows)
        XCTAssertEqual(restored.content, dated.content)
        model.navigate(to: try XCTUnwrap(model.workspace?.inbox))
        XCTAssertNil(model.lastConversion)
        let task = try XCTUnwrap(model.visibleRows.first { $0.id == "A-due" }?.record)
        model.selection = task.key
        model.changeDescription("[Keep](attachment:abc)", of: task)
        model.switchChecklist(task)
        XCTAssertNotNil(model.checklistFailure)
        XCTAssertEqual(model.detailDraft?.text.content, "[Keep](attachment:abc)")
        model.cancelDetail()
        XCTAssertNil(model.checklistFailure)
        model.changeDescription("Read the gauge\n- [x] Check the radio\nLog the weather", of: task)
        model.switchChecklist(task)
        try await waitForIdle(model)
        let active = try XCTUnwrap(model.workspace?.state.records[task.key])
        var entries = try XCTUnwrap(PersonalChecklist(active))
        XCTAssertEqual(entries.checkedCount, 1)
        XCTAssertNil(model.detailDraft)
        try await render(AccountPanel(model: model, openLocal: {}), name: "checklist-converted", widths: [1140, 400]) { panel, width in
            guard width == 1140 else { return }
            let first = try XCTUnwrap(entries.entries.first)
            let field = try XCTUnwrap(self.editableFields(in: panel).first { $0.accessibilityIdentifier() == "ChecklistTitle-" + first.id })
            // The converted row requests focus after the SwiftUI task yields,
            // then AppKit installs its field editor on the next main queue turn.
            for _ in 0..<50 where field.currentEditor() == nil {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertNotNil(field.currentEditor())
            XCTAssertEqual(field.currentEditor()?.selectedRange.location, 0)
        }
        for item in entries.entries { try entries.remove(item.id) }
        model.changeChecklist(entries, of: active, commit: true)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertNil(reopened.lastConversion)
        XCTAssertEqual(reopened.selection, task.key)
        let empty = try XCTUnwrap(reopened.workspace?.state.records[task.key])
        let list = try XCTUnwrap(PersonalChecklist(empty))
        XCTAssertTrue(list.isVisible)
        XCTAssertEqual(list.entries.count, 0)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "checklist-empty", widths: [400])
        reopened.switchChecklist(empty)
        try await waitForIdle(reopened)
        reopened.syncNow()
        try await waitForIdle(reopened)
        let plain = try XCTUnwrap(reopened.workspace?.state.records[task.key])
        XCTAssertFalse(try XCTUnwrap(PersonalChecklist(plain)).isVisible)
        XCTAssertEqual(plain.content, task.content)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testChecklistTitleFocusCancellationValidationAndBoardRestart() async throws {
        let (directory, model, session) = try await populatedAccount(board: true)
        model.navigate(to: "A-board")
        let task = try XCTUnwrap(model.visibleRows.first { $0.id == "B-next" }?.record)
        model.selection = task.key
        let original = try XCTUnwrap(PersonalChecklist(task))
        XCTAssertEqual(original.entries.map(\.id), ["dated", "checked"])
        try await render(AccountChecklistView(model: model, task: task).padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading),
                         name: "checklist-keyboard", widths: [340]) { panel, _ in
            let window = try XCTUnwrap(panel.window)
            let field = try XCTUnwrap(self.editableFields(in: panel).first { $0.accessibilityIdentifier() == "ChecklistTitle-checked" })
            XCTAssertTrue(window.makeFirstResponder(field))
            let input = try XCTUnwrap(field.currentEditor() as? NSTextView)
            let editor = try XCTUnwrap(field.delegate as? AccountChecklistField.Editor)
            input.setSelectedRange(NSRange(location: 1, length: 0))
            XCTAssertTrue(editor.control(field, textView: input, doCommandBy: #selector(NSResponder.insertNewline(_:))))
            try await Task.sleep(for: .milliseconds(90))
            let blank = try XCTUnwrap(self.editableFields(in: panel).first { $0.stringValue.isEmpty })
            let inserted = try XCTUnwrap(blank.currentEditor() as? NSTextView)
            let transient = try XCTUnwrap(blank.delegate as? AccountChecklistField.Editor)
            XCTAssertTrue(transient.control(blank, textView: inserted, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
            try await Task.sleep(for: .milliseconds(90))
            XCTAssertNotNil(field.currentEditor())
            XCTAssertEqual(self.editableFields(in: panel).count, 2)
            XCTAssertNil(model.detailDraft)
        }
        var invalid = original
        try invalid.rename("checked", to: "   ")
        model.changeChecklist(invalid, of: task, commit: false)
        model.moveChecklistItem("checked", to: 0, in: invalid, of: task)
        try await waitForIdle(model)
        XCTAssertEqual(model.detailDraft?.checklistError, "checked")
        XCTAssertEqual(model.detailDraft?.text.checklist, invalid)
        model.navigate(to: session.inbox)
        try await waitForIdle(model)
        XCTAssertEqual(model.selection, task.key)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.cancelDetail()
        var edited = original
        try edited.rename("dated", to: "Inspect 🌿 the antenna and check the test signal at the backup station")
        try edited.rename("checked", to: "Проверить давление")
        try edited.toggle("dated")
        model.changeDescription("Keep **Markdown** intact.\nExtra line", of: task)
        model.changeChecklist(edited, of: task, commit: true)
        try await waitForIdle(model)
        XCTAssertNil(model.detailDraft)
        XCTAssertEqual(edited.checkedCount, 2)
        let saved = try XCTUnwrap(model.workspace?.state.records[task.key])
        XCTAssertEqual(PersonalChecklist(saved), edited)
        model.moveChecklistItem("checked", to: 0, in: edited, of: saved)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.selection, task.key)
        let item = try XCTUnwrap(reopened.workspace?.state.records[task.key])
        try edited.move("checked", to: 0)
        XCTAssertEqual(PersonalChecklist(item), edited)
        XCTAssertEqual(item.visibleProgress, 40)
        XCTAssertEqual(item.content, "Keep **Markdown** intact.\nExtra line")
        XCTAssertEqual(reopened.workspace?.state.drafts, session.state.drafts)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "checklist-board", widths: [1140, 945, 400])
        try await render(AccountChecklistView(model: reopened, task: item).padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading),
                         name: "checklist-wrapped", widths: [400, 340]) { panel, _ in
            let fields = self.editableFields(in: panel)
            XCTAssertEqual(fields.count, 2)
            let dated = try XCTUnwrap(fields.first { $0.accessibilityIdentifier() == "ChecklistTitle-dated" })
            XCTAssertGreaterThan(dated.bounds.height, 25)
        }
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testProjectEmptyStateArtworkAndLocalizedHintsFit() async throws {
        for ru in [false, true] {
            let panel = HStack(spacing: 0) {
                AccountEmptyList(kind: .inbox, ru: ru).frame(width: 254)
                AccountEmptyList(kind: .list, ru: ru).frame(width: 254)
                AccountEmptyList(kind: .notes, ru: ru).frame(width: 254)
                AccountEmptyList(kind: .completed, ru: ru).frame(width: 254)
            }
            try await render(panel, name: ru ? "replacement-hints-ru" : "replacement-hints",
                             widths: [1016], fittingHeight: 240...300, dark: ru)
        }
    }

    func testInboxReplacementCancelsBeforeSaveAndCapturesOnlyToReplacementAfterRestart() async throws {
        let (root, initial, session) = try await populatedAccount(inboxReplacement: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let inbox = session.inbox
        let target = "I-desk"
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: session.profile.origin))
        XCTAssertEqual(model.navigation?.project, inbox)
        XCTAssertEqual(model.lists?.defaultProjectID, inbox)
        XCTAssertTrue(model.visibleInSidebar(inbox))
        model.manageSmart(.settings)
        let manager = try XCTUnwrap(model.smartManager)
        manager.selection = .inbox
        model.displayInbox(.hide, in: manager)
        let staged = try XCTUnwrap(model.inboxReplacement)
        staged.choice = target
        model.acceptInboxReplacement(staged)
        XCTAssertEqual(manager.draft.inboxDisplay, .hide)
        XCTAssertTrue(model.visibleInSidebar(inbox))
        try await render(AccountSmartManagerPanel(model: model, editor: manager), name: "replacement-manager",
                         widths: [364], fittingHeight: 310...535)
        model.closeSmartManager(manager, save: false)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(model.smartPreferences.inboxDisplay, .show)
        model.displayInbox(.auto)
        XCTAssertFalse(model.visibleInSidebar(inbox))
        XCTAssertEqual(model.inboxNavigationTarget, inbox)
        model.displayInbox(.show)
        XCTAssertTrue(model.visibleInSidebar(inbox))
        func exercise(_ prompt: AccountInboxReplacement, accept: Bool) async throws {
            let panel = AccountInboxReplacementPanel(model: model, prompt: prompt)
            let host = NSHostingView(rootView: panel)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(260))
            let field = try XCTUnwrap(window.firstResponder as? AccountChoiceField.Control)
            XCTAssertEqual(field.accessibilityIdentifier(), "ReplacementDefault")
            XCTAssertEqual(field.numberOfItems, 2)
            func press(_ code: UInt16, _ characters: String) async throws {
                let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil,
                                                        characters: characters, charactersIgnoringModifiers: characters,
                                                        isARepeat: false, keyCode: code))
                window.sendEvent(key)
                try await Task.sleep(for: .milliseconds(120))
            }
            if accept {
                try await press(125, "\u{f701}")
                XCTAssertTrue(prompt.isValid(in: model.lists))
                XCTAssertEqual(prompt.choice, target)
                try await press(126, "\u{f700}")
                XCTAssertFalse(prompt.isValid(in: model.lists))
                try await press(125, "\u{f701}")
                XCTAssertTrue(prompt.isValid(in: model.lists))
                try await press(36, "\r")
            } else {
                try await press(53, "\u{1b}")
            }
            try await waitForIdle(model)
            XCTAssertNil(model.inboxReplacement)
        }
        model.displayInbox(.hide)
        let cancel = try XCTUnwrap(model.inboxReplacement)
        XCTAssertEqual(cancel.choice, inbox)
        model.acceptInboxReplacement(cancel)
        XCTAssertTrue(model.inboxReplacement === cancel)
        try await render(AccountInboxReplacementPanel(model: model, prompt: cancel), name: "replacement-unchanged",
                         widths: [364], fittingHeight: 135...320)
        try await exercise(cancel, accept: false)
        XCTAssertTrue(model.visibleInSidebar(inbox))
        XCTAssertEqual(model.lists?.defaultProjectID, inbox)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.displayInbox(.hide)
        let next = try XCTUnwrap(model.inboxReplacement)
        next.choice = "missing"
        model.acceptInboxReplacement(next)
        XCTAssertTrue(model.inboxReplacement === next)
        next.choice = target
        try await render(AccountInboxReplacementPanel(model: model, prompt: next).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "replacement-chosen", widths: [364], fittingHeight: 135...320, dark: true)
        next.choice = inbox
        try await exercise(next, accept: true)
        XCTAssertTrue(model.hidesInbox)
        XCTAssertEqual(model.inboxNavigationTarget, target)
        XCTAssertEqual(model.navigation?.project, target)
        XCTAssertEqual(model.inlineDefaultList?.key.id, target)
        XCTAssertEqual(model.workspace?.state.pending.map(\.id), ["captureDefaults"])
        XCTAssertTrue(model.allowsInlineCapture)
        try await render(AccountPanel(model: model, openLocal: {}).frame(width: 1024, height: 768),
                         name: "replacement-empty", widths: [1024], fittingHeight: 768...768)
        let service = SearchReplayTransport(origin: session.profile.origin)
        let restored = try await launch(service)
        XCTAssertFalse(restored.visibleInSidebar(inbox))
        XCTAssertEqual(restored.navigation?.project, target)
        XCTAssertEqual(restored.lists?.defaultProjectID, target)
        try await render(AccountPanel(model: restored, openLocal: {}), name: "replacement-inline", widths: [400]) { view, _ in
            let field = try XCTUnwrap(self.editableFields(in: view).first { $0.delegate is AccountCaptureEditor })
            let editor = try XCTUnwrap(field.delegate as? AccountCaptureEditor)
            let window = try XCTUnwrap(view.window)
            XCTAssertTrue(window.makeFirstResponder(field))
            let input = try XCTUnwrap(field.currentEditor() as? NSTextView)
            input.insertText("Record parcel manifest", replacementRange: input.selectedRange())
            XCTAssertTrue(editor.control(field, textView: input, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        }
        try await waitForIdle(restored)
        let item = try XCTUnwrap(restored.visibleRows.first?.record, restored.status)
        XCTAssertEqual(item.projectID, target)
        XCTAssertEqual(item.title, "Record parcel manifest")
        XCTAssertTrue(restored.workspace?.inboxTasks.isEmpty == true)
        await service.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        XCTAssertFalse(restored.workspace?.state.pending.isEmpty == true)
        let first = await service.changes
        let responses = await service.replies
        XCTAssertEqual(responses.count, 1)
        let online = SearchReplayTransport(origin: session.profile.origin)
        await online.connect(dropping: false)
        let finished = try await launch(online)
        finished.syncNow()
        try await waitForIdle(finished)
        let server = try XCTUnwrap(finished.workspace)
        XCTAssertTrue(server.state.pending.isEmpty, finished.status)
        let retry = await online.changes
        XCTAssertEqual(first.first, retry.first)
        XCTAssertEqual(finished.visibleRows.map(\.record.key), [item.key])
        XCTAssertFalse(finished.visibleInSidebar(inbox))
        XCTAssertTrue(finished.lists?.projectsByID[inbox]?.isInbox == true)
        XCTAssertEqual(server.state.records[item.key]?.projectID, target)
        XCTAssertEqual(server.preferencePayload("captureDefaults")?["value"]?["projectId"], .string(target))
        try await render(AccountPanel(model: finished, openLocal: {}), name: "replacement-captured", widths: [1440, 946, 581, 400])
        finished.displayInbox(.show)
        XCTAssertTrue(finished.visibleInSidebar(inbox))
        finished.navigate(to: inbox)
        XCTAssertTrue(finished.visibleRows.isEmpty)
        finished.displayInbox(.hide)
        XCTAssertNil(finished.inboxReplacement)
        XCTAssertEqual(finished.navigation?.project, target)
        XCTAssertTrue(finished.workspace?.state.pending.isEmpty == true)
        finished.signOut()
        try await waitForIdle(finished)
        signedOut = true
    }

    func testBoardRankInsertionAcrossLanesAndIndependentDownload() async throws {
        let (root, first, owner) = try await populatedAccount(cardRanks: true)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        XCTAssertEqual(first.workspace?.session, owner.session)
        let project = "B-log"
        func launch(_ transport: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in transport })
            model.restore()
            try await waitForIdle(model)
            model.navigate(to: project)
            try await waitForIdle(model)
            return model
        }
        func board(_ model: MacAccount) throws -> PersonalBoard {
            try XCTUnwrap(model.lists?.boards[project])
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        let source = try XCTUnwrap(model.visibleRows.first { $0.id == "B-move" }?.record)
        let later = try XCTUnwrap(model.visibleRows.first { $0.id == "B-later" }?.record)
        let lanes = try board(model).lanes
        let firstLane = try XCTUnwrap(lanes.first)
        let secondLane = try XCTUnwrap(lanes.last)
        func check(_ model: MacAccount, rank: String, column: String, title: String = "Inspect the breakwater") throws {
            let state = try XCTUnwrap(model.workspace?.state)
            var payload = try XCTUnwrap(source.payload.object)
            payload["cardOrder"] = .string(rank)
            payload["columnId"] = .string(column)
            payload["title"] = .string(title)
            XCTAssertEqual(try state.records[source.key]?.payload.encoded(), try WireValue.object(payload).encoded(), model.status)
            XCTAssertEqual(state.records.count, owner.state.records.count)
            for (key, image) in owner.state.records where key != source.key {
                XCTAssertEqual(state.records[key]?.version, image.version)
                XCTAssertEqual(try state.records[key]?.payload.encoded(), try image.payload.encoded())
            }
        }
        func drag(_ model: MacAccount, width: Int, cross: Bool, below: Bool, cancel: Bool, label: String) async throws {
            let drop = model.boardDrop
            let workspace = try XCTUnwrap(model.workspace)
            let view = AccountBoard(model: model, workspace: workspace, board: try board(model), showDetail: {})
                .frame(width: CGFloat(width), height: 380)
                .background(Color(nsColor: .windowBackgroundColor))
            let host = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 380),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: width < 500 ? .darkAqua : .aqua)
            window.contentView = host
            window.center()
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(250))
            func mouse(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: point.x, y: 380 - point.y),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(85))
            }
            func capture(_ name: String) throws {
                guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: rep)
                let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                try data.write(to: URL(filePath: path).appending(path: "ranks-" + name + ".png"), options: .withoutOverwriting)
            }
            func center(_ frame: CGRect) -> CGPoint { .init(x: frame.midX, y: frame.midY) }
            let start = center(try XCTUnwrap(drop.frames[.card(source.key)]))
            let anchor = try XCTUnwrap(drop.frames[.card(later.key)])
            let target = try XCTUnwrap(drop.frames[.lane(secondLane.target)])
            let point = cross ? center(target) : CGPoint(x: anchor.midX, y: anchor.minY + anchor.height * (below ? 0.78 : 0.22))
            try capture(label + "-before")
            try await mouse(.leftMouseDown, start)
            try await mouse(.leftMouseDragged, CGPoint(x: start.x + 12, y: start.y))
            XCTAssertEqual(drop.drag?.card.key, source.key)
            if width < 500 {
                try await mouse(.leftMouseDragged, CGPoint(x: CGFloat(width) - 5, y: 170))
                try await Task.sleep(for: .milliseconds(240))
                XCTAssertLessThan(try XCTUnwrap(drop.frames[.lane(secondLane.target)]).minX, target.minX)
            }
            let end = width < 500 ? CGPoint(x: CGFloat(width) - 35, y: 165) : point
            try await mouse(.leftMouseDragged, end)
            XCTAssertEqual(drop.preview?.target, cross ? secondLane.target : firstLane.target)
            XCTAssertEqual(drop.preview?.anchor?.key, cross ? nil : later.key)
            XCTAssertEqual(drop.preview?.after, cross || below)
            try capture(label + "-held")
            if cancel {
                let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
                window.sendEvent(escape)
                try await Task.sleep(for: .milliseconds(70))
                XCTAssertNil(drop.drag)
                try await mouse(.leftMouseDragged, end)
                XCTAssertNil(drop.drag)
                try capture(label + "-cancelled")
            }
            try await mouse(.leftMouseUp, end)
            try await waitForIdle(model)
            XCTAssertNil(drop.drag)
            XCTAssertNil(drop.preview)
            if label == "insert" {
                let space = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
                window.sendEvent(space)
                try await Task.sleep(for: .milliseconds(100))
                XCTAssertEqual(model.selection, source.key)
            }
        }
        try check(model, rank: "3072", column: "B-watch")
        try await drag(model, width: 380, cross: true, below: false, cancel: true, label: "edge")
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        try await drag(model, width: 620, cross: false, below: false, cancel: false, label: "insert")
        try check(model, rank: "1536", column: "B-watch")
        XCTAssertEqual(try board(model).lanes.first?.cards.map(\.id), ["B-early", "B-move", "B-later"])
        let reopened = try await launch(SearchReplayTransport(origin: origin))
        try check(reopened, rank: "1536", column: "B-watch")
        try await drag(reopened, width: 620, cross: false, below: true, cancel: false, label: "after")
        try check(reopened, rank: "268437504", column: "B-watch")
        try await drag(reopened, width: 620, cross: true, below: false, cancel: false, label: "cross")
        try check(reopened, rank: "0", column: "B-next")
        let http = SearchReplayTransport(origin: origin)
        let restored = try await launch(http)
        try check(restored, rank: "0", column: "B-next")
        XCTAssertEqual(try board(restored).lanes.last?.cards.map(\.id), ["B-move"])
        try await drag(restored, width: 620, cross: false, below: false, cancel: false, label: "return")
        try check(restored, rank: "1536", column: "B-watch")
        let inserted = try XCTUnwrap(restored.workspace?.state.records[source.key])
        restored.selection = inserted.key
        restored.changeTitle("  ", of: inserted)
        restored.saveDetail()
        try await waitForIdle(restored)
        XCTAssertNotNil(restored.detailDraft?.error)
        restored.cancelDetail()
        try check(restored, rank: "1536", column: "B-watch")
        restored.changeTitle("Inspect outer breakwater", of: inserted)
        restored.saveDetail()
        try await waitForIdle(restored)
        try check(restored, rank: "1536", column: "B-watch", title: "Inspect outer breakwater")
        try await render(AccountPanel(model: restored, openLocal: {}), name: "ranks-detail", widths: [1440, 1024])
        await http.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let initial = await http.changes
        XCTAssertEqual(initial.count, 1)
        XCTAssertEqual(try XCTUnwrap(restored.workspace).state.pending, [source.key])
        let online = SearchReplayTransport(origin: origin)
        await online.connect(dropping: false)
        let final = try await launch(online)
        final.syncNow()
        try await waitForIdle(final)
        let replay = await online.changes
        XCTAssertEqual(initial.first, replay.first)
        let writes = try replay.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(writes.map { $0["entityId"] }, Array(repeating: .string(source.key.id), count: 5))
        XCTAssertEqual(writes.compactMap { $0["payload"]?["cardOrder"]?.string },
                       ["1536", "268437504", "0", "1536", "1536"])
        try check(final, rank: "1536", column: "B-watch", title: "Inspect outer breakwater")
        XCTAssertTrue(try XCTUnwrap(final.workspace).state.pending.isEmpty, final.status)
        XCTAssertEqual(final.workspace?.state.drafts, 0)
        final.signOut()
        try await waitForIdle(final)
        let (_, clean, _) = try await populatedAccount(cardRanks: true)
        XCTAssertEqual(clean.workspace?.state.records[source.key]?.version, 6)
        clean.navigate(to: project)
        try check(clean, rank: "1536", column: "B-watch", title: "Inspect outer breakwater")
        XCTAssertEqual(try board(clean).lanes.first?.cards.map(\.id), ["B-early", "B-move", "B-later"])
        try await render(AccountPanel(model: clean, openLocal: {}), name: "ranks-fresh", widths: [1440, 400])
        clean.signOut()
        try await waitForIdle(clean)
    }

    func testTimelineDayWidthsGrowOnlyForDays() {
        let scales = PersonalProjectTimeline.Scale.allCases
        XCTAssertEqual(scales.map { $0.dayWidth(available: 420) }, [48, 23, 12, 4])
        XCTAssertEqual(scales.map { $0.dayWidth(available: 960) }, [80, 23, 12, 4])
    }

    func testTimelineTrayTargetsRespectThePinnedLaneScrollAndDateLimits() throws {
        let first = try XCTUnwrap(AccountDay("2026-03-02"))
        let days = (0..<28).compactMap { first.adding(days: $0) }
        let frame = CGRect(x: 10, y: 20, width: 600, height: 300)
        let grid = AccountTimelineDrop.Grid(frame: frame, offset: CGPoint(x: 96, y: 34), step: 48, days: days, rows: 2)
        XCTAssertNil(grid.target(at: CGPoint(x: 169, y: 20)))
        XCTAssertNil(grid.target(at: CGPoint(x: 180, y: 19)))
        XCTAssertNil(grid.target(at: CGPoint(x: 610, y: 60)))
        XCTAssertNil(grid.target(at: CGPoint(x: 180, y: 88)))
        XCTAssertEqual(grid.target(at: CGPoint(x: 170, y: 20))?.edge, CGSize(width: -8, height: -12))
        XCTAssertEqual(grid.target(at: CGPoint(x: 217, y: 53))?.day, days[2])
        XCTAssertEqual(grid.target(at: CGPoint(x: 218, y: 56))?.day, days[3])
        XCTAssertEqual(grid.target(at: CGPoint(x: 218, y: 56))?.top, 34)
        XCTAssertGreaterThan(try XCTUnwrap(grid.target(at: CGPoint(x: 609, y: 60))).edge.width, 0)
        let empty = AccountTimelineDrop.Grid(frame: frame, offset: .zero, step: 4, days: [first], rows: 0)
        XCTAssertEqual(empty.target(at: CGPoint(x: 173, y: 153))?.day, first)
        XCTAssertNil(empty.target(at: CGPoint(x: 174, y: 153)))
        XCTAssertNil(empty.target(at: CGPoint(x: 170, y: 154)))
    }

    struct ProjectTimelineHost: View {
        @ObservedObject var model: MacAccount
        var body: some View {
            if let owner = model.workspace, let nav = model.navigation, let timeline = model.lists?.timelines[nav.project] {
                AccountProjectTimeline(model: model, workspace: owner, navigation: nav, timeline: timeline, showDetail: {})
            }
        }
    }

    func testTimelineTrayFilterEscapePlacementAndReplay() async throws {
        let (root, first, owner) = try await populatedAccount(layout: .tray)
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
        let desk = try XCTUnwrap(model.visibleRows.first { $0.id == "L-check" }?.record)
        let meter = try XCTUnwrap(model.visibleRows.first { $0.id == "L-meter" }?.record)
        func check(_ account: MacAccount, meterPlaced: Bool) throws {
            let state = try XCTUnwrap(account.workspace).state
            XCTAssertEqual(state.records.keys, before.records.keys)
            for (key, record) in before.records {
                var fields = try XCTUnwrap(record.payload.object)
                if key == desk.key || (key == meter.key && meterPlaced) {
                    fields["schedule"] = .object(["mode": .string("allDay"), "due": .null, "timeZone": .null,
                                                   "start": .string(key == desk.key ? "2026-03-03" : "2026-03-04")])
                }
                XCTAssertEqual(try state.records[key]?.payload.encoded(), try WireValue.object(fields).encoded(), key.id)
            }
        }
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
            try await Task.sleep(for: .milliseconds(300))
            func frame(_ name: String) throws {
                view.layoutSubtreeIfNeeded()
                try capture(view, name: "tray-" + name, width: Int(view.bounds.width))
            }
            func filter(_ text: String) async throws {
                let field = try XCTUnwrap(editableFields(in: view).first)
                XCTAssertTrue(window.makeFirstResponder(field))
                let input = try XCTUnwrap(field.currentEditor() as? NSTextView)
                input.insertText(text, replacementRange: NSRange(location: 0, length: input.string.utf16.count))
                try await Task.sleep(for: .milliseconds(120))
                XCTAssertEqual(input.string, text)
            }
            func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) async throws {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 480 - y),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(110))
            }
            func drag(to x: CGFloat, _ y: CGFloat) async throws {
                let field = try XCTUnwrap(editableFields(in: view).first)
                let box = field.convert(field.bounds, to: nil)
                try await mouse(.leftMouseDown, box.minX + 40, 480 - box.minY + 16)
                try await mouse(.leftMouseDragged, x, y)
            }
            try frame("start")
            try await filter("no such title")
            try frame("zero-of-two")
            try await filter(" DESK ")
            try frame("filtered")
            let scroller = try XCTUnwrap(drop.scroll)
            try await drag(to: 584, 78)
            let initialTarget = try XCTUnwrap(drop.preview)
            try await Task.sleep(for: .milliseconds(790))
            XCTAssertGreaterThan(scroller.contentView.bounds.minX, 0)
            XCTAssertGreaterThan(try XCTUnwrap(drop.preview).day, initialTarget.day)
            try frame("edge")
            try await mouse(.leftMouseUp, 42, 78)
            XCTAssertNil(drop.source)
            XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
            scroller.contentView.scroll(to: .zero)
            scroller.reflectScrolledClipView(scroller.contentView)
            try await Task.sleep(for: .milliseconds(180))
            try await drag(to: 232, 44)
            XCTAssertEqual(drop.preview?.day.value, "2026-03-03")
            try frame("preview")
            try await mouse(.leftMouseUp, 232, 44)
            try await waitForIdle(model)
            try check(model, meterPlaced: false)
            XCTAssertEqual(model.workspace?.state.pending, [desk.key])
            try frame("no-matches")
            try await filter("")
            try await drag(to: 280, 78)
            XCTAssertEqual(drop.preview?.day.value, "2026-03-04")
            let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
            window.sendEvent(escape)
            try await Task.sleep(for: .milliseconds(70))
            XCTAssertNil(drop.source?.task.key)
            try await mouse(.leftMouseDragged, 290, 78)
            XCTAssertNil(drop.source?.task.key)
            try await mouse(.leftMouseUp, 290, 78)
            try frame("escaped")
            try await drag(to: 110, 78)
            XCTAssertNotNil(drop.source)
            XCTAssertNil(drop.preview)
            try await mouse(.leftMouseUp, 110, 78)
            XCTAssertNil(model.selection)
            try check(model, meterPlaced: false)
            XCTAssertEqual(model.workspace?.state.pending, [desk.key])
            window.setContentSize(CGSize(width: 799, height: 480))
            window.appearance = NSAppearance(named: .darkAqua)
            view.rootView = ProjectTimelineHost(model: model).environment(\.locale, Locale(identifier: "ru_RU"))
                .background(Color(nsColor: .windowBackgroundColor))
            try await Task.sleep(for: .milliseconds(250))
            try frame("below")
            try await drag(to: 290, 78)
            XCTAssertEqual(drop.preview?.day.value, "2026-03-04")
            try frame("last-preview")
            try await mouse(.leftMouseUp, 290, 78)
            try await waitForIdle(model)
            try check(model, meterPlaced: true)
            XCTAssertTrue(editableFields(in: view).isEmpty)
            try frame("empty")
        }
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        try check(restored, meterPlaced: true)
        XCTAssertEqual(restored.workspace?.state.pending, [desk.key, meter.key])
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
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(lost.last, requests.first)
        let writes = try requests.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(writes.compactMap { $0["entityId"]?.string }, ["L-check", "L-meter"])
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, fresh) = try await populatedAccount(layout: .tray)
        try check(clean, meterPlaced: true)
        for key in [desk.key, meter.key] { XCTAssertEqual(fresh.state.records[key]?.version, 2) }
        clean.setProjectViewport(.init(day), project: owner.inbox, session: fresh.session)
        let timeline = try XCTUnwrap(clean.lists?.timelines[owner.inbox])
        XCTAssertTrue(timeline.page(.init(day), includingCompleted: true).unscheduled.isEmpty)
        try await render(AccountPanel(model: clean, openLocal: {}).frame(width: 1024, height: 768),
                         name: "tray-clean", widths: [1024], fittingHeight: 768...768)
        clean.signOut()
        try await waitForIdle(clean)
    }

    func testInboxLayoutsKeepSectionsAndOrderAfterLostReplyAndCleanDownload() async throws {
        let (root, first, owner) = try await populatedAccount(layout: .layouts)
        XCTAssertTrue(owner.supportsListPresentation)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        XCTAssertEqual(first.workspace?.session, owner.session)
        let day = try XCTUnwrap(AccountDay("2026-03-02"))
        let now = try XCTUnwrap(Calendar(identifier: .gregorian).date(from:
            DateComponents(timeZone: .current, year: 2026, month: 3, day: 2, hour: 9)))
        let original = try XCTUnwrap(owner.state.records.values.first(where: \.isInbox))
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.localNow = { now }
            model.restore()
            try await waitForIdle(model)
            return model
        }
        func project(_ model: MacAccount) throws -> AccountRecord {
            try XCTUnwrap(model.workspace?.state.records[original.key])
        }
        func check(_ model: MacAccount, _ layout: PersonalListDraft.Layout) throws {
            var fields = try XCTUnwrap(original.payload.object)
            fields["layout"] = .string(layout.rawValue)
            XCTAssertEqual(try project(model).payload.encoded(), try WireValue.object(fields).encoded(), model.status)
            let state = try XCTUnwrap(model.workspace).state
            XCTAssertEqual(state.records.count, 8)
            for (key, image) in owner.state.records where key != original.key {
                XCTAssertEqual(state.records[key]?.version, image.version)
                XCTAssertEqual(try state.records[key]?.payload.encoded(), try image.payload.encoded())
            }
        }
        func frame(_ model: MacAccount, _ name: String, _ width: Int, _ height: Int, ru: Bool = false) async throws {
            let view = AccountPanel(model: model, openLocal: {}).frame(width: CGFloat(width), height: CGFloat(height))
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            try await render(view, name: "layouts-" + name, widths: [width], fittingHeight: height...height, dark: ru)
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        XCTAssertEqual(model.viewOrder()?.sort, .title)
        let ids = model.visibleRows.map(\.id)
        try await frame(model, "list", 1440, 900)
        model.chooseLayout(.list, for: original)
        try await waitForIdle(model)
        let row = try XCTUnwrap(model.visibleRows.first { $0.id == "L-check" })
        model.selection = row.record.key
        model.changeTitle("  ", of: row.record)
        model.chooseLayout(.board, for: original)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        try check(model, .list)
        model.cancelDetail()
        model.selection = nil
        model.chooseLayout(.board, for: original)
        try await waitForIdle(model)
        try check(model, .board)
        let board = try XCTUnwrap(model.lists?.boards[owner.inbox])
        XCTAssertTrue(board.lanes.contains { $0.name == "Morning rounds" && $0.cards.contains { $0.id == "L-meter" } })
        try await frame(model, "board", 1440, 900)
        model.chooseLayout(.timeline, for: try project(model))
        try await waitForIdle(model)
        try check(model, .timeline)
        let workspace = try XCTUnwrap(model.workspace)
        let timeline = try XCTUnwrap(model.lists?.timelines[owner.inbox])
        let nav = try XCTUnwrap(model.navigation)
        XCTAssertEqual(nav.projectViewport(timeline).anchor, day)
        XCTAssertEqual(model.visibleRows.map(\.id), ["L-check", "L-meter", "L-station", "L-log"])
        XCTAssertFalse(model.allowsInlineCapture)
        try await frame(model, "timeline", 1440, 900)
        XCTAssertEqual(model.displayStatus(russian: true), "Ожидание синхронизации")
        try await frame(model, "compact", 400, 400, ru: true)
        for width in [799, 800] {
            let panel = AccountProjectTimeline(model: model, workspace: workspace, navigation: nav,
                                               timeline: timeline, showDetail: {}).frame(width: CGFloat(width), height: 480)
            try await render(panel, name: "layouts-threshold", widths: [width], fittingHeight: 480...480)
        }
        func change(_ date: AccountDay, _ scale: PersonalProjectTimeline.Scale) {
            model.setProjectViewport(.init(date, scale: scale), project: owner.inbox, session: workspace.session)
        }
        do {
            let panel = AccountProjectTimeline(model: model, workspace: workspace, navigation: nav,
                                               timeline: timeline, showDetail: {}).frame(width: 800, height: 480)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 480),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: panel.environment(\.locale, Locale(identifier: "en_US")))
            window.center()
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(250))
            // Dispatch actual clicks to the first scheduled label and Next on the Days toolbar.
            func click(_ x: CGFloat, _ y: CGFloat) async throws {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 480 - y),
                        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                    window.sendEvent(event)
                    try await Task.sleep(for: .milliseconds(type == .leftMouseDown ? 50 : 170))
                }
            }
            try await click(70, 78)
            XCTAssertEqual(model.selection?.id, "L-station")
            try await click(220, 12)
            XCTAssertEqual(model.navigation?.projectViewport(timeline).anchor, day.adding(days: 14))
            XCTAssertFalse(model.visibleRows.contains { $0.id == "L-station" })
        }
        change(try XCTUnwrap(day.adding(days: 42)), .weeks)
        XCTAssertEqual(model.visibleRows.map(\.id), ["L-check", "L-meter"])
        try await frame(model, "weeks", 1024, 768)
        change(day, .months)
        try await frame(model, "months", 1024, 768)
        change(day, .years)
        try await frame(model, "years", 1024, 768)
        change(try XCTUnwrap(AccountDay("2026-03-31")), .years)
        try await frame(model, "boundary", 1140, 780)
        change(day, .weeks)
        model.selection = row.record.key
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        try check(restored, .timeline)
        XCTAssertEqual(restored.selection, row.record.key)
        XCTAssertEqual(restored.navigation?.projectViewport(timeline).scale, .weeks)
        try await frame(restored, "offline", 1140, 780)
        // Bringing the rendered panel forward can start an offline refresh.
        // syncNow coalesces with that worker. Finish it before reconnecting
        // so this test drops the first accepted layout write.
        restored.syncNow()
        try await waitForIdle(restored)
        let refreshes = await retry.offlineRefreshes
        XCTAssertGreaterThan(refreshes, 0)
        XCTAssertEqual(restored.workspace?.state.pending, [original.key])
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
        XCTAssertEqual(writes.compactMap { $0["payload"]?["layout"]?.string }, ["board", "timeline"])
        XCTAssertTrue(writes.allSatisfy { $0["entityId"] == .string(owner.inbox) && $0["kind"] == .string("project") })
        XCTAssertTrue(try XCTUnwrap(synced.workspace).state.pending.isEmpty, synced.status)
        XCTAssertEqual(try project(synced).version, 3)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, clean, _) = try await populatedAccount(layout: .layouts)
        try check(clean, .timeline)
        let fresh = try XCTUnwrap(clean.lists?.timelines[owner.inbox])
        XCTAssertEqual(clean.navigation?.projectViewport(fresh).scale, .days)
        clean.setProjectViewport(.init(day), project: owner.inbox, session: try XCTUnwrap(clean.workspace?.session))
        try await frame(clean, "clean", 1024, 768)
        clean.chooseLayout(.list, for: try project(clean))
        try await waitForIdle(clean)
        clean.syncNow()
        try await waitForIdle(clean)
        try check(clean, .list)
        XCTAssertEqual(try project(clean).version, 4)
        XCTAssertEqual(clean.viewOrder()?.sort, .title)
        XCTAssertEqual(clean.visibleRows.map(\.id), ids)
        XCTAssertTrue(try XCTUnwrap(clean.workspace).state.pending.isEmpty)
        try await frame(clean, "returned", 1440, 900)
        clean.signOut()
        try await waitForIdle(clean)
    }

    func testListDisplaySettingsPersistPerProfileWithoutMutatingTheList() async throws {
        let (root, first, owner) = try await populatedAccount(display: true)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        XCTAssertEqual(first.workspace?.session, owner.session)
        let offline = SearchReplayTransport(origin: origin)
        func launch() async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in offline })
            model.restore()
            try await waitForIdle(model)
            XCTAssertEqual(model.workspace?.profile, owner.profile)
            return model
        }
        func frame(_ model: MacAccount, _ name: String, _ width: Int = 1440, _ height: Int = 900, ru: Bool = false) async throws {
            let view = AccountPanel(model: model, openLocal: {}).frame(width: CGFloat(width), height: CGFloat(height))
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            try await render(view, name: "display-" + name, widths: [width], fittingHeight: height...height, dark: ru)
        }
        func settings(_ model: MacAccount, _ name: String, ru: Bool = false) async throws {
            let session = try XCTUnwrap(model.workspace?.session)
            let view = Form { AccountDisplaySettings(model: model, session: session) }.formStyle(.grouped)
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
                .frame(width: ru ? 400 : 600, height: 430)
            try await render(view, name: "display-" + name, widths: [ru ? 400 : 600], fittingHeight: 430...430, dark: ru)
        }
        let model = try await launch()
        let session = try XCTUnwrap(model.workspace?.session)
        let lists = try XCTUnwrap(model.lists)
        let pier = try XCTUnwrap(lists.entries.first { $0.id == "V-pier" })
        let defaults = AccountListDisplay()
        let saved = AccountListDisplay(showsColor: true, counts: .tasks, strikeClosed: true)
        let hidden = AccountListDisplay(showsColor: false, counts: .hidden, strikeClosed: false)
        XCTAssertEqual(model.listDisplay, defaults)
        XCTAssertEqual(defaults.count(pier), 2)
        XCTAssertEqual(defaults.count(.tasks(.all), in: lists), 3)
        model.setListDisplay(hidden, session: UUID())
        XCTAssertEqual(model.listDisplay, defaults)
        model.setSmartVisibility(.all, show: true)
        model.showSmart(.all)
        let items = model.visibleRows.map(\.id)
        XCTAssertEqual(Set(items), ["V-note", "V-desk", "V-check", "V-open"])
        let task = try XCTUnwrap(model.visibleRows.first { $0.id == "V-check" })
        XCTAssertEqual(defaults.color(task.record, in: lists, isProject: false), "#52A6E3")
        XCTAssertNil(defaults.color(task.record, in: lists, isProject: true))
        try await settings(model, "default")
        try await frame(model, "all", 1024, 768)
        model.setListDisplay(hidden, session: session)
        XCTAssertEqual(model.listDisplay.count(pier), 0)
        XCTAssertEqual(model.listDisplay.count(.closed(.completed), in: lists), 0)
        XCTAssertNil(model.listDisplay.color(task.record, in: lists, isProject: false))
        XCTAssertEqual(model.visibleRows.map(\.id), items)
        try await frame(model, "hidden", 1024, 768)
        try await chooseDisplay(model, session: session)
        XCTAssertEqual(model.listDisplay, saved)
        XCTAssertEqual(model.listDisplay.count(pier), 1)
        XCTAssertEqual(model.listDisplay.count(.tasks(.all), in: lists), 2)
        XCTAssertEqual(model.visibleRows.map(\.id), items)
        model.navigate(to: "V-station")
        model.toggleListDetails()
        XCTAssertEqual(model.visibleRows.first?.preview, "Read the signed plan.")
        try await frame(model, "station")
        let restored = try await launch()
        XCTAssertEqual(restored.navigation?.project, "V-station")
        XCTAssertEqual(restored.navigation?.showsDetails, true)
        XCTAssertEqual(restored.listDisplay, saved)
        XCTAssertFalse(restored.navigationError)
        XCTAssertEqual(restored.visibleRows.first?.id, "V-check")
        restored.setListDisplay(hidden, session: session)
        XCTAssertEqual(restored.listDisplay, saved)
        try await frame(restored, "reopened", 1024, 768)
        try await settings(restored, "restored")
        try await settings(restored, "restored-ru", ru: true)
        restored.showSmart(.all)
        XCTAssertEqual(restored.visibleRows.map(\.id), items)
        try await frame(restored, "mixed")
        try await frame(restored, "mixed-ru", 1024, 768, ru: true)
        try await frame(restored, "mixed-ru", 400, 400, ru: true)
        let snapshot = try XCTUnwrap(restored.workspace).state
        XCTAssertTrue(snapshot.pending.isEmpty)
        XCTAssertEqual(snapshot.records.count, 7)
        for (key, before) in owner.state.records {
            XCTAssertEqual(snapshot.records[key]?.version, before.version)
            XCTAssertEqual(try snapshot.records[key]?.payload.encoded(), try before.payload.encoded())
        }
        let writes = await offline.changes
        XCTAssertTrue(writes.isEmpty)
        await offline.connect(dropping: false)
        restored.signOut()
        try await waitForIdle(restored)
        let (_, clean, independent) = try await populatedAccount(display: true)
        XCTAssertEqual(independent.profile, owner.profile)
        XCTAssertEqual(clean.listDisplay, defaults)
        XCTAssertFalse(try XCTUnwrap(clean.navigation).showsDetails)
        XCTAssertTrue(independent.state.pending.isEmpty)
        clean.signOut()
        try await waitForIdle(clean)
    }

    private func chooseDisplay(_ model: MacAccount, session: UUID) async throws {
        let panel = Form { AccountDisplaySettings(model: model, session: session) }.formStyle(.grouped)
            .environment(\.locale, Locale(identifier: "en_US"))
        let host = NSHostingView(rootView: panel)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 430),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))
        // Radio centers in the 600 × 430 point Settings form. AppKit
        // dispatches the events into the SwiftUI pickers.
        func click(_ x: CGFloat, _ y: CGFloat) async throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 430 - y),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(type == .leftMouseDown ? 50 : 170))
            }
        }
        try await click(474, 140)
        XCTAssertTrue(model.listDisplay.strikeClosed)
        try await click(458, 64)
        XCTAssertTrue(model.listDisplay.showsColor)
        try await click(380, 102)
        XCTAssertEqual(model.listDisplay.counts, .tasks)
    }

    func testCompletedPagesOfflineFooterSelectionAndRestart() async throws {
        let (root, first, owner) = try await populatedAccount(completedPages: true)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        XCTAssertEqual(first.workspace?.session, owner.session)
        let offline = SearchReplayTransport(origin: origin)
        func launch() async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in offline })
            model.restore()
            try await waitForIdle(model)
            XCTAssertEqual(model.workspace?.profile, owner.profile)
            return model
        }
        func page(_ model: MacAccount, shown: Int, next: String?, folded: Bool = false) throws {
            let nav = try XCTUnwrap(model.navigation)
            let lists = try XCTUnwrap(model.lists)
            let projection = try XCTUnwrap(nav.completedPage(in: lists))
            XCTAssertEqual(nav.completedFolded, folded)
            XCTAssertEqual(projection.completedCount, shown)
            XCTAssertEqual(projection.nextID, next)
            XCTAssertEqual(model.visibleRows.first?.id, "P-desk")
            let ids = folded ? [] : (0..<shown).map { String(format: "P-%02d", 57 - $0) }
            XCTAssertEqual(model.visibleRows.dropFirst().map(\.id), ids)
            XCTAssertEqual(lists.completedCount(in: owner.inbox), 57)
            XCTAssertEqual(lists.completedCount(in: "P-station"), 1)
            XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        }
        func frame(_ model: MacAccount, _ name: String, _ width: Int = 1440, _ height: Int = 900) async throws {
            let panel = AccountPanel(model: model, openLocal: {}).frame(width: CGFloat(width), height: CGFloat(height))
            try await render(panel, name: "pages-" + name, widths: [width], fittingHeight: height...height)
        }
        let model = try await launch()
        try page(model, shown: 5, next: "P-52")
        try await frame(model, "first")
        let russian = AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU"))
            .transaction { $0.disablesAnimations = true }.frame(width: 1024, height: 768)
        try await render(russian, name: "pages-first-ru", widths: [1024], fittingHeight: 768...768, dark: true)
        let desk = try XCTUnwrap(model.visibleRows.first?.record)
        model.selection = desk.key
        model.changeTitle(" ", of: desk)
        model.changeCompletedView(.older("P-52"))
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        try page(model, shown: 5, next: "P-52")
        model.cancelDetail()
        let receipt = try XCTUnwrap(model.visibleRows.first { $0.id == "P-57" })
        model.selection = receipt.record.key
        model.changeCompletedView(.fold)
        model.changeCompletedView(.older("P-52"))
        XCTAssertNil(model.selection)
        try page(model, shown: 5, next: "P-52", folded: true)
        try await frame(model, "folded", 400, 400)
        model.navigate(to: "P-station")
        XCTAssertEqual(model.visibleRows.map(\.id), ["P-other"])
        model.changeCompletedView(.older("P-52"))
        XCTAssertNil(model.navigation?.completedPage(in: try XCTUnwrap(model.lists))?.nextID)
        model.navigate(to: owner.inbox)
        try page(model, shown: 5, next: "P-52", folded: true)
        model.changeCompletedView(.fold)
        model.selection = receipt.record.key
        try await exerciseCompletedFooter(model, selected: receipt.record.key)
        try page(model, shown: 57, next: nil)
        model.changeCompletedView(.older("P-01"))
        try page(model, shown: 57, next: nil)
        model.recordScroll(session: try XCTUnwrap(model.workspace?.session), project: owner.inbox,
                           closedView: nil, id: "P-desk", offset: 0)
        try await frame(model, "last", 1024, 768)
        let full = try await launch()
        XCTAssertEqual(full.selection, receipt.record.key)
        try page(full, shown: 5, next: "P-52")
        full.changeCompletedView(.older("P-52"))
        full.changeCompletedView(.older("P-52"))
        try page(full, shown: 55, next: "P-02")
        try await frame(full, "selected")
        full.selection = nil
        full.recordScroll(session: try XCTUnwrap(full.workspace?.session), project: owner.inbox, closedView: nil, id: "P-desk", offset: 0)
        try await frame(full, "next")
        full.navigate(to: "P-station")
        full.toggleListDetails()
        XCTAssertEqual(full.visibleRows.first?.preview, "Read the signed plan.")
        try await frame(full, "station", 1024, 768)
        full.navigate(to: owner.inbox)
        try page(full, shown: 5, next: "P-52")
        full.changeCompletedView(.toggleVisibility)
        full.changeCompletedView(.older("P-52"))
        XCTAssertEqual(full.visibleRows.map(\.id), ["P-desk"])
        let restored = try await launch()
        XCTAssertEqual(restored.visibleRows.map(\.id), ["P-desk"])
        XCTAssertTrue(try XCTUnwrap(restored.navigation).showsDetails)
        XCTAssertFalse(try XCTUnwrap(restored.navigation).showsCompleted)
        try await frame(restored, "hidden", 1024, 768)
        restored.changeCompletedView(.toggleVisibility)
        try page(restored, shown: 5, next: "P-52")
        XCTAssertEqual(restored.visibleRows.last?.preview, "Read the signed plan.")
        try await frame(restored, "preview")
        try await frame(restored, "preview", 400, 400)
        restored.toggleListDetails()
        XCTAssertFalse(try XCTUnwrap(restored.navigation).showsDetails)
        let snapshot = try XCTUnwrap(restored.workspace).state
        XCTAssertEqual(snapshot.records.count, 61)
        for (key, before) in owner.state.records {
            XCTAssertEqual(snapshot.records[key]?.version, before.version)
            XCTAssertEqual(try snapshot.records[key]?.payload.encoded(), try before.payload.encoded())
        }
        let writes = await offline.changes
        XCTAssertTrue(writes.isEmpty)
        restored.signOut()
        try await waitForIdle(restored)
    }

    private func exerciseCompletedFooter(_ model: MacAccount, selected: RecordKey) async throws {
        let host = NSHostingView(rootView: AccountPanel(model: model, openLocal: {}))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1024, height: 768),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        func footer(_ view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.accessibilityIdentifier() == "LoadMoreCompleted" { return button }
            for child in view.subviews {
                if let button = footer(child) { return button }
            }
            return nil
        }
        try await Task.sleep(for: .milliseconds(300))
        let load = try XCTUnwrap(footer(host))
        let scroll = try XCTUnwrap(load.enclosingScrollView)
        XCTAssertEqual(load.title, "Load more completed tasks")
        XCTAssertFalse(load.visibleRect.isEmpty)
        load.performClick(nil)
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(model.visibleRows.count, 56)
        XCTAssertEqual(model.selection, selected)
        XCTAssertTrue(scroll.contentView.bounds.contains(NSPoint(x: 1, y: 7 * 40 + 20)))
        let receipts = model.visibleRows.dropFirst().map(\.record.key)
        XCTAssertEqual(receipts.first, selected)
        XCTAssertEqual(receipts.last?.id, "P-03")
        model.extendSelection(to: receipts[1], range: true)
        XCTAssertEqual(model.selectionGroup?.keys, Set(receipts.prefix(2)))
        let bottom = try XCTUnwrap(scroll.documentView).bounds.height - scroll.contentView.bounds.height
        XCTAssertGreaterThan(bottom, 0)
        func scrollTo(_ offset: CGFloat) async throws {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: offset))
            scroll.reflectScrolledClipView(scroll.contentView)
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertEqual(scroll.contentView.bounds.minY, offset, accuracy: 1)
        }
        try await scrollTo(bottom)
        model.extendSelection(to: try XCTUnwrap(receipts.last), range: true)
        XCTAssertEqual(model.selectionGroup?.keys, Set(receipts))
        XCTAssertEqual(model.selectionGroup?.anchor, selected)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(scroll.contentView.bounds.minY, bottom, accuracy: 1)
        try capture(host, name: "pages-range-bottom", width: 1024)
        try await scrollTo(0)
        XCTAssertEqual(model.selectionGroup?.keys, Set(receipts))
        XCTAssertEqual(model.selectionGroup?.anchor, selected)
        try capture(host, name: "pages-range-top", width: 1024)
        model.extendSelection(to: receipts[1], range: true)
        XCTAssertEqual(model.selectionGroup?.keys, Set(receipts.prefix(2)))
        model.selection = selected
        XCTAssertNil(model.selectionGroup)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        try await scrollTo(bottom)
        let last = try XCTUnwrap(footer(host))
        XCTAssertFalse(last.visibleRect.isEmpty)
        XCTAssertTrue(window.makeFirstResponder(last))
        let space = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
        window.sendEvent(space)
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(model.selection, selected)
        XCTAssertEqual(model.visibleRows.count, 58)
        XCTAssertNil(footer(host))
        XCTAssertFalse(window.firstResponder === last)
        XCTAssertTrue(scroll.contentView.bounds.contains(NSPoint(x: 1, y: 57 * 40 + 20)))
    }

    func testScopedOrderSheetTieDirectionResetTodayAndLostReply() async throws {
        let (root, initial, session) = try await populatedAccount(scopedOrder: true)
        let origin = session.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + session.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        let day = try XCTUnwrap(AccountDay("2026-03-02"))
        let clock = try XCTUnwrap(Calendar(identifier: .gregorian).date(from:
            DateComponents(timeZone: .current, year: 2026, month: 3, day: 2, hour: 9)))
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: vault) { _ in http }
            let model = MacAccount(client: client)
            model.localNow = { clock }
            model.restore()
            try await waitForIdle(model)
            return model
        }
        func frame(_ model: MacAccount, _ name: String, _ width: Int, _ height: Int) async throws {
            let panel = AccountPanel(model: model, openLocal: {}).frame(width: CGFloat(width), height: CGFloat(height))
            try await render(panel, name: "order-" + name, widths: [width], fittingHeight: height...height)
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        let list = "O-dock"
        let manual = ["O-z", "O-winch", "O-anchor", "O-a"]
        XCTAssertEqual(model.visibleRows.map(\.id), ["O-inbox"])
        let inbox = try XCTUnwrap(model.viewOrder())
        try await frame(model, "inbox", 1440, 900)
        model.navigate(to: list)
        model.chooseViewOrder(inbox, .sort(.title))
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(model.visibleRows.map(\.id), manual)
        func edit() throws -> AccountViewOrderEditor {
            model.editViewOrder()
            return try XCTUnwrap(model.viewOrderEditor)
        }
        func press(_ editor: AccountViewOrderEditor, escape: Bool) async throws {
            let view = NSHostingView(rootView: AccountViewOrderPanel(model: model, editor: editor))
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            window.center()
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(200))
            let text = escape ? "\u{1b}" : "\r"
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: escape ? 53 : 36))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(150))
            try await waitForIdle(model)
            XCTAssertNil(model.viewOrderEditor, editor.error ?? model.status)
        }
        let cancel = try edit()
        XCTAssertEqual(cancel.draft.group, .section)
        cancel.draft.sort = .priority
        try await press(cancel, escape: true)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let up = try edit()
        up.draft.sort = .title
        try await render(AccountViewOrderPanel(model: model, editor: up), name: "order-title",
                         widths: [364], fittingHeight: 360...535)
        try await press(up, escape: false)
        XCTAssertEqual(model.visibleRows.map(\.id), ["O-anchor", "O-z", "O-a", "O-winch"])
        let projectKey = try XCTUnwrap(model.workspace?.state.pending.first)
        XCTAssertEqual(projectKey.id, digest("project/" + list))
        try await frame(model, "ascending", 1440, 900)
        let down = try edit()
        down.draft.descending = true
        model.saveViewOrder(down)
        model.saveViewOrder(down)
        try await waitForIdle(model)
        XCTAssertEqual(model.visibleRows.map(\.id), ["O-winch", "O-z", "O-a", "O-anchor"])
        try await frame(model, "descending", 1024, 768)
        model.chooseViewOrder(try XCTUnwrap(model.viewOrder()), .sort(.manual))
        try await waitForIdle(model)
        XCTAssertEqual(model.visibleRows.map(\.id), manual)
        let move = try edit()
        move.selection = "O-winch"
        move.draft.move("O-winch", up: true)
        try await render(AccountViewOrderPanel(model: model, editor: move).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "order-move-ru", widths: [364], fittingHeight: 360...535)
        model.saveViewOrder(move)
        try await waitForIdle(model)
        XCTAssertEqual(model.visibleRows.map(\.id), ["O-winch", "O-z", "O-anchor", "O-a"])
        let reset = try edit()
        reset.draft.reset()
        try await render(AccountViewOrderPanel(model: model, editor: reset), name: "order-reset",
                         widths: [364], fittingHeight: 360...535)
        model.saveViewOrder(reset)
        try await waitForIdle(model)
        XCTAssertEqual(model.visibleRows.map(\.id), manual)
        model.showSmart(.today)
        let today = try edit()
        XCTAssertEqual(today.draft.sort, .standard)
        today.draft.sort = .due
        today.draft.descending = true
        today.draft.group = .due
        try await render(AccountViewOrderPanel(model: model, editor: today), name: "order-today",
                         widths: [364], fittingHeight: 360...535)
        model.saveViewOrder(today)
        try await waitForIdle(model)
        let todayKey = try PersonalSmartRoute.tasks(.today).key(session.profile)
        func checkToday(_ model: MacAccount) throws {
            XCTAssertEqual(model.navigation?.smartView, .today)
            XCTAssertEqual(model.smartOrder?.sort, .due)
            XCTAssertEqual(model.smartOrder?.descending, true)
            let lists = try XCTUnwrap(model.lists)
            let groups = try XCTUnwrap(model.navigation?.taskSections(in: lists))
            XCTAssertEqual(groups.map(\.heading.id), [.due(day)])
            XCTAssertEqual(groups.first?.heading.id.fieldTitle(false), day.value)
            XCTAssertEqual(model.visibleRows.map(\.id), manual)
        }
        try checkToday(model)
        try await frame(model, "grouped", 1440, 900)
        model.toggleSection(.due(day))
        XCTAssertTrue(model.visibleRows.isEmpty)
        try await frame(model, "folded", 400, 400)
        model.navigate(to: list)
        XCTAssertEqual(model.visibleRows.map(\.id), manual)
        let retry = SearchReplayTransport(origin: origin)
        let offline = try await launch(retry)
        XCTAssertEqual(offline.navigation?.project, list)
        XCTAssertEqual(offline.visibleRows.map(\.id), manual)
        XCTAssertEqual(offline.viewOrder()?.sort, .standard)
        XCTAssertEqual(offline.viewOrder()?.group, PersonalListOrder.Group.none)
        try await frame(offline, "reset-reopen", 1024, 768)
        offline.showSmart(.today)
        XCTAssertTrue(offline.visibleRows.isEmpty)
        offline.toggleSection(.due(day))
        try checkToday(offline)
        try await frame(offline, "offline", 1024, 768)
        XCTAssertEqual(Set(try XCTUnwrap(offline.workspace?.state.pending)), [projectKey, todayKey])
        try await settleOfflineRefresh(offline, transport: retry)
        await retry.connect(dropping: true)
        offline.syncNow()
        try await waitForIdle(offline)
        let lost = await retry.changes, replies = await retry.replies
        XCTAssertEqual(lost.count, 1, offline.status)
        XCTAssertEqual(replies.count, 1, offline.status)
        XCTAssertEqual(Set(try XCTUnwrap(offline.workspace?.state.pending)), [projectKey, todayKey])
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let final = try await launch(http)
        final.syncNow()
        try await waitForIdle(final)
        let writes = await http.changes
        XCTAssertEqual(lost.first, writes.first)
        let requests = try writes.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertTrue(requests.allSatisfy { $0["kind"] == .string("viewSort") })
        XCTAssertEqual(requests.filter { $0["entityId"] == .string(projectKey.id) }.compactMap { $0["payload"]?["orderBy"]?.string },
                       ["title", "title", "manual", "manual", "default"])
        XCTAssertEqual(requests.filter { $0["entityId"] == .string(todayKey.id) }.count, 1)
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true, final.status)
        XCTAssertEqual(final.workspace?.state.drafts, 0)
        try checkToday(final)
        final.signOut()
        try await waitForIdle(final)
        XCTAssertEqual(initial.workspace?.session, session.session)
        let (_, clean, snapshot) = try await populatedAccount(scopedOrder: true)
        clean.localNow = { clock }
        clean.navigate(to: list)
        XCTAssertEqual(clean.visibleRows.map(\.id), manual)
        XCTAssertEqual(snapshot.state.records[projectKey]?.version, 5)
        XCTAssertEqual(snapshot.state.records[projectKey]?.payload["manualOrder"], .array([]))
        XCTAssertEqual(snapshot.state.records[todayKey]?.version, 1)
        XCTAssertEqual(snapshot.state.records.count, session.state.records.count + 2)
        for (key, image) in session.state.records {
            XCTAssertEqual(snapshot.state.records[key]?.version, image.version)
            XCTAssertEqual(try snapshot.state.records[key]?.payload.encoded(), try image.payload.encoded(), key.id)
        }
        clean.showSmart(.today)
        try checkToday(clean)
        try await frame(clean, "fresh", 1140, 780)
        clean.signOut()
        try await waitForIdle(clean)
    }

    func testPinnedCompletedSortHideMoveRestoreAndIndependentProjectOrder() async throws {
        let (root, initial, session) = try await populatedAccount(pins: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let http = SearchReplayTransport(origin: session.profile.origin)
        func launch() async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let completed = PersonalSmartRoute.closed(.completed), trash = PersonalSmartRoute.closed(.trash)
        let model = try await launch()
        XCTAssertEqual(model.smartSections.bottom, [completed, trash])
        XCTAssertEqual(model.smartSections.top, [.tasks(.today), .tasks(.week)])
        XCTAssertEqual(model.lists?.history?.count(.completed), 0)
        model.pinSmart(completed, pinned: true)
        model.showHistory(.completed)
        XCTAssertEqual(model.smartSections.top.first, completed)
        XCTAssertEqual(model.smartSections.bottom, [trash])
        XCTAssertTrue(model.visibleRows.isEmpty)
        for (width, height) in [(1440, 900), (1024, 768)] {
            let frame = AccountPanel(model: model, openLocal: {}).frame(width: CGFloat(width), height: CGFloat(height))
            try await render(frame, name: "pinned-completed", widths: [width], fittingHeight: height...height)
        }
        model.editViewOrder()
        let cancel = try XCTUnwrap(model.viewOrderEditor)
        cancel.draft.sort = .title
        model.cancelViewOrder(cancel)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.editViewOrder()
        let order = try XCTUnwrap(model.viewOrderEditor)
        XCTAssertTrue(order.draft.rows.isEmpty)
        order.draft.sort = .title
        try await render(AccountViewOrderPanel(model: model, editor: order), name: "pinned-options",
                         widths: [364], fittingHeight: 160...320)
        model.saveViewOrder(order)
        try await waitForIdle(model)
        XCTAssertNil(model.viewOrderEditor, model.status)
        XCTAssertEqual(model.smartOrder?.sort, .title)
        let key = try XCTUnwrap(model.workspace?.state.pending.first)
        XCTAssertEqual(key.kind, "viewSort")
        XCTAssertEqual(model.workspace?.state.pending, [key])
        let target = try XCTUnwrap(model.workspace?.state.records[key])
        XCTAssertEqual(target.payload["view"], .string("completed"))
        XCTAssertEqual(target.payload["targetId"], .null)
        XCTAssertEqual(target.payload["direction"], .string("ascending"))
        await http.connect(dropping: true)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.pending, [key])
        let offline = try await launch()
        XCTAssertEqual(offline.navigation?.route, completed)
        XCTAssertEqual(offline.smartSections.top.first, completed)
        XCTAssertEqual(offline.smartOrder?.sort, .title)
        offline.pinSmart(completed, pinned: false)
        XCTAssertEqual(offline.smartSections.bottom, [completed, trash])
        offline.pinSmart(completed, pinned: true)
        offline.pinSmart(trash, pinned: true)
        XCTAssertEqual(Array(offline.smartSections.top.prefix(2)), [completed, trash])
        func managerKey(_ editor: AccountSmartManager, text: String, code: UInt16) async throws {
            let view = NSHostingView(rootView: AccountSmartManagerPanel(model: offline, editor: editor))
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            window.center()
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(210))
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(180))
            XCTAssertNil(offline.smartManager)
        }
        offline.manageSmart(.sidebar)
        let abandoned = try XCTUnwrap(offline.smartManager)
        abandoned.draft[completed] = .hide
        abandoned.draft.pins.remove(trash)
        try await managerKey(abandoned, text: "\u{1b}", code: 53)
        XCTAssertEqual(Array(offline.smartSections.top.prefix(2)), [completed, trash])
        offline.manageSmart(.settings)
        let manager = try XCTUnwrap(offline.smartManager)
        manager.draft.move(trash, up: false)
        XCTAssertEqual(manager.draft.routes.last, trash)
        manager.selection = .route(trash)
        manager.draft.move(trash, up: true)
        manager.draft.move(trash, up: true)
        manager.selection = .route(completed)
        manager.draft[completed] = .hide
        try await render(AccountSmartManagerPanel(model: offline, editor: manager), name: "pinned-management",
                         widths: [364], fittingHeight: 320...540)
        try await managerKey(manager, text: "\r", code: 36)
        XCTAssertEqual(offline.smartSections.top, [trash, .tasks(.today), .tasks(.week)])
        XCTAssertTrue(offline.smartSections.bottom.isEmpty)
        XCTAssertEqual(offline.navigation?.route, completed)
        XCTAssertEqual(offline.workspace?.state.pending, [key])
        try await render(AccountPanel(model: offline, openLocal: {}), name: "pinned-hidden", widths: [1140, 581])
        offline.displaySmart(completed, as: .show)
        XCTAssertEqual(Array(offline.smartSections.top.prefix(2)), [trash, completed])
        offline.displaySmart(.tasks(.today), as: .auto)
        XCTAssertFalse(offline.smartSections.top.contains(.tasks(.today)))
        offline.displaySmart(.tasks(.today), as: .show)
        offline.displaySmart(completed, as: .auto)
        XCTAssertEqual(offline.smartPreferences[completed], .show)
        let restarted = try await launch()
        XCTAssertEqual(restarted.navigation?.route, completed)
        XCTAssertEqual(Array(restarted.smartSections.top.prefix(2)), [trash, completed])
        XCTAssertEqual(restarted.smartOrder?.sort, .title)
        await http.connect(dropping: false)
        restarted.syncNow()
        try await waitForIdle(restarted)
        XCTAssertTrue(restarted.workspace?.state.pending.isEmpty == true, restarted.status)
        let requests = await http.changes
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests.first, requests.last)
        try await render(AccountPanel(model: restarted, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "pinned-restored", widths: [1140, 400], dark: true)
        await http.disconnect()
        restarted.navigate(to: session.inbox)
        restarted.title = "Anemometer"
        restarted.add()
        try await waitForIdle(restarted)
        let fan = try XCTUnwrap(restarted.visibleRows.first { $0.record.title == "Anemometer" }?.record)
        let desk = try XCTUnwrap(restarted.visibleRows.first { $0.id == "P-desk" }?.record)
        for item in [fan, desk] {
            restarted.toggleCompletion(item)
            try await waitForIdle(restarted)
        }
        restarted.showHistory(.completed)
        XCTAssertEqual(restarted.visibleRows.map(\.id), [fan.key.id, desk.key.id])
        XCTAssertEqual(restarted.lists?.history?.count(.completed), 2)
        restarted.selection = fan.key
        restarted.editViewOrder()
        let manual = try XCTUnwrap(restarted.viewOrderEditor)
        manual.selection = desk.key.id
        manual.draft.move(desk.key.id, up: true)
        try await render(AccountViewOrderPanel(model: restarted, editor: manual), name: "pinned-manual",
                         widths: [364], fittingHeight: 320...510)
        restarted.saveViewOrder(manual)
        try await waitForIdle(restarted)
        XCTAssertNil(restarted.viewOrderEditor, restarted.status)
        XCTAssertEqual(restarted.visibleRows.map(\.id), [desk.key.id, fan.key.id])
        XCTAssertEqual(restarted.selection, fan.key)
        let final = try await launch()
        XCTAssertEqual(final.smartOrder?.sort, .manual)
        XCTAssertEqual(final.selection, fan.key)
        XCTAssertEqual(final.visibleRows.map(\.id), [desk.key.id, fan.key.id])
        await http.connect(dropping: false)
        final.syncNow()
        try await waitForIdle(final)
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true, final.status)
        XCTAssertEqual(final.workspace?.state.records[key]?.version, 2)
        let project = try XCTUnwrap(session.state.records.values.first { $0.key.kind == "viewSort" })
        XCTAssertNotEqual(key, project.key)
        XCTAssertEqual(final.workspace?.state.records[project.key]?.payload, project.payload)
        XCTAssertEqual(final.workspace?.state.records[project.key]?.version, project.version)
        try await render(AccountPanel(model: final, openLocal: {}), name: "pinned-saved", widths: [1140, 581])
        final.signOut()
        try await waitForIdle(final)
        signedOut = true
    }

    private func cycleSmartSidebar(_ model: MacAccount, from: PersonalSmartView = .today,
                                   to: PersonalSmartView = .tomorrow, capture: String = "smart-sidebar") async throws {
        model.showSmart(from)
        var closed = 0
        let host = NSHostingView(rootView: AccountSidebar(model: model, compact: true, requestRemoval: { _ in }) {
            closed += 1
        }.frame(width: 244, height: 660).background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 244, height: 660), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(210))
        func monitor(_ view: NSView) -> CompactSidebarEscapeInput.InputView? {
            if let result = view as? CompactSidebarEscapeInput.InputView { return result }
            for child in view.subviews { if let result = monitor(child) { return result } }
            return nil
        }
        let input = try XCTUnwrap(monitor(host))
        let cycle = try XCTUnwrap(input.cycle)
        func activate(_ reverse: Bool, _ text: String, _ code: UInt16) async throws {
            cycle(reverse)
            try await Task.sleep(for: .milliseconds(125))
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(125))
        }
        try await activate(false, "\r", 36)
        XCTAssertEqual(model.navigation?.smartView, to)
        XCTAssertEqual(closed, 1)
        if let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] {
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try data.write(to: URL(filePath: path).appending(path: capture + ".png"), options: .withoutOverwriting)
        }
        try await activate(true, " ", 49)
        XCTAssertEqual(model.navigation?.smartView, from)
        XCTAssertEqual(closed, 2)
        input.dismiss?()
        XCTAssertEqual(closed, 3)
    }

    func testUpcomingTaskMembershipMidnightCaptureAndLostReply() async throws {
        let (root, initial, session) = try await populatedAccount(smart: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let http = SearchReplayTransport(origin: session.profile.origin)
        let first = try XCTUnwrap(AccountDay("2026-11-29"))
        let second = try XCTUnwrap(first.adding(days: 1))
        var local = Calendar(identifier: .gregorian)
        local.timeZone = .current
        let midnight = try XCTUnwrap(local.date(from: DateComponents(year: 2026, month: 11, day: 30)))
        func launch(_ transport: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in transport }
            let model = MacAccount(client: client)
            model.localNow = { midnight.addingTimeInterval(-1) }
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: session.profile.origin))
        let daily = try XCTUnwrap(session.inboxTasks.first { $0.occurrence?.series.id == "A-daily" }?.key.id)
        let weekly = try XCTUnwrap(session.inboxTasks.first { $0.occurrence?.series.id == "fd847120-5300-4c16-90fa-ac3d42c98d63" }?.key.id)
        let old = ["A-range", "A-due", daily, "A-journal", "A-slot0", "A-slot1", weekly]
        let inbox = Set(["A-Inbox", "A-due", "A-journal", "A-completed", daily, weekly, "S-desk", "S-done",
                         "S-due", "S-span", "S-edge", "S-later"])
        let undated = ["A-note", "A-root", "A-level1", "A-level2", "A-level3", "A-level4", "A-Inbox", "S-desk", "A-completed"]
        let tomorrow = ["S-next", "S-done"]
        let dated = ["S-due", "S-span"] + tomorrow + ["S-edge", "S-later"]
        XCTAssertEqual(model.smartSidebar, [.today, .week])
        XCTAssertEqual(Set(model.visibleRows.map(\.id)), inbox)
        model.showSmart(.tomorrow)
        XCTAssertNil(model.navigation?.smartView)
        model.setSmartVisibility(.tomorrow, show: true)
        model.setSmartVisibility(.all, show: true)
        XCTAssertEqual(model.smartSidebar, [.all, .today, .tomorrow, .week])
        try await render(Form { AccountSmartSettings(model: model) }.formStyle(.grouped),
                         name: "smart-settings", widths: [400])
        func checkHistory() {
            model.showHistory(.completed)
            XCTAssertEqual(model.visibleRows.map(\.id), ["S-done", "A-completed"])
            model.showHistory(.abandoned)
            XCTAssertEqual(model.visibleRows.map(\.id), ["A-abandoned"])
            model.showHistory(.trash)
            XCTAssertEqual(model.visibleRows.map(\.id), ["A-trash"])
        }
        try await cycleSmartSidebar(model)
        checkHistory()
        model.navigate(to: "A-board")
        model.showSmart(.all)
        XCTAssertEqual(Set(model.visibleRows.map(\.id)), Set(old + dated + undated))
        XCTAssertEqual(model.lists?.smart?.count(.all), 20)
        XCTAssertTrue(model.visibleRows.allSatisfy { $0.depth == 0 && $0.expanded == nil })
        try await render(AccountPanel(model: model, openLocal: {}), name: "smart-all", widths: [1140, 581])
        model.showSmart(.today)
        XCTAssertEqual(model.visibleRows.map(\.id), ["S-due", "S-span"] + old)
        XCTAssertEqual(model.lists?.smart?.count(.today), 9)
        model.showSmart(.week)
        XCTAssertEqual(model.visibleRows.map(\.id), Array(dated.dropLast()) + old)
        XCTAssertEqual(model.lists?.smart?.count(.week), 11)
        model.showSmart(.tomorrow)
        XCTAssertEqual(model.visibleRows.map(\.id), tomorrow)
        XCTAssertEqual(model.lists?.smart?.count(.tomorrow), 1)
        XCTAssertEqual(model.inlineDefaultList?.key.id, "A-empty")
        XCTAssertEqual(model.smartCaptureDay, second)
        model.changeCompletedView(.toggleVisibility)
        XCTAssertEqual(model.visibleRows.map(\.id), ["S-next"])
        let item = try XCTUnwrap(model.visibleRows.first?.record)
        model.selection = item.key
        XCTAssertFalse(model.canInsert(item, child: true))
        model.recordScroll(session: try XCTUnwrap(model.workspace?.session), project: "A-board", closedView: nil,
                           smartView: .today, id: "S-next", offset: 5)
        XCTAssertNil(model.navigation?.anchor)
        model.changeTitle("  ", of: item)
        model.showSmart(.week)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertEqual(model.navigation?.smartView, .tomorrow)
        model.localNow = { midnight }
        model.refreshHistoryClock()
        XCTAssertEqual(model.selection, item.key)
        XCTAssertNotNil(model.detailDraft?.error)
        model.cancelDetail()
        model.checkSmartDay()
        XCTAssertEqual(model.lists?.smart?.today, second)
        XCTAssertTrue(model.visibleRows.isEmpty)
        XCTAssertNil(model.selection)
        XCTAssertEqual(model.lists?.smart?.count(.tomorrow), 0)
        model.changeCompletedView(.toggleVisibility)
        model.showSmart(.today)
        XCTAssertEqual(model.visibleRows.map(\.id), ["S-span"] + tomorrow + old + ["S-due"])
        model.showSmart(.week)
        model.toggleListDetails()
        XCTAssertEqual(model.visibleRows.map(\.id), Array(dated.dropFirst()) + old + ["S-due"])
        XCTAssertEqual(model.lists?.smart?.count(.week), 12)
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "smart-week", widths: [1140, 400], dark: true)
        model.showSmart(.all)
        XCTAssertEqual(Set(model.visibleRows.map(\.id)), Set(old + dated + undated))
        model.navigate(to: session.inbox)
        XCTAssertEqual(Set(model.visibleRows.map(\.id)), inbox)
        checkHistory()
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.localNow = { midnight.addingTimeInterval(-1) }
        model.checkSmartDay()
        XCTAssertEqual(model.lists?.smart?.today, first)
        model.showSmart(.tomorrow)
        model.selection = item.key
        try await render(AccountPanel(model: model, openLocal: {}), name: "smart-tomorrow", widths: [1140, 946, 581, 400])
        model.changeCompletedView(.toggleVisibility)
        model.toggleCompletion(item)
        try await waitForIdle(model)
        XCTAssertTrue(model.visibleRows.isEmpty)
        XCTAssertEqual(model.lists?.smart?.count(.tomorrow), 0)
        let notice = try XCTUnwrap(model.completionNotice)
        model.undoCompletion(notice)
        try await waitForIdle(model)
        XCTAssertEqual(model.selection, item.key)
        XCTAssertEqual(model.visibleRows.first?.record.payload, item.payload)
        model.selection = nil
        model.title = " "
        model.add()
        XCTAssertFalse(model.adding)
        model.title = ""
        let name = "Check the channel marker"
        try await render(AccountPanel(model: model, openLocal: {}), name: "smart-capture", widths: [400]) { view, _ in
            let field = try XCTUnwrap(self.editableFields(in: view).first { $0.delegate is AccountCaptureEditor })
            let editor = try XCTUnwrap(field.delegate as? AccountCaptureEditor)
            XCTAssertEqual(editor.today(), first)
            let window = try XCTUnwrap(view.window)
            XCTAssertTrue(window.makeFirstResponder(field))
            let input = try XCTUnwrap(field.currentEditor() as? NSTextView)
            input.insertText(name, replacementRange: input.selectedRange())
            XCTAssertTrue(editor.openDate())
            XCTAssertEqual(editor.stagedDate?.day, second)
            editor.showingDate = false
            editor.restoreFocus()
            XCTAssertTrue(editor.control(field, textView: input, doCommandBy: #selector(NSResponder.insertNewline(_:))))
            try await self.waitForIdle(model)
            try await Task.sleep(for: .milliseconds(90))
        }
        let added = try XCTUnwrap(model.visibleRows.first { $0.record.title == name }?.record, model.status)
        XCTAssertEqual(added.projectID, "A-empty")
        XCTAssertEqual(added.schedule(clock: AccountClock(zone: .gmt))?.start.day, second)
        XCTAssertEqual(model.lists?.smart?.count(.tomorrow), 2)
        model.selection = added.key
        let reopened = try await launch(http)
        XCTAssertEqual(reopened.navigation?.smartView, .tomorrow)
        XCTAssertEqual(reopened.smartSidebar, [.all, .today, .tomorrow, .week])
        XCTAssertEqual(reopened.selection, added.key)
        XCTAssertEqual(reopened.navigation?.showsCompleted, false)
        XCTAssertEqual(Set(reopened.visibleRows.map(\.id)), [added.key.id, item.key.id])
        try await settleOfflineRefresh(reopened, transport: http)
        await http.connect(dropping: true)
        reopened.syncNow()
        try await waitForIdle(reopened)
        XCTAssertFalse(try XCTUnwrap(reopened.workspace).state.pending.isEmpty)
        let lostReplies = await http.replies
        XCTAssertEqual(lostReplies.count, 1, reopened.status)
        await http.connect(dropping: false)
        let final = try await launch(http)
        final.syncNow()
        try await waitForIdle(final)
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(final.workspace?.state.records[item.key]?.payload, item.payload)
        XCTAssertEqual(final.workspace?.state.records[added.key]?.payload, added.payload)
        XCTAssertEqual(final.selection, added.key)
        let requests = await http.changes
        XCTAssertGreaterThanOrEqual(requests.count, 2)
        if requests.count >= 2 { XCTAssertEqual(requests[0], requests[1]) }
        try await render(AccountPanel(model: final, openLocal: {}), name: "smart-saved", widths: [1140, 581])
        final.showCalendar(on: first)
        XCTAssertNil(final.navigation?.smartView)
        final.showSmart(.today)
        XCTAssertTrue(final.navigation?.inCalendar == false)
        final.showResults("buoy")
        XCTAssertNil(final.navigation?.smartView)
        final.showSmart(.tomorrow)
        XCTAssertNil(final.navigation?.searchQuery)
        final.navigate(to: "A-board")
        XCTAssertNil(final.navigation?.smartView)
        XCTAssertTrue(final.visibleRows.contains { $0.id == "A-root" })
        final.signOut()
        try await waitForIdle(final)
        signedOut = true
    }

    func testClosedHistorySwitchFoldGuardRegroupAndRestore() async throws {
        let (directory, model, session) = try await populatedAccount(board: true)
        model.navigate(to: "A-board")
        model.showHistory(.completed)
        XCTAssertEqual(model.navigation?.closedView, .completed)
        XCTAssertEqual(model.visibleRows.map(\.id), ["A-completed"])
        let task = try XCTUnwrap(model.visibleRows.first?.record)
        model.selection = task.key
        model.changeTitle(" ", of: task)
        let current = try XCTUnwrap(task.completionTime(in: AccountClock(zone: .current))).day
        model.toggleHistoryDate(current.value)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        model.showHistory(.abandoned)
        try await waitForIdle(model)
        XCTAssertEqual(model.navigation?.closedView, .completed)
        XCTAssertEqual(model.selection, task.key)
        model.cancelDetail()
        model.toggleHistoryDate(current.value)
        XCTAssertNil(model.selection)
        XCTAssertTrue(model.visibleRows.isEmpty)
        try await render(AccountPanel(model: model, openLocal: {}), name: "history-folded", widths: [1140, 400])
        model.showHistory(.abandoned)
        XCTAssertEqual(model.visibleRows.map(\.id), ["A-abandoned"])
        let dropped = try XCTUnwrap(model.visibleRows.first?.record)
        model.selection = dropped.key
        model.toggleCompletion(dropped)
        try await waitForIdle(model)
        XCTAssertTrue(model.visibleRows.isEmpty)
        XCTAssertEqual(model.lists?.history?.sidebar, [.completed, .trash])
        let undo = try XCTUnwrap(model.completionNotice)
        model.undoCompletion(undo)
        try await waitForIdle(model)
        XCTAssertEqual(model.selection, dropped.key)
        XCTAssertEqual(model.lists?.history?.count(.abandoned), 1)
        model.syncNow()
        try await waitForIdle(model)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.navigation?.closedView, .abandoned)
        XCTAssertEqual(reopened.selection, dropped.key)
        XCTAssertEqual(reopened.workspace?.state.drafts, session.state.drafts)
        XCTAssertTrue(reopened.workspace?.state.pending.isEmpty == true)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "history-abandoned", widths: [1140, 581, 400])
        reopened.showHistory(.completed)
        XCTAssertTrue(reopened.visibleRows.isEmpty)
        reopened.toggleHistoryDate(current.value)
        reopened.selection = task.key
        reopened.chooseCompletionDate(task, zone: .current)
        let editor = try XCTUnwrap(reopened.completionDateEditor)
        let target = try XCTUnwrap(current.adding(days: -1))
        editor.day = target
        reopened.applyCompletionDate(editor)
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.lists?.history?.sections.map(\.day), [target])
        XCTAssertEqual(reopened.selection, task.key)
        let correction = try XCTUnwrap(reopened.completionNotice)
        reopened.undoCompletion(correction)
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.lists?.history?.sections.map(\.day), [current])
        XCTAssertEqual(reopened.selection, task.key)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "history-completed", widths: [1140, 581, 400])
        reopened.navigate(to: "A-board")
        XCTAssertNil(reopened.navigation?.closedView)
        XCTAssertNil(reopened.selection)
        XCTAssertTrue(reopened.visibleRows.contains { $0.id == "A-root" })
        reopened.showHistory(.completed)
        reopened.showCalendar()
        XCTAssertTrue(reopened.navigation?.inCalendar == true)
        XCTAssertNil(reopened.navigation?.closedView)
        reopened.showHistory(.abandoned)
        XCTAssertFalse(reopened.navigation?.inCalendar == true)
        reopened.showResults("Field")
        XCTAssertNil(reopened.navigation?.closedView)
        reopened.syncNow()
        try await waitForIdle(reopened)
        XCTAssertTrue(reopened.workspace?.state.pending.isEmpty == true)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testCompletionHeadingUsesTheLocalYearAndLocale() throws {
        let day = try XCTUnwrap(AccountDay("2026-03-02"))
        XCTAssertEqual(CompletionHeading.label(day, today: day, russian: false), "Mar 2, Mon")
        let prior = try XCTUnwrap(AccountDay("2025-12-31"))
        XCTAssertTrue(CompletionHeading.label(prior, today: day, russian: false).contains("2025"))
        XCTAssertTrue(CompletionHeading.label(prior, today: day, russian: true).contains("2025"))
        XCTAssertFalse(CompletionHeading.label(day, today: day, russian: true).contains("Mar"))
        XCTAssertEqual(CompletionHeading.label(nil, today: day, russian: false), "Unknown completion date")
    }

    func testClosedStatusChoicesAndCompletionDateThroughRestart() async throws {
        let (directory, model, session) = try await populatedAccount(board: true)
        let task = try XCTUnwrap(model.visibleRows.first { $0.id == "A-Inbox" }?.record)
        let key = task.key
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let clock = AccountClock(zone: zone)
        func current() throws -> AccountRecord { try XCTUnwrap(model.workspace?.state.records[key]) }
        model.selection = key
        model.changeTitle(" ", of: task)
        model.toggleCompletion(task, action: .abandon)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertFalse(try current().isClosed)
        model.cancelDetail()
        model.chooseCompletionDate(task, zone: zone)
        XCTAssertNil(model.completionDateEditor)
        model.toggleCompletion(task, action: .abandon)
        try await waitForIdle(model)
        XCTAssertTrue(try current().isAbandoned)
        XCTAssertFalse(model.visibleRows.contains { $0.record.key == key })
        let first = try XCTUnwrap(model.completionNotice)
        XCTAssertEqual(first.change.outcome, .abandoned)
        try await render(AccountPanel(model: model, openLocal: {}), name: "abandoned", widths: [1140, 400])
        model.undoCompletion(first)
        try await waitForIdle(model)
        XCTAssertEqual(model.selection, key)
        XCTAssertFalse(try current().isClosed)
        model.toggleCompletion(try current(), action: .complete)
        try await waitForIdle(model)
        let completed = try current()
        let timestamp = try XCTUnwrap(completed.completionTime(in: clock))
        model.chooseCompletionDate(completed, zone: zone)
        let cancel = try XCTUnwrap(model.completionDateEditor)
        XCTAssertEqual(cancel.original, timestamp.day)
        XCTAssertFalse(cancel.canApply)
        model.applyCompletionDate(cancel)
        XCTAssertTrue(model.completionDateEditor === cancel)
        cancel.day = try XCTUnwrap(cancel.today.adding(days: 1))
        XCTAssertFalse(cancel.canApply)
        cancel.day = try XCTUnwrap(timestamp.day.adding(days: -1))
        XCTAssertTrue(cancel.canApply)
        try await render(AccountCompletionDateSheet(model: model, editor: cancel), name: "correct-day", widths: [314])
        model.cancelCompletionDate(cancel)
        model.applyCompletionDate(cancel)
        XCTAssertEqual(try current().completionTime(in: clock), timestamp)
        model.chooseCompletionDate(completed, zone: zone)
        let edit = try XCTUnwrap(model.completionDateEditor)
        let target = try XCTUnwrap(timestamp.day.adding(days: -2))
        edit.day = target
        model.applyCompletionDate(edit)
        model.applyCompletionDate(edit)
        try await waitForIdle(model)
        XCTAssertNil(model.completionDateEditor)
        let corrected = try XCTUnwrap(current().completionTime(in: clock))
        XCTAssertEqual(corrected.day, target)
        XCTAssertEqual(corrected.second, timestamp.second)
        let notice = try XCTUnwrap(model.completionNotice)
        XCTAssertEqual(notice.change.outcome, .corrected)
        try await render(AccountPanel(model: model, openLocal: {}), name: "corrected", widths: [1140, 581, 400])
        model.undoCompletion(notice)
        try await waitForIdle(model)
        XCTAssertEqual(try current().completionTime(in: clock), timestamp)
        model.chooseCompletionDate(completed, zone: zone)
        let final = try XCTUnwrap(model.completionDateEditor)
        final.day = cancel.day
        model.applyCompletionDate(final)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        let restored = try XCTUnwrap(reopened.workspace?.state.records[key])
        XCTAssertEqual(restored.completionTime(in: clock)?.day, final.day)
        XCTAssertEqual(restored.completionTime(in: clock)?.second, timestamp.second)
        XCTAssertEqual(restored.version, task.version + 6)
        XCTAssertEqual(reopened.workspace?.state.drafts, session.state.drafts)
        XCTAssertNil(reopened.completionNotice)
        reopened.toggleCompletion(restored)
        try await waitForIdle(reopened)
        reopened.syncNow()
        try await waitForIdle(reopened)
        XCTAssertFalse(try XCTUnwrap(reopened.workspace?.state.records[key]).isClosed)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testAccountCompletionFlushesDetailBeforeUndoAndRejectsLateChanges() async throws {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Only run with an isolated TaskovskyNet service")
        }
        let root = try directory()
        let model = MacAccount(client: AccountClient(root: root))
        model.restore()
        try await waitForIdle(model)
        model.server = "http://127.0.0.1:55433"
        model.email = UUID().uuidString + "@example.invalid"
        model.password = UUID().uuidString
        model.authenticate(register: true)
        try await waitForIdle(model)
        model.title = "Reading"
        model.add()
        try await waitForIdle(model)
        let item = try XCTUnwrap(model.workspace?.inboxTasks.first)
        model.selection = item.key
        model.changeCompletedView(.fold)
        model.changeTitle(" ", of: item)
        model.toggleCompletion(item)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertNil(model.completionNotice)
        XCTAssertEqual(model.selection, item.key)
        XCTAssertFalse(try XCTUnwrap(model.workspace?.state.records[item.key]).isClosed)

        model.changeTitle("Review the instrument log", of: item)
        model.changeDescription("Logbook entry verified", of: item)
        model.toggleCompletion(item)
        try await waitForIdle(model)
        XCTAssertNil(model.detailDraft)
        XCTAssertEqual(model.selection, item.key)
        XCTAssertFalse(try XCTUnwrap(model.navigation).completedFolded)
        let done = try XCTUnwrap(model.workspace?.state.records[item.key])
        XCTAssertTrue(done.isCompleted)
        XCTAssertTrue(try XCTUnwrap(model.visibleRows.first { $0.id == item.key.id }).record.isCompleted)
        XCTAssertEqual(done.title, "Review the instrument log")
        XCTAssertEqual(done.content, "Logbook entry verified")
        let undo = try XCTUnwrap(model.completionNotice)
        let presentation = AccountDetailPresentation()
        let panel = AccountPanel(model: model, presentation: presentation, openLocal: {})
        try await render(panel, name: "completed", widths: [1140, 581, 400]) { view, _ in
            presentation.show()
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(model.completionNotice?.id, undo.id)
            XCTAssertEqual(model.selection, item.key)
        }
        model.undoCompletion(undo)
        try await waitForIdle(model)
        XCTAssertNil(model.completionNotice)
        XCTAssertEqual(model.selection, item.key)
        XCTAssertFalse(try XCTUnwrap(model.visibleRows.first { $0.id == item.key.id }).record.isClosed)
        XCTAssertFalse(try XCTUnwrap(model.workspace?.state.records[item.key]).isClosed)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.selection, item.key)
        let saved = try XCTUnwrap(reopened.workspace?.state.records[item.key])
        XCTAssertEqual(saved.title, done.title)
        XCTAssertEqual(saved.content, done.content)
        XCTAssertFalse(saved.isClosed)
        reopened.toggleCompletion(saved)
        try await waitForIdle(reopened)
        let expired = try XCTUnwrap(reopened.completionNotice)
        let completed = try XCTUnwrap(reopened.workspace?.state.records[item.key])
        reopened.changeTitle("A newer title", of: completed)
        reopened.undoCompletion(expired)
        try await waitForIdle(reopened)
        XCTAssertNil(reopened.completionNotice)
        XCTAssertTrue(try XCTUnwrap(reopened.workspace?.state.records[item.key]).isCompleted)
        XCTAssertEqual(reopened.workspace?.state.records[item.key]?.title, "A newer title")
        reopened.changeCompletedView(.toggleVisibility)
        XCTAssertTrue(reopened.visibleRows.isEmpty)
        reopened.changeCompletedView(.toggleVisibility)
        XCTAssertEqual(reopened.visibleRows.map(\.id), [item.key.id])
        reopened.changeCompletedView(.fold)
        XCTAssertTrue(reopened.visibleRows.isEmpty)
        reopened.changeCompletedView(.fold)
        XCTAssertEqual(reopened.visibleRows.map(\.id), [item.key.id])
        reopened.syncNow()
        try await waitForIdle(reopened)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testTaskDescriptionUndoCancellationValidationAndReopen() async throws {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Only run with an isolated TaskovskyNet service")
        }
        let root = try directory()
        let model = MacAccount(client: AccountClient(root: root))
        model.restore()
        try await waitForIdle(model)
        model.server = "http://127.0.0.1:55433"
        model.email = UUID().uuidString + "@example.invalid"
        model.password = UUID().uuidString
        model.authenticate(register: true)
        try await waitForIdle(model)
        model.title = "Reading"
        model.add()
        try await waitForIdle(model)
        let item = try XCTUnwrap(model.workspace?.inboxTasks.first)
        model.selection = item.key
        let body = "Logbook **entry** 🌿 e\u{301}\r\nNext line\n"
        let presentation = AccountDetailPresentation()
        let panel = AccountPanel(model: model, presentation: presentation, openLocal: {})
        func editor(_ view: NSView) -> NSTextView? {
            if let text = view as? NSTextView, text.accessibilityIdentifier() == "AccountTaskDescription" { return text }
            for child in view.subviews { if let text = editor(child) { return text } }
            return nil
        }
        func reveal(_ view: NSView) async throws -> NSTextView {
            // Moving from the host window's initial 1140 points into the
            // overlay hides detail. Reopen the still-selected row.
            presentation.show()
            for _ in 0..<100 {
                view.layoutSubtreeIfNeeded()
                if let input = editor(view) { return input }
                try await Task.sleep(for: .milliseconds(10))
            }
            return try XCTUnwrap(editor(view))
        }
        try await render(panel, name: "description", widths: [581, 400, 1140]) { view, _ in
            let input = try await reveal(view)
            XCTAssertTrue(try XCTUnwrap(view.window).makeFirstResponder(input))
            input.insertText(body, replacementRange: NSRange(location: 0, length: 0))
            XCTAssertEqual(model.detailDraft?.text.content.utf8.map { $0 }, Array(body.utf8))
            try await Task.sleep(for: .milliseconds(20))
            input.breakUndoCoalescing()
            let history = try XCTUnwrap(input.undoManager)
            XCTAssertTrue(history.canUndo)
            history.undo()
            XCTAssertTrue(input.string.isEmpty)
            XCTAssertNil(model.detailDraft)
            history.redo()
            XCTAssertEqual(model.detailDraft?.text.content, body)
            model.changeTitle("Discard both", of: item)
            model.cancelDetail()
            XCTAssertNil(model.detailDraft)
            XCTAssertEqual(model.workspace?.inboxTasks.first?.title, "Reading")
            XCTAssertEqual(model.workspace?.inboxTasks.first?.content, "")
        }
        model.changeDescription("[Field notes](./log)", of: item)
        try await Task.sleep(for: .milliseconds(950))
        XCTAssertTrue(model.detailDraft?.introducesStructure == true)
        XCTAssertEqual(model.workspace?.inboxTasks.first?.content, "")
        model.cancelDetail()
        model.changeDescription(String(repeating: "a", count: 32_769), of: item)
        model.selection = nil
        try await waitForIdle(model)
        XCTAssertEqual(model.selection, item.key)
        XCTAssertTrue(model.detailDraft?.error?.contains("32,768") == true)
        model.changeDescription("Intermediate", of: item)
        model.changeTitle("Instrument log", of: item)
        model.saveDetail()
        model.changeDescription(body, of: item)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertNil(model.detailDraft)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.selection, item.key)
        let current = try XCTUnwrap(reopened.workspace?.state.records[item.key])
        XCTAssertEqual(current.title, "Instrument log")
        XCTAssertEqual(current.content.map { Data($0.utf8) }, Data(body.utf8))
        let saved = AccountPanel(model: reopened, presentation: presentation, openLocal: {})
        try await render(saved, name: "description-saved", widths: [581, 400, 1140]) { view, _ in
            let input = try await reveal(view)
            XCTAssertEqual(Data(input.string.utf8), Data(body.utf8))
        }
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testRestoreSelectionKeepsNarrowListVisibleBeforeReopeningDetail() async throws {
        let (directory, initial, owner) = try await populatedAccount()
        let row = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "A-due" })
        initial.selection = row.key
        initial.recordScroll(session: owner.session, project: owner.inbox, closedView: nil, id: row.key.id, offset: 0)
        let reopened = MacAccount(client: AccountClient(root: directory), openingSavedAccount: true)
        let presentation = AccountDetailPresentation()
        let panel = AccountPanel(model: reopened, presentation: presentation, openLocal: {})
        try await render(panel, name: "selection-restored", widths: [400, 946]) { view, width in
            try await self.waitForIdle(reopened)
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(reopened.selection, row.key)
            let fields = self.editableFields(in: view)
            let hasTitle = fields.contains { $0.stringValue == row.title && !$0.isHiddenOrHasHiddenAncestor }
            XCTAssertEqual(hasTitle, width == 946)
            XCTAssertEqual(presentation.hidden, width == 400)
        }
        reopened.signOut()
        try await waitForIdle(reopened)
        XCTAssertNil(reopened.workspace)
    }

    func testTitleFoldingValidationAndSessionOwnership() async throws {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Only run with an isolated TaskovskyNet service")
        }
        let root = try directory()
        let model = MacAccount(client: AccountClient(root: root))
        model.server = "http://127.0.0.1:55433"
        model.email = UUID().uuidString + "@example.invalid"
        model.password = UUID().uuidString
        model.authenticate(register: true)
        try await waitForIdle(model)
        let session = try XCTUnwrap(model.workspace)
        model.title = "Station"
        model.add()
        try await waitForIdle(model)
        let task = try XCTUnwrap(model.workspace?.inboxTasks.first)
        model.selection = task.key
        let presentation = AccountDetailPresentation()
        let panel = AccountPanel(model: model, presentation: presentation, openLocal: {})
        model.changeTitle("  ", of: task)
        model.selection = nil
        try await waitForIdle(model)
        XCTAssertEqual(model.selection, task.key)
        XCTAssertEqual(model.detailDraft?.text.title, "  ")
        XCTAssertTrue(model.detailDraft?.error?.contains("1,024") == true)
        model.signOut()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.session, session.session)
        try await render(panel, name: "title-invalid", widths: [946, 945, 581, 400]) { view, width in
            XCTAssertTrue(model.detailDraft?.error?.contains("1,024") == true)
            XCTAssertEqual(model.detailDraft?.text.title, "  ")
            XCTAssertEqual(model.selection, task.key)
            let editors = self.editableFields(in: view)
            XCTAssertEqual(editors.count, 2, "Expected Quick Add and a single detail field at width \(width)")
            XCTAssertEqual(editors.filter { $0.stringValue == "  " }.count, 1)
        }
        model.cancelDetail()
        XCTAssertNil(model.detailDraft)
        XCTAssertEqual(model.workspace?.inboxTasks.first?.title, "Station")

        let revised = "  Маршрут 🌲 e\u{301}  "
        model.changeTitle(revised, of: task)
        // Cross the actual boundary before the 800 ms debounce expires.
        try await render(panel, name: "title-fold", widths: [946, 945, 900, 956]) { view, width in
            if width == 946 { XCTAssertNotNil(model.detailDraft) }
            if width == 945 {
                // The local transaction and the view update complete separately.
                for _ in 0..<150 {
                    if presentation.hidden && self.editableFields(in: view).count == 1 { break }
                    try await Task.sleep(for: .milliseconds(10))
                    view.layoutSubtreeIfNeeded()
                }
                XCTAssertNil(model.detailDraft)
                XCTAssertEqual(model.workspace?.inboxTasks.first?.title, revised)
                XCTAssertTrue(presentation.hidden)
            }
            if width == 900 {
                // Reopen the same selected row after capturing the folded state.
                XCTAssertTrue(presentation.hidden)
                model.selection = task.key
                presentation.show()
                for _ in 0..<150 {
                    if self.editableFields(in: view).count == 2 { break }
                    try await Task.sleep(for: .milliseconds(10))
                    view.layoutSubtreeIfNeeded()
                }
            }
            let editors = self.editableFields(in: view)
            XCTAssertEqual(editors.count, width == 945 ? 1 : 2)
            XCTAssertEqual(editors.filter { $0.stringValue.utf8.elementsEqual(revised.utf8) }.count, width == 945 ? 0 : 1)
            XCTAssertEqual(model.selection, task.key)
        }
        try await waitForIdle(model)
        XCTAssertNil(model.detailDraft)
        XCTAssertEqual(model.selection, task.key)
        let edited = try XCTUnwrap(model.workspace?.inboxTasks.first)
        XCTAssertEqual(edited.title.map { Array($0.utf8) }, Array(revised.utf8))
        model.changeTitle("Intermediate", of: edited)
        model.saveDetail()
        model.changeTitle("Latest", of: edited)
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.inboxTasks.first?.title, "Latest")
        let latest = try XCTUnwrap(model.workspace?.inboxTasks.first)
        model.changeTitle("Autosaved", of: latest)
        try await Task.sleep(for: .milliseconds(950))
        try await waitForIdle(model)
        XCTAssertNil(model.detailDraft)
        model.syncNow()
        try await waitForIdle(model)
        let confirmed = try XCTUnwrap(model.workspace)
        XCTAssertTrue(confirmed.state.pending.isEmpty)
        XCTAssertEqual(confirmed.state.drafts, 0)
        XCTAssertEqual(confirmed.inboxTasks.first?.title, "Autosaved")
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.selection, task.key)
        XCTAssertEqual(reopened.workspace?.inboxTasks.first?.title, "Autosaved")
        do {
            _ = try await reopened.client.saveTaskTitle(session: session.session, generation: session.state.generation,
                                                        original: task, title: "Wrong session")
            XCTFail("A previous session cannot edit the new workspace")
        } catch ReplicaError.staleRequest {}
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    enum LayoutFixture: String {
        case datePilot = "date-pilot"
        case notes
        case batchPriority = "batch-priority"
        case batchDate = "batch-date"
        case batchShift = "batch-shift"
        case noteConversion = "note-conversion"
        case noteFilter = "note-filter"
        case writing
        case listWriting = "list-writing"
        case taskLinks = "task-links"
        case writingActions = "writing-actions"
        case writingViews = "writing-views"
        case blockWriting = "block-writing"
        case webWriting = "web-writing"
        case inlineWriting = "inline-writing"
        case layouts
        case tray = "timeline-tray"
        case navigation = "timeline-navigation"
        case timelineDisplay = "timeline-display"
        case timelineBlocks = "timeline-blocks"
        case savedFilter = "saved-filter"
        case scopedFilter = "scoped-filter"
        case advancedFilter = "advanced-filter"
        case previewFilter = "preview-filter"
        case matrix
        case matrixEditor = "matrix-editor"
        case matrixBatch = "matrix-batch"
        case repeatSkip = "repeat-skip"
        case repeatPatterns = "repeat-patterns"
        case repeatAnchors = "repeat-anchors"
        case repeatScope = "repeat-scope"
        case calendarOverflow = "calendar-overflow"
        case calendarZones = "calendar-zones"
        case calendarClocks = "calendar-clocks"
        case calendarDisplay = "calendar-display"
        case calendarLayers = "calendar-layers"
        case calendarActivity = "calendar-activity"
        case calendarCheckIn = "calendar-check-in"
        case ownedEvent = "owned-event"
        case ownedEventDrag = "owned-event-drag"
        case matrixSwap = "matrix-swap"
        case matrixTransfer = "matrix-transfer"
        case matrixOrder = "matrix-order"
        case matrixCapture = "matrix-capture"
        case legacyMatrix = "legacy-matrix"
        case reservedMatrix = "reserved-matrix"
        case deleteFilter = "delete-filter"
        case memberFilter = "member-filter"
        case timelineSections = "timeline-sections"
    }

    func populatedAccount(board: Bool = false, transfer: Bool = false,
                          sections: Bool = false, groups: Bool = false,
                          search: Bool = false, dates: Bool = false, repeating: Bool = false,
                          linked: Bool = false, future: Bool = false,
                          timeline: Bool = false, arrange: Bool = false,
                          placement: Bool = false, events: Bool = false,
                          calendarPreferences: Bool = false, mini: Bool = false,
                          range: Bool = false, ending: Bool = false,
                          smart: Bool = false, pins: Bool = false,
                          inboxReplacement: Bool = false, tagPicker: Bool = false,
                          tagMerge: Bool = false, tagRemoval: Bool = false,
                          sectionNames: Bool = false,
                          sectionTransfer: Bool = false,
                          sectionRemoval: Bool = false,
                          sectionRestore: Bool = false, scopedOrder: Bool = false,
                          completedPages: Bool = false, display: Bool = false,
                          layout: LayoutFixture? = nil, cardRanks: Bool = false,
                          boardColumns: Bool = false, boardOptions: Bool = false) async throws -> (URL, MacAccount, AccountWorkspace) {
        guard let folder = ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] else {
            throw XCTSkip("Only run with an isolated TaskovskyNet service")
        }
        let directoryURL = URL(filePath: folder)
        let name = layout?.rawValue ?? (boardOptions ? "board-options" : boardColumns ? "board-columns" : cardRanks ? "board-ranks" : display ? "display" : completedPages ? "completed-pages" : scopedOrder ? "scoped-order" : sectionRestore ? "section-restore" : sectionRemoval ? "section-removal" : sectionTransfer ? "section-transfer" : sectionNames ? "section-names" : tagRemoval ? "tag-removal" : tagMerge ? "tag-merge" : tagPicker ? "tag-picker" : inboxReplacement ? "inbox" : pins ? "pins" : smart ? "smart" : ending ? "ending" : range ? "range" : mini ? "mini" : calendarPreferences ? "calendar-preferences" : events ? "events" : placement ? "placement" : arrange ? "arrange" : timeline ? "timeline" : future ? "future" : linked ? "linked" : repeating ? "repeat" : dates ? "dates" : search ? "search" : groups ? "groups" : sections ? "sections" : transfer ? "transfer" : board ? "board" : "mac")
        let mac = directoryURL.appending(path: name + "/account.json")
        if board || transfer || sections || groups || search || dates || repeating || linked || future || timeline || arrange || placement || events || calendarPreferences || mini || range || ending || smart || pins || inboxReplacement || tagPicker || tagMerge || tagRemoval || sectionNames || sectionTransfer || sectionRemoval || sectionRestore || scopedOrder || completedPages || display || layout != nil || cardRanks || boardColumns || boardOptions, !FileManager.default.fileExists(atPath: mac.path) {
            throw XCTSkip("Seed the separate " + name + " account with --duplicate")
        }
        let fixture = FileManager.default.fileExists(atPath: mac.path) ? mac : directoryURL.appending(path: "account.json")
        let config = try WireValue.parse(Data(contentsOf: fixture))
        let email = try XCTUnwrap(config["email"]?.string)
        guard config["origin"]?.string == "http://127.0.0.1:55433", email.hasSuffix("@example.invalid"),
              UUID(uuidString: String(email.prefix(36))) != nil else { throw WireError.unsupported("disposable account") }
        let root = try directory()
        let model = MacAccount(client: AccountClient(root: root))
        // Match AccountPanel.onAppear before signing in. Otherwise hosting
        // a panel midway through a test starts the first restore over its edits.
        model.restore()
        try await waitForIdle(model)
        model.server = "http://127.0.0.1:55433"
        model.email = email
        model.password = try XCTUnwrap(config["password"]?.string)
        model.authenticate(register: false)
        try await waitForIdle(model)
        let session = try XCTUnwrap(model.workspace, model.status)
        return (root, model, session)
    }

    private func shellWindow(_ shell: AccountShell) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 480),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Taskovsky · Disposable window"
        window.isReleasedWhenClosed = false
        window.contentView = AccountShellAttachment.Anchor(shell: shell)
        return window
    }

    func testDockAndMenuTargetOnlyThePrimaryAccountWindow() async throws {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        let shell = delegate.shell
        let model = MacAccount(client: AccountClient(root: try directory()))
        var opened = 0
        XCTAssertTrue(delegate.applicationShouldTerminateAfterLastWindowClosed(app))
        XCTAssertTrue(delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false))
        shell.configure(model) { opened += 1 }
        XCTAssertFalse(delegate.applicationShouldTerminateAfterLastWindowClosed(app))
        let window = shellWindow(shell)
        defer { window.close() }
        XCTAssertTrue(shell.window === window)
        let menu = shell.menu()
        XCTAssertEqual(menu.items.first?.title, "Open Taskovsky")
        XCTAssertEqual(menu.items.last?.action, #selector(NSApplication.terminate(_:)))
        menu.performActionForItem(at: 0)
        XCTAssertTrue(window.isVisible)
        XCTAssertEqual(opened, 0)
        window.miniaturize(nil)
        for _ in 0..<50 where !window.isMiniaturized { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(window.isMiniaturized)
        XCTAssertFalse(delegate.applicationShouldHandleReopen(app, hasVisibleWindows: true))
        for _ in 0..<50 where window.isMiniaturized { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertFalse(window.isMiniaturized)
        XCTAssertTrue(window.isVisible)
        window.orderOut(nil)
        menu.performActionForItem(at: 0)
        menu.performActionForItem(at: 0)
        XCTAssertTrue(window.isVisible)
        XCTAssertTrue(shell.window === window)
        XCTAssertEqual(opened, 0)
        model.password = UUID().uuidString
        window.close()
        XCTAssertNil(shell.window)
        XCTAssertTrue(model.password.isEmpty)
        XCTAssertFalse(delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false))
        XCTAssertEqual(opened, 1)
        let other = shellWindow(shell)
        defer { other.close() }
        window.close()
        XCTAssertTrue(shell.window === other)
        shell.configure(nil) { XCTFail("Local mode must not open the account") }
        menu.performActionForItem(at: 0)
        XCTAssertNil(shell.window)
        XCTAssertEqual(opened, 1)
        XCTAssertTrue(delegate.applicationShouldTerminateAfterLastWindowClosed(app))
        XCTAssertEqual(delegate.applicationShouldTerminate(app), .terminateNow)
    }

    func testListIconsBrowseSearchResultsAndEmptyState() async throws {
        let catalog = try XCTUnwrap(ListIconCatalog.shared)
        for (name, query) in [("browse", ""), ("anchor", "anchor"), ("none", "zzzzyzx")] {
            let panel = AccountListIconPicker(catalog: catalog, recent: ["👩🏽‍💻", "🏳️‍🌈"], selected: "👩🏽‍💻",
                                              apply: { _, _ in XCTFail("Displaying icons must leave the draft alone") },
                                              query: query)
            try await render(panel, name: "list-icons-" + name, widths: [310])
        }
    }

    func testEditPersonalListAndInboxAndConfirmRemovalSeparately() async throws {
        let (root, model, session) = try await populatedAccount()
        let inbox = try XCTUnwrap(model.lists?.projectsByID[session.inbox])
        model.editList(inbox)
        let palette = try XCTUnwrap(model.listEditor)
        model.requestDeletion(palette)
        XCTAssertNil(palette.confirmation)
        palette.draft.color = "#4CA1FF"
        try await render(AccountListSheet(model: model, editor: palette, width: 364, height: 198),
                         name: "edit-inbox", widths: [364]) { view, _ in
            XCTAssertTrue(self.editableFields(in: view).isEmpty)
        }
        model.saveList(palette)
        try await waitForIdle(model)
        XCTAssertEqual(model.lists?.entries.first { $0.id == session.inbox }?.color, "#4CA1FF")
        let work = try XCTUnwrap(model.lists?.projectsByID["A-board"])
        model.editList(work)
        let protected = try XCTUnwrap(model.listEditor)
        model.requestDeletion(protected)
        XCTAssertNil(protected.confirmation)
        XCTAssertTrue(protected.failure?.contains("History and Trash") == true)
        try await render(AccountListSheet(model: model, editor: protected, width: 364, height: 315),
                         name: "edit-protected", widths: [364])
        protected.draft.kind = .note
        model.saveList(protected)
        XCTAssertTrue(protected.explainNotes)
        XCTAssertTrue(model.navigation?.explainedNoteList == true)
        protected.explainNotes = false
        model.cancelList(protected)
        XCTAssertEqual(model.lists?.entries.first { $0.id == work.key.id }?.kind, .mixed)

        model.newList()
        let new = try XCTUnwrap(model.listEditor)
        let title = UUID().uuidString
        new.draft.name = title
        model.saveList(new)
        try await waitForIdle(model)
        let id = try XCTUnwrap(model.lists?.entries.first { $0.name == title }?.id)
        model.navigate(to: id)
        let list = try XCTUnwrap(model.lists?.projectsByID[id])
        model.editList(list)
        let edit = try XCTUnwrap(model.listEditor)
        edit.draft.order = "4.5"
        model.saveList(edit)
        XCTAssertTrue(edit === model.listEditor)
        try await render(AccountListSheet(model: model, editor: edit, width: 364, height: 435),
                         name: "edit-order", widths: [364])
        edit.draft.order = "-84"
        edit.draft.name = "Harbor safety"
        edit.draft.pinned = true
        edit.draft.showInSmartLists = false
        try await render(AccountListSheet(model: model, editor: edit, width: 774, height: 552),
                         name: "edit-list", widths: [774])
        model.saveList(edit)
        try await waitForIdle(model)
        XCTAssertEqual(model.navigation?.project, id)
        let renamed = try XCTUnwrap(model.lists?.projectsByID[id])
        XCTAssertEqual(renamed.rank, -84)
        XCTAssertEqual(model.lists?.entries.first { $0.id == id }?.name, "Harbor safety")
        model.changeList(renamed, .makeDefault(replacing: session.inbox))
        try await waitForIdle(model)
        model.editList(renamed)
        let deletion = try XCTUnwrap(model.listEditor)
        deletion.draft.name = "Unsaved"
        model.requestDeletion(deletion)
        let replace = try XCTUnwrap(deletion.confirmation)
        XCTAssertTrue(replace.needsReplacement)
        XCTAssertFalse(replace.canConfirm)
        try await render(AccountArchiveSheet(model: model, editor: replace, width: 364, availableHeight: 315),
                         name: "delete-default", widths: [364])
        replace.selection = session.inbox
        model.confirmArchive(replace)
        try await waitForIdle(model)
        XCTAssertEqual(model.lists?.defaultProjectID, session.inbox)
        XCTAssertTrue(deletion === model.listEditor)
        XCTAssertEqual(deletion.draft.name, "Unsaved")
        model.requestDeletion(deletion)
        let prompt = try XCTUnwrap(deletion.confirmation)
        XCTAssertEqual(prompt.name, "Harbor safety")
        XCTAssertTrue(prompt.deleting)
        XCTAssertFalse(prompt.needsReplacement)
        try await render(AccountArchiveSheet(model: model, editor: prompt, width: 440, availableHeight: 315),
                         name: "delete-empty", widths: [440])
        model.cancelArchive(prompt)
        model.confirmArchive(prompt)
        XCTAssertTrue(deletion === model.listEditor)
        XCTAssertNotNil(model.lists?.projectsByID[id])
        model.requestDeletion(deletion)
        let accepted = try XCTUnwrap(deletion.confirmation)
        model.confirmArchive(accepted)
        model.confirmArchive(accepted)
        try await waitForIdle(model)
        XCTAssertNil(model.listEditor)
        XCTAssertNil(model.lists?.projectsByID[id])
        XCTAssertEqual(model.navigation?.project, session.inbox)
        for _ in 0..<8 where model.workspace?.state.pending.isEmpty != true {
            model.sync()
            try await waitForIdle(model)
        }
        XCTAssertEqual(model.workspace?.state.pending.count, 0)
        XCTAssertEqual(model.workspace?.state.drafts, session.state.drafts)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertNil(reopened.lists?.projectsByID[id])
        XCTAssertEqual(reopened.navigation?.project, session.inbox)
        XCTAssertTrue(reopened.navigation?.explainedNoteList == true)
        XCTAssertEqual(reopened.lists?.entries.first { $0.id == session.inbox }?.color, "#4CA1FF")
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testSidebarDefaultMustChangeSeparatelyBeforeArchiving() async throws {
        let (root, model, session) = try await populatedAccount()
        let inbox = try XCTUnwrap(model.lists?.projectsByID[session.inbox])
        model.requestArchive(inbox)
        XCTAssertNil(model.archiveEditor)
        let list = try XCTUnwrap(model.lists?.projectsByID["A-line"])
        model.navigate(to: list.key.id)
        let visit = try XCTUnwrap(session.state.records.values.first { $0.key.id == "A-range" })
        let day = try XCTUnwrap(visit.schedule(clock: AccountClock(zone: .current))?.start.day)
        model.setProjectViewport(.init(day), project: list.key.id, session: session.session)
        XCTAssertTrue(model.visibleRows.contains { $0.record.key == visit.key })
        let task = try XCTUnwrap(model.visibleRows.first?.record)
        let rows = model.visibleRows.map(\.id)
        model.selection = task.key
        model.changeTitle("  ", of: task)
        model.requestArchive(list)
        try await waitForIdle(model)
        XCTAssertNil(model.archiveEditor)
        XCTAssertNotNil(model.detailDraft?.error)
        model.cancelDetail()
        model.changeList(list, .pin(true))
        try await waitForIdle(model)
        let pinned = try XCTUnwrap(model.lists?.projectsByID[list.key.id])
        XCTAssertTrue(try XCTUnwrap(model.lists).ungrouped.contains { $0.id == list.key.id && $0.pinned })
        try await render(AccountPanel(model: model, openLocal: {}), name: "sidebar-pin", widths: [1140, 582])
        model.changeList(pinned, .makeDefault(replacing: session.inbox))
        try await waitForIdle(model)
        XCTAssertEqual(model.lists?.defaultProjectID, list.key.id)
        model.requestArchive(pinned)
        let blocked = try XCTUnwrap(model.archiveEditor)
        XCTAssertTrue(blocked.needsReplacement)
        XCTAssertFalse(blocked.canConfirm)
        XCTAssertEqual(blocked.choices.first?.id, list.key.id)
        model.confirmArchive(blocked)
        XCTAssertTrue(blocked === model.archiveEditor)
        try await render(AccountArchiveSheet(model: model, editor: blocked, width: 440, availableHeight: 500),
                         name: "default-required", widths: [440])
        model.cancelArchive(blocked)
        XCTAssertEqual(model.lists?.defaultProjectID, list.key.id)
        model.requestArchive(pinned)
        let replace = try XCTUnwrap(model.archiveEditor)
        replace.selection = session.inbox
        XCTAssertTrue(replace.canConfirm)
        try await render(AccountArchiveSheet(model: model, editor: replace, width: 364, availableHeight: 315),
                         name: "default-change", widths: [364])
        model.confirmArchive(replace)
        try await waitForIdle(model)
        XCTAssertEqual(model.lists?.defaultProjectID, session.inbox)
        XCTAssertFalse(try XCTUnwrap(model.lists).archived.contains { $0.id == list.key.id })
        model.requestArchive(pinned)
        let cancel = try XCTUnwrap(model.archiveEditor)
        XCTAssertFalse(cancel.needsReplacement)
        try await render(AccountArchiveSheet(model: model, editor: cancel, width: 440, availableHeight: 500),
                         name: "archive", widths: [440])
        try await render(AccountArchiveSheet(model: model, editor: cancel, width: 364, availableHeight: 315),
                         name: "archive", widths: [364])
        model.cancelArchive(cancel)
        model.confirmArchive(cancel)
        XCTAssertFalse(try XCTUnwrap(model.lists).archived.contains { $0.id == list.key.id })
        model.requestArchive(pinned)
        model.confirmArchive(try XCTUnwrap(model.archiveEditor))
        try await waitForIdle(model)
        model.sync()
        try await waitForIdle(model)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertTrue(try XCTUnwrap(reopened.lists).archived.contains { $0.id == list.key.id })
        XCTAssertEqual(reopened.navigation?.project, list.key.id)
        XCTAssertEqual(reopened.visibleRows.map(\.id), rows)
        XCTAssertFalse(try XCTUnwrap(reopened.workspace).canEditTitle(task))
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "archived-list", widths: [1140, 581])
        reopened.changeList(try XCTUnwrap(reopened.lists?.projectsByID[list.key.id]), .archive(false))
        try await waitForIdle(reopened)
        XCTAssertTrue(try XCTUnwrap(reopened.workspace).canEditTitle(task))
        reopened.changeList(pinned, .pin(false))
        try await waitForIdle(reopened)
        reopened.sync()
        try await waitForIdle(reopened)
        XCTAssertTrue(try XCTUnwrap(reopened.workspace).state.pending.isEmpty)
        XCTAssertEqual(reopened.lists?.projectsByID[list.key.id]?.payload, list.payload)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testDuplicateListPromptEdgesDoNotDependOnTextSelection() {
        let prompt = AccountPromptScroll(frame: NSRect(x: 0, y: 0, width: 300, height: 66))
        let label = NSTextField(wrappingLabelWithString: String(repeating: "W", count: 256))
        label.frame = NSRect(x: 0, y: 0, width: 284, height: 238)
        prompt.documentView = label
        prompt.layoutSubtreeIfNeeded()
        let visible = prompt.documentVisibleRect
        prompt.goToEdge(end: true)
        XCTAssertNotEqual(prompt.documentVisibleRect.minY, visible.minY)
        XCTAssertEqual(prompt.documentVisibleRect.maxY, label.bounds.height, accuracy: 1)
        prompt.goToEdge(end: false)
        XCTAssertEqual(prompt.documentVisibleRect.minY, visible.minY, accuracy: 1)
    }

    func testDuplicateListCancelValidationCommitAndReopen() async throws {
        let (root, model, session) = try await populatedAccount()
        let lists = try XCTUnwrap(model.lists)
        for id in [session.inbox, "A-archive"] {
            model.duplicateList(try XCTUnwrap(lists.projectsByID[id]))
            XCTAssertNil(model.copyEditor)
        }
        let source = try XCTUnwrap(lists.projectsByID["A-board"])
        let task = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "A-due" })
        model.selection = task.key
        model.changeTitle(" ", of: task)
        model.duplicateList(source)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertNil(model.copyEditor)
        model.cancelDetail()
        model.duplicateList(source)
        let original = try XCTUnwrap(model.copyEditor)
        XCTAssertEqual(original.policy, .incomplete)
        XCTAssertFalse(model.canChangeLists)
        try await render(AccountCopySheet(model: model, editor: original, width: 550, availableHeight: 540),
                         name: "duplicate", widths: [550])
        let long = AccountCopyEditor(workspace: session, source: source, name: String(repeating: "W", count: 256))
        long.policy = .reset
        try await render(AccountCopySheet(model: model, editor: long, width: 364, availableHeight: 290),
                         name: "duplicate-long", widths: [364])
        original.policy = .reset
        model.cancelCopy(original)
        model.confirmCopy(original)
        XCTAssertNil(model.copyEditor)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        model.duplicateList(source)
        let editor = try XCTUnwrap(model.copyEditor)
        XCTAssertEqual(editor.policy, .incomplete)
        editor.policy = .keep
        try await render(AccountCopySheet(model: model, editor: editor, width: 550, availableHeight: 500),
                         name: "duplicate-keep", widths: [550])
        model.confirmCopy(editor)
        model.confirmCopy(editor)
        try await waitForIdle(model)
        XCTAssertNil(model.copyEditor)
        let copy = try XCTUnwrap(model.navigation?.project)
        XCTAssertNotEqual(copy, source.key.id)
        let row = try XCTUnwrap(model.lists?.entries.first { $0.id == copy })
        XCTAssertEqual(row.name, "Observations Copy")
        let rows = model.visibleRows.map(\.id)
        XCTAssertEqual(rows.count, 6)
        XCTAssertTrue(rows.allSatisfy { UUID(uuidString: $0) != nil })
        model.sync()
        try await waitForIdle(model)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.navigation?.project, copy)
        XCTAssertEqual(reopened.visibleRows.map(\.id), rows)
        XCTAssertEqual(reopened.lists?.entries.filter { $0.name == row.name }.count, 1)
        XCTAssertTrue(try XCTUnwrap(reopened.workspace).state.pending.isEmpty)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "duplicate-open", widths: [1140, 582, 581])
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testDeleteFolderKeepsSelectedListAndRejectsAnOldConfirmation() async throws {
        let (root, model, session) = try await populatedAccount()
        let existing = try XCTUnwrap(model.lists?.foldersByID["A-folder"])
        let invalid = try XCTUnwrap(model.lists?.projectsByID["A-board"])
        XCTAssertNil(model.removalPrompt(for: invalid))
        let cancelled = try XCTUnwrap(model.removalPrompt(for: existing))
        let stale = AccountFolderRemoval(session: UUID(), generation: cancelled.generation, folder: existing)
        model.removeFolder(stale)
        model.removeFolder(AccountFolderRemoval(session: session.session, generation: "old", folder: existing))
        XCTAssertNil(model.operation)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        let task = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "A-due" })
        model.selection = task.key
        model.changeTitle(" ", of: task)
        model.removeFolder(cancelled)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        model.cancelDetail()
        model.newList()
        let editor = try XCTUnwrap(model.listEditor)
        model.removeFolder(cancelled)
        XCTAssertNotNil(model.lists?.foldersByID["A-folder"])
        editor.draft.name = "West pier"
        model.newFolder(in: editor)
        editor.folderEditor?.draft.name = "Temporary sites"
        model.createFolder(in: editor)
        try await waitForIdle(model)
        let id = try XCTUnwrap(editor.draft.folder)
        model.saveList(editor)
        try await waitForIdle(model)
        let list = try XCTUnwrap(model.lists?.entries.first { $0.folder == id })
        model.navigate(to: list.id)
        let folder = try XCTUnwrap(model.lists?.foldersByID[id])
        let request = try XCTUnwrap(model.removalPrompt(for: folder))
        model.removeFolder(request)
        model.removeFolder(request)
        try await waitForIdle(model)
        XCTAssertNil(model.lists?.foldersByID[id])
        XCTAssertNil(model.removalPrompt(for: folder))
        XCTAssertEqual(model.navigation?.project, list.id)
        XCTAssertEqual(model.lists?.ungrouped.first { $0.id == list.id }?.name, list.name)
        XCTAssertNotNil(model.lists?.foldersByID["A-folder"])
        model.sync()
        try await waitForIdle(model)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.navigation?.project, list.id)
        XCTAssertNil(reopened.lists?.foldersByID[id])
        XCTAssertNil(reopened.lists?.entries.first { $0.id == list.id }?.folder)
        XCTAssertEqual(reopened.lists?.ungrouped.first { $0.id == list.id }?.name, list.name)
        XCTAssertTrue(try XCTUnwrap(reopened.workspace).state.pending.isEmpty)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "removed-folder", widths: [1140, 582, 581])
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testListMoveHonorsInvalidTitleAndKeepsTheOpenProjectAndItsRows() async throws {
        let (root, model, session) = try await populatedAccount()
        let lists = try XCTUnwrap(model.lists)
        let first = try XCTUnwrap(lists.projectsByID["A-board"])
        let folder = try XCTUnwrap(lists.foldersByID["A-folder"])
        let entry = try XCTUnwrap(lists.entries.first { $0.id == "A-board" })
        let out = try XCTUnwrap(PersonalListMove(assigning: first, folder: nil))
        let task = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "A-due" })
        model.selection = task.key
        model.changeTitle(" ", of: task)
        model.moveListEntry(out)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        model.cancelDetail()
        model.navigate(to: entry.id)
        let rows = model.visibleRows.map(\.id)
        XCTAssertFalse(rows.isEmpty)
        model.moveListEntry(out)
        try await waitForIdle(model)
        XCTAssertEqual(model.navigation?.project, entry.id)
        XCTAssertEqual(model.visibleRows.map(\.id), rows)
        XCTAssertTrue(try XCTUnwrap(model.lists).ungrouped.contains { $0.id == entry.id })
        model.moveListEntry(out)
        try await waitForIdle(model)
        XCTAssertTrue(model.status.contains("changed"))
        let moved = try XCTUnwrap(model.lists?.projectsByID[entry.id])
        let back = try XCTUnwrap(PersonalListMove(assigning: moved, folder: folder))
        model.moveListEntry(back)
        try await waitForIdle(model)
        XCTAssertEqual(model.lists?.entries.first { $0.id == entry.id }, entry)
        model.sync()
        try await waitForIdle(model)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.navigation?.project, entry.id)
        XCTAssertEqual(reopened.visibleRows.map(\.id), rows)
        XCTAssertEqual(reopened.lists?.entries.first { $0.id == entry.id }, entry)
        XCTAssertTrue(try XCTUnwrap(reopened.workspace).state.pending.isEmpty)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "moved-list", widths: [1140, 582, 581])
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testNestedFolderValidationCancelSaveAndIndependentPersistence() async throws {
        let (root, model, session) = try await populatedAccount()
        let initialHeight = AccountLayout.sidebarContentHeight(model.lists)
        let count = try XCTUnwrap(model.lists).sections.count
        model.newList(folder: "A-folder")
        let editor = try XCTUnwrap(model.listEditor)
        editor.draft.name = "Inspection log"
        editor.draft.layout = .board
        model.pickListIcon("🌍", in: editor, remember: true)
        let before = editor.draft
        model.newFolder(in: editor)
        let cancelled = try XCTUnwrap(editor.folderEditor)
        try await render(AccountListSheet(model: model, editor: editor, width: 774, height: 460),
                         name: "new-folder", widths: [774])
        model.newFolder(in: editor)
        model.cancelList(editor)
        model.saveList(editor)
        XCTAssertTrue(model.listEditor === editor && editor.folderEditor === cancelled)
        model.pickListIcon("⚓", in: editor, remember: true)
        cancelled.draft.name = "   "
        model.createFolder(in: editor)
        XCTAssertEqual(cancelled.failure, "Folder name is empty.")
        try await render(AccountListSheet(model: model, editor: editor, width: 364, height: 335),
                         name: "new-folder-required", widths: [364])
        cancelled.draft.name = "   "
        XCTAssertEqual(cancelled.failure, "Folder name is empty.")
        cancelled.draft.name = String(repeating: "🪸", count: 33)
        XCTAssertNil(cancelled.failure)
        model.createFolder(in: editor)
        XCTAssertEqual(cancelled.failure, PersonalFolderDraft.Issue.tooLong.message)
        model.cancelFolder(in: editor)
        model.createFolder(in: editor)
        XCTAssertNil(editor.folderEditor)
        XCTAssertEqual(editor.draft, before)
        XCTAssertEqual(model.workspace?.state.pending.count, 0)
        XCTAssertEqual(model.lists?.sections.count, count)
        var ids = [String]()
        for index in 0...1 {
            if index == 1 { model.newList() }
            let owner = try XCTUnwrap(model.listEditor)
            owner.draft.name = before.name
            model.newFolder(in: owner)
            let folder = try XCTUnwrap(owner.folderEditor)
            folder.draft.name = "Dockyard"
            model.pickListIcon("⚓", in: owner, remember: true)
            if index == 0 {
                try await render(AccountListSheet(model: model, editor: owner, width: 774, height: 460),
                                 name: "new-folder-name", widths: [774])
            }
            model.createFolder(in: owner)
            model.createFolder(in: owner)
            model.cancelFolder(in: owner)
            model.cancelList(owner)
            try await waitForIdle(model)
            XCTAssertTrue(model.listEditor === owner)
            XCTAssertNil(owner.folderEditor)
            let id = try XCTUnwrap(owner.draft.folder)
            XCTAssertNotEqual(id, "A-folder")
            XCTAssertFalse(ids.contains(id))
            ids.append(id)
            let first = try XCTUnwrap(model.lists?.sections.first)
            XCTAssertEqual(first.folder.id, id)
            XCTAssertEqual(first.folder.name, "⚓Dockyard")
            XCTAssertEqual(AccountLayout.sidebarContentHeight(model.lists), initialHeight + Double(30 * (index + 1)))
            XCTAssertTrue(first.children.isEmpty)
            if index == 0 {
                var selected = before
                selected.folder = id
                XCTAssertEqual(owner.draft, selected)
                model.cancelList(owner)
                XCTAssertNil(model.listEditor)
                try await render(AccountPanel(model: model, openLocal: {}), name: "empty-folder", widths: [1140])
            } else {
                model.saveList(owner)
                try await waitForIdle(model)
            }
        }
        model.sync()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.pending.count, 0)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        let lists = try XCTUnwrap(reopened.lists)
        XCTAssertEqual(lists.sections.count, count + 2)
        XCTAssertEqual(lists.entries.count, PersonalLists(session).entries.count + 1)
        XCTAssertTrue(try XCTUnwrap(lists.sections.first { $0.id == ids[0] }).children.isEmpty)
        let children = try XCTUnwrap(lists.sections.first { $0.id == ids[1] }).children
        XCTAssertEqual(children.map(\.name), ["Inspection log"])
        XCTAssertEqual(children.first?.folder, ids[1])
        XCTAssertEqual(reopened.navigation?.listIcons, ["⚓", "🌍"])
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testListCreationCancelCollisionAndRestoredSelection() async throws {
        let (root, model, session) = try await populatedAccount()
        let task = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "A-due" })
        let before = try XCTUnwrap(model.lists).entries.count
        model.selection = task.key
        model.changeTitle("  ", of: task)
        model.newList(folder: "A-folder")
        try await waitForIdle(model)
        XCTAssertNil(model.listEditor)
        XCTAssertNotNil(model.detailDraft?.error)
        model.cancelDetail()
        model.newList()
        let cancelled = try XCTUnwrap(model.listEditor)
        XCTAssertEqual(cancelled.draft, PersonalListDraft())
        try await render(AccountListSheet(model: model, editor: cancelled, width: 774, height: 460),
                         name: "new-list", widths: [774])
        cancelled.draft.name = "Discard this"
        model.pickListIcon("👩🏽‍💻", in: cancelled, remember: true)
        model.pickListIcon("⚓", in: cancelled, remember: false)
        XCTAssertEqual(cancelled.draft.emoji, "⚓")
        model.pickListIcon("", in: cancelled, remember: true)
        XCTAssertEqual(cancelled.draft.emoji, "")
        XCTAssertEqual(model.navigation?.listIcons, ["👩🏽‍💻"])
        model.cancelList(cancelled)
        model.pickListIcon("🌍", in: cancelled, remember: true)
        XCTAssertEqual(model.navigation?.listIcons, ["👩🏽‍💻"])
        model.saveList(cancelled)
        XCTAssertNil(model.listEditor)
        XCTAssertEqual(model.workspace?.state.pending.count, 0)
        XCTAssertEqual(model.lists?.entries.count, before)
        model.newList(folder: "A-folder")
        let editor = try XCTUnwrap(model.listEditor)
        model.cancelList(cancelled)
        model.newList()
        model.present(.commands)
        XCTAssertTrue(editor === model.listEditor)
        XCTAssertNil(model.picker)
        XCTAssertEqual(editor.draft.folder, "A-folder")
        editor.draft.layout = .timeline
        editor.draft.kind = .note
        XCTAssertEqual(editor.draft.layout, .list)
        editor.draft.layout = .board
        editor.draft.color = "#4CA1FF"
        editor.draft.showInSmartLists = false
        editor.draft.name = "Observations"
        model.saveList(editor)
        XCTAssertEqual(model.lists?.catalog.issue(editor.draft), .duplicate)
        XCTAssertTrue(editor === model.listEditor)
        XCTAssertEqual(model.workspace?.state.pending.count, 0)
        for width in [774, 581, 364] {
            try await render(AccountListSheet(model: model, editor: editor, width: Double(width),
                                             height: width == 364 ? 335 : 460),
                             name: "new-list-collision", widths: [width])
        }
        model.pickListIcon("not an icon", in: editor, remember: true)
        XCTAssertEqual(editor.draft.emoji, "")
        model.pickListIcon("🏳️‍🌈", in: editor, remember: true)
        XCTAssertNil(model.lists?.catalog.issue(editor.draft))
        model.pickListIcon("👩🏽‍💻", in: editor, remember: true)
        XCTAssertEqual(model.navigation?.listIcons, ["👩🏽‍💻", "🏳️‍🌈"])
        let name = "Карта 🌿"
        editor.draft.name = "  " + name
        model.sync()
        try await waitForIdle(model)
        XCTAssertTrue(editor === model.listEditor)
        XCTAssertNil(model.lists?.catalog.issue(editor.draft))
        try await render(AccountListSheet(model: model, editor: editor, width: 774, height: 460),
                         name: "new-list-note", widths: [774])
        model.saveList(editor)
        model.saveList(editor)
        model.cancelList(editor)
        try await waitForIdle(model)
        XCTAssertNil(model.listEditor)
        XCTAssertEqual(model.lists?.entries.count, before + 1)
        XCTAssertEqual(model.navigation?.project, session.inbox)
        let list = try XCTUnwrap(model.lists?.entries.first { $0.name == name })
        XCTAssertEqual(list.folder, "A-folder")
        XCTAssertEqual(list.folderName, "Field trips")
        XCTAssertEqual(list.layout, .board)
        XCTAssertEqual(list.kind, .note)
        XCTAssertEqual(list.color, "#4CA1FF")
        XCTAssertFalse(list.showInSmartLists)
        model.navigate(to: list.id)
        model.sync()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.pending.count, 0)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(list.emoji, "👩🏽‍💻")
        XCTAssertEqual(reopened.navigation?.listIcons, ["👩🏽‍💻", "🏳️‍🌈"])
        XCTAssertEqual(reopened.navigation?.project, list.id)
        XCTAssertEqual(reopened.lists?.entries.first { $0.id == list.id }, list)
        XCTAssertEqual(reopened.lists?.entries.filter { $0.name == name }.count, 1)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "list-reopened", widths: [1140, 581])
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testIsolatedAccountKeepsItsKeychainNamespaceAcrossFirstLaunch() throws {
        let base = URL(fileURLWithPath: "/private/tmp").appending(path: "Taskovsky-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: base) }
        let url = base.appending(path: "agenda.json")
        let first = MacWorkspaceMode.isolatedAccountRoot(for: url)
        let service = DeviceKeychain(root: first).service
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: false)
        let reopened = MacWorkspaceMode.isolatedAccountRoot(for: url)
        XCTAssertEqual(DeviceKeychain(root: reopened).service, service)
        XCTAssertEqual(DeviceKeychain(root: base.appending(path: "agenda.json.account")).service, service)
        let other = MacWorkspaceMode.isolatedAccountRoot(for: base.appending(path: "other.json"))
        XCTAssertNotEqual(DeviceKeychain(root: other).service, service)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testSavedShellStartupAndClosingWithDraft() async throws {
        let (root, original, session) = try await populatedAccount()
        XCTAssertTrue(MacWorkspaceMode.hasSavedAccount(root))
        let model = MacAccount(client: AccountClient(root: root), openingSavedAccount: MacWorkspaceMode.hasSavedAccount(root))
        let panel = AccountPanel(model: model, openLocal: {})
        XCTAssertEqual(model.operation, .restoring)
        XCTAssertNil(model.workspace)
        try await render(panel.startup, name: "startup-rail", widths: [1140, 581, 400])
        model.restore()
        model.restore()
        try await waitForIdle(model)
        let loaded = try XCTUnwrap(model.workspace)
        XCTAssertEqual(loaded.profile, session.profile)
        XCTAssertEqual(loaded.email, original.email)
        XCTAssertNotEqual(loaded.session, session.session)
        model.sync()
        XCTAssertEqual(model.railStatus, "Syncing…")
        try await waitForIdle(model)
        XCTAssertEqual(model.railStatus, "Up to date")
        let task = try XCTUnwrap(loaded.inboxTasks.first { $0.key.id == "A-due" })
        model.selection = task.key
        try await render(panel, name: "startup-ready", widths: [1140, 581, 400])
        let shell = AccountShell()
        var opened = 0
        shell.configure(model) { opened += 1 }
        let window = shellWindow(shell)
        model.changeTitle("  ", of: task)
        window.close()
        try await waitForIdle(model)
        XCTAssertEqual(opened, 1)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertEqual(model.selection, task.key)
        XCTAssertEqual(model.workspace?.state.pending.count, 0)
        model.cancelDetail()
        let other = shellWindow(shell)
        model.title = "Close shell"
        model.add()
        try await waitForIdle(model)
        let added = try XCTUnwrap(model.workspace?.inboxTasks.first { $0.title == "Close shell" })
        model.selection = added.key
        model.changeTitle("Resume 🌿", of: added)
        other.close()
        try await waitForIdle(model)
        XCTAssertNil(model.detailDraft)
        XCTAssertEqual(opened, 1)
        XCTAssertEqual(model.workspace?.session, loaded.session)
        model.sync()
        try await waitForIdle(model)
        XCTAssertEqual(model.railStatus, "Up to date")
        let resumed = MacAccount(client: AccountClient(root: root), openingSavedAccount: true)
        resumed.restore()
        try await waitForIdle(resumed)
        XCTAssertEqual(resumed.workspace?.state.records[added.key]?.title, "Resume 🌿")
        XCTAssertEqual(resumed.selection, added.key)
        XCTAssertEqual(resumed.workspace?.state.pending.count, 0)
        resumed.signOut()
        try await waitForIdle(resumed)
        XCTAssertFalse(MacWorkspaceMode.hasSavedAccount(root))
    }

    @MainActor final class CalendarWindow {
        let target: MacAccount
        let parent: NSWindow
        let view: NSHostingView<AccountPanel>
        let prefix: String
        let waitForIdle: (MacAccount) async throws -> Void

        init(_ target: MacAccount, prefix: String, wait: @escaping (MacAccount) async throws -> Void) async throws {
            self.target = target
            self.prefix = prefix
            waitForIdle = wait
            let frame = try XCTUnwrap(NSScreen.main).visibleFrame
            parent = NSWindow(contentRect: NSRect(x: frame.minX, y: frame.minY, width: 1140, height: 760),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            parent.isReleasedWhenClosed = false
            view = NSHostingView(rootView: AccountPanel(model: target, openLocal: {}))
            parent.contentView = view
            parent.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(260))
        }

        func capture(_ name: String) throws {
            guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            let bytes = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try bytes.write(to: URL(filePath: path).appending(path: prefix + "-" + name + ".png"), options: .withoutOverwriting)
        }
        func mouse(_ type: NSEvent.EventType, _ p: CGPoint) async throws {
            let point = view.convert(CGPoint(x: p.x, y: view.isFlipped ? p.y : view.bounds.height - p.y), to: nil)
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: parent.windowNumber, context: nil,
                                                        eventNumber: 1, clickCount: 1, pressure: 1))
            parent.sendEvent(event)
            try await Task.sleep(for: .milliseconds(75))
        }
        func escape() async throws {
            let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                    timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: parent.windowNumber, context: nil,
                                                    characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                                    isARepeat: false, keyCode: 53))
            parent.sendEvent(key)
            try await Task.sleep(for: .milliseconds(125))
        }
        func drag(_ start: CGPoint, _ end: CGPoint, _ name: String, cancel: Bool = false,
                  hold: Int = 0) async throws {
            try await mouse(.leftMouseDown, start)
            try await mouse(.leftMouseDragged, CGPoint(x: start.x + 12, y: start.y))
            try await mouse(.leftMouseDragged, end)
            if hold > 0 { try await Task.sleep(for: .milliseconds(hold)) }
            try capture(name)
            if cancel {
                try await escape()
                try await mouse(.leftMouseDragged, CGPoint(x: end.x, y: end.y + 11))
            }
            try await mouse(.leftMouseUp, end)
            try await waitForIdle(target)
            XCTAssertNil(target.arrangeError)
            XCTAssertNil(target.selection)
        }
    }

    func testCalendarMiniNavigationListVisibilityAndOfflineReopen() async throws {
        let (root, initial, session) = try await populatedAccount(mini: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let service = SearchReplayTransport(origin: session.profile.origin)
        let clock = AccountClock(zone: .current)
        func launch() async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in service }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let sunday = try XCTUnwrap(AccountDay("2026-11-29"))
        let monday = try XCTUnwrap(sunday.adding(days: 1))
        let tuesday = try XCTUnwrap(sunday.adding(days: 2))
        let model = try await launch()
        let owner = try XCTUnwrap(model.workspace)
        model.showCalendar(on: sunday, timeline: .init(.month))
        model.setWeekNumbers(true, session: owner.session)
        XCTAssertTrue(try XCTUnwrap(model.navigation).calendarSidebar)
        let host = try await CalendarWindow(model, prefix: "mini", wait: waitForIdle)
        defer { host.parent.close() }
        func lists() throws -> AccountCalendarLists {
            AccountCalendarLists(owner, hidden: try XCTUnwrap(model.navigation?.hiddenCalendars))
        }
        func markers() throws -> Set<AccountDay> {
            AccountMiniCalendar(owner, at: sunday, clock: clock, showFuture: false, hidden: try lists().hidden).scheduled
        }
        func click(_ x: CGFloat, _ y: CGFloat) async throws {
            let p = CGPoint(x: x, y: y)
            try await host.mouse(.leftMouseDown, p)
            try await host.mouse(.leftMouseUp, p)
            try await waitForIdle(model)
        }
        func space() async throws {
            let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                     timestamp: ProcessInfo.processInfo.systemUptime,
                                                     windowNumber: host.parent.windowNumber, context: nil,
                                                     characters: " ", charactersIgnoringModifiers: " ",
                                                     isARepeat: false, keyCode: 49))
            host.parent.sendEvent(key)
            try await Task.sleep(for: .milliseconds(165))
            try await waitForIdle(model)
        }
        XCTAssertEqual(try lists().state, .all)
        XCTAssertTrue(try markers().contains(sunday))
        XCTAssertFalse(try markers().contains(monday))
        XCTAssertTrue(try markers().contains(tuesday))
        try host.capture("month")
        try await click(268, 36)
        try host.capture("december")
        try await space()
        try host.capture("january")
        XCTAssertEqual(model.navigation?.calendarDay, sunday)
        try await click(234, 91)
        XCTAssertEqual(model.navigation?.calendarDay?.value, "2027-01-01")
        try await click(220, 36)
        try await space()
        try host.capture("november")
        XCTAssertEqual(model.navigation?.calendarDay?.value, "2027-01-01")
        try await click(139, 227)
        XCTAssertEqual(model.navigation?.calendarDay, tuesday)
        try host.capture("spillover")
        try await click(244, 36)
        XCTAssertEqual(model.navigation?.calendarDay, clock.local(Date()).day)
        model.showCalendar(on: tuesday)
        try await Task.sleep(for: .milliseconds(130))
        try await click(75, 91)
        XCTAssertEqual(model.navigation?.calendarDay, sunday)
        let pier = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "T-pier" })
        let move = try AccountArrange.Move(pier, in: owner, fromTray: false)
        try await click(268, 349)
        XCTAssertEqual(try lists().state, .mixed)
        XCTAssertTrue(try lists().hidden.contains(owner.inbox))
        XCTAssertFalse(try markers().contains(sunday))
        XCTAssertFalse(try markers().contains(tuesday))
        model.openCalendarTask(pier)
        XCTAssertNil(model.calendarTask)
        model.arrange(move, on: .allDay(monday))
        XCTAssertNotNil(model.arrangeError)
        model.arrangeError = nil
        try host.capture("mixed")
        try await space()
        XCTAssertEqual(try lists().state, .all)
        try await click(80, 349)
        XCTAssertEqual(try lists().state, .mixed)
        try await click(122, 316)
        XCTAssertEqual(try lists().state, .all)
        try await space()
        XCTAssertEqual(try lists().state, .none)
        try host.capture("empty")
        try await space()
        XCTAssertEqual(try lists().state, .all)
        XCTAssertTrue(try markers().contains(sunday))
        model.toggleCalendarList("missing")
        XCTAssertEqual(try lists().state, .all)
        model.openCalendarTask(pier)
        XCTAssertEqual(model.calendarTask?.key, pier.key)
        model.toggleCalendarList(owner.inbox)
        try await waitForIdle(model)
        XCTAssertNil(model.calendarTask)
        XCTAssertEqual(try lists().state, .mixed)
        try await Task.sleep(for: .milliseconds(260))
        try await host.mouse(.leftMouseDown, CGPoint(x: 293, y: 242))
        try await host.mouse(.leftMouseDragged, CGPoint(x: 297, y: 242))
        try await host.mouse(.leftMouseDragged, CGPoint(x: 314, y: 242))
        try await host.mouse(.leftMouseDragged, CGPoint(x: 397, y: 242))
        try await host.mouse(.leftMouseUp, CGPoint(x: 397, y: 242))
        XCTAssertEqual(model.navigation?.sidebarWidth, 305)
        try host.capture("resized")
        model.setCalendarSidebar(false)
        try await Task.sleep(for: .milliseconds(230))
        try host.capture("hidden")
        host.parent.orderOut(nil)
        let restored = try await launch()
        let navigation = try XCTUnwrap(restored.navigation)
        XCTAssertFalse(navigation.calendarSidebar)
        XCTAssertEqual(navigation.sidebarWidth, 305)
        XCTAssertEqual(navigation.hiddenCalendars, [owner.inbox])
        XCTAssertTrue(navigation.showWeekNumbers)
        XCTAssertEqual(navigation.calendarDay, sunday)
        let workspace = try XCTUnwrap(restored.workspace)
        XCTAssertTrue(workspace.state.pending.isEmpty)
        XCTAssertEqual(try workspace.state.records.mapValues { try $0.payload.encoded() },
                       try session.state.records.mapValues { try $0.payload.encoded() })
        restored.setCalendarSidebar(true)
        restored.toggleCalendarList(nil)
        let view = AccountPanel(model: restored, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU"))
        try await render(view, name: "mini-restored", widths: [1140, 1024, 620, 510, 400], dark: true)
        XCTAssertTrue(restored.navigation?.hiddenCalendars.isEmpty == true)
        let writes = await service.changes
        XCTAssertTrue(writes.isEmpty)
        restored.signOut()
        try await waitForIdle(restored)
        signedOut = true
    }

    func testCalendarPreferencesReopenAndReplayWithoutChangingScheduledDates() async throws {
        let (root, initial, session) = try await populatedAccount(calendarPreferences: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let service = SearchReplayTransport(origin: session.profile.origin)
        func launch() async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in service }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let day = try XCTUnwrap(AccountDay("2026-03-21"))
        let nowruz = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "C-nowruz" })
        let model = try await launch()
        let original = try XCTUnwrap(model.workspace)
        XCTAssertTrue(original.supportsAllWeekStarts)
        XCTAssertTrue(original.supportsAlternateCalendar)
        XCTAssertFalse(try XCTUnwrap(model.navigation).showWeekNumbers)
        XCTAssertEqual(original.firstWeekday, 1)
        XCTAssertEqual(original.additionalCalendar, .none)
        model.setCalendarPreference(.startWeek(7), in: original)
        try await waitForIdle(model)
        let local = try XCTUnwrap(model.workspace)
        XCTAssertEqual(local.firstWeekday, 7)
        model.setCalendarPreference(.additional(.persian), in: local)
        try await waitForIdle(model)
        model.setWeekNumbers(true, session: UUID())
        XCTAssertFalse(try XCTUnwrap(model.navigation).showWeekNumbers)
        model.setWeekNumbers(true, session: local.session)
        let changed = try XCTUnwrap(model.workspace)
        XCTAssertEqual(changed.state.pending.map(\.id).sorted(), ["alternateCalendar", "weekStart"])
        XCTAssertEqual(changed.additionalCalendar, .persian)
        for ru in [false, true] {
            let settings = Form { AccountCalendarSettings(model: model, workspace: changed) }
                .formStyle(.grouped).environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            try await render(settings, name: ru ? "preferences-settings-ru" : "preferences-settings",
                             widths: [400], dark: ru)
        }
        func check(_ model: MacAccount, _ name: String, ru: Bool) async throws {
            let workspace = try XCTUnwrap(model.workspace)
            let locale = Locale(identifier: ru ? "ru_RU" : "en_US")
            XCTAssertEqual(workspace.firstWeekday, 7)
            XCTAssertTrue(try XCTUnwrap(model.navigation).showWeekNumbers)
            XCTAssertEqual(workspace.additionalCalendar, .persian)
            XCTAssertTrue(workspace.supportsAllWeekStarts)
            XCTAssertTrue(workspace.supportsAlternateCalendar)
            model.navigate(to: workspace.inbox)
            model.selection = nowruz.key
            model.chooseTaskDate(nowruz, now: day.utcMidnight, zone: .gmt)
            let editor = try XCTUnwrap(model.taskDateEditor)
            XCTAssertEqual(editor.additionalCalendar, .persian)
            XCTAssertEqual(editor.days[0]?.value, "2026-02-28")
            XCTAssertEqual(editor.days[1]?.value, "2026-03-01")
            XCTAssertEqual(editor.days[21], day)
            XCTAssertEqual(editor.additionalCalendar.caption(day, russian: false, picker: true), "Far")
            let panel = AccountTaskDatePanel(model: model, editor: editor).environment(\.locale, locale)
            try await render(panel, name: "preferences-picker-" + name, widths: [336], fittingHeight: 116...540, dark: ru)
            model.cancelTaskDate(editor)
            model.showCalendar(on: day, timeline: AccountTimeline(.week))
            let week = AccountWeek(workspace, containing: day, clock: AccountClock(zone: .gmt))
            XCTAssertEqual(week.days.first, day)
            XCTAssertEqual(week.days.last?.value, "2026-03-27")
            let view = AccountPanel(model: model, openLocal: {}).environment(\.locale, locale)
            try await render(view, name: "preferences-week-" + name, widths: [1140, 510], dark: ru)
            model.showCalendar(on: day, timeline: AccountTimeline(.month))
            let grid = AccountTimeline(.month).dates(at: day, firstWeekday: 7)
            XCTAssertEqual(grid.first?.value, "2026-02-28")
            XCTAssertEqual(grid[21], day)
            try await render(view, name: "preferences-month-" + name, widths: [1140, 510, 400], dark: ru)
            XCTAssertEqual(try nowruz.payload.encoded(), try model.workspace?.state.records[nowruz.key]?.payload.encoded())
        }
        try await check(model, "local", ru: false)
        try await waitForIdle(model)
        let offline = try await launch()
        XCTAssertEqual(offline.navigation?.calendarDay, day)
        XCTAssertEqual(offline.navigation?.timeline.mode, .month)
        try await check(offline, "reopen", ru: true)
        try await waitForIdle(offline)
        XCTAssertEqual(offline.workspace?.state.pending, changed.state.pending)
        await service.connect(dropping: true)
        offline.syncNow()
        try await waitForIdle(offline)
        XCTAssertEqual(offline.workspace?.state.pending, changed.state.pending)
        await service.connect(dropping: false)
        let online = try await launch()
        online.syncNow()
        try await waitForIdle(online)
        let saved = try XCTUnwrap(online.workspace)
        XCTAssertTrue(saved.state.pending.isEmpty, online.status)
        XCTAssertEqual(saved.state.drafts, 0)
        XCTAssertEqual(saved.firstWeekday, 7)
        XCTAssertEqual(saved.additionalCalendar, .persian)
        XCTAssertTrue(try XCTUnwrap(online.navigation).showWeekNumbers)
        let writes = await service.changes
        let replies = await service.replies
        XCTAssertEqual(writes.count, 2)
        XCTAssertEqual(writes.first, writes.last)
        XCTAssertEqual(replies.first?["results"], replies.last?["results"])
        let mutations = try XCTUnwrap(WireValue.parse(XCTUnwrap(writes.first))["mutations"]?.array)
        XCTAssertEqual(mutations.compactMap { $0["entityId"]?.string }, ["weekStart", "alternateCalendar"])
        for task in session.state.records.values where task.key.id != "weekStart" {
            XCTAssertEqual(try task.payload.encoded(), try saved.state.records[task.key]?.payload.encoded())
            XCTAssertEqual(task.version, saved.state.records[task.key]?.version)
        }
        online.setWeekNumbers(false, session: saved.session)
        XCTAssertTrue(online.workspace?.state.pending.isEmpty == true)
        let final = try await launch()
        XCTAssertFalse(try XCTUnwrap(final.navigation).showWeekNumbers)
        XCTAssertEqual(final.workspace?.additionalCalendar, .persian)
        final.signOut()
        try await waitForIdle(final)
        signedOut = true
    }

    func testCalendarEventEditCreateAlertMoveAndReplay() async throws {
        let (root, initial, session) = try await populatedAccount(events: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let poster = TestTaskNotifications()
        // The drag window retains its old model, including its delayed sync.
        // Reconnecting a later launch must not let an earlier one rotate the
        // same refresh token or apply the pending events on its behalf.
        func launch(_ connection: SearchReplayTransport? = nil) async throws -> MacAccount {
            let service = connection ?? SearchReplayTransport(origin: session.profile.origin)
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in service }
            let model = MacAccount(client: client, notifications: poster)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch()
        let lamp = try XCTUnwrap(session.state.records.values.first { $0.key.id == "E-lamp" })
        let tuesday = try XCTUnwrap(AccountDay("2026-12-01"))
        let wednesday = try XCTUnwrap(tuesday.adding(days: 1))
        let thursday = try XCTUnwrap(tuesday.adding(days: 2))
        let later = try XCTUnwrap(AccountDay("2029-01-03"))
        func capture(_ editor: AccountEventEditor, _ name: String, compact: Bool = false,
                     ru: Bool = false) async throws {
            let size = CGSize(width: compact ? 400 : 510, height: 600)
            let panel = AccountEventPanel(model: model, editor: editor, size: size)
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            try await render(panel, name: "event-" + name, widths: [compact ? 370 : 430],
                             fittingHeight: 140...600, dark: ru) { view, width in
                guard name == "timed" else { return }
                @MainActor func endpoints(_ node: NSView) -> [NSDatePicker] {
                    if let picker = node as? NSDatePicker { return [picker] }
                    return node.subviews.flatMap { endpoints($0) }
                }
                let controls = endpoints(view)
                XCTAssertEqual(controls.count, 2)
                for control in controls {
                    let frame = control.convert(control.bounds, to: view)
                    XCTAssertGreaterThanOrEqual(frame.minX, 14)
                    XCTAssertLessThanOrEqual(frame.maxX, CGFloat(width - 14))
                    XCTAssertTrue(view.bounds.contains(frame))
                }
            }
        }
        func save(_ editor: AccountEventEditor, success: Bool = true) async throws {
            model.saveCalendarEvent(editor)
            try await waitForIdle(model)
            if success { XCTAssertNil(model.eventEditor, editor.error ?? "") }
            else {
                XCTAssertTrue(model.eventEditor === editor)
                XCTAssertNotNil(editor.error)
            }
        }
        model.showCalendar(on: tuesday)
        model.setCalendarSidebar(false)
        let host = try await CalendarWindow(model, prefix: "event", wait: waitForIdle)
        defer { host.parent.close() }
        try host.capture("week")
        let plus = CGPoint(x: 874, y: 35)
        try await host.mouse(.leftMouseDown, plus)
        try await host.mouse(.leftMouseUp, plus)
        try await Task.sleep(for: .milliseconds(350))
        let new = try XCTUnwrap(model.eventEditor)
        XCTAssertNil(new.value.original)
        XCTAssertEqual(new.draft.start?.day, tuesday)
        let sheet = try XCTUnwrap(host.parent.attachedSheet)
        func dateField(_ view: NSView) -> NSDatePicker? {
            if let picker = view as? NSDatePicker { return picker }
            return view.subviews.lazy.compactMap(dateField).first
        }
        let picker = try XCTUnwrap(dateField(XCTUnwrap(sheet.contentView)))
        XCTAssertEqual(picker.dateValue, tuesday.utcMidnight)
        picker.dateValue = wednesday.utcMidnight
        XCTAssertTrue(picker.sendAction(picker.action, to: picker.target))
        XCTAssertEqual(new.draft.start?.day, wednesday)
        sheet.cancelOperation(nil)
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertNil(model.eventEditor)
        XCTAssertNil(host.parent.attachedSheet)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let point = CGPoint(x: 475, y: 378)
        try await host.mouse(.leftMouseDown, point)
        try await host.mouse(.leftMouseUp, point)
        let unchanged = try XCTUnwrap(model.eventEditor)
        XCTAssertEqual(unchanged.value.key, lamp.key)
        XCTAssertFalse(unchanged.expanded)
        XCTAssertEqual(try XCTUnwrap(unchanged.draft.rules.first).minutes, -15)
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertNotNil(host.parent.attachedSheet)
        try await save(unchanged)
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertNil(host.parent.attachedSheet)
        host.parent.orderOut(nil)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.openCalendarTask(lamp)
        let editor = try XCTUnwrap(model.eventEditor)
        try await capture(editor, "summary")
        editor.expanded = true
        try await capture(editor, "timed", compact: true, ru: true)
        editor.draft.setMode(.allDay, device: .current)
        editor.setEndpoint(end: false, to: wednesday.utcMidnight)
        try await save(editor, success: false)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        editor.setEndpoint(end: true, to: thursday.utcMidnight)
        editor.removeReminder(try XCTUnwrap(editor.draft.rules.first))
        try await capture(editor, "all-day")
        try await save(editor)
        let saved = try XCTUnwrap(model.workspace?.state.records[lamp.key])
        XCTAssertEqual(saved.payload["reminders"], .array([]))
        XCTAssertEqual(saved.payload["schedule"]?["start"], .string(wednesday.value))
        XCTAssertEqual(saved.payload["schedule"]?["due"], .string(thursday.value))
        XCTAssertEqual(saved.payload["schedule"]?["mode"], .string("allDay"))
        XCTAssertNil(saved.payload["details"])
        model.newCalendarEvent()
        let cancelled = try XCTUnwrap(model.eventEditor)
        XCTAssertTrue(cancelled.expanded)
        XCTAssertEqual(cancelled.draft.start?.day, tuesday)
        cancelled.value.title = "Discard this event"
        cancelled.draft.setMode(.instant, device: .current)
        let zone = AccountTaskZoneChoice(draft: cancelled.draft, advanced: true, device: .current, recent: [], ru: false)
        cancelled.zoneChoice = zone
        zone.query = "New York"
        try await capture(cancelled, "zone", compact: true)
        cancelled.selectZone(zone)
        XCTAssertEqual(cancelled.draft.zone, "America/New_York")
        try await capture(cancelled, "zoned", compact: true)
        model.cancelCalendarEvent(cancelled)
        XCTAssertNil(model.workspace?.state.records[cancelled.value.key])
        model.newCalendarEvent()
        let allDay = try XCTUnwrap(model.eventEditor)
        try await save(allDay, success: false)
        try await capture(allDay, "invalid", compact: true)
        allDay.value.title = "Map the harbor"
        try await save(allDay)
        let dayKey = allDay.value.key
        XCTAssertEqual(model.workspace?.state.records[dayKey]?.payload["schedule"]?["start"], .string(tuesday.value))
        model.showCalendar(on: later, timeline: AccountTimeline(.day))
        model.newCalendarEvent()
        let timed = try XCTUnwrap(model.eventEditor)
        timed.value.title = "Take depth readings"
        timed.draft.setMode(.floating, device: .current)
        timed.setEndpoint(end: false, to: later.utcMidnight.addingTimeInterval(36000))
        timed.setEndpoint(end: true, to: later.utcMidnight.addingTimeInterval(39600))
        timed.editReminder()
        let form = try XCTUnwrap(timed.reminderEditor)
        form.value.preset = -15
        try await capture(timed, "reminder", compact: true)
        try timed.saveReminder(form)
        let rule = try XCTUnwrap(timed.draft.rules.first)
        XCTAssertEqual(rule.minutes, -15)
        try await capture(timed, "new")
        try await save(timed)
        let key = timed.value.key
        let now = try XCTUnwrap(PersonalTaskAlert.plan(XCTUnwrap(model.workspace).state, zone: .current).first { $0.key == key }?.fire)
        let clock = AccountClock(zone: .current)
        XCTAssertEqual(clock.local(now).day, later)
        XCTAssertEqual(clock.local(now).second, 9 * 3600 + 45 * 60)
        await model.taskAlarms.tick(at: now, zone: .current, background: false)
        let alert = try XCTUnwrap(model.taskAlarms.visible)
        XCTAssertEqual(alert.key, key)
        try await render(AccountTaskAlertBanner(model: model, delivery: model.taskAlarms).frame(width: 400),
                         name: "event-alert", widths: [400], fittingHeight: 40...150)
        let snooze = now.addingTimeInterval(600)
        model.respond(to: alert, alarm: .snoozed(snooze), now: now)
        try await waitForIdle(model)
        XCTAssertNil(model.taskAlarms.visible)
        XCTAssertNotNil(model.workspace?.state.records[key]?.payload["reminders"]?.array?.first?["snooze"])
        let restored = try await launch()
        await restored.taskAlarms.tick(at: snooze, zone: .current, background: false)
        let again = try XCTUnwrap(restored.taskAlarms.visible)
        XCTAssertEqual(again.key, key)
        XCTAssertNotEqual(again.id, alert.id)
        await restored.taskAlarms.dismiss(again)
        XCTAssertNil(restored.taskAlarms.visible)
        let reopened = try await launch()
        await reopened.taskAlarms.tick(at: snooze, zone: .current, background: false)
        XCTAssertNil(reopened.taskAlarms.visible)
        let moving = try await CalendarWindow(reopened, prefix: "event", wait: waitForIdle)
        defer { moving.parent.close() }
        try moving.capture("day")
        try await moving.drag(CGPoint(x: 475, y: 291), CGPoint(x: 475, y: 335), "move")
        let offline = try XCTUnwrap(reopened.workspace)
        let moved = try XCTUnwrap(offline.state.records[key])
        XCTAssertEqual(moved.payload["schedule"]?["start"], .string("2029-01-03T11:00:00"))
        XCTAssertEqual(moved.payload["schedule"]?["due"], .string("2029-01-03T12:00:00"))
        let reminder = try XCTUnwrap(moved.payload["reminders"]?.array?.first)
        XCTAssertEqual(reminder["id"], .string(rule.id))
        XCTAssertNil(reminder["snooze"])
        XCTAssertThrowsError(try again.change(.skipped, in: offline, zone: .current, now: snooze))
        let next = PersonalTaskAlert.plan(offline.state, zone: .current).filter { $0.key == key }
        XCTAssertEqual(next.map(\.fire), [now.addingTimeInterval(3600)])
        for mode in [AccountTimeline.Mode.week, .multiDay, .month, .multiWeek, .agenda] {
            let timeline = AccountTimeline(mode)
            let week = AccountWeek(offline, containing: later, clock: clock, timeline: timeline)
            XCTAssertEqual(week.entries.filter { $0.id == key }.map(\.record.title), [timed.value.title])
        }
        moving.parent.orderOut(nil)
        XCTAssertEqual(offline.state.pending, [lamp.key, dayKey, key, key, key])
        let dropped = SearchReplayTransport(origin: session.profile.origin)
        let retry = try await launch(dropped)
        XCTAssertEqual(retry.workspace?.state.records[key]?.payload, moved.payload)
        retry.showCalendar(on: later, timeline: AccountTimeline(.week))
        try await render(AccountPanel(model: retry, openLocal: {}), name: "event-offline", widths: [1140, 400])
        try await settleOfflineRefresh(retry, transport: dropped)
        await dropped.connect(dropping: true)
        retry.syncNow()
        try await waitForIdle(retry)
        XCTAssertEqual(retry.workspace?.state.pending, offline.state.pending)
        let originalReplies = await dropped.replies
        XCTAssertEqual(originalReplies.count, 1, retry.status)
        let service = SearchReplayTransport(origin: session.profile.origin)
        await service.connect(dropping: false)
        let online = try await launch(service)
        online.syncNow()
        try await waitForIdle(online)
        let server = try XCTUnwrap(online.workspace)
        XCTAssertTrue(server.state.pending.isEmpty, online.status)
        XCTAssertEqual(server.state.drafts, 0)
        let original = await dropped.changes
        let writes = await service.changes
        let replies = await service.replies
        XCTAssertGreaterThanOrEqual(writes.count, 3)
        XCTAssertEqual(original.first, writes.first)
        XCTAssertEqual(originalReplies.first?["results"], replies.first?["results"])
        XCTAssertEqual(server.state.records[lamp.key]?.version, 2)
        XCTAssertEqual(server.state.records[dayKey]?.version, 1)
        XCTAssertEqual(server.state.records[key]?.version, 3)
        XCTAssertEqual(try server.state.records.mapValues { try $0.payload.encoded() },
                       try offline.state.records.mapValues { try $0.payload.encoded() })
        for item in session.state.records.values where item.key != lamp.key {
            XCTAssertEqual(try item.payload.encoded(), try server.state.records[item.key]?.payload.encoded())
        }
        online.signOut()
        try await waitForIdle(online)
        signedOut = true
    }

    func testCalendarPlacementResizeCancelEdgePagingAndReload() async throws {
        let (root, initial, session) = try await populatedAccount(placement: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let clock = AccountClock(zone: .current)
        func launch(_ service: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in service }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: session.profile.origin))
        let sunday = try XCTUnwrap(AccountDay("2026-11-29"))
        let monday = try XCTUnwrap(sunday.adding(days: 1))
        let wednesday = try XCTUnwrap(sunday.adding(days: 3))
        func task(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(session.inboxTasks.first { $0.key.id == "T-" + id })
        }
        let pier = try task("pier"), radio = try task("radio"), tide = try task("tide"), gauge = try task("gauge")
        func schedule(_ task: AccountRecord) throws -> AccountSchedule {
            try XCTUnwrap(model.workspace?.state.records[task.key]?.schedule(clock: clock))
        }
        model.showCalendar(on: sunday)
        model.setCalendarSidebar(false)
        let failed = try AccountArrange.Move(pier, in: XCTUnwrap(model.workspace), fromTray: false, resize: true)
        model.arrange(failed, on: .timed(sunday, minute: 141))
        XCTAssertNotNil(model.arrangeError)
        model.arrangeError = nil
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let outside = try AccountArrange.Move(pier, in: XCTUnwrap(model.workspace), fromTray: false)
        model.arrange(outside, on: .allDay(try XCTUnwrap(sunday.adding(days: -1))))
        XCTAssertNotNil(model.arrangeError)
        model.arrangeError = nil
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let host = try await CalendarWindow(model, prefix: "placement", wait: waitForIdle)
        defer { host.parent.close() }
        try host.capture("week")
        let top = CGPoint(x: 143, y: 337)
        try await host.drag(top, CGPoint(x: 143, y: 350), "resize")
        XCTAssertEqual(try schedule(pier).due?.second, 11 * 3600 + 45 * 60)
        XCTAssertEqual(model.workspace?.state.records[radio.key]?.payload, radio.payload)
        let saved = try XCTUnwrap(model.workspace?.state.records[pier.key])
        try await host.drag(CGPoint(x: 143, y: 348), CGPoint(x: 143, y: 383), "cancel", cancel: true)
        XCTAssertEqual(model.workspace?.state.records[pier.key]?.payload, saved.payload)
        XCTAssertEqual(model.workspace?.state.records[radio.key]?.payload, radio.payload)
        try await host.drag(CGPoint(x: 249, y: 114), CGPoint(x: 329, y: 114), "all-day")
        XCTAssertEqual(try schedule(tide).start.day, sunday)
        XCTAssertEqual(try schedule(tide).due?.day, monday)
        XCTAssertTrue(try schedule(tide).allDay)
        try await host.drag(CGPoint(x: 458, y: 114), CGPoint(x: 603, y: 492), "to-hour")
        XCTAssertEqual(try schedule(gauge).start.day, wednesday)
        XCTAssertEqual(try schedule(gauge).start.second, 15 * 3600)
        XCTAssertNil(try schedule(gauge).due)
        try host.capture("moved")
        model.showCalendar(on: sunday, timeline: .init(.day))
        try await Task.sleep(for: .milliseconds(280))
        try host.capture("day")
        let held = CGPoint(x: 820, y: 310)
        let edge = CGPoint(x: 1135, y: 310)
        try await host.drag(held, edge, "page-cancel", cancel: true, hold: 930)
        XCTAssertEqual(model.navigation?.calendarDay, monday)
        XCTAssertEqual(model.workspace?.state.records[radio.key]?.payload, radio.payload)
        try await Task.sleep(for: .milliseconds(805))
        XCTAssertEqual(model.navigation?.calendarDay, monday)
        model.showCalendar(on: sunday)
        try await Task.sleep(for: .milliseconds(220))
        try await host.drag(held, edge, "page-drop", hold: 930)
        XCTAssertEqual(model.navigation?.calendarDay, monday)
        XCTAssertEqual(try schedule(radio).start.day, monday)
        XCTAssertEqual(try schedule(radio).start.second, 10 * 3600 + 30 * 60)
        XCTAssertEqual(try schedule(radio).due?.second, 11 * 3600 + 30 * 60)
        let moved = try XCTUnwrap(model.workspace?.state.records[radio.key])
        try await host.drag(CGPoint(x: 500, y: 314), CGPoint(x: 500, y: 719), "scroll", cancel: true, hold: 690)
        try await Task.sleep(for: .milliseconds(240))
        let offset = try XCTUnwrap(model.navigation?.hourOffset)
        XCTAssertGreaterThan(offset, 7 * 44)
        XCTAssertEqual(model.workspace?.state.records[radio.key]?.payload, moved.payload)
        let original = try XCTUnwrap(model.workspace)
        XCTAssertEqual(Set(original.state.pending), Set([pier.key, radio.key, tide.key, gauge.key]))
        host.parent.orderOut(nil)
        // The original drag host remains alive. Keep its scheduled sync
        // offline when the relaunched account reconnects.
        let service = SearchReplayTransport(origin: session.profile.origin)
        let restored = try await launch(service)
        XCTAssertEqual(restored.navigation?.calendarDay, monday)
        XCTAssertEqual(restored.navigation?.timeline.mode, .day)
        XCTAssertEqual(restored.navigation?.hourOffset, offset)
        let reopened = try XCTUnwrap(restored.workspace)
        XCTAssertEqual(try reopened.state.records.mapValues { try $0.payload.encoded() },
                       try original.state.records.mapValues { try $0.payload.encoded() })
        try await render(AccountPanel(model: restored, openLocal: {}), name: "placement-offline", widths: [1140, 400])
        try await waitForIdle(restored)
        await service.connect(dropping: false)
        restored.syncNow()
        try await waitForIdle(restored)
        let server = try XCTUnwrap(restored.workspace)
        let sent = await service.changes
        let accepted = await service.replies
        XCTAssertFalse(sent.isEmpty, restored.status)
        XCTAssertEqual(accepted.count, sent.count, restored.status)
        XCTAssertTrue(server.state.pending.isEmpty, restored.status)
        XCTAssertEqual(server.state.drafts, 0)
        for record in session.state.records.values {
            let current = try XCTUnwrap(server.state.records[record.key])
            if original.state.pending.contains(record.key) {
                XCTAssertEqual(current.version, record.version + 1)
                XCTAssertEqual(current.payload, original.state.records[record.key]?.payload)
                for (field, value) in try XCTUnwrap(record.payload.object) where field != "schedule" {
                    XCTAssertEqual(try current.payload[field]?.encoded(), try value.encoded())
                }
            } else {
                XCTAssertEqual(current.version, record.version)
                XCTAssertEqual(try current.payload.encoded(), try record.payload.encoded())
            }
        }
        restored.signOut()
        try await waitForIdle(restored)
        signedOut = true
    }

    func testArrangeCalendarFilterCancelScheduleClearAndOfflineRestart() async throws {
        let (root, initial, session) = try await populatedAccount(arrange: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let clock = AccountClock(zone: .current)
        func launch(_ service: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in service }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let sunday = try XCTUnwrap(AccountDay("2026-11-29"))
        let monday = try XCTUnwrap(sunday.adding(days: 1))
        let desk = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "T-desk" })
        let model = try await launch(SearchReplayTransport(origin: session.profile.origin))
        model.showCalendar(on: sunday)
        model.setCalendarSidebar(false)
        var options = AccountArrange.Options()
        options.visible = true
        func rows(_ target: MacAccount) throws -> [String] {
            let owner = try XCTUnwrap(target.workspace)
            let current = try XCTUnwrap(target.navigation?.arrange)
            return AccountArrange(owner, options: current).groups.flatMap(\.rows).map(\.id)
        }
        func shot(_ target: MacAccount, _ name: String, _ widths: [Int] = [1140, 510, 400]) async throws {
            try await render(AccountPanel(model: target, openLocal: {}), name: "arrange-" + name, widths: widths)
        }
        model.setArrange(options)
        XCTAssertTrue(try rows(model).contains("A-note"))
        try await shot(model, "all")
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "arrange-ru", widths: [510, 400], dark: true)
        options.grouping = .tag
        options.tags = ["A-tag"]
        model.setArrange(options)
        XCTAssertTrue(try rows(model).contains("T-desk"))
        XCTAssertFalse(try rows(model).contains("A-Inbox"))
        try await shot(model, "tag", [510])
        options.grouping = .priority
        model.setArrange(options)
        try await shot(model, "priority", [510])
        options.grouping = .list
        options.list = "T-log"
        model.setArrange(options)
        XCTAssertTrue(try rows(model).isEmpty)
        model.openCalendarTask(desk)
        XCTAssertNil(model.selection)
        try await shot(model, "empty", [510])
        options.list = session.inbox
        model.setArrange(options)
        XCTAssertEqual(try rows(model), ["T-desk", "A-Inbox"])
        model.openCalendarTask(desk)
        XCTAssertEqual(model.selection, desk.key)
        model.selection = nil
        let lifted = try AccountArrange.Move(desk, in: XCTUnwrap(model.workspace), fromTray: true)
        model.arrange(lifted, on: .timed(sunday, minute: 7))
        XCTAssertNotNil(model.arrangeError)
        model.arrangeError = nil
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        func gestures(_ target: MacAccount, clear: Bool) async throws {
            let host = try await CalendarWindow(target, prefix: "arrange", wait: waitForIdle)
            defer { host.parent.close() }
            let row = CGPoint(x: 981, y: 173)
            let slot = CGPoint(x: 275, y: 195)
            func picker(_ host: NSView) -> NSPopUpButton? {
                if let field = host as? AccountChoiceField.Control,
                   field.accessibilityIdentifier() == "CalendarArrangeList" { return field }
                return host.subviews.lazy.compactMap { picker($0) }.first
            }
            if clear {
                try host.capture("before-clear")
                try await host.drag(CGPoint(x: slot.x, y: slot.y + 10), CGPoint(x: 980, y: 306), "clear-held")
                XCTAssertEqual(try rows(target), ["T-desk", "A-Inbox"])
                try await host.escape()
                XCTAssertFalse(try XCTUnwrap(target.navigation?.arrange.visible))
                let toggle = CGPoint(x: 902, y: 36)
                try await host.mouse(.leftMouseDown, toggle)
                try await host.mouse(.leftMouseUp, toggle)
                XCTAssertEqual(target.navigation?.arrange, options)
                try await host.escape()
                XCTAssertFalse(try XCTUnwrap(target.navigation?.arrange.visible))
            } else {
                let filter = try XCTUnwrap(picker(host.view))
                func selectList(_ name: String) async throws {
                    XCTAssertTrue(filter.itemTitles.contains(name))
                    filter.selectItem(withTitle: name)
                    XCTAssertTrue(filter.sendAction(filter.action, to: filter.target))
                    try await Task.sleep(for: .milliseconds(130))
                }
                try await selectList("Inspection log")
                XCTAssertTrue(try rows(target).isEmpty)
                try await selectList("Inbox")
                XCTAssertEqual(try rows(target), ["T-desk", "A-Inbox"])
                try host.capture("filtered")
                try await host.drag(row, CGPoint(x: 47, y: 325), "outside")
                XCTAssertTrue(target.workspace?.state.pending.isEmpty == true)
                try await host.drag(row, slot, "schedule-held")
                XCTAssertEqual(try rows(target), ["A-Inbox"])
                try host.capture("placed")
                try await host.drag(row, CGPoint(x: 403, y: 292), "cancel-held", cancel: true)
                XCTAssertEqual(target.navigation?.arrange, options)
                XCTAssertEqual(try rows(target), ["A-Inbox"])
                XCTAssertEqual(target.workspace?.state.pending, [desk.key])
            }
        }
        try await gestures(model, clear: false)
        let stored = try XCTUnwrap(model.workspace?.state.records[desk.key])
        let date = try XCTUnwrap(stored.schedule(clock: clock))
        XCTAssertEqual(date.start.day, monday)
        XCTAssertEqual(date.start.second, 8 * 3600 + 15 * 60)
        XCTAssertNil(date.due)
        XCTAssertEqual(stored.payload["schedule"]?["timeZone"], .string(clock.zone.identifier))
        XCTAssertEqual(stored.content?.utf8.map { $0 }, desk.content?.utf8.map { $0 })
        model.arrange(lifted, on: .allDay(sunday))
        XCTAssertNotNil(model.arrangeError)
        model.arrangeError = nil
        XCTAssertEqual(model.workspace?.state.records[desk.key]?.payload, stored.payload)
        let service = SearchReplayTransport(origin: session.profile.origin)
        let offline = try await launch(service)
        XCTAssertEqual(offline.navigation?.arrange, options)
        XCTAssertEqual(offline.navigation?.calendarDay, sunday)
        XCTAssertEqual(try rows(offline), ["A-Inbox"])
        XCTAssertEqual(offline.workspace?.state.records[desk.key]?.payload, stored.payload)
        offline.arrange(lifted, on: .timed(sunday, minute: 60))
        XCTAssertEqual(offline.workspace?.state.records[desk.key]?.payload, stored.payload)
        try await shot(offline, "reopen")
        try await settleOfflineRefresh(offline, transport: service)
        await service.connect(dropping: false)
        offline.syncNow()
        try await waitForIdle(offline)
        XCTAssertEqual(offline.workspace?.state.records[desk.key]?.version, desk.version + 1)
        XCTAssertTrue(offline.workspace?.state.pending.isEmpty == true, offline.status)
        let firstWrites = await service.changes
        XCTAssertEqual(firstWrites.count, 1)
        await service.disconnect()
        try await gestures(offline, clear: true)
        let clearing = SearchReplayTransport(origin: session.profile.origin)
        let cleared = try await launch(clearing)
        XCTAssertEqual(cleared.navigation?.arrange.list, session.inbox)
        XCTAssertTrue(cleared.navigation?.arrange.visible == false)
        XCTAssertEqual(cleared.workspace?.state.pending, [desk.key])
        cleared.setArrange(options)
        XCTAssertEqual(try rows(cleared), ["T-desk", "A-Inbox"])
        XCTAssertEqual(try cleared.workspace?.state.records[desk.key]?.payload.encoded(), try desk.payload.encoded())
        try await settleOfflineRefresh(cleared, transport: clearing)
        await clearing.connect(dropping: false)
        cleared.syncNow()
        try await waitForIdle(cleared)
        let server = try XCTUnwrap(cleared.workspace)
        XCTAssertTrue(server.state.pending.isEmpty, cleared.status)
        let clearWrites = await clearing.changes
        XCTAssertEqual(clearWrites.count, 1)
        XCTAssertEqual(server.state.drafts, 0)
        XCTAssertEqual(server.state.records[desk.key]?.version, desk.version + 2)
        XCTAssertEqual(try server.state.records.mapValues { try $0.payload.encoded() },
                       try session.state.records.mapValues { try $0.payload.encoded() })
        cleared.signOut()
        try await waitForIdle(cleared)
        signedOut = true
    }

    func testOverviewCalendarSpilloverOrderDetailAndOfflineReopen() async throws {
        let (root, initial, session) = try await populatedAccount(timeline: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let service = SearchReplayTransport(origin: session.profile.origin)
        let clock = AccountClock(zone: .gmt)
        func launch() async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in service }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch()
        let sunday = try XCTUnwrap(AccountDay("2026-11-29"))
        let monday = try XCTUnwrap(sunday.adding(days: 1))
        let tuesday = try XCTUnwrap(sunday.adding(days: 2))
        let gauge = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "T-gauge" })
        let desk = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "T-desk" })
        let month = AccountTimeline(.month), weeks = AccountTimeline(.multiWeek, weeks: 4)
        func page() throws -> AccountCalendarPage {
            let nav = try XCTUnwrap(model.navigation)
            return AccountCalendarPage(try XCTUnwrap(model.workspace), containing: try XCTUnwrap(nav.calendarDay),
                                       clock: clock, showFuture: nav.showFuture, timeline: nav.timeline)
        }
        func shot(_ name: String, _ widths: [Int] = [1140, 510, 400]) async throws {
            try await render(AccountPanel(model: model, openLocal: {}), name: "overview-" + name, widths: widths)
        }
        model.showCalendar(on: sunday, timeline: month)
        model.setCalendarSidebar(false)
        let grid = try page()
        XCTAssertEqual(grid.days.first?.value, "2026-11-01")
        XCTAssertEqual(grid.days.last?.value, "2026-12-05")
        let full = try XCTUnwrap(grid.monthRows(capacity: 3).last)
        XCTAssertEqual(full.visible.map(\.id.id), ["T-pier", "T-radio", "T-tide", "T-gauge"])
        XCTAssertEqual(full.visible.map(\.row), [0, 1, 2, 0])
        XCTAssertTrue(full.overflow.isEmpty)
        let small = try XCTUnwrap(grid.monthRows(capacity: 2).last)
        XCTAssertEqual(small.visible.map(\.id.id), ["T-pier", "T-gauge"])
        XCTAssertEqual(small.overflow, [0: 2])
        XCTAssertEqual(small.items[0]?.map(\.id.id), ["T-tide", "T-pier", "T-radio"])
        try await shot("month")
        model.openCalendarTask(desk)
        XCTAssertNil(model.selection)
        model.openCalendarTask(gauge)
        XCTAssertEqual(model.selection, gauge.key)
        model.changeTitle("  ", of: gauge)
        model.showCalendar(on: tuesday, timeline: .init(.year))
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertEqual(model.navigation?.timeline, month)
        XCTAssertEqual(model.navigation?.calendarDay, sunday)
        model.cancelDetail()
        model.selection = nil
        model.showCalendar(timeline: .init(.year))
        let occupied = try page().occupiedDays()
        XCTAssertTrue(occupied.contains(sunday))
        XCTAssertTrue(occupied.contains(tuesday))
        XCTAssertFalse(occupied.contains(monday))
        try await shot("year")
        model.showCalendar(timeline: weeks)
        XCTAssertEqual(try page().days.first, sunday)
        XCTAssertEqual(try page().days.last?.value, "2026-12-26")
        try await shot("weeks")
        model.showCalendar(on: weeks.next(sunday))
        XCTAssertEqual(try page().days.last?.value, "2027-01-23")
        model.showCalendar(on: weeks.previous(try XCTUnwrap(model.navigation?.calendarDay)))
        XCTAssertEqual(model.navigation?.calendarDay, sunday)
        model.showCalendar(timeline: weeks.selecting(.agenda))
        let agenda = try page().agenda(selected: sunday)
        XCTAssertEqual(agenda.first(where: { $0.id == sunday })?.entries.map(\.id.id), ["T-tide", "T-pier", "T-radio"])
        XCTAssertFalse(agenda.contains { $0.id == monday })
        XCTAssertFalse(agenda.flatMap(\.entries).contains { $0.id == desk.key })
        try await shot("agenda")
        model.openCalendarTask(gauge)
        XCTAssertEqual(model.selection, gauge.key)
        try await shot("detail", [1140])
        model.selection = nil
        XCTAssertEqual(model.navigation?.calendarDay, sunday)
        model.showCalendar(on: monday)
        XCTAssertEqual(try page().agenda(selected: monday).first(where: { $0.id == monday })?.entries.count, 0)
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "overview-empty", widths: [510, 400], dark: true)
        let restored = try await launch()
        XCTAssertEqual(restored.navigation?.timeline, weeks.selecting(.agenda))
        XCTAssertEqual(restored.navigation?.calendarDay, monday)
        XCTAssertNil(restored.selection)
        let replica = try XCTUnwrap(restored.workspace)
        XCTAssertTrue(replica.state.pending.isEmpty)
        XCTAssertEqual(replica.state.drafts, 0)
        XCTAssertEqual(try session.state.records.mapValues { try $0.payload.encoded() },
                       try replica.state.records.mapValues { try $0.payload.encoded() })
        restored.signOut()
        try await waitForIdle(restored)
        signedOut = true
    }

    func testTimelineModeNavigationTaskDetailInvalidExitAndOfflineReopen() async throws {
        let (root, initial, session) = try await populatedAccount(timeline: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let service = SearchReplayTransport(origin: session.profile.origin)
        let clock = AccountClock(zone: .gmt)
        func launch() async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in service }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch()
        let sunday = try XCTUnwrap(AccountDay("2026-11-29"))
        let monday = try XCTUnwrap(AccountDay("2026-11-30"))
        let tuesday = try XCTUnwrap(AccountDay("2026-12-01"))
        let pier = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "T-pier" })
        let desk = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "T-desk" })
        let gauge = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "T-gauge" })
        let day = AccountTimeline(.day), multi = AccountTimeline(.multiDay)
        func view(_ model: MacAccount) throws -> AccountWeek {
            let nav = try XCTUnwrap(model.navigation)
            XCTAssertTrue(nav.inCalendar)
            return AccountWeek(try XCTUnwrap(model.workspace), containing: try XCTUnwrap(nav.calendarDay), clock: clock,
                               showFuture: nav.showFuture, timeline: nav.timeline)
        }
        func shot(_ model: MacAccount, _ name: String, _ widths: [Int] = [1140, 510, 400]) async throws {
            try await render(AccountPanel(model: model, openLocal: {}), name: "timeline-" + name, widths: widths)
        }
        model.showCalendar(on: sunday)
        model.setCalendarSidebar(false)
        let week = try view(model)
        XCTAssertEqual(model.navigation?.timeline, AccountTimeline())
        XCTAssertEqual(week.days.first, sunday)
        XCTAssertEqual(week.days.last?.value, "2026-12-05")
        XCTAssertEqual(week.spans.map(\.entry.record.key.id), ["T-tide", "T-gauge"])
        XCTAssertEqual(week.spans.map(\.columns), [0...0, 2...2])
        let timed = WeekCell.layout(week.timed[sunday] ?? [], day: sunday, hour: 44)
        XCTAssertEqual(timed.map(\.top), [440, 462])
        XCTAssertEqual(timed.map(\.count), [2, 2])
        XCTAssertEqual(timed.map(\.item.record.key.id), ["T-pier", "T-radio"])
        func checkKeys() async throws {
            let frame = try XCTUnwrap(NSScreen.main).visibleFrame
            let parent = NSWindow(contentRect: NSRect(x: frame.maxX - 520, y: frame.minY + 10, width: 510, height: 600),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            parent.isReleasedWhenClosed = false
            parent.contentView = NSHostingView(rootView: AccountPanel(model: model, openLocal: {}))
            parent.makeKeyAndOrderFront(nil)
            defer { parent.close() }
            try await Task.sleep(for: .milliseconds(210))
            let visible = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
            func popup() -> NSWindow? {
                NSApp.windows.first { $0.isVisible && !visible.contains(ObjectIdentifier($0)) &&
                    $0.frame.width >= 150 && $0.frame.height >= 100 }
            }
            func send(_ win: NSWindow, _ text: String, _ code: UInt16,
                      _ flags: NSEvent.ModifierFlags = []) async throws {
                let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: win.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
                win.sendEvent(key)
                try await Task.sleep(for: .milliseconds(220))
            }
            for (key, code, mode) in [("d", UInt16(2), AccountTimeline.Mode.day),
                                      ("w", 13, .week), ("1", 18, .day), ("2", 19, .week),
                                      ("m", 46, .month), ("y", 16, .year), ("a", 0, .agenda),
                                      ("3", 20, .month), ("4", 21, .year), ("5", 23, .agenda),
                                      ("2", 19, .week)] {
                try await send(parent, key, code)
                XCTAssertEqual(model.navigation?.timeline.mode, mode)
                XCTAssertEqual(model.navigation?.calendarDay, sunday)
            }
            for _ in 0..<2 {
                try await send(parent, " ", 49)
                for _ in 0..<40 where popup() == nil { try await Task.sleep(for: .milliseconds(15)) }
                let modes = try XCTUnwrap(popup())
                XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(modes.frame))
                try await send(modes, "\u{1b}", 53)
                for _ in 0..<50 where modes.isVisible { try await Task.sleep(for: .milliseconds(15)) }
                XCTAssertFalse(modes.isVisible)
                XCTAssertEqual(model.navigation?.timeline.mode, .week)
                try await Task.sleep(for: .milliseconds(130))
            }
            // The test window owns all mouse and key events. A fixed
            // content size keeps these positions in points at either scale.
            func click(_ x: CGFloat, _ y: CGFloat, _ window: NSWindow? = nil) async throws {
                let target = window ?? parent
                let content = try XCTUnwrap(target.contentView)
                let point = content.convert(NSPoint(x: x, y: content.isFlipped ? y : content.bounds.height - y), to: nil)
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                                timestamp: ProcessInfo.processInfo.systemUptime,
                                                                windowNumber: target.windowNumber, context: nil,
                                                                eventNumber: 1, clickCount: 1, pressure: 1))
                    target.sendEvent(event)
                }
                try await Task.sleep(for: .milliseconds(260))
            }
            try await send(parent, "y", 16)
            try await click(94, 92)
            XCTAssertEqual(model.navigation?.timeline.mode, .month)
            XCTAssertEqual(model.navigation?.calendarDay?.value, "2026-01-01")
            model.showCalendar(on: sunday, timeline: .init(.year))
            try await Task.sleep(for: .milliseconds(210))
            try await click(199, 118)
            XCTAssertEqual(model.navigation?.timeline.mode, .week)
            XCTAssertEqual(model.navigation?.calendarDay?.value, "2026-01-01")
            parent.setContentSize(NSSize(width: 510, height: 550))
            model.showCalendar(on: sunday, timeline: .init(.month))
            try await Task.sleep(for: .milliseconds(240))
            func snapshot(_ window: NSWindow, _ name: String) throws {
                guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
                let view = try XCTUnwrap(window.contentView)
                let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: rep)
                let bytes = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                try bytes.write(to: URL(filePath: path).appending(path: name + ".png"), options: .withoutOverwriting)
            }
            try snapshot(parent, "overview-overflow-day")
            try await click(99, 511)
            for _ in 0..<40 where popup() == nil { try await Task.sleep(for: .milliseconds(15)) }
            let overflow = try XCTUnwrap(popup())
            try snapshot(overflow, "overview-overflow-list")
            // Tide, pier, radio. Target the last row from the bottom so the
            // localized date heading cannot move the hit into the pier row.
            let content = try XCTUnwrap(overflow.contentView)
            try await click(105, content.bounds.height - 39, overflow)
            XCTAssertEqual(model.selection?.id, "T-radio")
            XCTAssertFalse(overflow.isVisible)
            XCTAssertNil(model.detailDraft)
            try await Task.sleep(for: .milliseconds(120))
            try await send(parent, "\u{1b}", 53)
            guard model.selection == nil else { return XCTFail("Overflow detail remained open") }
            parent.setContentSize(NSSize(width: 510, height: 600))
            model.showCalendar(on: sunday, timeline: .init())
            try await Task.sleep(for: .milliseconds(210))
            try await click(485, 36)
            XCTAssertEqual(model.navigation?.calendarDay?.value, "2026-12-06")
            try await click(386, 36)
            XCTAssertEqual(model.navigation?.calendarDay, sunday)
            try await click(142, 303)
            XCTAssertEqual(model.selection, pier.key)
            try await send(parent, "\u{1b}", 53)
            XCTAssertNil(model.selection)
            XCTAssertEqual(model.navigation?.calendarDay, sunday)
            try await send(parent, "\r", 36)
            XCTAssertEqual(model.selection, pier.key)
            try await send(parent, "\u{1b}", 53)
            XCTAssertNil(model.selection)
            guard model.selection == nil else { return XCTFail("Calendar detail remained open") }
            try await click(440, 36)
            XCTAssertEqual(model.navigation?.calendarDay, AccountClock(zone: .current).local(Date()).day)
            try await click(152, 36)
            for _ in 0..<40 where popup() == nil { try await Task.sleep(for: .milliseconds(15)) }
            let jump = try XCTUnwrap(popup(), String(describing: NSApp.windows.filter {
                $0.isVisible && !visible.contains(ObjectIdentifier($0))
            }.map { $0.frame }))
            func picker(in host: NSView) -> NSDatePicker? {
                if let picker = host as? NSDatePicker { return picker }
                return host.subviews.lazy.compactMap { picker(in: $0) }.first
            }
            let calendar = try XCTUnwrap(picker(in: XCTUnwrap(jump.contentView)))
            calendar.dateValue = tuesday.utcMidnight
            XCTAssertTrue(calendar.sendAction(calendar.action, to: calendar.target))
            try await Task.sleep(for: .milliseconds(260))
            XCTAssertEqual(model.navigation?.calendarDay, tuesday)
            XCTAssertFalse(jump.isVisible)
            try await click(315, 36)
            let choices = try XCTUnwrap(popup())
            let bounds = try XCTUnwrap(choices.contentView?.bounds)
            try await click(bounds.midX + 99, bounds.midY + 96, choices)
            XCTAssertEqual(model.navigation?.timeline, AccountTimeline(.multiWeek, weeks: 3))
            try await click(315, 36)
            try await click(bounds.midX + 35, bounds.midY + 96, XCTUnwrap(popup()))
            XCTAssertEqual(model.navigation?.timeline, AccountTimeline(.multiWeek))
            try await click(315, 36)
            try await click(bounds.midX - 60, bounds.midY - 96, XCTUnwrap(popup()))
            XCTAssertEqual(model.navigation?.timeline.mode, .day)
            XCTAssertEqual(model.navigation?.calendarDay, tuesday)
            try await click(315, 36)
            let increase = try XCTUnwrap(popup())
            try await click(bounds.midX + 99, bounds.midY + 64, increase)
            XCTAssertEqual(model.navigation?.timeline, AccountTimeline(.multiDay, days: 4))
            try await click(315, 36)
            let decrease = try XCTUnwrap(popup())
            try await click(bounds.midX + 35, bounds.midY + 64, decrease)
            XCTAssertEqual(model.navigation?.timeline, multi)
            XCTAssertEqual(model.navigation?.calendarDay, tuesday)
            model.showCalendar(on: sunday, timeline: AccountTimeline())
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        }
        try await checkKeys()
        try await shot(model, "week")
        model.showCalendar(timeline: day)
        XCTAssertEqual(model.navigation?.calendarDay, sunday)
        let current = try view(model)
        XCTAssertEqual(current.days, [sunday])
        XCTAssertEqual(current.spans.map(\.id.id), ["T-tide"])
        XCTAssertEqual(current.timed[sunday]?.count, 2)
        try await shot(model, "day")
        model.openCalendarTask(desk)
        model.openCalendarTask(gauge)
        XCTAssertNil(model.selection)
        model.showCalendar(on: day.next(sunday))
        XCTAssertEqual(try view(model).days, [monday])
        XCTAssertTrue(try view(model).timed.isEmpty)
        model.openCalendarTask(pier)
        XCTAssertNil(model.selection)
        model.showCalendar(on: day.previous(monday))
        model.showCalendar(timeline: multi)
        XCTAssertEqual(try view(model).days, [sunday, monday, tuesday])
        XCTAssertEqual(try view(model).spans.map(\.entry.record.key.id), ["T-tide", "T-gauge"])
        try await shot(model, "multi")
        try await render(AccountTimelinePicker(timeline: multi, choose: { _ in }, close: {}),
                         name: "timeline-choices", widths: [254], fittingHeight: 230...285)
        try await render(AccountTimelinePicker(timeline: .init(.multiDay, days: 14), choose: { _ in }, close: {})
            .environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "timeline-choices-ru", widths: [254], fittingHeight: 230...285, dark: true)
        model.showCalendar(on: multi.next(sunday))
        XCTAssertEqual(model.navigation?.calendarDay?.value, "2026-12-02")
        XCTAssertTrue(try view(model).spans.isEmpty)
        model.showCalendar(on: multi.previous(try XCTUnwrap(model.navigation?.calendarDay)))
        XCTAssertEqual(model.navigation?.calendarDay, sunday)
        model.openCalendarTask(pier)
        XCTAssertEqual(model.calendarTask?.key, pier.key)
        XCTAssertEqual(model.selection, pier.key)
        try await shot(model, "detail")
        model.changeTitle("  ", of: pier)
        model.showCalendar(on: tuesday, timeline: day)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertEqual(model.selection, pier.key)
        XCTAssertEqual(model.navigation?.calendarDay, sunday)
        XCTAssertEqual(model.navigation?.timeline, multi)
        model.cancelDetail()
        model.selection = nil
        XCTAssertNil(model.calendarTask)
        XCTAssertEqual(model.navigation?.calendarDay, sunday)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.openCalendarTask(pier)
        model.changeTitle("Inspect the east pier at low tide", of: pier)
        model.selection = nil
        try await waitForIdle(model)
        XCTAssertNil(model.calendarTask)
        XCTAssertEqual(model.navigation?.calendarDay, sunday)
        XCTAssertEqual(model.workspace?.state.pending, [pier.key])
        let restored = try await launch()
        XCTAssertEqual(restored.navigation?.timeline, multi)
        XCTAssertEqual(restored.navigation?.calendarDay, sunday)
        XCTAssertNil(restored.selection)
        let update = try XCTUnwrap(try view(restored).timed[sunday]?.first?.record)
        XCTAssertEqual(update.title, "Inspect the east pier at low tide")
        XCTAssertEqual(update.content?.utf8.map { $0 }, pier.content?.utf8.map { $0 })
        XCTAssertEqual(update.payload["schedule"], pier.payload["schedule"])
        restored.openCalendarTask(gauge)
        XCTAssertEqual(restored.selection, gauge.key)
        restored.selection = nil
        restored.showCalendar(on: tuesday, timeline: AccountTimeline(.multiDay, days: 14))
        XCTAssertEqual(try view(restored).days.count, 14)
        try await shot(restored, "fourteen", [1140, 400])
        restored.navigate(to: session.inbox)
        XCTAssertNil(restored.calendarTask)
        restored.showCalendar()
        XCTAssertEqual(restored.navigation?.timeline.days, 14)
        XCTAssertEqual(restored.navigation?.calendarDay, tuesday)
        await service.connect(dropping: false)
        restored.syncNow()
        try await waitForIdle(restored)
        let final = try await launch()
        XCTAssertEqual(final.navigation?.timeline, AccountTimeline(.multiDay, days: 14))
        XCTAssertEqual(final.navigation?.calendarDay, tuesday)
        let server = try XCTUnwrap(final.workspace)
        XCTAssertTrue(server.state.pending.isEmpty)
        XCTAssertEqual(server.state.drafts, 0)
        XCTAssertEqual(server.state.records[pier.key]?.version, pier.version + 1)
        XCTAssertEqual(server.state.records[pier.key]?.payload, update.payload)
        for record in session.state.records.values where record.key != pier.key {
            XCTAssertEqual(server.state.records[record.key]?.version, record.version)
            XCTAssertEqual(try server.state.records[record.key]?.payload.encoded(), try record.payload.encoded())
        }
        final.signOut()
        try await waitForIdle(final)
        signedOut = true
    }

    func testWeekNavigationOnTheDisposableProfile() async throws {
        let (root, model, session) = try await populatedAccount()
        let task = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "A-due" })
        model.selection = task.key
        model.changeTitle("   ", of: task)
        model.showCalendar()
        try await waitForIdle(model)
        XCTAssertFalse(try XCTUnwrap(model.navigation).inCalendar)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertEqual(model.selection, task.key)
        model.cancelDetail()

        let date = try XCTUnwrap(AccountDay("2026-03-02"))
        let week = AccountWeek(session, containing: date,
                               clock: AccountClock(zone: try XCTUnwrap(TimeZone(identifier: "America/New_York"))))
        let slots = WeekCell.layout(week.timed[date] ?? [], day: date, hour: 44)
        XCTAssertEqual(slots.map { $0.top }, [396, 418])
        XCTAssertEqual(slots.map { $0.height }, [44, 44])
        XCTAssertEqual(slots.map { $0.column }, [0, 1])
        XCTAssertEqual(slots.map { $0.count }, [2, 2])
        model.showCalendar(on: date)
        XCTAssertTrue(try XCTUnwrap(model.navigation).inCalendar)
        XCTAssertNil(model.selection)
        XCTAssertEqual(model.navigation?.calendarDay, date)
        try await render(AccountPanel(model: model, openLocal: {}), name: "account-week",
                         widths: [1140, 945, 581, 400]) { view, _ in
            XCTAssertTrue(self.editableFields(in: view).isEmpty)
        }
        let sunday = try XCTUnwrap(date.adding(days: 6))
        model.showCalendar(on: sunday)
        try await render(AccountPanel(model: model, openLocal: {}), name: "account-sunday", widths: [400, 581])
        let after = try XCTUnwrap(date.adding(days: 7))
        model.showCalendar(on: after)
        model.navigate(to: session.inbox)
        XCTAssertFalse(try XCTUnwrap(model.navigation).inCalendar)
        XCTAssertEqual(model.navigation?.project, session.inbox)
        model.showCalendar()
        XCTAssertEqual(model.navigation?.calendarDay, after)
        model.showCalendar(on: date)
        try await waitForIdle(model)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertTrue(try XCTUnwrap(reopened.navigation).inCalendar)
        XCTAssertEqual(reopened.navigation?.calendarDay, date)
        XCTAssertEqual(reopened.workspace?.state.records[task.key]?.payload, task.payload)
        XCTAssertEqual(reopened.workspace?.state.pending, [])
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testTomorrowUndoOpensTheSameDayAcrossMidnightAndClearKeepsLiteralText() async throws {
        let (_, model, session) = try await populatedAccount()
        let today = try XCTUnwrap(AccountDay("2026-03-07"))
        let tomorrow = try XCTUnwrap(today.adding(days: 1))
        let editor = AccountCaptureEditor()
        editor.today = { today }
        let panel = AccountCaptureField(model: model, editor: editor)
            .environment(\.locale, Locale(identifier: "en_US"))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        try await render(panel, name: "date-field", widths: [400]) { view, _ in
            let field = try XCTUnwrap(self.editableFields(in: view).first)
            XCTAssertTrue(try XCTUnwrap(view.window).makeFirstResponder(field))
            let input = try XCTUnwrap(field.currentEditor() as? NSTextView)
            @MainActor func send(_ selector: Selector) {
                XCTAssertTrue(editor.control(field, textView: input, doCommandBy: selector))
            }
            input.insertText("Lamp *", replacementRange: input.selectedRange())
            try await Task.sleep(for: .milliseconds(30))
            send(#selector(NSResponder.moveDown(_:)))
            XCTAssertEqual(editor.selected, 1)
            editor.today = { tomorrow }
            send(#selector(NSResponder.insertNewline(_:)))
            XCTAssertEqual(model.title, "Lamp *Tomorrow ")
            XCTAssertEqual(model.capture.day, tomorrow)
            XCTAssertTrue(editor.openDate())
            XCTAssertTrue(editor.showingDate)
            XCTAssertNil(editor.menu)
            send(#selector(NSResponder.insertNewline(_:)))
            XCTAssertFalse(model.adding)
            XCTAssertTrue(editor.showingDate)
            send(#selector(NSResponder.cancelOperation(_:)))
            XCTAssertFalse(editor.showingDate)
            XCTAssertEqual(model.title, "Lamp *Tomorrow ")
            XCTAssertEqual(model.capture.day, tomorrow)
            editor.restoreFocus()
            XCTAssertTrue(input.tryToPerform(NSSelectorFromString("undo:"), with: nil))
            XCTAssertEqual(model.title, "Lamp *")
            XCTAssertEqual(model.capture.day, tomorrow)
            XCTAssertTrue(input.tryToPerform(NSSelectorFromString("redo:"), with: nil))
            XCTAssertEqual(model.capture.title, "Lamp")
            XCTAssertEqual(model.capture.day, tomorrow)
            XCTAssertTrue(input.tryToPerform(NSSelectorFromString("undo:"), with: nil))
            XCTAssertTrue(editor.openDate())
            XCTAssertTrue(editor.commitDay(nil))
            XCTAssertNil(model.capture.day)
            XCTAssertNil(editor.menu)
            XCTAssertEqual(input.string, "Lamp *")
            XCTAssertTrue(field.currentEditor() === input)
            input.insertText("Tomorrow", replacementRange: input.selectedRange())
            send(#selector(NSResponder.cancelOperation(_:)))
            XCTAssertNil(model.capture.day)
            XCTAssertEqual(model.capture.title, "Lamp *Tomorrow")
        }
        model.add()
        try await waitForIdle(model)
        let literal = try XCTUnwrap(model.workspace?.inboxTasks.first { $0.title == "Lamp *Tomorrow" })
        XCTAssertEqual(literal.payload["schedule"], .null)
        XCTAssertEqual(model.workspace?.inboxTasks.count, session.inboxTasks.count + 1)
        model.signOut()
        try await waitForIdle(model)
    }

    func testAcceptedDayAndPriorityReachCalendarTogetherAndLeaveTheNextDraftUndated() async throws {
        let (_, model, session) = try await populatedAccount()
        if model.navigation?.showsDetails == false { model.toggleListDetails() }
        XCTAssertEqual(model.navigation?.showsDetails, true)
        let today = try XCTUnwrap(AccountDay("2026-09-30"))
        let tomorrow = try XCTUnwrap(today.adding(days: 1))
        for (locale, title) in [("ru_RU", "Осмотр"), ("en_US", "Examine")] {
            let ru = locale == "ru_RU"
            let draft = CaptureDraft(title + " *")
            let menu = try XCTUnwrap(draft.menu(selection: NSRange(location: draft.text.utf16.count, length: 0),
                                                schema: session.state.schema, russian: ru, today: today))
            let popup = AccountCaptureSuggestions(menu: menu, selected: 1, priority: session.defaultPriority, choose: { _ in })
            try await render(popup, name: "date-choices-" + locale, widths: [292])
            let picker = CaptureDatePanel(day: tomorrow, today: today, firstWeekday: session.firstWeekday,
                                          russian: ru, cancel: {}, commit: { _ in }).environment(\.locale, Locale(identifier: locale))
            try await render(picker.frame(maxWidth: .infinity, maxHeight: .infinity),
                             name: "date-picker-" + locale, widths: [340, 400])
            let accepted = try XCTUnwrap(draft.accept(.date(.tomorrow, tomorrow), from: menu)).draft
            let flagged = accepted.changingText(to: accepted.text + "!")
            let choices = try XCTUnwrap(flagged.menu(selection: NSRange(location: flagged.text.utf16.count, length: 0),
                                                      schema: session.state.schema, russian: ru, today: today))
            model.capture = try XCTUnwrap(flagged.accept(.priority(.high), from: choices)).draft
            model.add()
            try await waitForIdle(model)
            XCTAssertEqual(model.capture, CaptureDraft())
            let workspace = try XCTUnwrap(model.workspace)
            let task = try XCTUnwrap(workspace.inboxTasks.first { $0.title == title })
            XCTAssertEqual(task.priority, .high)
            let week = AccountWeek(workspace, containing: tomorrow, clock: AccountClock(zone: .gmt))
            let schedule = try XCTUnwrap(task.schedule(clock: AccountClock(zone: .gmt)))
            let caption = schedule.listCaption(today: today, russian: ru)
            XCTAssertEqual(caption, ru ? "Завтра" : "Tomorrow")
            try await render(AccountTaskList(model: model, workspace: workspace,
                                             navigation: try XCTUnwrap(model.navigation), showDetail: {})
                                .environment(\.locale, Locale(identifier: locale)),
                             name: "date-list-" + locale, widths: [340, 400])
            XCTAssertTrue(week.spans.contains { $0.entry.record.key == task.key && $0.entry.schedule.start.day == tomorrow })
        }
        model.signOut()
        try await waitForIdle(model)
    }

    private func capturePanel(_ composer: AccountComposer, _ name: String) async throws {
        guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
        let window = try XCTUnwrap(composer.window)
        let view = try XCTUnwrap(window.contentView)
        window.appearance = NSAppearance(named: composer.source == .global ? .aqua : .darkAqua)
        try await Task.sleep(for: .milliseconds(50))
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(view.bounds.height, composer.height)
        let image = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let bytes = try XCTUnwrap(image.representation(using: .png, properties: [:]))
        try bytes.write(to: URL(filePath: path).appending(path: "\(name)-\(Int(view.bounds.width)).png"),
                        options: .withoutOverwriting)
    }

    func testParentLinkExcludedChoicesOverflowCancellationAndCrossListReopen() async throws {
        let (directory, model, session) = try await populatedAccount(transfer: true)
        model.navigate(to: "A-board")
        let root = try XCTUnwrap(model.visibleRows.first { $0.id == "A-root" }?.record)
        model.selection = root.key
        model.changeTitle("  ", of: root)
        model.chooseParent(root)
        try await waitForIdle(model)
        XCTAssertNil(model.parentPicker)
        XCTAssertNotNil(model.detailDraft?.error)
        model.cancelDetail()

        model.chooseParent(root, fromRow: true)
        let picker = try XCTUnwrap(model.parentPicker)
        XCTAssertFalse(model.canChangeLists)
        XCTAssertNil(picker.selected)
        XCTAssertFalse(picker.rows.contains { $0.id.id == "A-root" || $0.id.id.hasPrefix("A-level") })
        picker.change("Level 5")
        XCTAssertTrue(picker.rows.isEmpty)
        picker.move(1)
        XCTAssertNil(picker.selected)
        try await render(AccountParentSheet(model: model, picker: picker), name: "parent-empty", widths: [352])
        picker.change("Inspection")
        XCTAssertEqual(picker.rows.count, 2)
        picker.move(-1)
        XCTAssertEqual(picker.selected, picker.rows.last?.id)
        picker.move(1)
        XCTAssertNil(picker.selected)
        picker.change("Inspection 2")
        picker.move(1)
        let target = try XCTUnwrap(picker.selected)
        XCTAssertEqual(target.id, "A-slot1")
        try await render(AccountParentSheet(model: model, picker: picker), name: "parent-choice", widths: [352])
        model.selectParent(picker, target: target)
        XCTAssertEqual(picker.warning?.id, target)
        try await render(AccountParentSheet(model: model, picker: picker), name: "parent-limit", widths: [336], fittingHeight: 110...230)
        try await render(AccountParentSheet(model: model, picker: picker).environment(\.locale, Locale(identifier: "ru")),
                         name: "parent-limit-ru", widths: [340], fittingHeight: 110...230)
        model.cancelParent(picker)
        XCTAssertTrue(model.restoreParentRow())
        XCTAssertFalse(model.restoreParentRow())
        XCTAssertEqual(model.parentRowFocus?.key, root.key)
        model.confirmParent(picker)
        XCTAssertNil(model.parentPicker)
        XCTAssertEqual(model.selection, root.key)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(model.navigation?.project, "A-board")

        model.changeTitle("Read the tide table", of: root)
        model.chooseParent(root)
        try await waitForIdle(model)
        let confirmed = try XCTUnwrap(model.parentPicker)
        XCTAssertEqual(confirmed.link.root.title, "Read the tide table")
        // The delayed title save can sync while the picker is still open.
        model.syncNow()
        try await waitForIdle(model)
        let acknowledged = try XCTUnwrap(model.workspace?.state.records[root.key])
        XCTAssertEqual(try acknowledged.payload.encoded(), try confirmed.link.root.payload.encoded())
        XCTAssertEqual(acknowledged.version, confirmed.link.root.version + 1)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        confirmed.change("Inspection 2")
        model.selectParent(confirmed, target: target)
        XCTAssertEqual(confirmed.warning?.id, target)
        model.confirmParent(confirmed)
        try await waitForIdle(model)
        XCTAssertNil(model.parentPicker, confirmed.error ?? model.status)
        XCTAssertEqual(model.navigation?.project, "A-line")
        XCTAssertEqual(model.selection, root.key)
        XCTAssertEqual(model.rowFocus?.showDetail, true)
        XCTAssertEqual(model.visibleRows.filter { $0.depth == 4 }.map(\.id), ["A-level3", "A-level4"])
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true, model.status)
        XCTAssertEqual(model.workspace?.state.drafts, 0)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        let owner = try XCTUnwrap(reopened.workspace)
        XCTAssertEqual(owner.profile, session.profile)
        XCTAssertEqual(reopened.selection, root.key)
        let moved = try XCTUnwrap(owner.state.records[root.key])
        XCTAssertEqual(moved.projectID, "A-line")
        XCTAssertEqual(moved.title, "Read the tide table")
        XCTAssertEqual(moved.content?.utf8.map { $0 }, root.content?.utf8.map { $0 })
        XCTAssertEqual(owner.parent(of: moved)?.key, target)
        XCTAssertEqual(reopened.visibleRows.filter { $0.depth == 4 }.map(\.id), ["A-level3", "A-level4"])
        reopened.chooseParent(moved)
        let linked = try XCTUnwrap(reopened.parentPicker)
        XCTAssertEqual(linked.linked?.key, target)
        try await render(AccountParentSheet(model: reopened, picker: linked), name: "parent-linked", widths: [352])
        linked.change("Inspection 2")
        XCTAssertNil(linked.linked)
        XCTAssertTrue(linked.rows.isEmpty)
        linked.change("")
        reopened.selectParent(linked, target: nil)
        try await waitForIdle(reopened)
        XCTAssertNil(reopened.workspace?.parent(of: moved))
        XCTAssertEqual(reopened.workspace?.state.records[root.key]?.projectID, "A-line")
        reopened.syncNow()
        try await waitForIdle(reopened)
        XCTAssertTrue(reopened.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(reopened.workspace?.state.drafts, 0)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testGroupBranchRowAndHeadingUseFieldDestinationsThroughSyncAndRestart() async throws {
        let (directory, model, _) = try await populatedAccount(groups: true)
        model.navigate(to: "S-log")
        func choose(_ choice: PersonalListOrder.Choice) async throws {
            model.chooseViewOrder(try XCTUnwrap(model.viewOrder()), choice)
            try await waitForIdle(model)
        }
        try await choose(.sort(.title))
        try await choose(.group(.priority))
        model.syncNow()
        try await waitForIdle(model)
        let root = try XCTUnwrap(model.visibleRows.first { $0.id == "S-radio" }?.record)
        let child = try XCTUnwrap(model.visibleRows.first { $0.id == "S-cable" }?.record)
        XCTAssertEqual(model.visibleRows.map(\.id), ["S-radio", "S-cable", "S-tools", "S-alpha", "S-zeta"])
        let tree = model.branchDrop
        func hover(_ item: AccountRecord, start: Int, end: Int) {
            model.cancelTaskDrag()
            tree.begin(item, in: model, at: CGPoint(x: tree.viewport.minX + 16,
                                                   y: tree.content.minY + CGFloat(40 * start + 20)))
            tree.update(CGPoint(x: tree.viewport.midX, y: tree.content.minY + CGFloat(40 * end + 8)))
        }
        try await render(AccountPanel(model: model, openLocal: {}), name: "group-priority", widths: [1140, 400]) { view, _ in
            hover(child, start: 2, end: 4)
            XCTAssertNil(tree.preview)
            hover(root, start: 1, end: 4)
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(tree.label(false), "Move to Low")
            XCTAssertEqual(tree.preview?.top, 160)
            XCTAssertEqual(tree.preview?.crossing, true)
            XCTAssertEqual(tree.preview?.position.group, .priority(.low))
            XCTAssertEqual(tree.preview?.position.isHeading, false)
        }
        model.cancelTaskDrag()
        tree.release(in: model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        hover(root, start: 1, end: 4)
        tree.release(in: model)
        try await waitForIdle(model)
        let low = try XCTUnwrap(model.workspace?.state.records[root.key])
        var expected = try XCTUnwrap(root.payload.object)
        expected["priority"] = .integer(1)
        XCTAssertEqual(try low.payload.encoded(), try WireValue.object(expected).encoded())
        try await choose(.group(.due))
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true, model.status)
        XCTAssertEqual(model.visibleRows.map(\.id), ["S-radio", "S-cable", "S-tools", "S-alpha", "S-zeta"])
        let current = try XCTUnwrap(model.workspace?.state.records[root.key])
        try await render(AccountPanel(model: model, openLocal: {}), name: "group-date", widths: [1140, 400]) { view, _ in
            hover(current, start: 1, end: 3)
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(tree.label(false), "Move to 2026-03-08")
            XCTAssertEqual(tree.preview?.top, 160)
            XCTAssertEqual(tree.preview?.position.isHeading, true)
        }
        model.cancelTaskDrag()
        tree.begin(current, in: model)
        tree.step(vertical: 1)
        XCTAssertEqual(tree.preview?.position.group, .due(AccountDay("2026-03-08")))
        tree.release(in: model)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.drafts, 0)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true, model.status)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.lists?.orders["S-log"]?.group, .due)
        XCTAssertEqual(reopened.lists?.orders["S-log"]?.sort, .title)
        let moved = try XCTUnwrap(reopened.workspace?.state.records[root.key])
        var schedule = try XCTUnwrap(root.payload["schedule"]?.object)
        schedule["start"] = .string("2026-03-08T07:30:17Z")
        schedule["due"] = schedule["start"]
        expected["schedule"] = .object(schedule)
        expected["reminders"] = root.payload["reminders"]?.withoutSnoozes
        XCTAssertEqual(try moved.payload.encoded(), try WireValue.object(expected).encoded())
        XCTAssertEqual(try reopened.workspace?.state.records[child.key]?.payload.encoded(), try child.payload.encoded())
        XCTAssertEqual(reopened.workspace?.state.records[child.key]?.version, child.version)
        XCTAssertEqual(reopened.visibleRows.map(\.id).prefix(3), ["S-radio", "S-cable", "S-tools"])
    }

    func testSortedSectionFoldedBranchDropBoundaryAndRelaunch() async throws {
        let (directory, model, session) = try await populatedAccount(sections: true)
        XCTAssertTrue(session.supportsListPresentation)
        model.navigate(to: "S-log")
        let order = try XCTUnwrap(model.lists?.orders["S-log"])
        XCTAssertTrue(order.showsSections)
        let root = try XCTUnwrap(model.visibleRows.first { $0.id == "S-radio" }?.record)
        let child = try XCTUnwrap(model.visibleRows.first { $0.id == "S-cable" }?.record)
        XCTAssertEqual(model.visibleRows.map(\.id), ["S-tools", "S-radio", "S-cable", "S-zeta", "S-alpha"])
        model.toggleBranch(root.key)
        model.chooseViewOrder(try XCTUnwrap(model.viewOrder()), .sort(.title))
        try await waitForIdle(model)
        XCTAssertEqual(model.visibleRows.map(\.id), ["S-radio", "S-tools", "S-alpha", "S-zeta"])
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertEqual(model.lists?.orders["S-log"]?.sort, .title)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true, model.status)
        let tree = model.branchDrop
        func start(_ line: Int) throws {
            let item = try XCTUnwrap(model.workspace?.state.records[root.key])
            tree.begin(item, in: model, at: CGPoint(x: tree.viewport.minX + 16,
                                                   y: tree.content.minY + CGFloat(40 * line + 20)))
            XCTAssertEqual(tree.drag?.tree.members, ["S-radio", "S-cable"])
        }
        func hover(_ line: Int) {
            tree.update(CGPoint(x: tree.viewport.minX + 8, y: tree.content.minY + CGFloat(40 * line + 8)))
        }
        try await render(AccountPanel(model: model, openLocal: {}), name: "sorted-section-row", widths: [1140, 400]) { view, _ in
            model.cancelTaskDrag()
            try start(1)
            hover(2)
            XCTAssertNil(tree.preview)
            hover(4)
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(tree.label(false), "Move before Alpha peer")
            XCTAssertEqual(tree.preview?.top, 160)
            XCTAssertEqual(tree.preview?.crossing, true)
            XCTAssertEqual(tree.preview?.position.section, "S-south")
        }
        model.cancelTaskDrag()
        let box = CGRect(x: 50, y: 120, width: 350, height: 310)
        tree.frame(box, viewport: true)
        tree.frame(box, viewport: false)
        tree.overlayEdge = nil
        try start(1)
        hover(6)
        XCTAssertEqual(tree.preview?.position.section, "S-empty")
        model.cancelTaskDrag()
        tree.release(in: model)
        XCTAssertEqual(model.workspace?.state.records[root.key]?.taskSectionID, "S-north")
        try start(1)
        hover(4)
        tree.release(in: model)
        try await waitForIdle(model)
        XCTAssertEqual(model.visibleRows.map(\.id), ["S-tools", "S-alpha", "S-radio", "S-zeta"])
        XCTAssertTrue(model.navigation?.folded.contains("S-radio") == true)
        XCTAssertEqual(model.workspace?.state.records[child.key]?.taskSectionID, "S-south")
        XCTAssertEqual(model.workspace?.parent(of: child)?.key, root.key)
        XCTAssertEqual(model.workspace?.state.records[root.key]?.content, root.content)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true, model.status)
        XCTAssertEqual(model.workspace?.state.drafts, 0)
        model.selection = nil
        model.toggleSection(.column("S-north"))
        XCTAssertEqual(model.visibleRows.map(\.id), ["S-alpha", "S-radio", "S-zeta"])
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.visibleRows.map(\.id), ["S-alpha", "S-radio", "S-zeta"])
        XCTAssertEqual(reopened.lists?.orders["S-log"]?.sort, .title)
        let again = reopened.branchDrop
        let moved = try XCTUnwrap(reopened.workspace?.state.records[root.key])
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "sorted-section-heading",
                         widths: [1140, 400]) { view, _ in
            reopened.cancelTaskDrag()
            again.begin(moved, in: reopened, at: CGPoint(x: again.viewport.minX + 16, y: again.content.minY + 140))
            again.update(CGPoint(x: again.viewport.midX, y: again.content.minY + 20))
            try await Task.sleep(for: .milliseconds(80))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(again.label(false), "Move to the end of the section")
            XCTAssertEqual(again.preview?.top, 40)
            XCTAssertTrue(again.preview?.position.isHeading == true)
            XCTAssertEqual(again.preview?.position.section, "S-north")
        }
        reopened.cancelTaskDrag()
        again.begin(moved, in: reopened)
        for _ in 0..<3 { again.step(vertical: -1) }
        XCTAssertEqual(again.preview?.position.section, "S-north")
        again.release(in: reopened)
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.visibleRows.map(\.id), ["S-radio", "S-tools", "S-alpha", "S-zeta"])
        XCTAssertEqual(reopened.selection, root.key)
        XCTAssertEqual(reopened.workspace?.state.records[child.key]?.taskSectionID, "S-north")
        reopened.toggleBranch(root.key)
        XCTAssertEqual(reopened.visibleRows.dropFirst().first?.record.key, child.key)
        reopened.syncNow()
        try await waitForIdle(reopened)
        XCTAssertTrue(reopened.workspace?.state.pending.isEmpty == true, reopened.status)
        XCTAssertEqual(reopened.workspace?.state.drafts, 0)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testBranchDragUsesThePointerIndentAndSignedOffsets() {
        XCTAssertEqual(AccountBranchDrop.depth(initial: 2, origin: 58, x: 19), 0)
        XCTAssertEqual(AccountBranchDrop.depth(initial: 2, origin: 58, x: 38), 1)
        XCTAssertEqual(AccountBranchDrop.depth(initial: 2, origin: 58, x: 39), 2)
        XCTAssertEqual(AccountBranchDrop.depth(initial: 2, origin: 80, x: 58), 2)
        XCTAssertEqual(AccountBranchDrop.depth(initial: 1, origin: 38, x: 77), 1)
        XCTAssertEqual(AccountBranchDrop.depth(initial: 1, origin: 38, x: 78), 2)
    }

    func testBranchDragPreviewCancelValidationFoldedMoveAndRelaunch() async throws {
        let (directory, model, session) = try await populatedAccount(transfer: true)
        model.navigate(to: "A-line")
        func find(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(model.visibleRows.first { $0.id == id }?.record)
        }
        let parent = try find("A-range")
        let destination = try find("A-slot0")
        func add(_ name: String, to task: AccountRecord) async throws -> AccountRecord {
            model.beginRelative(task, child: true)
            model.editRelative(try XCTUnwrap(model.relativeDraft), title: name)
            model.saveDetail()
            try await waitForIdle(model)
            let key = try XCTUnwrap(model.selection)
            return try XCTUnwrap(model.workspace?.state.records[key])
        }
        let source = try await add("Inspect the compass", to: parent)
        let child = try await add("Check the light", to: source)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.toggleBranch(source.key)
        XCTAssertEqual(model.selection, source.key)
        let tree = model.branchDrop
        func start() throws {
            let at = try XCTUnwrap(model.visibleRows.firstIndex { $0.record.key == source.key })
            tree.begin(try find(source.key.id), in: model,
                       at: CGPoint(x: tree.viewport.minX + 36, y: tree.content.minY + CGFloat(at * 40 + 20)))
            XCTAssertEqual(tree.drag?.tree.members, Set([source.key.id, child.key.id]))
        }
        func hover() throws {
            let at = try XCTUnwrap(model.visibleRows.firstIndex { $0.record.key == destination.key })
            tree.update(CGPoint(x: tree.viewport.minX + 80, y: tree.content.minY + CGFloat(at * 40 + 30)))
            XCTAssertEqual(tree.preview?.position.parent, destination.key.id)
            XCTAssertNil(tree.preview?.position.before)
            XCTAssertEqual(tree.label(false), "Move inside " + (destination.title ?? ""))
        }
        try await render(AccountPanel(model: model, openLocal: {}), name: "branch-guide", widths: [1140, 400]) { view, _ in
            model.cancelTaskDrag()
            try start()
            try hover()
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(tree.preview?.position.parent, destination.key.id)
            XCTAssertEqual(model.selection, source.key)
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        }
        model.cancelTaskDrag()
        let box = CGRect(x: 50, y: 120, width: 350, height: 160)
        tree.frame(box, viewport: true)
        tree.frame(box, viewport: false)
        tree.overlayEdge = nil
        try start()
        tree.update(CGPoint(x: 135, y: 124))
        XCTAssertEqual(tree.edge, -1)
        tree.update(CGPoint(x: 190, y: 274))
        XCTAssertEqual(tree.edge, 1)
        try hover()
        tree.overlayEdge = 100
        XCTAssertNil(tree.preview)
        tree.overlayEdge = nil
        try hover()
        tree.update(CGPoint(x: 402, y: 235))
        XCTAssertNil(tree.preview)
        tree.release(in: model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        try start()
        try hover()
        model.cancelTaskDrag()
        tree.release(in: model)
        XCTAssertEqual(model.selection, source.key)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)

        model.changeTitle("   ", of: source)
        tree.begin(source, in: model, at: CGPoint(x: 86, y: 180))
        XCTAssertNil(tree.drag)
        tree.update(CGPoint(x: 130, y: 230))
        XCTAssertNil(tree.preview)
        tree.release(in: model)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertEqual(model.detailDraft?.text.title, "   ")
        XCTAssertEqual(model.workspace?.parent(of: source)?.key, parent.key)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.cancelDetail()
        model.changeTitle("Move the compass", of: source)
        try start()
        try hover()
        tree.release(in: model)
        try await waitForIdle(model)
        XCTAssertEqual(model.selection, source.key)
        XCTAssertEqual(try find(source.key.id).title, "Move the compass")
        XCTAssertTrue(model.navigation?.folded.contains(source.key.id) == true)
        XCTAssertEqual(model.workspace?.parent(of: source)?.key, destination.key)
        XCTAssertFalse(model.visibleRows.contains { $0.record.key == child.key })
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.drafts, 0)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.workspace?.profile, session.profile)
        XCTAssertEqual(reopened.workspace?.parent(of: source)?.key, destination.key)
        XCTAssertEqual(reopened.workspace?.parent(of: child)?.key, source.key)
        XCTAssertEqual(reopened.selection, source.key)
        reopened.toggleBranch(source.key)
        XCTAssertTrue(reopened.visibleRows.contains { $0.record.key == child.key && $0.depth == 2 })
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testRelativeTaskFocusValidationFoldsParentAndIndependentCompletion() async throws {
        let (directory, model, owner) = try await populatedAccount(transfer: true)
        let root = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "A-due" })
        let linked = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "A-journal" })
        model.selection = root.key
        XCTAssertFalse(model.canInsert(linked, child: true))
        model.changeTitle(" ", of: root)
        model.beginRelative(root, child: true)
        try await waitForIdle(model)
        XCTAssertNil(model.relativeDraft)
        XCTAssertNotNil(model.detailDraft?.error)
        model.cancelDetail()
        model.beginRelative(root, child: false)
        let below = try XCTUnwrap(model.relativeDraft)
        model.editRelative(below, title: " \t ")
        model.saveDetail()
        XCTAssertNil(model.relativeDraft)
        XCTAssertEqual(model.rowFocus?.key, root.key)
        model.beginRelative(root, child: true)
        let cancelled = try XCTUnwrap(model.relativeDraft)
        model.editRelative(cancelled, title: "Not saved")
        model.cancelRelative()
        model.beginRelative(root, child: true)
        let shown = try XCTUnwrap(model.relativeDraft)
        model.editRelative(cancelled, title: "Stale")
        XCTAssertEqual(model.relativeDraft?.title, "")
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let presentation = AccountDetailPresentation()
        let panel = AccountPanel(model: model, presentation: presentation, openLocal: {})
        try await render(panel, name: "relative-field", widths: [1140, 400]) { view, _ in
            for _ in 0..<30 where !self.editableFields(in: view).contains(where: {
                $0.accessibilityIdentifier() == "inline-A-due" && $0.currentEditor() != nil
            }) {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertEqual(model.relativeDraft?.id, shown.id)
            let field = try XCTUnwrap(self.editableFields(in: view).first { $0.accessibilityIdentifier() == "inline-A-due" })
            XCTAssertNotNil(field.currentEditor())
        }
        // Closing the hosting window can end editing and cancel its blank row.
        model.cancelRelative()
        model.beginRelative(root, child: true)
        let draft = try XCTUnwrap(model.relativeDraft)
        model.editRelative(draft, title: String(repeating: "🌿", count: 1025))
        model.saveDetail()
        try await waitForIdle(model)
        XCTAssertNotNil(model.relativeDraft?.error)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.editRelative(draft, title: "  Inspect the lamp  ")
        model.saveDetail()
        model.saveDetail()
        try await waitForIdle(model)
        XCTAssertNil(model.relativeDraft)
        let first = try XCTUnwrap(model.selection)
        let child = try XCTUnwrap(model.workspace?.state.records[first])
        XCTAssertEqual(child.title, "Inspect the lamp")
        XCTAssertEqual(model.workspace?.parent(of: child)?.key, root.key)
        XCTAssertEqual(model.rowFocus?.key, first)
        XCTAssertEqual(model.workspace?.state.records.count, owner.state.records.count + 1)
        model.openParent(of: child)
        XCTAssertEqual(model.selection, root.key)
        model.toggleBranch(root.key)
        XCTAssertFalse(model.visibleRows.contains { $0.record.key == first })
        model.beginRelative(root, child: true)
        model.editRelative(try XCTUnwrap(model.relativeDraft), title: "Second lamp")
        model.saveDetail()
        try await waitForIdle(model)
        let second = try XCTUnwrap(model.selection)
        XCTAssertFalse(model.navigation?.folded.contains(root.key.id) == true)
        model.beginRelative(child, child: false)
        model.editRelative(try XCTUnwrap(model.relativeDraft), title: "Сверить 🌿")
        model.saveDetail()
        try await waitForIdle(model)
        let middle = try XCTUnwrap(model.selection)
        let rows = model.visibleRows.filter { $0.parent == root.key.id }
        XCTAssertEqual(rows.map(\.record.key), [first, middle, second])
        XCTAssertEqual(rows.map { $0.record.payload["siblingOrder"]?.string }, ["0", "512", "1024"])
        model.recordScroll(session: owner.session, project: owner.inbox, closedView: nil, id: root.key.id, offset: 0)
        try await render(AccountPanel(model: model, openLocal: {}), name: "relative-created", widths: [400, 1140])
        try await render(panel, name: "relative-parent", widths: [400]) { view, _ in
            presentation.show()
            let selected = try XCTUnwrap(model.workspace?.state.records[middle])
            model.openParent(of: selected)
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(model.selection, root.key)
            XCTAssertTrue(presentation.hidden)
            model.beginRelative(root, child: true)
            try await Task.sleep(for: .milliseconds(90))
            presentation.show()
            model.cancelRelative()
            try await Task.sleep(for: .milliseconds(90))
            XCTAssertTrue(presentation.hidden)
            XCTAssertEqual(model.rowFocus?.key, root.key)
        }
        model.selection = middle
        model.toggleCompletion(child)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertTrue(model.workspace?.state.records[first]?.isCompleted == true)
        XCTAssertFalse(model.workspace?.state.records[middle]?.isCompleted == true)
        XCTAssertEqual(try model.workspace?.state.records[root.key]?.payload.encoded(), try root.payload.encoded())
        model.toggleBranch(root.key)
        XCTAssertEqual(model.selection, root.key)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertTrue(reopened.navigation?.folded.contains(root.key.id) == true)
        XCTAssertFalse(reopened.visibleRows.contains { $0.record.key == middle })
        reopened.toggleBranch(root.key)
        XCTAssertTrue(reopened.visibleRows.contains { $0.record.key == middle && $0.depth == 1 })
        XCTAssertEqual(reopened.workspace?.state.records[middle]?.title, "Сверить 🌿")
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testTaskCopyPromptCancellationSelectionAndReopen() async throws {
        let (directory, model, session) = try await populatedAccount(board: true)
        model.navigate(to: "A-board")
        let root = try XCTUnwrap(model.visibleRows.first { $0.id == "A-root" }?.record)
        model.selection = root.key
        model.changeTitle(" ", of: root)
        model.duplicateTask(root, russian: false)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertNil(model.taskCopyPrompt)
        model.cancelDetail()
        model.duplicateTask(root, russian: true)
        let cancel = try XCTUnwrap(model.taskCopyPrompt)
        try await render(AccountTaskCopySheet(model: model, prompt: cancel), name: "task-copy-ru", widths: [350])
        model.cancelTaskCopy(cancel)
        model.confirmTaskCopy(cancel, keep: true)
        XCTAssertEqual(model.selection, root.key)
        XCTAssertEqual(model.workspace?.state.records.count, session.state.records.count)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.duplicateTask(root, russian: false)
        let prompt = try XCTUnwrap(model.taskCopyPrompt)
        try await render(AccountTaskCopySheet(model: model, prompt: prompt), name: "task-copy", widths: [350])
        model.confirmTaskCopy(prompt, keep: true)
        model.confirmTaskCopy(prompt, keep: false)
        try await waitForIdle(model)
        XCTAssertNil(model.taskCopyPrompt)
        let key = try XCTUnwrap(model.selection)
        XCTAssertNotEqual(key, root.key)
        XCTAssertEqual(model.workspace?.state.records[key]?.title, "Field notes Copy")
        XCTAssertEqual(model.workspace?.state.records.count, session.state.records.count + 5)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.selection, key)
        XCTAssertEqual(reopened.workspace?.state.drafts, 0)
        XCTAssertEqual(reopened.workspace?.state.records[key]?.content.map { Data($0.utf8) }, root.content.map { Data($0.utf8) })
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "task-copy-reopened", widths: [1140, 581, 400])
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testTaskMoveCancelSectionMemoryBoardReturnAndPendingDescendant() async throws {
        let (directory, model, session) = try await populatedAccount(board: true)
        model.navigate(to: "A-board")
        let root = try XCTUnwrap(model.visibleRows.first { $0.id == "A-root" }?.record)
        let child = try XCTUnwrap(model.visibleRows.first { $0.id == "A-level4" }?.record)
        model.selection = root.key
        model.changeTitle(" ", of: root)
        model.chooseTaskDestination(root)
        try await waitForIdle(model)
        XCTAssertNotNil(model.detailDraft?.error)
        XCTAssertNil(model.taskMoveEditor)
        model.cancelDetail()
        model.chooseTaskDestination(root, preferred: session.inbox)
        let cancel = try XCTUnwrap(model.taskMoveEditor)
        XCTAssertEqual(cancel.project, session.inbox)
        XCTAssertTrue(cancel.sections.isEmpty)
        XCTAssertFalse(cancel.choices.contains { $0.id == "A-archive" })
        cancel.project = "A-board"
        XCTAssertEqual(cancel.section, "A-column")
        cancel.section = "B-column"
        cancel.project = session.inbox
        XCTAssertEqual(cancel.section, "")
        cancel.project = "A-board"
        XCTAssertEqual(cancel.section, "B-column")
        try await render(AccountTaskMoveSheet(model: model, editor: cancel), name: "move-task", widths: [330])
        model.cancelTaskMove(cancel)
        model.confirmTaskMove(cancel)
        XCTAssertEqual(model.workspace?.state.records[root.key]?.taskSectionID, "A-column")
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.chooseTaskDestination(root)
        let first = try XCTUnwrap(model.taskMoveEditor)
        first.section = "B-column"
        model.confirmTaskMove(first)
        try await waitForIdle(model)
        XCTAssertNil(model.taskMoveEditor)
        XCTAssertNil(model.moveNotice)
        XCTAssertEqual(model.selection, root.key)
        XCTAssertEqual(model.workspace?.state.records[child.key]?.taskSectionID, "B-column")
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let moved = try XCTUnwrap(model.workspace?.state.records[root.key])
        model.moveTask(moved, directlyTo: session.inbox)
        try await waitForIdle(model)
        let notice = try XCTUnwrap(model.moveNotice)
        XCTAssertEqual(notice.project, session.inbox)
        XCTAssertFalse(model.visibleRows.contains { $0.id == child.key.id })
        let projected = try XCTUnwrap(model.workspace?.state.records[child.key])
        XCTAssertNil(projected.taskSectionID)
        XCTAssertEqual(projected.projectID, session.inbox)
        model.openMoveDestination(notice)
        XCTAssertNil(model.moveNotice)
        XCTAssertEqual(model.navigation?.project, session.inbox)
        XCTAssertEqual(model.visibleRows.first { $0.id == child.key.id }?.depth, 4)
        model.changeTask(projected, .pin(true))
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(model.workspace?.state.drafts, 0)
        let transfer = try XCTUnwrap(model.workspace?.state.records[root.key])
        model.chooseTaskDestination(transfer, preferred: "A-board")
        let back = try XCTUnwrap(model.taskMoveEditor)
        back.section = "A-column"
        model.confirmTaskMove(back)
        try await waitForIdle(model)
        XCTAssertEqual(model.moveNotice?.project, "A-board")
        let presentation = AccountDetailPresentation()
        try await render(AccountPanel(model: model, presentation: presentation, openLocal: {}),
                         name: "move-task-notice", widths: [1140, 581, 400])
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let reopened = MacAccount(client: AccountClient(root: directory))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertNil(reopened.moveNotice)
        let destination = try XCTUnwrap(reopened.workspace?.state.records[root.key])
        let nested = try XCTUnwrap(reopened.workspace?.state.records[child.key])
        XCTAssertEqual(destination.projectID, "A-board")
        XCTAssertEqual(destination.taskSectionID, "A-column")
        XCTAssertEqual(destination.content.map { Data($0.utf8) }, root.content.map { Data($0.utf8) })
        XCTAssertEqual(nested.projectID, "A-board")
        XCTAssertEqual(nested.taskSectionID, "A-column")
        XCTAssertTrue(nested.taskPinned)
        XCTAssertEqual(reopened.workspace?.state.drafts, 0)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testBoardCaptureKeepsFocusTargetAndRejectsDuplicateSubmit() async throws {
        let (_, model, session) = try await populatedAccount(board: true)
        model.title = "An independent Inbox draft"
        model.navigate(to: "A-board")
        let lane = try XCTUnwrap(model.lists?.boards["A-board"]?.lanes.first)
        XCTAssertEqual(lane.id, "A-column")
        XCTAssertTrue(model.visibleRows.contains { $0.id == "A-level4" })
        let capture = AccountBoardCapture()
        capture.open(lane.target)
        capture.draft = CaptureDraft("   ")
        model.submitBoard(capture)
        XCTAssertNotNil(capture.error)
        XCTAssertFalse(model.adding)
        capture.draft = CaptureDraft("Log tide reading").settingDay(AccountDay("2026-03-07"))
        model.submitBoard(capture)
        model.submitBoard(capture)
        try await waitForIdle(model)
        XCTAssertNil(capture.error)
        XCTAssertEqual(capture.current, lane.target)
        XCTAssertEqual(capture.draft, CaptureDraft())
        let added = try XCTUnwrap(model.lists?.boards["A-board"]?.lanes.first?.cards)
        XCTAssertEqual(added.count, lane.cards.count + 1)
        XCTAssertEqual(added.first?.record.title, "Log tide reading")
        XCTAssertEqual(added.first?.record.projectID, "A-board")
        XCTAssertEqual(model.workspace?.state.records.count, session.state.records.count + 1)
        capture.draft = CaptureDraft("Discard this")
        capture.cancel()
        XCTAssertNil(capture.current)
        XCTAssertEqual(capture.returnTo, "A-column")
        capture.open(lane.target)
        XCTAssertEqual(capture.draft, CaptureDraft())
        XCTAssertEqual(model.title, "An independent Inbox draft")
        let field = AccountCaptureField(model: model, editor: capture.editor, board: capture)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        try await render(field, name: "board-keyboard", widths: [400]) { view, _ in
            let title = try XCTUnwrap(self.editableFields(in: view).first)
            XCTAssertTrue(try XCTUnwrap(view.window).makeFirstResponder(title))
            let input = try XCTUnwrap(title.currentEditor() as? NSTextView)
            input.insertText("Draft #Unmatched", replacementRange: input.selectedRange())
            XCTAssertNil(capture.editor.menu)
            XCTAssertEqual(capture.draft.text, "Draft #Unmatched")
            XCTAssertTrue(capture.editor.control(title, textView: input, doCommandBy: #selector(NSResponder.insertTab(_:))))
            XCTAssertEqual(capture.dateFocusRequest, 1)
            XCTAssertTrue(capture.editor.cancel())
            XCTAssertNil(capture.current)
            XCTAssertEqual(model.title, "An independent Inbox draft")
        }
        let other = try XCTUnwrap(model.lists?.boards["A-board"]?.lanes.last)
        capture.open(other.target)
        capture.draft = CaptureDraft("After midnight")
        capture.open(lane.target)
        XCTAssertEqual(capture.draft, CaptureDraft())
        capture.open(other.target)
        XCTAssertEqual(capture.draft.text, "After midnight")
        capture.cancel()
        model.toggleListDetails()
        try await render(AccountPanel(model: model, openLocal: {}), name: "board", widths: [1140, 946, 581, 400])
        model.sync()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.drafts, 0)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.signOut()
        try await waitForIdle(model)
    }

    func testTaskDefaultsKeepDraftThroughErrorCancelAndPerTaskOverrides() async throws {
        let (_, model, session) = try await populatedAccount()
        let title = "Keep this capture draft"
        model.title = title
        model.openDefaults(from: .inline)
        let editor = try XCTUnwrap(model.defaultsEditor)
        XCTAssertTrue(editor.draft.supportsPlacement)
        XCTAssertTrue(editor.draft.supportsDateMode)
        XCTAssertFalse(model.canCapture(.global))
        model.openDefaults(from: .settings)
        XCTAssertTrue(model.defaultsEditor === editor)
        editor.draft.usesDuration = true
        editor.draft.minutes = "0"
        model.saveDefaults(editor)
        XCTAssertTrue(editor.invalidDuration)
        XCTAssertFalse(editor.saving)
        XCTAssertEqual(model.title, title)
        for width in [364, 520] {
            let view = AccountDefaultsSheet(model: model, editor: editor, width: CGFloat(width), height: width == 364 ? 315 : 550)
            try await render(view, name: "capture-defaults-error", widths: [width])
        }
        model.closeDefaults(editor)
        XCTAssertNil(model.defaultsEditor)
        XCTAssertEqual(model.title, title)
        model.openDefaults(from: .settings)
        let settings = try XCTUnwrap(model.defaultsEditor)
        XCTAssertFalse(settings.draft.usesDuration)
        settings.draft.usesDuration = true
        settings.draft.minutes = "90"
        settings.draft.date = .tomorrow
        settings.draft.timedReminder = -15
        settings.draft.allDayReminder = 540
        settings.draft.priority = .high
        settings.draft.tags = ["A-tag"]
        settings.draft.destination = "A-board"
        settings.draft.placement = .bottom
        settings.draft.overduePlacement = .bottom
        let view = AccountDefaultsSheet(model: model, editor: settings, width: 520, height: 550)
        try await render(view, name: "capture-defaults", widths: [520])
        func submit(_ draft: AccountDefaultsEditor) async throws {
            model.saveDefaults(draft)
            for _ in 0..<300 where draft.saving { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertNil(model.defaultsEditor, draft.error ?? "settings stayed open")
            model.sync()
            try await waitForIdle(model)
        }
        try await submit(settings)
        XCTAssertEqual(model.title, title)
        let updated = try XCTUnwrap(model.workspace)
        XCTAssertEqual(updated.defaultPriority, .high)
        let tag = try XCTUnwrap(updated.inheritedTags.first)
        let other = try XCTUnwrap(updated.captureTags.first { $0.key.id == "A-childTag" })
        model.showCapture(.global)
        let global = try XCTUnwrap(model.globalCapture)
        XCTAssertEqual(global.selectedList.key.id, "A-board")
        XCTAssertEqual(global.selectedTags, [tag])
        global.draft = CaptureDraft("Single override").settingDay(nil)
        global.toggleTag(tag)
        global.toggleTag(other)
        global.chooseList(try XCTUnwrap(updated.captureLists(russian: false).first { $0.key.id == session.inbox }))
        global.choosePriority(.low)
        XCTAssertEqual(global.selectedTags, [other])
        global.submit(another: true)
        try await waitForIdle(model)
        let override = try XCTUnwrap(model.workspace?.inboxTasks.first { $0.title == "Single override" })
        XCTAssertEqual(override.priority, .low)
        XCTAssertEqual(override.payload["tagIds"], .array([.string("A-childTag")]))
        XCTAssertEqual(override.payload["schedule"], .null)
        XCTAssertEqual(override.payload["reminders"], .array([]))
        let following = try XCTUnwrap(model.globalCapture)
        XCTAssertEqual(following.selectedTags, [tag])
        XCTAssertEqual(following.selectedList.key.id, "A-board")
        following.cancel()
        model.capture = model.capture.togglingTag(tag, in: updated).togglingTag(other, in: updated)
        model.add()
        try await waitForIdle(model)
        let item = try XCTUnwrap(model.workspace?.inboxTasks.first { $0.title == title })
        XCTAssertEqual(item.priority, .high)
        XCTAssertEqual(item.payload["tagIds"], .array([.string("A-childTag")]))
        XCTAssertEqual(item.payload["reminders"]?.array?.first?["offsetMinutes"], .integer(-15))
        XCTAssertEqual(item.payload["schedule"]?["mode"], .string("instant"))
        XCTAssertEqual(model.capture, CaptureDraft())
        model.openDefaults(from: .inline)
        let original = try XCTUnwrap(model.defaultsEditor)
        original.reset()
        model.closeDefaults(original)
        model.openDefaults(from: .inline)
        let reset = try XCTUnwrap(model.defaultsEditor)
        XCTAssertEqual(reset.draft.minutes, "90")
        XCTAssertEqual(reset.draft.placement, .bottom)
        reset.reset()
        try await submit(reset)
        let clean = try XCTUnwrap(CaptureDefaults(try XCTUnwrap(model.workspace)))
        XCTAssertEqual(clean.placement, .top)
        XCTAssertEqual(clean.overduePlacement, .bottom)
        XCTAssertEqual(clean.destination, session.inbox)
        XCTAssertEqual(clean.priority, .none)
        XCTAssertTrue(clean.tags.isEmpty)
        model.signOut()
        try await waitForIdle(model)
    }

    func testListAndMenuBarDraftIsolationDismissalSubmitAndReopen() async throws {
        let (root, model, session) = try await populatedAccount()
        let shell = AccountShell()
        shell.configure(model) {}
        let window = shellWindow(shell)
        defer { model.closeCaptures(); window.close() }
        window.makeKeyAndOrderFront(nil)
        model.title = "An unrelated inline title"
        model.navigate(to: "A-board")
        model.showCapture(.list)
        let list = try XCTUnwrap(model.listCapture)
        let owned = try XCTUnwrap(list.window)
        XCTAssertTrue(owned.parent === window)
        XCTAssertEqual(list.selectedList.key.id, "A-board")
        XCTAssertTrue(list.draft.text.isEmpty)
        list.submit()
        XCTAssertFalse(model.adding)
        let listTitle = try XCTUnwrap(owned.firstResponder as? NSTextView)
        listTitle.insertText("Log the inspection", replacementRange: NSRange(location: 0, length: 0))
        XCTAssertEqual(list.draft.text, "Log the inspection")
        let height = owned.frame.height
        list.focusBody()
        XCTAssertTrue(owned.firstResponder === list.bodyInput)
        try await Task.sleep(for: .milliseconds(90))
        XCTAssertGreaterThan(owned.frame.height, height)
        let body = try XCTUnwrap(list.bodyInput)
        body.insertText("Local **draft** 🌲 e\u{301}\r\nSecond line.", replacementRange: NSRange(location: 0, length: 0))
        XCTAssertEqual(list.descriptionText, "Local **draft** 🌲 e\u{301}\r\nSecond line.")
        XCTAssertTrue(list.textView(body, doCommandBy: #selector(NSResponder.insertBacktab(_:))))
        try await capturePanel(list, "capture-window-tab")
        XCTAssertTrue(list.editor.cancel())
        XCTAssertFalse(owned.isVisible)
        XCTAssertNil(owned.parent)
        let menu = shell.menu()
        let item = try XCTUnwrap(menu.items.firstIndex { $0.action == #selector(AccountShell.quickAdd) })
        XCTAssertTrue(shell.validateMenuItem(menu.items[item]))
        menu.performActionForItem(at: item)
        let global = try XCTUnwrap(model.globalCapture)
        XCTAssertTrue(try XCTUnwrap(global.window).isVisible)
        XCTAssertNil(global.window?.parent)
        XCTAssertEqual(global.selectedList.key.id, session.inbox)
        XCTAssertTrue(global.draft.text.isEmpty)
        try await capturePanel(global, "capture-global-empty")
        let globalTitle = try XCTUnwrap(global.window?.firstResponder as? NSTextView)
        globalTitle.insertText("Log the inspection", replacementRange: NSRange(location: 0, length: 0))
        XCTAssertEqual(global.draft.text, "Log the inspection")
        global.focusBody()
        XCTAssertTrue(global.window?.firstResponder === global.bodyInput)
        let globalBody = try XCTUnwrap(global.bodyInput)
        globalBody.insertText("Global body", replacementRange: NSRange(location: 0, length: 0))
        XCTAssertEqual(global.descriptionText, "Global body")
        try await capturePanel(global, "capture-global-tab")
        global.dismiss()
        XCTAssertEqual(model.title, "An unrelated inline title")
        XCTAssertEqual(model.workspace?.state.records.count, session.state.records.count)
        model.showCapture(.list)
        XCTAssertTrue(model.listCapture === list)
        // Simulate the workspace reclaiming key status during menu dismissal.
        window.makeKey()
        try await Task.sleep(for: .milliseconds(50))
        if NSApp.isActive { XCTAssertTrue(owned.isKeyWindow) }
        XCTAssertTrue(owned.firstResponder === listTitle)
        XCTAssertEqual(list.draft.title, "Log the inspection")
        XCTAssertEqual(list.descriptionText, "Local **draft** 🌲 e\u{301}\r\nSecond line.")
        list.submit()
        list.submit()
        try await waitForIdle(model)
        XCTAssertNil(model.listCapture)
        XCTAssertTrue(model.globalCapture === global)
        XCTAssertEqual(model.title, "An unrelated inline title")
        let created = try XCTUnwrap(model.workspace?.state.records.values.first {
            session.state.records[$0.key] == nil && $0.title == "Log the inspection"
        })
        XCTAssertEqual(created.projectID, "A-board")
        XCTAssertEqual(created.content.map { Data($0.utf8) }, Data(list.descriptionText.utf8))
        model.showCapture(.global)
        XCTAssertTrue(model.globalCapture === global)
        XCTAssertEqual(global.descriptionText, "Global body")
        global.submit(another: true)
        try await waitForIdle(model)
        let another = try XCTUnwrap(model.globalCapture)
        XCTAssertFalse(another === global)
        XCTAssertEqual(another.draft, CaptureDraft())
        XCTAssertTrue(another.descriptionText.isEmpty)
        try await Task.sleep(for: .milliseconds(90))
        XCTAssertTrue(another.window?.firstResponder is NSTextView)
        another.cancel()
        XCTAssertNil(model.globalCapture)
        model.sync()
        try await waitForIdle(model)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        let records = try XCTUnwrap(reopened.workspace).state.records.values.filter {
            session.state.records[$0.key] == nil && $0.title == "Log the inspection"
        }
        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(records.first { $0.projectID == session.inbox }?.content, "Global body")
        XCTAssertEqual(records.first { $0.projectID == "A-board" }?.key, created.key)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testCaptureCommandGuardValidationCancelAndAccountBoundary() async throws {
        let (_, model, session) = try await populatedAccount()
        defer { model.closeCaptures() }
        model.present(.commands)
        let picker = try XCTUnwrap(model.picker)
        picker.change("Quick Add")
        picker.move(1)
        XCTAssertEqual(picker.enter, .quickAdd)
        model.choose(picker.enter, from: picker)
        XCTAssertNil(model.picker)
        model.pickerClosed()
        let window = try XCTUnwrap(model.globalCapture)
        window.draft = CaptureDraft("Body check")
        window.descriptionText = String(repeating: "a", count: 32769)
        window.submit()
        XCTAssertNotNil(window.error)
        XCTAssertEqual(window.descriptionText.count, 32769)
        XCTAssertFalse(model.adding)
        window.descriptionText = "short"
        window.draft = CaptureDraft(String(repeating: "A", count: 1025))
        window.submit()
        try await waitForIdle(model)
        XCTAssertNotNil(window.error)
        XCTAssertTrue(model.globalCapture === window)
        XCTAssertEqual(window.draft.text.count, 1025)
        XCTAssertEqual(window.descriptionText, "short")
        window.cancel()
        XCTAssertNil(model.globalCapture)
        XCTAssertEqual(model.workspace?.state.records.count, session.state.records.count)
        model.showCapture(.global)
        let fresh = try XCTUnwrap(model.globalCapture)
        XCTAssertTrue(fresh.draft.text.isEmpty)
        XCTAssertTrue(fresh.descriptionText.isEmpty)
        fresh.draft = CaptureDraft("Private draft")
        fresh.dismiss()
        model.signOut()
        try await waitForIdle(model)
        XCTAssertNil(model.workspace)
        XCTAssertNil(model.globalCapture)
        XCTAssertNil(fresh.window)
        XCTAssertFalse(model.canCapture(.global))
    }

    func testListAndTagSuggestionsKeepKeyboardFocusAndResolveCopiedLinks() async throws {
        let (_, model, session) = try await populatedAccount()
        let editor = AccountCaptureEditor()
        let panel = AccountCaptureField(model: model, editor: editor)
            .environment(\.locale, Locale(identifier: "en_US"))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        let task = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "A-Inbox" })
        let address = try XCTUnwrap(session.taskAddress(task))
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        AccountTaskList.copyLink(address, to: board)
        let copied = try XCTUnwrap(board.string(forType: .string))
        XCTAssertEqual(copied, address)
        try await render(panel, name: "capture-target", widths: [400]) { view, _ in
            let field = try XCTUnwrap(self.editableFields(in: view).first)
            XCTAssertTrue(try XCTUnwrap(view.window).makeFirstResponder(field))
            let input = try XCTUnwrap(field.currentEditor() as? NSTextView)
            @MainActor func send(_ selector: Selector) {
                XCTAssertTrue(editor.control(field, textView: input, doCommandBy: selector))
            }
            @MainActor func insert(_ text: String) {
                input.insertText(text, replacementRange: input.selectedRange())
            }
            insert("Review ^Obs")
            send(#selector(NSResponder.insertNewline(_:)))
            insert("#Spr")
            XCTAssertEqual(editor.menu?.choices.count, 2)
            send(#selector(NSResponder.insertTab(_:)))
            XCTAssertEqual(model.title, "Review ^Observations #Spring ")
            insert("#NorthWatch")
            XCTAssertEqual(editor.menu?.choices, [.createTag("NorthWatch")])
            send(#selector(NSResponder.insertNewline(_:)))
            for _ in 0..<100 where model.capture.references.count < 3 {
                try await Task.sleep(for: .milliseconds(20))
            }
            XCTAssertEqual(model.capture.references.count, 3)
            XCTAssertEqual(model.capture.title, "Review")
            XCTAssertTrue(field.currentEditor() === input)
            try await Task.sleep(for: .milliseconds(30))
            let link = try XCTUnwrap(editor.pasteLink(copied))
            insert(link)
            XCTAssertEqual(model.capture.title, "Review [Survey route](" + address + ")")
            XCTAssertTrue(input.tryToPerform(NSSelectorFromString("undo:"), with: nil))
            XCTAssertEqual(model.capture.title, "Review")
            XCTAssertTrue(input.tryToPerform(NSSelectorFromString("redo:"), with: nil))
            XCTAssertEqual(model.capture.title, "Review [Survey route](" + address + ")")
        }
        let tag = try XCTUnwrap(model.capture.references.last?.key)
        model.add()
        try await waitForIdle(model)
        let all = try XCTUnwrap(model.workspace?.state.records)
        let created = try XCTUnwrap(all.values.first { $0.title == "Review [Survey route](" + address + ")" })
        XCTAssertEqual(created.projectID, "A-board")
        XCTAssertEqual(created.payload["tagIds"], .array([.string("A-childTag"), .string(tag.id)]))
        XCTAssertEqual(all[tag]?.payload["name"], .string("NorthWatch"))
        let workspace = try XCTUnwrap(model.workspace)
        let rows = PersonalLists(workspace).rows(in: "A-board", folded: [])
        XCTAssertEqual(rows.first { $0.id == created.key.id }?.tagSummary, "Spring · NorthWatch")
        let root = try XCTUnwrap(rows.first { $0.id == "A-root" })
        XCTAssertEqual(root.tagSummary, "Spring")
        XCTAssertEqual(root.preview, "**Съёмка** 🌲 é")
        let nav = try XCTUnwrap(model.navigation)
        XCTAssertFalse(AccountNavigation(workspace).showsDetails)
        model.toggleListDetails()
        XCTAssertEqual(AccountNavigation.restore(workspace).showsDetails, !nav.showsDetails)
        XCTAssertEqual(model.navigation?.showsDetails, !nav.showsDetails)
        model.toggleListDetails()
        XCTAssertEqual(model.navigation?.showsDetails, nav.showsDetails)
        XCTAssertEqual(all[task.key]?.payload, task.payload)
        XCTAssertEqual(model.capture, CaptureDraft())
        model.signOut()
        try await waitForIdle(model)
    }

    func testUnresolvedTagDismissalSavesOnlyLiteralText() async throws {
        let (_, model, session) = try await populatedAccount()
        let title = "Keep [[Watch and #unmatched"
        let draft = CaptureDraft(title)
        let menu = try XCTUnwrap(draft.menu(selection: NSRange(location: draft.text.utf16.count, length: 0),
                                            schema: 3, russian: false, workspace: session))
        XCTAssertEqual(menu.choices, [.createTag("unmatched")])
        for (marker, ru) in [("#Spr", false), ("#Spr", true), ("^", false)] {
            let text = "Review " + marker
            let options = try XCTUnwrap(CaptureDraft(text).menu(selection: NSRange(location: text.utf16.count, length: 0),
                                                               schema: 3, russian: ru, workspace: session))
            let popup = AccountCaptureSuggestions(menu: options, selected: 0, priority: session.defaultPriority, choose: { _ in })
            try await render(popup, name: "capture-" + (marker == "^" ? "lists" : (ru ? "tags-ru" : "tags-en")), widths: [292])
        }
        model.capture = draft
        model.add()
        try await waitForIdle(model)
        let result = try XCTUnwrap(model.workspace)
        XCTAssertEqual(result.state.records.count, session.state.records.count + 1)
        let literal = try XCTUnwrap(result.inboxTasks.first { $0.title == title })
        XCTAssertEqual(literal.payload["tagIds"], .array([]))
        XCTAssertFalse(result.state.records.values.contains { $0.key.kind == "tag" && $0.payload["name"] == .string("unmatched") })
        model.signOut()
        try await waitForIdle(model)
    }

    func testInlinePriorityKeyboardUndoRedoAndCancelKeepTheFieldActive() async throws {
        let (_, model, session) = try await populatedAccount()
        let editor = AccountCaptureEditor()
        let panel = AccountCaptureField(model: model, editor: editor)
            .environment(\.locale, Locale(identifier: "en_US"))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        try await render(panel, name: "capture-field", widths: [400]) { view, _ in
            let field = try XCTUnwrap(self.editableFields(in: view).first)
            XCTAssertTrue(try XCTUnwrap(view.window).makeFirstResponder(field))
            let input = try XCTUnwrap(field.currentEditor() as? NSTextView)
            @MainActor func send(_ selector: Selector) {
                XCTAssertTrue(editor.control(field, textView: input, doCommandBy: selector))
            }
            input.insertText("Lamp /Pri", replacementRange: input.selectedRange())
            XCTAssertEqual(editor.menu?.choices, [.priorityCommand])
            send(#selector(NSResponder.insertNewline(_:)))
            XCTAssertEqual(model.title, "Lamp !")
            send(#selector(NSResponder.moveUp(_:)))
            XCTAssertEqual(editor.selected, 3)
            send(#selector(NSResponder.moveDown(_:)))
            XCTAssertEqual(editor.selected, 0)
            input.insertText("Hi", replacementRange: input.selectedRange())
            // The field's UndoManager groups edits from a single event.
            // Deliver Tab on a subsequent turn, like a physical key press.
            try await Task.sleep(for: .milliseconds(30))
            send(#selector(NSResponder.insertTab(_:)))
            XCTAssertEqual(model.title, "Lamp !High ")
            XCTAssertEqual(model.capture.priority, .high)
            XCTAssertNil(editor.menu)
            XCTAssertTrue(input.tryToPerform(NSSelectorFromString("undo:"), with: nil))
            XCTAssertEqual(model.title, "Lamp !Hi")
            XCTAssertNil(model.capture.priority)
            XCTAssertEqual(editor.menu?.choices, [.priority(.high)])
            XCTAssertTrue(input.tryToPerform(NSSelectorFromString("redo:"), with: nil))
            XCTAssertEqual(model.title, "Lamp !High ")
            XCTAssertEqual(model.capture.priority, .high)
            input.insertText("dispatch", replacementRange: input.selectedRange())
            XCTAssertEqual(model.capture.title, "Lamp dispatch")
            input.insertText("Cancel /Pri", replacementRange: NSRange(location: 0, length: input.string.utf16.count))
            XCTAssertNil(model.capture.priority)
            send(#selector(NSResponder.cancelOperation(_:)))
            XCTAssertNil(editor.menu)
            XCTAssertEqual(model.title, "Cancel /Pri")
            send(#selector(NSResponder.cancelOperation(_:)))
            XCTAssertEqual(input.string, "")
            XCTAssertEqual(model.title, "")
            XCTAssertTrue(field.currentEditor() === input)
        }
        XCTAssertEqual(model.workspace?.state.pending, session.state.pending)
        XCTAssertEqual(model.workspace?.inboxTasks.map(\.key), session.inboxTasks.map(\.key))
        model.signOut()
        try await waitForIdle(model)
    }

    func testInlinePriorityChoicePersistsTheLiteralTitleAndExplicitValue() async throws {
        let (root, model, session) = try await populatedAccount()
        let priorStatus = model.status
        for (marker, russian) in [("!Hi", false), ("!Вы", true)] {
            let draft = CaptureDraft(marker)
            let menu = try XCTUnwrap(draft.menu(selection: NSRange(location: marker.utf16.count, length: 0),
                                                schema: session.state.schema, russian: russian))
            model.capture = try XCTUnwrap(draft.accept(.priority(.high), from: menu)).draft
            model.add()
            XCTAssertFalse(model.adding)
            XCTAssertEqual(model.workspace?.state.pending, session.state.pending)
            XCTAssertEqual(model.capture.priority, .high)
            XCTAssertTrue(model.status.contains("Enter a title"))
            model.title = ""
            XCTAssertEqual(model.status, priorStatus)
        }
        let draft = CaptureDraft("🌲 Lamp !")
        let menu = try XCTUnwrap(draft.menu(selection: NSRange(location: draft.text.utf16.count, length: 0),
                                            schema: session.state.schema, russian: false))
        for (index, width) in [(0, 400), (3, 364)] {
            let popup = AccountCaptureSuggestions(menu: menu, selected: index, priority: session.defaultPriority,
                                                   choose: { _ in })
            try await render(popup, name: "capture-choices", widths: [width])
        }
        let accepted = try XCTUnwrap(draft.accept(.priority(.high), from: menu)).draft
        model.capture = accepted.changingText(to: accepted.text + "dispatch")
        model.add()
        model.add()
        try await waitForIdle(model)
        XCTAssertTrue(model.title.isEmpty)
        let created = try XCTUnwrap(model.workspace?.inboxTasks.first { $0.title == "🌲 Lamp dispatch" })
        XCTAssertEqual(created.priority, .high)
        XCTAssertEqual(model.workspace?.inboxTasks.count, session.inboxTasks.count + 1)
        model.title = "Literal !High"
        model.add()
        try await waitForIdle(model)
        let literal = try XCTUnwrap(model.workspace?.inboxTasks.first { $0.title == "Literal !High" })
        XCTAssertEqual(literal.priority, session.defaultPriority)
        model.sync()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.pending.count, 0)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.workspace?.state.records[created.key]?.priority, .high)
        XCTAssertEqual(reopened.workspace?.state.records[created.key]?.title, "🌲 Lamp dispatch")
        XCTAssertEqual(reopened.workspace?.state.records[literal.key]?.title, "Literal !High")
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "capture-persisted", widths: [1140, 400, 581])
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testTaskDatePopoverFitsDisplayEdgeAndCancelsWithoutSaving() async throws {
        let (_, model, _) = try await populatedAccount(dates: true)
        let item = try XCTUnwrap(model.visibleRows.first { $0.id == "D-range" }?.record)
        model.selection = item.key
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-30T09:32:00Z"))
        let frame = try XCTUnwrap(NSScreen.main).visibleFrame
        let parent = NSWindow(contentRect: NSRect(x: frame.maxX - 250, y: frame.minY + 8, width: 244, height: 66),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.contentView = NSHostingView(rootView: AccountTaskDateButton(model: model, item: item).padding(10))
        parent.makeKeyAndOrderFront(nil)
        defer {
            parent.close()
            if model.workspace != nil { model.signOut() }
        }
        try await Task.sleep(for: .milliseconds(90))
        let visible = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        model.chooseTaskDate(item, now: date, zone: .gmt)
        let editor = try XCTUnwrap(model.taskDateEditor)
        func popup() -> NSWindow? {
            NSApp.windows.first { $0.isVisible && !visible.contains(ObjectIdentifier($0)) &&
                $0.frame.width >= 330 && $0.frame.height >= 340 }
        }
        for _ in 0..<70 where popup() == nil { try await Task.sleep(for: .milliseconds(15)) }
        let window = try XCTUnwrap(popup())
        try await Task.sleep(for: .milliseconds(260))
        XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(window.frame), "\(frame) vs \(window.frame)")
        XCTAssertLessThan(abs(window.frame.minY - parent.frame.maxY), 70)
        XCTAssertEqual(editor.pivot.value, "2026-12-31")
        // Deliver events to this test's hosted window only.
        func key(_ text: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) async throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(45))
        }
        try await key("\u{f703}", 124, .function)
        XCTAssertEqual(editor.pivot.value, "2027-01-01")
        try await key("\t", 48)
        try await key("\u{f703}", 124, .function)
        XCTAssertEqual(editor.pivot.value, "2027-01-01")
        try await key("\t", 48, .shift)
        try await key("\u{f702}", 123, .function)
        XCTAssertEqual(editor.pivot.value, "2026-12-31")
        try await key("\u{f703}", 124, .function)
        try await key(" ", 49)
        XCTAssertEqual(editor.draft.current.day.value, "2027-01-01")
        for _ in 0..<3 { try await key("\t", 48) }
        try await key(" ", 49)
        let repeatForm = try XCTUnwrap(editor.repeatEditor)
        repeatForm.frequency = .daily
        repeatForm.counted = true
        try await Task.sleep(for: .milliseconds(260))
        XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(window.frame))
        try await key("\r", 36)
        XCTAssertNil(editor.repeatEditor)
        XCTAssertEqual(editor.repetition, try PersonalTaskRepeat(.daily, interval: 1, count: 2))
        try await Task.sleep(for: .milliseconds(260))
        try await key(" ", 49)
        let changed = try XCTUnwrap(editor.repeatEditor)
        changed.frequency = .weekly
        try await key("\u{1b}", 53)
        XCTAssertNil(editor.repeatEditor)
        XCTAssertTrue(model.taskDateEditor === editor)
        XCTAssertEqual(editor.repetition?.frequency, .daily)
        try await Task.sleep(for: .milliseconds(260))
        try await key("\u{1b}", 53)
        for _ in 0..<50 where window.isVisible { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertFalse(window.isVisible)
        XCTAssertNil(model.taskDateEditor)
        XCTAssertEqual(model.selection, item.key)
        XCTAssertEqual(model.workspace?.state.records[item.key]?.payload, item.payload)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        // Escape should restore focus to the anchor, so Space opens a
        // new picker without a pointer event or a programmatic focus change.
        try await Task.sleep(for: .milliseconds(150))
        let space = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                   timestamp: ProcessInfo.processInfo.systemUptime,
                                                   windowNumber: parent.windowNumber, context: nil,
                                                   characters: " ", charactersIgnoringModifiers: " ",
                                                   isARepeat: false, keyCode: 49))
        parent.sendEvent(space)
        for _ in 0..<40 where model.taskDateEditor == nil { try await Task.sleep(for: .milliseconds(15)) }
        let reopened = try XCTUnwrap(model.taskDateEditor)
        XCTAssertFalse(reopened === editor)
        XCTAssertEqual(reopened.draft.current.day.value, "2026-12-31")
        for _ in 0..<50 where popup() == nil { try await Task.sleep(for: .milliseconds(15)) }
        let second = try XCTUnwrap(popup())
        try await Task.sleep(for: .milliseconds(240))
        reopened.options()
        try await Task.sleep(for: .milliseconds(250))
        func send(_ text: String, _ code: UInt16) async throws {
            let press = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: second.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
            second.sendEvent(press)
            try await Task.sleep(for: .milliseconds(240))
        }
        try await send(" ", 49)
        XCTAssertEqual(reopened.adjustment?.kind, .shift)
        try await send("\u{1b}", 53)
        XCTAssertNil(reopened.adjustment)
        XCTAssertTrue(model.taskDateEditor === reopened && second.isVisible)
        try await send(" ", 49)
        XCTAssertEqual(reopened.adjustment?.kind, .shift)
        XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(second.frame))
        reopened.adjustment?.preset = nil
        reopened.adjustment?.amount = "0"
        try await Task.sleep(for: .milliseconds(90))
        try await send("\r", 36)
        XCTAssertEqual(reopened.adjustment?.amount, "0")
        XCTAssertTrue(second.firstResponder is NSTextView)
        try await send("\u{1b}", 53)
        XCTAssertNil(reopened.adjustment)
        XCTAssertEqual(reopened.draft.current.day.value, "2026-12-31")
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        reopened.chooseZone(recent: [], ru: false)
        try await Task.sleep(for: .milliseconds(210))
        let zones = try XCTUnwrap(reopened.zoneChoice)
        XCTAssertEqual(zones.selected, "")
        try await send("\u{f701}", 125)
        XCTAssertEqual(zones.selected, reopened.clock.zone.identifier)
        func zoneList(_ view: NSView) -> NSTableView? {
            if let table = view as? NSTableView { return table }
            for child in view.subviews { if let table = zoneList(child) { return table } }
            return nil
        }
        let table = try XCTUnwrap(second.contentView.flatMap(zoneList))
        XCTAssertEqual(table.numberOfRows, zones.rows.count)
        XCTAssertTrue(NSLocationInRange(1, table.rows(in: table.visibleRect)))
        XCTAssertEqual(table.selectedRow, 1)
        XCTAssertGreaterThan(table.rect(ofColumn: 0).width, 220)
        table.selectRowIndexes([2], byExtendingSelection: false)
        XCTAssertEqual(zones.selected, zones.rows[2].id)
        zones.step(zones.rows.count)
        for _ in 0..<40 where !NSLocationInRange(zones.rows.count - 1, table.rows(in: table.visibleRect)) {
            try await Task.sleep(for: .milliseconds(15))
        }
        XCTAssertEqual(zones.selected, zones.rows.last?.id)
        XCTAssertTrue(NSLocationInRange(zones.rows.count - 1, table.rows(in: table.visibleRect)))
        zones.query = "Europe/London"
        try await Task.sleep(for: .milliseconds(100))
        try await send("\r", 36)
        XCTAssertNil(reopened.zoneChoice)
        XCTAssertEqual(reopened.draft.zone, "Europe/London")
        XCTAssertTrue(model.taskDateEditor === reopened && second.isVisible)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        reopened.advanced = false
        reopened.editReminder(custom: true)
        let custom = try XCTUnwrap(reopened.reminderEditor)
        custom.value.weeks = true
        custom.value.advance = "13"
        try await Task.sleep(for: .milliseconds(260))
        try await send("\r", 36)
        XCTAssertNotNil(custom.error)
        XCTAssertTrue(second.firstResponder is NSTextView)
        XCTAssertEqual(reopened.draft.reminderCount, 0)
        try await send("\u{1b}", 53)
        XCTAssertNil(reopened.reminderEditor)
        XCTAssertTrue(model.taskDateEditor === reopened && second.isVisible)
        reopened.editReminder(custom: true)
        try await Task.sleep(for: .milliseconds(260))
        try await send("\r", 36)
        XCTAssertNil(reopened.reminderEditor)
        XCTAssertEqual(reopened.draft.reminderCount, 1)
        reopened.showReminders()
        try await Task.sleep(for: .milliseconds(240))
        reopened.beginSnooze()
        try await Task.sleep(for: .milliseconds(260))
        let entered = try XCTUnwrap(reopened.snooze)
        entered.fire = nil
        try await Task.sleep(for: .milliseconds(150))
        try await send("\r", 36)
        XCTAssertNotNil(entered.error)
        XCTAssertTrue(reopened.snooze === entered)
        try await send("\u{1b}", 53)
        XCTAssertNil(reopened.snooze)
        XCTAssertTrue(model.taskDateEditor === reopened && second.isVisible)
        XCTAssertEqual(reopened.selectedReminder?.alarm, .original)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.cancelTaskDate(reopened)
        XCTAssertEqual(model.workspace?.state.records[item.key]?.payload, item.payload)
        model.signOut()
        try await waitForIdle(model)
    }

    func testTaskAlertSnoozeSkipDismissAndClearAcrossRelaunch() async throws {
        let (root, initial, session) = try await populatedAccount(dates: true)
        let task = try XCTUnwrap(initial.visibleRows.first { $0.id == "R-bell" }?.record)
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2029-01-03T08:45:00Z"))
        let poster = TestTaskNotifications()
        let otherID = "taskovsky.personal-task.unknown"
        let staleID = "taskovsky.personal-task." + String(repeating: "a", count: 64)
        poster.history = [otherID, staleID]
        func launch() async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root), notifications: poster)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch()
        let alerts = model.taskAlarms
        await alerts.checkPermission()
        XCTAssertEqual(alerts.authorization, .notDetermined)
        XCTAssertEqual(poster.requests, 0)
        try await render(AccountTaskNotificationSettings(delivery: alerts).padding(12).frame(width: 400, alignment: .leading),
                         name: "alert-permission",
                         widths: [400], fittingHeight: 28...120)
        await alerts.checkPermission(request: true)
        XCTAssertEqual(poster.requests, 1)
        XCTAssertEqual(alerts.authorization, .authorized)
        await alerts.tick(at: now, zone: .gmt, background: true)
        let first = try XCTUnwrap(alerts.visible)
        XCTAssertEqual(first.key, task.key)
        XCTAssertEqual(first.rule.id, "today")
        XCTAssertEqual(alerts.alerts.count, 1)
        XCTAssertEqual(poster.history, [otherID, "taskovsky.personal-task." + first.id])
        XCTAssertEqual(poster.posts.count, 1)
        let notice = try XCTUnwrap(poster.posts.first)
        XCTAssertEqual(notice.title, "Taskovsky")
        XCTAssertFalse(notice.body.contains(try XCTUnwrap(task.title)))
        XCTAssertEqual(notice.metadata, ["source": "personal-task-v1"])
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        await alerts.tick(at: now, zone: .gmt, background: true)
        XCTAssertEqual(poster.posts.count, 1)
        try await render(AccountPanel(model: model, openLocal: {}), name: "alert-due", widths: [1140, 510, 400])
        try await render(AccountTaskAlertBanner(model: model, delivery: alerts).environment(\.locale, Locale(identifier: "ru_RU"))
                         .frame(width: 400), name: "alert-ru", widths: [400], fittingHeight: 42...160, dark: true)
        model.respond(to: first, alarm: .snoozed(now), now: now, zone: .gmt)
        XCTAssertEqual(alerts.visible, first)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let snooze = now.addingTimeInterval(600)
        model.respond(to: first, alarm: .snoozed(snooze), now: now, zone: .gmt)
        try await waitForIdle(model)
        XCTAssertNil(alerts.visible)
        XCTAssertEqual(poster.history, [otherID])
        model.syncNow()
        try await waitForIdle(model)
        let saved = try XCTUnwrap(model.workspace?.state.records[task.key])
        XCTAssertEqual(saved.version, task.version + 1)
        let rule = try XCTUnwrap(saved.payload["reminders"]?.array?[1])
        XCTAssertEqual(rule["snooze"]?["fireAt"], .string("2029-01-03T08:55:00Z"))
        let after = try await launch()
        let delivery = after.taskAlarms
        await delivery.tick(at: snooze.addingTimeInterval(-1), zone: .gmt, background: false)
        XCTAssertNil(delivery.visible)
        await delivery.tick(at: snooze, zone: .gmt, background: false)
        let second = try XCTUnwrap(delivery.visible)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(second.rule.alarm, .snoozed(snooze))
        XCTAssertEqual(poster.posts.count, 1)
        after.respond(to: first, alarm: .skipped, now: snooze, zone: .gmt)
        await delivery.dismiss(first)
        XCTAssertEqual(delivery.visible, second)
        XCTAssertTrue(after.workspace?.state.pending.isEmpty == true)
        after.respond(to: second, alarm: .skipped, now: snooze, zone: .gmt)
        try await waitForIdle(after)
        after.syncNow()
        try await waitForIdle(after)
        XCTAssertNil(delivery.visible)
        let skipped = try XCTUnwrap(after.workspace?.state.records[task.key])
        XCTAssertEqual(skipped.version, task.version + 2)
        var original = try XCTUnwrap(task.payload.object)
        var rules = try XCTUnwrap(original["reminders"]?.array)
        var picked = try XCTUnwrap(rules[1].object)
        picked["snooze"] = .object(["occurrence": try XCTUnwrap(rule["snooze"]?["occurrence"]), "fireAt": .null])
        rules[1] = .object(picked)
        original["reminders"] = .array(rules)
        XCTAssertEqual(skipped.payload, .object(original))
        poster.access = .denied
        let next = now.addingTimeInterval(900)
        await delivery.tick(at: next, zone: .gmt, background: true)
        let third = try XCTUnwrap(delivery.visible)
        XCTAssertEqual(third.rule.id, "next")
        XCTAssertEqual(delivery.authorization, .denied)
        XCTAssertEqual(poster.requests, 1)
        XCTAssertEqual(poster.posts.count, 1)
        try await render(AccountTaskNotificationSettings(delivery: delivery).padding(12).frame(width: 400, alignment: .leading),
                         name: "alert-denied",
                         widths: [400], fittingHeight: 28...120, dark: true)
        let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 110),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: AccountTaskAlertBanner(model: after, delivery: delivery))
        panel.makeKeyAndOrderFront(nil)
        defer { panel.close() }
        try await Task.sleep(for: .milliseconds(150))
        panel.makeFirstResponder(nil)
        panel.selectPreviousKeyView(nil)
        try await Task.sleep(for: .milliseconds(90))
        let space = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                   timestamp: ProcessInfo.processInfo.systemUptime,
                                                   windowNumber: panel.windowNumber, context: nil,
                                                   characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
        panel.sendEvent(space)
        for _ in 0..<40 where delivery.visible != nil { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertNil(delivery.visible)
        await delivery.dismiss(third)
        XCTAssertNil(delivery.visible)
        XCTAssertTrue(after.workspace?.state.pending.isEmpty == true)
        let final = try await launch()
        let last = final.taskAlarms
        await last.tick(at: next, zone: .gmt, background: true)
        XCTAssertNil(last.visible)
        XCTAssertEqual(final.workspace?.state.records[task.key]?.version, skipped.version)
        poster.access = .authorized
        poster.fail = true
        let finalDate = next.addingTimeInterval(3600)
        await last.tick(at: finalDate, zone: .gmt, background: true)
        let fourth = try XCTUnwrap(last.visible)
        XCTAssertEqual(fourth.rule.id, "last")
        XCTAssertTrue(last.systemFailed)
        XCTAssertEqual(poster.attempts, 2)
        await last.tick(at: finalDate, zone: .gmt, background: true)
        XCTAssertEqual(poster.attempts, 2)
        final.selection = task.key
        final.chooseTaskDate(skipped)
        final.saveTaskDate(try XCTUnwrap(final.taskDateEditor), clear: true)
        try await waitForIdle(final)
        XCTAssertNil(last.visible)
        final.respond(to: fourth, alarm: .skipped, now: finalDate, zone: .gmt)
        final.syncNow()
        try await waitForIdle(final)
        let cleared = try XCTUnwrap(final.workspace?.state.records[task.key])
        XCTAssertEqual(cleared.version, task.version + 3)
        original["schedule"] = .null
        original["reminders"] = .array([])
        XCTAssertEqual(cleared.payload, .object(original))
        await last.tick(at: finalDate.addingTimeInterval(3600), zone: .gmt, background: true)
        XCTAssertNil(last.visible)
        for (key, source) in session.state.records where key != task.key {
            XCTAssertEqual(final.workspace?.state.records[key]?.payload, source.payload)
        }
        final.signOut()
        try await waitForIdle(final)
        XCTAssertNil(final.workspace)
        XCTAssertTrue(last.alerts.isEmpty)
    }

    func testTaskReminderCivilTimedSnoozeSkipRestoreAndReopen() async throws {
        let (root, first, session) = try await populatedAccount(dates: true)
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-03-05T07:05:04Z"))
        let ny = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let spring = try XCTUnwrap(first.visibleRows.first { $0.id == "R-spring" }?.record)
        let night = try XCTUnwrap(first.visibleRows.first { $0.id == "R-night" }?.record)
        let sibling = try XCTUnwrap(spring.payload["reminders"]?.array?.first)

        func open(_ model: MacAccount, _ task: AccountRecord) throws -> AccountTaskDateEditor {
            let item = try XCTUnwrap(model.workspace?.state.records[task.key])
            model.selection = item.key
            model.chooseTaskDate(item, now: now, zone: ny)
            return try XCTUnwrap(model.taskDateEditor, model.status)
        }
        func save(_ model: MacAccount, _ editor: AccountTaskDateEditor) async throws -> AccountRecord {
            let task = editor.task
            model.saveTaskDate(editor)
            try await waitForIdle(model)
            XCTAssertNil(model.taskDateEditor, editor.error ?? model.status)
            model.syncNow()
            try await waitForIdle(model)
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true, model.status)
            let result = try XCTUnwrap(model.workspace?.state.records[task.key])
            XCTAssertEqual(result.version, task.version + 1)
            var wanted = try XCTUnwrap(task.payload.object)
            wanted["reminders"] = result.payload["reminders"]
            XCTAssertEqual(try result.payload.encoded(), try WireValue.object(wanted).encoded())
            if task.key == spring.key { XCTAssertEqual(result.payload["reminders"]?.array?.first, sibling) }
            return result
        }
        func capture(_ model: MacAccount, _ editor: AccountTaskDateEditor, _ label: String,
                     dark: Bool = false, ru: Bool = false) async throws {
            let panel = AccountTaskDatePanel(model: model, editor: editor)
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            try await render(panel, name: "reminder-" + label, widths: [336], fittingHeight: 116...540, dark: dark)
        }
        func launch() async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root))
            model.restore()
            try await waitForIdle(model)
            return model
        }

        let editor = try open(first, spring)
        editor.editReminder(custom: true)
        let custom = try XCTUnwrap(editor.reminderEditor)
        custom.value.weeks = true
        custom.value.advance = "13"
        custom.value.time = "09:30"
        XCTAssertNil(custom.preview(ru: false, explicitZone: ny.identifier))
        XCTAssertThrowsError(try editor.saveReminder(custom)) { error in
            custom.error = TaskDateText.reminderError(error, ru: false)
        }
        XCTAssertEqual(custom.error, "Choose between 0 and 12 weeks.")
        try await capture(first, editor, "invalid")
        custom.value.advance = "1"
        custom.error = nil
        XCTAssertEqual(custom.preview(ru: false, explicitZone: ny.identifier), "Remind at 3/8/2027 9:30 AM · America/New_York")
        try await capture(first, editor, "civil")
        try editor.saveReminder(custom)
        let id = try XCTUnwrap(editor.selectedRule)
        XCTAssertTrue(first.workspace?.state.pending.isEmpty == true)
        let original = try await save(first, editor)
        XCTAssertEqual(original.payload["reminders"]?.array?.last, .object([
            "id": .string(id), "anchor": .string("start"), "offsetMinutes": .integer(-9450)
        ]))
        let edit = try open(first, spring)
        edit.showReminders()
        edit.selectedRule = id
        edit.editReminder(try XCTUnwrap(edit.selectedReminder))
        let revise = try XCTUnwrap(edit.reminderEditor)
        XCTAssertEqual(revise.value.advance, "1")
        XCTAssertTrue(revise.value.weeks)
        XCTAssertEqual(revise.value.time, "09:30")
        revise.value.time = "11:45"
        XCTAssertEqual(revise.preview(ru: false, explicitZone: ny.identifier), "Remind at 3/8/2027 11:45 AM · America/New_York")
        edit.reminderEditor = nil
        XCTAssertEqual(edit.selectedReminder?.minutes, -9450)
        edit.beginSnooze(now: now)
        let cancelled = try XCTUnwrap(edit.snooze)
        cancelled.fire = nil
        XCTAssertThrowsError(try edit.saveSnooze(cancelled))
        edit.snooze = nil
        XCTAssertEqual(edit.selectedReminder?.alarm, .original)
        edit.beginSnooze(now: now)
        XCTAssertThrowsError(try edit.saveSnooze(cancelled))
        let snooze = try XCTUnwrap(edit.snooze)
        XCTAssertEqual(snooze.initial, now.addingTimeInterval(600))
        try await capture(first, edit, "snooze", dark: true, ru: true)
        try edit.saveSnooze(snooze)
        try await capture(first, edit, "snoozed")
        let delayed = try await save(first, edit)
        let fingerprint = "93ff78cef51b1bb817933a2db1bbea043815842e956dda3ec3a3d9eb5503c3b0"
        XCTAssertEqual(delayed.payload["reminders"]?.array?.last?["snooze"], .object([
            "occurrence": .string(fingerprint), "fireAt": .string("2027-03-05T07:15:04Z")
        ]))
        let next = try await launch()
        let skip = try open(next, spring)
        skip.showReminders()
        skip.selectedRule = id
        skip.beginSnooze(now: now.addingTimeInterval(3600))
        XCTAssertEqual(skip.snooze?.fire, snooze.initial)
        skip.snooze = nil
        try skip.changeAlarm(.skipped, on: XCTUnwrap(skip.selectedReminder))
        try await capture(next, skip, "skip", dark: true, ru: true)
        let skipped = try await save(next, skip)
        XCTAssertEqual(skipped.payload["reminders"]?.array?.last?["snooze"], .object([
            "occurrence": .string(fingerprint), "fireAt": .null
        ]))
        let restore = try open(next, spring)
        restore.showReminders()
        restore.selectedRule = id
        XCTAssertEqual(restore.selectedReminder?.alarm, .skipped)
        try restore.changeAlarm(.original, on: XCTUnwrap(restore.selectedReminder))
        let reset = try await save(next, restore)
        XCTAssertEqual(reset.payload, original.payload)
        let remove = try open(next, spring)
        remove.showReminders()
        remove.selectedRule = id
        remove.removeReminder(try XCTUnwrap(remove.selectedReminder))
        let one = try await save(next, remove)
        XCTAssertEqual(one.payload, spring.payload)
        let replace = try open(next, spring)
        replace.editReminder(custom: true)
        let sameDay = try XCTUnwrap(replace.reminderEditor)
        sameDay.value.time = "10:15"
        try replace.saveReminder(sameDay)
        XCTAssertNotEqual(replace.selectedRule, id)
        let changed = try await save(next, replace)
        XCTAssertEqual(changed.payload["reminders"]?.array?.last?["offsetMinutes"], .integer(615))

        let timed = try open(next, night)
        timed.editReminder(custom: true)
        let before = try XCTUnwrap(timed.reminderEditor)
        before.value.amount = "30"
        XCTAssertEqual(before.preview(ru: false, explicitZone: nil), "Remind at 11/29/2026 11:00 PM")
        try await capture(next, timed, "night")
        try timed.saveReminder(before)
        let earlier = try XCTUnwrap(timed.selectedReminder)
        try timed.changeAlarm(.snoozed(now.addingTimeInterval(600)), on: earlier)
        try await capture(next, timed, "summary", dark: true, ru: true)
        try timed.changeAlarm(.original, on: XCTUnwrap(timed.selectedReminder))
        timed.editReminder(custom: true)
        let later = try XCTUnwrap(timed.reminderEditor)
        later.value.amount = "30"
        XCTAssertThrowsError(try timed.saveReminder(later))
        later.value.anchor = .due
        later.value.amount = "90"
        later.value.after = true
        XCTAssertEqual(later.preview(ru: false, explicitZone: nil), "Remind at 11/30/2026 2:15 AM")
        try await capture(next, timed, "after", dark: true, ru: true)
        try timed.saveReminder(later)
        try timed.changeAlarm(.skipped, on: earlier)
        let pair = try await save(next, timed)
        let moved = try open(next, night)
        moved.editReminder(try XCTUnwrap(moved.draft.rules.first))
        let form = try XCTUnwrap(moved.reminderEditor)
        form.value.anchor = .due
        try moved.saveReminder(form)
        XCTAssertEqual(moved.selectedRule, earlier.id)
        let updated = try await save(next, moved)
        XCTAssertEqual(updated.payload["reminders"]?.array?.last, pair.payload["reminders"]?.array?.last)
        XCTAssertEqual(updated.payload["reminders"]?.array?.first, .object([
            "id": .string(earlier.id), "anchor": .string("due"), "offsetMinutes": .integer(-30)
        ]))
        let final = try await launch()
        XCTAssertEqual(final.workspace?.state.records[night.key]?.payload, updated.payload)
        XCTAssertEqual(final.workspace?.state.records[spring.key]?.payload, changed.payload)
        for (key, source) in session.state.records where key != night.key && key != spring.key {
            XCTAssertEqual(final.workspace?.state.records[key]?.payload, source.payload)
        }
        final.signOut()
        try await waitForIdle(final)
        XCTAssertNil(final.workspace)
    }

    func testFuturePreviewPersistsFilterAndOnlyCurrentTaskRingsThroughDST() async throws {
        let (root, initial, session) = try await populatedAccount(future: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let poster = TestTaskNotifications()
        let service = SearchReplayTransport(origin: session.profile.origin)
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let clock = AccountClock(zone: zone)
        let day = try XCTUnwrap(AccountDay("2027-03-10"))
        let saturday = try XCTUnwrap(AccountDay("2027-03-13"))
        let sunday = try XCTUnwrap(AccountDay("2027-03-14"))
        func date(_ stamp: String) throws -> Date { try XCTUnwrap(ISO8601DateFormatter().date(from: stamp)) }
        let now = try date("2027-03-10T15:00:00Z")
        let first = try date("2027-03-13T13:45:00Z"), second = try date("2027-03-14T12:45:00Z")
        func launch() async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in service }
            let model = MacAccount(client: client, notifications: poster)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch()
        model.showCalendarFuture(true)
        XCTAssertFalse(try XCTUnwrap(model.navigation).showFuture)
        model.showCalendar(on: day)
        func week(_ model: MacAccount) throws -> AccountWeek {
            let nav = try XCTUnwrap(model.navigation)
            XCTAssertTrue(nav.inCalendar)
            return AccountWeek(try XCTUnwrap(model.workspace), containing: try XCTUnwrap(nav.calendarDay),
                               clock: clock, showFuture: nav.showFuture)
        }
        func show(_ model: MacAccount, _ name: String) async throws {
            let nav = try XCTUnwrap(model.navigation)
            try await render(AccountWeekView(workspace: XCTUnwrap(model.workspace),
                                             date: XCTUnwrap(nav.calendarDay), clock: clock, now: now,
                                             timeline: nav.timeline, setTimeline: { model.showCalendar(timeline: $0) },
                                             drill: { model.showCalendar(on: $0, timeline: $1) },
                                             selected: model.calendarTask?.key, openTask: model.openCalendarTask,
                                             showFuture: nav.showFuture, setFuture: model.showCalendarFuture,
                                             select: { model.showCalendar(on: $0) }),
                             name: "future-" + name, widths: [1140, 510, 400])
        }
        let hidden = try week(model)
        XCTAssertEqual(hidden.spans.map(\.entry.record.title), ["Inspect the pier"])
        XCTAssertTrue(hidden.timed[sunday, default: []].isEmpty)
        try await show(model, "hidden")
        model.showCalendarFuture(true)
        let shown = try week(model)
        XCTAssertEqual(shown.spans.compactMap(\.entry.preview?.index), [1, 2])
        let preview = try XCTUnwrap(shown.spans.dropFirst().first?.entry)
        let info = try XCTUnwrap(preview.preview)
        XCTAssertEqual(info.series.id, "P-pier")
        XCTAssertEqual(preview.schedule.start.day.value, "2027-03-11")
        XCTAssertEqual(TaskDateText.caption(preview.record, ru: false, today: day), "Tomorrow · Mar 11")
        XCTAssertFalse(model.canComplete(preview.record))
        XCTAssertFalse(session.canEditTitle(preview.record))
        try await show(model, "shown")
        try await render(AccountFutureDetail(entry: preview, preview: info, today: day, close: {}),
                         name: "future-preview", widths: [322], fittingHeight: 180...370)
        try await render(AccountFutureDetail(entry: preview, preview: info, today: day, close: {})
            .environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "future-preview-ru", widths: [322], fittingHeight: 180...370, dark: true)
        func exercisePreview() async throws {
            let frame = try XCTUnwrap(NSScreen.main).visibleFrame
            let parent = NSWindow(contentRect: NSRect(x: frame.maxX - 295, y: frame.minY + 10, width: 280, height: 66),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            parent.isReleasedWhenClosed = false
            parent.contentView = NSHostingView(rootView:
                AccountFutureBlock(entry: preview, preview: info, today: day,
                                   content: Text("Inspect the pier").frame(width: 175, height: 24)).padding(12))
            parent.makeKeyAndOrderFront(nil)
            defer { parent.close() }
            try await Task.sleep(for: .milliseconds(130))
            let visible = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
            func popover() -> NSWindow? {
                NSApp.windows.first { $0.isVisible && !visible.contains(ObjectIdentifier($0)) &&
                    $0.frame.width >= 320 && $0.frame.height >= 160 }
            }
            func send(_ window: NSWindow, _ text: String, _ code: UInt16) async throws {
                let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
                window.sendEvent(key)
                try await Task.sleep(for: .milliseconds(250))
            }
            for _ in 0..<2 {
                try await send(parent, " ", 49)
                for _ in 0..<50 where popover() == nil { try await Task.sleep(for: .milliseconds(15)) }
                let window = try XCTUnwrap(popover())
                XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(window.frame))
                try await send(window, "\u{1b}", 53)
                for _ in 0..<50 where window.isVisible { try await Task.sleep(for: .milliseconds(15)) }
                XCTAssertFalse(window.isVisible, "\(window.frame) \(type(of: window))")
                try await Task.sleep(for: .milliseconds(120))
                XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
            }
        }
        try await exercisePreview()
        let current = try XCTUnwrap(shown.timed[saturday]?.first)
        let next = try XCTUnwrap(shown.timed[sunday]?.first)
        XCTAssertEqual(current.record.occurrence?.index, 0)
        XCTAssertNil(current.preview)
        XCTAssertEqual(next.preview?.index, 1)
        XCTAssertEqual(next.preview?.series.id, "P-gate")
        XCTAssertEqual(current.schedule.start.second, 32400)
        XCTAssertEqual(next.schedule.start.second, 32400)
        XCTAssertFalse(model.canComplete(next.record))
        model.showCalendarFuture(false)
        XCTAssertTrue(try week(model).timed[sunday, default: []].isEmpty)
        model.showCalendarFuture(true)
        let restored = try await launch()
        XCTAssertTrue(try XCTUnwrap(restored.navigation).showFuture)
        XCTAssertEqual(try week(restored).timed[sunday]?.first?.id, next.id)
        let before = try XCTUnwrap(restored.workspace)
        XCTAssertTrue(before.state.pending.isEmpty)
        XCTAssertEqual(before.state.records.count, session.state.records.count)
        XCTAssertNil(before.state.records[next.id])
        XCTAssertNil(before.state.records[preview.id])
        let plan = PersonalTaskAlert.plan(before.state, zone: zone).filter(\.repeats)
        XCTAssertEqual(plan.map(\.key), [current.id])
        XCTAssertEqual(plan.map(\.fire), [first])
        let alerts = restored.taskAlarms
        await alerts.checkPermission(request: true)
        await alerts.tick(at: first.addingTimeInterval(-1), zone: zone, background: true)
        XCTAssertNil(alerts.visible)
        await alerts.tick(at: first, zone: zone, background: true)
        let fired = try XCTUnwrap(alerts.visible)
        XCTAssertEqual(fired.key, current.id)
        XCTAssertTrue(fired.repeats)
        XCTAssertEqual(poster.posts.count, 1)
        XCTAssertThrowsError(try fired.change(.snoozed(second), in: before, zone: zone, now: first))
        try await render(AccountTaskAlertBanner(model: restored, delivery: alerts).frame(width: 400),
                         name: "future-alarm", widths: [400], fittingHeight: 38...120)
        restored.navigate(to: before.inbox)
        restored.toggleCompletion(current.record)
        try await waitForIdle(restored)
        let advanced = try XCTUnwrap(restored.workspace)
        XCTAssertNil(alerts.visible)
        XCTAssertTrue(advanced.state.records[current.id]?.isCompleted == true)
        XCTAssertNil(advanced.state.records[next.id])
        XCTAssertEqual(advanced.state.pending, [try XCTUnwrap(next.preview?.series)])
        let newPlan = PersonalTaskAlert.plan(advanced.state, zone: zone).filter(\.repeats)
        XCTAssertEqual(newPlan.map(\.key), [next.id])
        XCTAssertEqual(newPlan.map(\.fire), [second])
        XCTAssertEqual(second.timeIntervalSince(first), 23 * 3600)
        restored.showCalendar(on: sunday)
        let displayed = try week(restored)
        XCTAssertTrue(displayed.timed[saturday, default: []].isEmpty)
        XCTAssertEqual(displayed.timed[sunday]?.first?.id, next.id)
        XCTAssertNil(displayed.timed[sunday]?.first?.preview)
        XCTAssertEqual(displayed.timed[sunday]?.first?.record.occurrence?.index, 1)
        try await show(restored, "advanced")
        // Rendering can outlast the 350 ms debounce. Finish any offline
        // request before asking for a manual sync, which ignores overlap.
        try await waitForIdle(restored)
        XCTAssertEqual(restored.workspace?.state.pending, advanced.state.pending)
        await service.connect(dropping: false)
        restored.syncNow()
        try await waitForIdle(restored)
        XCTAssertTrue(restored.workspace?.state.pending.isEmpty == true, restored.status)
        let online = try await launch()
        let saved = try XCTUnwrap(online.workspace)
        XCTAssertTrue(saved.state.pending.isEmpty)
        XCTAssertEqual(saved.state.drafts, 0)
        XCTAssertEqual(saved.state.records.count, session.state.records.count + 1)
        XCTAssertNil(saved.state.records[next.id])
        XCTAssertNil(saved.state.records[preview.id])
        XCTAssertEqual(try week(online).timed[sunday]?.first?.record.occurrence?.index, 1)
        await online.taskAlarms.checkPermission()
        await online.taskAlarms.tick(at: second, zone: zone, background: true)
        XCTAssertEqual(online.taskAlarms.visible?.key, next.id)
        await online.taskAlarms.tick(at: second, zone: zone, background: true)
        XCTAssertEqual(poster.posts.count, 2)
        online.showCalendarFuture(false)
        let final = try await launch()
        XCTAssertFalse(try XCTUnwrap(final.navigation).showFuture)
        XCTAssertEqual(try week(final).timed[sunday]?.first?.id, next.id)
        final.signOut()
        try await waitForIdle(final)
        signedOut = true
    }

    func testLinkedRepeatStartsOfflineReplaysAndClosesOriginalTask() async throws {
        let (root, initial, session) = try await populatedAccount(linked: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let service = SearchReplayTransport(origin: session.profile.origin)
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-25T13:00:00Z"))
        let daily = try PersonalTaskRepeat(.daily, interval: 1, count: 2)
        func launch() async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in service })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let pump = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "L-pump" })
        let model = try await launch()
        model.selection = pump.key
        func open() throws -> AccountTaskDateEditor {
            model.chooseTaskDate(pump, now: now, zone: .gmt)
            return try XCTUnwrap(model.taskDateEditor, model.status)
        }
        func stage(_ edit: AccountTaskDateEditor) throws {
            edit.chooseRepeat()
            let form = try XCTUnwrap(edit.repeatEditor)
            form.frequency = .daily
            form.counted = true
            form.count = "2"
            form.apply { edit.applyRepeat($0, from: form) }
            XCTAssertNil(edit.repeatEditor)
            XCTAssertEqual(edit.repetition, daily)
            XCTAssertTrue(edit.returnToRepeat)
        }
        func verify(_ owner: AccountWorkspace, _ day: String, completed: Bool = false,
                    file: StaticString = #filePath, line: UInt = #line) throws {
            for item in session.state.records.values where item.key != pump.key {
                let current = try XCTUnwrap(owner.state.records[item.key], file: file, line: line)
                XCTAssertEqual(current.version, item.version, file: file, line: line)
                XCTAssertEqual(try current.payload.encoded(), try item.payload.encoded(), item.key.id, file: file, line: line)
            }
            let original = try XCTUnwrap(owner.state.records[pump.key])
            var expected = try XCTUnwrap(pump.payload.object)
            var schedule = try XCTUnwrap(expected["schedule"]?.object)
            schedule["start"] = .string(day)
            expected["schedule"] = .object(schedule)
            if completed {
                XCTAssertNotNil(original.payload["completedAt"]?.string, file: file, line: line)
                expected["status"] = .string("completed")
                expected["completedAt"] = original.payload["completedAt"]
            }
            XCTAssertEqual(try original.payload.encoded(), try WireValue.object(expected).encoded(), file: file, line: line)
        }
        let discarded = try open()
        try stage(discarded)
        model.cancelTaskDate(discarded)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        let edit = try open()
        XCTAssertNil(edit.repetition)
        try stage(edit)
        try await render(AccountTaskDatePanel(model: model, editor: edit), name: "linked-dates",
                         widths: [336], fittingHeight: 340...540)
        model.saveTaskDate(edit)
        try await waitForIdle(model)
        XCTAssertNil(model.taskDateEditor, edit.error ?? model.status)
        let saved = try XCTUnwrap(model.workspace)
        let first = try XCTUnwrap(saved.inboxTasks.first { $0.key == pump.key })
        let occurrence = try XCTUnwrap(first.occurrence)
        XCTAssertTrue(occurrence.linked)
        XCTAssertEqual(occurrence.number, 1)
        XCTAssertEqual(occurrence.rule, daily)
        XCTAssertEqual(saved.state.pending, [pump.key])
        XCTAssertFalse(saved.canEditTitle(first))
        XCTAssertEqual(saved.state.records.count, session.state.records.count + 1)
        try verify(saved, "2026-11-26")
        model.chooseTaskDate(pump, now: now, zone: .gmt)
        XCTAssertNil(model.taskDateEditor)
        func detail(_ model: MacAccount, _ name: String) async throws {
            model.selection = pump.key
            let presentation = AccountDetailPresentation()
            try await render(AccountPanel(model: model, presentation: presentation, openLocal: {}),
                             name: "linked-" + name, widths: [1140, 400]) { view, _ in
                presentation.show()
                try await Task.sleep(for: .milliseconds(90))
                view.layoutSubtreeIfNeeded()
                XCTAssertFalse(presentation.hidden)
                XCTAssertEqual(model.selection, pump.key)
            }
        }
        try await detail(model, "first")
        model.toggleCompletion(first)
        try await waitForIdle(model)
        let after = try XCTUnwrap(model.workspace)
        XCTAssertEqual(after.state.pending, [pump.key, occurrence.series])
        let second = try XCTUnwrap(after.inboxTasks.first { $0.key == pump.key })
        XCTAssertEqual(second.occurrence?.number, 2)
        XCTAssertEqual(second.occurrence?.remaining, 1)
        XCTAssertEqual(model.selection, pump.key)
        let id = PersonalTaskRepeat.id(session.profile.account, occurrence.series.id, 0)
        let history = try XCTUnwrap(after.state.records.values.first { $0.key.id == id })
        XCTAssertTrue(history.isCompleted)
        XCTAssertEqual(history.payload["schedule"], pump.payload["schedule"])
        XCTAssertEqual(history.content, pump.content)
        try verify(after, "2026-11-27")
        // A real restart discards this process's delayed sync. Drain it
        // offline before reconnecting the shared transport in the new model.
        model.syncNow()
        try await waitForIdle(model)
        let offlineWrites = await service.changes
        XCTAssertTrue(offlineWrites.isEmpty)
        XCTAssertEqual(model.workspace?.state.pending, [pump.key, occurrence.series])
        let restored = try await launch()
        try verify(XCTUnwrap(restored.workspace), "2026-11-27")
        await service.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        XCTAssertEqual(restored.workspace?.state.pending, [pump.key, occurrence.series])
        await service.connect(dropping: false)
        let online = try await launch()
        online.syncNow()
        try await waitForIdle(online)
        let synced = try XCTUnwrap(online.workspace)
        XCTAssertTrue(synced.state.pending.isEmpty, online.status)
        XCTAssertEqual(synced.state.drafts, 0)
        XCTAssertEqual(synced.state.records[pump.key]?.version, 3)
        XCTAssertEqual(synced.state.records[occurrence.series]?.version, 2)
        let writes = await service.changes
        let replies = await service.replies
        XCTAssertEqual(writes.count, 3)
        XCTAssertEqual(writes.first, writes.dropFirst().first)
        XCTAssertEqual(replies.first?["results"], replies.dropFirst().first?["results"])
        let changes = try writes.map { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array?.first) }
        XCTAssertEqual(changes.map { $0["operation"]?.string }, ["startTaskRepeat", "startTaskRepeat", "completeOccurrence"])
        XCTAssertEqual(changes.last?["baseVersion"], .string("1"))
        try verify(synced, "2026-11-27")
        try await detail(online, "second")
        let last = try XCTUnwrap(synced.inboxTasks.first { $0.key == pump.key })
        online.toggleCompletion(last)
        try await waitForIdle(online)
        let pending = try XCTUnwrap(online.workspace)
        XCTAssertTrue(pending.state.records[pump.key]?.isCompleted == true)
        XCTAssertEqual(pending.state.pending, [occurrence.series])
        XCTAssertEqual(pending.state.records.count, session.state.records.count + 2)
        online.syncNow()
        try await waitForIdle(online)
        let final = try await launch()
        let ended = try XCTUnwrap(final.workspace)
        XCTAssertTrue(ended.state.pending.isEmpty, final.status)
        XCTAssertEqual(ended.state.drafts, 0)
        XCTAssertEqual(ended.state.records[pump.key]?.version, 4)
        XCTAssertEqual(ended.state.records[occurrence.series]?.version, 3)
        XCTAssertEqual(ended.state.records[occurrence.series]?.payload["finished"], .bool(true))
        XCTAssertNil(ended.state.records[occurrence.series]?.payload["linkedTaskId"])
        XCTAssertEqual(ended.state.records[history.key]?.payload, history.payload)
        XCTAssertEqual(ended.state.records.count, session.state.records.count + 2)
        XCTAssertFalse(ended.inboxTasks.contains { $0.key == pump.key })
        try verify(ended, "2026-11-27", completed: true)
        try await render(AccountPanel(model: final, openLocal: {}), name: "linked-terminal", widths: [1140, 510])
        final.signOut()
        try await waitForIdle(final)
        signedOut = true
    }

    func testRepeatEndingPreviewCancelCountAndDateAcrossOfflineRecovery() async throws {
        let (root, initial, session) = try await populatedAccount(ending: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        // Each launch owns its connection. A debounced sync in an earlier
        // window must stay offline when the relaunched client reconnects.
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let original = SearchReplayTransport(origin: session.profile.origin)
        let model = try await launch(original)
        let today = try XCTUnwrap(AccountDay("2026-11-29"))
        let tomorrow = try XCTUnwrap(today.adding(days: 1))
        let title = "Check harbor tide twice"
        let editor = AccountCaptureEditor()
        editor.today = { today }
        let panel = HStack(spacing: 8) {
            AccountCaptureField(model: model, editor: editor)
            CaptureDateButton(editor: editor, day: nil, firstWeekday: session.firstWeekday)
        }.padding(8).environment(\.locale, Locale(identifier: "en_US"))
        let view = NSHostingView(rootView: panel)
        let parent = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 510, height: 600),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.contentView = view
        parent.center()
        parent.makeKeyAndOrderFront(nil)
        defer { parent.close() }
        func sheet(_ owner: NSWindow) async throws -> NSWindow {
            for _ in 0..<80 where owner.attachedSheet == nil { try await Task.sleep(for: .milliseconds(15)) }
            try await Task.sleep(for: .milliseconds(270))
            return try XCTUnwrap(owner.attachedSheet)
        }
        func key(_ window: NSWindow, _ text: String = "\r", _ code: UInt16 = 36) async throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(310))
        }
        func click(_ window: NSWindow, _ x: CGFloat, _ y: CGFloat) async throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: y), modifierFlags: [],
                                                            timestamp: ProcessInfo.processInfo.systemUptime,
                                                            windowNumber: window.windowNumber, context: nil, eventNumber: 1,
                                                            clickCount: 1, pressure: 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(type == .leftMouseDown ? 50 : 330))
            }
        }
        func capture(_ window: NSWindow, _ name: String) throws {
            guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
            let host = try XCTUnwrap(window.contentView)
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            let bytes = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try bytes.write(to: URL(filePath: path).appending(path: "ending-" + name + ".png"), options: .withoutOverwriting)
        }
        try await Task.sleep(for: .milliseconds(180))
        let field = try XCTUnwrap(editableFields(in: view).first)
        XCTAssertTrue(parent.makeFirstResponder(field))
        let input = try XCTUnwrap(field.currentEditor() as? NSTextView)
        input.insertText(title, replacementRange: input.selectedRange())
        XCTAssertTrue(editor.openDate())
        let owner = try await sheet(parent)
        let staged = try XCTUnwrap(editor.stagedDate)
        XCTAssertEqual(staged.day, today)
        XCTAssertEqual(staged.days.compactMap { $0 }.count, 42)
        XCTAssertEqual(staged.previews, [])
        try capture(owner, "picker")
        try await click(owner, 62, 59)
        let cadence = try XCTUnwrap(staged.form)
        cadence.frequency = .daily
        let frequencySheet = try await sheet(owner)
        try await key(frequencySheet)
        XCTAssertNil(staged.form)
        XCTAssertEqual(staged.rule, try PersonalTaskRepeat(.daily, interval: 1, count: nil))
        let preview = staged.previews
        XCTAssertTrue(preview.contains(tomorrow))
        XCTAssertFalse(preview.contains(today))
        XCTAssertGreaterThan(preview.count, 1)
        try capture(owner, "daily")
        let visible = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        func popup() async throws -> NSWindow {
            func current() -> NSWindow? {
                NSApp.windows.first { $0.isVisible && !$0.isSheet && !visible.contains(ObjectIdentifier($0))
                    && $0.frame.width >= 270 && $0.frame.width < owner.frame.width }
            }
            for _ in 0..<70 where current() == nil { try await Task.sleep(for: .milliseconds(15)) }
            return try XCTUnwrap(current())
        }
        try await click(owner, 65, 59)
        let ending = try XCTUnwrap(staged.ending)
        let controls = try await popup()
        XCTAssertEqual(ending.choice, .never)
        ending.choice = .count
        ending.number = "0"
        try await Task.sleep(for: .milliseconds(200))
        try await key(controls)
        XCTAssertTrue(ending.invalid)
        XCTAssertTrue(staged.ending === ending)
        let text = try XCTUnwrap(controls.firstResponder as? NSTextView)
        XCTAssertEqual(text.selectedRange(), NSRange(location: 0, length: 1))
        try capture(controls, "invalid")
        text.insertText("2", replacementRange: text.selectedRange())
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertEqual(ending.number, "2")
        XCTAssertFalse(ending.invalid)
        text.insertText("10001", replacementRange: NSRange(location: 0, length: 1))
        try await key(controls)
        XCTAssertTrue(ending.invalid)
        XCTAssertEqual(text.selectedRange(), NSRange(location: 0, length: 5))
        ending.choice = .date
        XCTAssertFalse(ending.invalid)
        ending.date = "2026-11-28"
        try await Task.sleep(for: .milliseconds(190))
        try await key(controls)
        XCTAssertTrue(ending.invalid)
        try capture(controls, "earlier")
        try await key(controls, "\u{1b}", 53)
        XCTAssertNil(staged.ending)
        XCTAssertEqual(staged.previews, preview)
        XCTAssertNil(staged.rule?.count)
        XCTAssertNil(staged.rule?.until)
        try await key(owner, " ", 49)
        let second = try XCTUnwrap(staged.ending)
        second.choice = .count
        second.number = "2"
        let again = try await popup()
        try await Task.sleep(for: .milliseconds(210))
        XCTAssertLessThan(again.frame.height, 112)
        try capture(again, "count")
        try await key(again)
        XCTAssertEqual(staged.rule?.count, 2)
        XCTAssertEqual(staged.previews, [tomorrow])
        XCTAssertNil(model.capture.repetition)
        XCTAssertEqual(model.workspace?.state.records.count, session.state.records.count)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        try capture(owner, "limited")
        try await render(AccountCaptureDateView(draft: staged, ru: true, today: today)
            .environment(\.locale, Locale(identifier: "ru_RU")), name: "ending-ru",
            widths: [300], fittingHeight: 250...365, dark: true)
        try await click(owner, owner.frame.width - 48, 23)
        XCTAssertFalse(editor.showingDate)
        XCTAssertEqual(model.capture.repetition?.count, 2)
        XCTAssertEqual(model.capture.day, today)
        XCTAssertTrue(parent.firstResponder === input)
        XCTAssertTrue(editor.control(field, textView: input, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        try await waitForIdle(model)
        let counted = try XCTUnwrap(model.visibleRows.first { $0.record.title == title }?.record)
        XCTAssertEqual(counted.occurrence?.remaining, 2)
        XCTAssertEqual(counted.occurrence?.rule.count, 2)

        let weeklyTitle = "Weekly pilot check"
        model.capture = CaptureDraft(weeklyTitle).settingDay(today)
        model.capture.repetition = try PersonalTaskRepeat(.weekly, interval: 1, count: nil)
        XCTAssertTrue(editor.openDate())
        let weeklySheet = try await sheet(parent)
        let weekly = try XCTUnwrap(editor.stagedDate)
        try await click(weeklySheet, 62, 59)
        let end = try XCTUnwrap(weekly.ending)
        end.choice = .date
        end.date = "2026-12-06"
        let dateForm = try await popup()
        try await Task.sleep(for: .milliseconds(230))
        XCTAssertFalse(dateForm === weeklySheet)
        try capture(dateForm, "until")
        try await key(dateForm)
        let finalDay = try XCTUnwrap(today.adding(days: 7))
        XCTAssertEqual(weekly.rule?.until, finalDay)
        XCTAssertEqual(weekly.previews, [finalDay])
        weekly.choose(try XCTUnwrap(finalDay.adding(days: 1)))
        XCTAssertTrue(weekly.invalid)
        XCTAssertTrue(weekly.previews.isEmpty)
        try await Task.sleep(for: .milliseconds(175))
        try await click(weeklySheet, weeklySheet.frame.width - 46, 22)
        XCTAssertTrue(editor.showingDate)
        XCTAssertNil(model.capture.repetition?.until)
        weekly.choose(today)
        try await Task.sleep(for: .milliseconds(140))
        try await click(weeklySheet, weeklySheet.frame.width - 46, 22)
        XCTAssertFalse(editor.showingDate)
        XCTAssertEqual(model.capture.repetition?.until, finalDay)
        parent.orderOut(nil)
        model.add()
        try await waitForIdle(model)
        let pending = try XCTUnwrap(model.workspace)
        XCTAssertEqual(pending.state.records.count, session.state.records.count + 2)
        XCTAssertEqual(pending.state.pending.count, 2)
        let http = SearchReplayTransport(origin: session.profile.origin)
        let restarted = try await launch(http)
        let prepared = try XCTUnwrap(restarted.workspace)
        let first = try XCTUnwrap(prepared.inboxTasks.first { $0.title == weeklyTitle })
        let occurrence = try XCTUnwrap(first.occurrence)
        XCTAssertEqual(occurrence.rule.until, finalDay)
        XCTAssertEqual(occurrence.index, 0)
        XCTAssertEqual(prepared.state.records[occurrence.series]?.payload["cursorStart"], .string(today.value))
        await http.connect(dropping: false)
        restarted.syncNow()
        try await waitForIdle(restarted)
        XCTAssertTrue(restarted.workspace?.state.pending.isEmpty == true, restarted.status)
        await http.connect(dropping: true)
        restarted.toggleCompletion(first)
        try await waitForIdle(restarted)
        restarted.syncNow()
        try await waitForIdle(restarted)
        XCTAssertEqual(restarted.workspace?.state.pending, [occurrence.series])
        let offline = try XCTUnwrap(restarted.workspace)
        XCTAssertEqual(offline.state.records[occurrence.series]?.payload["cursorStart"], .string(finalDay.value))
        XCTAssertTrue(offline.state.records[first.key]?.isCompleted == true)
        let replay = SearchReplayTransport(origin: session.profile.origin)
        await replay.connect(dropping: false)
        let final = try await launch(replay)
        final.syncNow()
        try await waitForIdle(final)
        let originalReplies = await original.replies
        XCTAssertTrue(originalReplies.isEmpty)
        let firstWrites = await http.changes, retries = await replay.changes
        XCTAssertEqual(firstWrites.count, 2)
        XCTAssertEqual(retries.count, 1)
        let changes = firstWrites + retries
        XCTAssertEqual(changes.count, 3)
        let receipts = await http.replies, replayReceipts = await replay.replies
        XCTAssertEqual(receipts.count, 2)
        XCTAssertEqual(replayReceipts.count, 1)
        XCTAssertEqual(receipts.last?["results"], replayReceipts.first?["results"])
        XCTAssertEqual(Set(changes.suffix(2)).count, 1)
        let secondTask = try XCTUnwrap(final.workspace?.inboxTasks.first { $0.title == weeklyTitle })
        XCTAssertEqual(secondTask.occurrence?.index, 1)
        XCTAssertEqual(secondTask.payload["schedule"]?["start"], .string(finalDay.value))
        final.toggleCompletion(secondTask)
        try await waitForIdle(final)
        final.syncNow()
        try await waitForIdle(final)
        let done = try XCTUnwrap(final.workspace)
        XCTAssertTrue(done.state.pending.isEmpty)
        XCTAssertFalse(done.inboxTasks.contains { $0.title == weeklyTitle })
        XCTAssertEqual(done.state.records[occurrence.series]?.payload["finished"], .bool(true))
        XCTAssertEqual(done.state.records[occurrence.series]?.payload["cursorStart"], .null)
        XCTAssertEqual(done.state.records[occurrence.series]?.version, 3)
        XCTAssertEqual(done.state.records.values.filter { $0.title == weeklyTitle && $0.isCompleted }.count, 2)
        XCTAssertEqual(done.state.records.count, session.state.records.count + 4)
        XCTAssertEqual(done.inboxTasks.first { $0.title == title }?.occurrence?.remaining, 2)
        let item = try XCTUnwrap(done.inboxTasks.first { $0.key.id == "A-Inbox" })
        final.selection = item.key
        final.chooseTaskDate(item, now: today.utcMidnight, zone: .gmt)
        let detail = try XCTUnwrap(final.taskDateEditor)
        detail.select(today)
        detail.chooseRepeat()
        let edit = try XCTUnwrap(detail.repeatEditor)
        edit.frequency = .daily
        edit.apply { detail.applyRepeat($0, from: edit) }
        XCTAssertEqual(detail.previews, preview)
        let limit = AccountRepeatEnding(try XCTUnwrap(detail.repetition), from: today, firstWeekday: session.firstWeekday)
        detail.ending = limit
        limit.choice = .date
        limit.date = tomorrow.value
        final.saveTaskDate(detail)
        XCTAssertTrue(final.taskDateEditor === detail)
        XCTAssertNil(final.operation)
        detail.ending = nil
        limit.apply { detail.repetition = $0 }
        XCTAssertEqual(detail.previews, [tomorrow])
        try await render(AccountTaskDatePanel(model: final, editor: detail), name: "ending-detail",
                         widths: [336], fittingHeight: 340...540)
        detail.select(finalDay)
        final.saveTaskDate(detail)
        XCTAssertNotNil(detail.error)
        XCTAssertTrue(detail.previews.isEmpty)
        final.cancelTaskDate(detail)
        XCTAssertEqual(final.workspace?.state.records[item.key]?.payload, item.payload)
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true)
        final.signOut()
        try await waitForIdle(final)
        signedOut = true
    }

    func testRepeatQuickAddDailyWeeklyOfflineAdvanceAndLostReply() async throws {
        let (root, initial, session) = try await populatedAccount(repeating: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let day = try XCTUnwrap(AccountDay("2028-02-28"))
        let daily = try PersonalTaskRepeat(.daily, interval: 2, count: 3)
        let weekly = try PersonalTaskRepeat(.weekly, interval: 3, count: nil)
        let title = "Inspect the tide gauge"
        let text = "**Stage** the sensor"
        initial.showCapture(.global)
        let composer = try XCTUnwrap(initial.globalCapture)
        let window = try XCTUnwrap(composer.window)
        let input = try XCTUnwrap(window.firstResponder as? NSTextView)
        input.insertText(title, replacementRange: NSRange(location: 0, length: 0))
        composer.choosePriority(.high)
        composer.editor.applyToolbar(composer.draft.settingDay(day))
        composer.focusBody()
        composer.bodyInput?.insertText(text, replacementRange: NSRange(location: 0, length: 0))
        composer.editor.focusTitle()
        func sheet() async throws -> NSWindow {
            for _ in 0..<70 where window.attachedSheet == nil { try await Task.sleep(for: .milliseconds(15)) }
            try await Task.sleep(for: .milliseconds(210))
            return try XCTUnwrap(window.attachedSheet)
        }
        func send(_ panel: NSWindow, text: String = "\r", key: UInt16 = 36) async throws {
            let press = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: panel.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: key))
            panel.sendEvent(press)
            try await Task.sleep(for: .milliseconds(270))
        }
        func capture(_ form: AccountRepeatEditor, _ name: String, ru: Bool = false) async throws {
            try await render(AccountRepeatPanel(editor: form, ru: ru, cancel: {}, accept: { _ in })
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US")),
                name: "repeat-" + name, widths: [314], fittingHeight: 100...340, dark: ru)
        }
        composer.editor.openRepeat()
        let cancel = try XCTUnwrap(composer.editor.repeatEditor)
        cancel.frequency = .weekly
        cancel.interval = "3"
        let first = try await sheet()
        try await capture(cancel, "weekly", ru: true)
        try await send(first, text: "\u{1b}", key: 53)
        XCTAssertNil(composer.editor.repeatEditor)
        XCTAssertNil(composer.draft.repetition)
        XCTAssertEqual(composer.draft.title, title)
        XCTAssertEqual(composer.descriptionText, text)
        XCTAssertTrue(window.firstResponder === input)
        XCTAssertTrue(initial.workspace?.state.pending.isEmpty == true)
        composer.editor.openRepeat()
        let form = try XCTUnwrap(composer.editor.repeatEditor)
        form.frequency = .daily
        form.interval = "366"
        form.counted = true
        form.count = "0"
        let panel = try await sheet()
        try await send(panel)
        XCTAssertEqual(form.invalid, .interval)
        XCTAssertTrue(panel.firstResponder is NSTextView)
        form.interval = "2"
        try await send(panel)
        XCTAssertEqual(form.invalid, .count)
        XCTAssertTrue(composer.editor.repeatEditor === form)
        try await capture(form, "invalid")
        form.count = "3"
        try await capture(form, "daily")
        try await send(panel)
        XCTAssertEqual(composer.draft.repetition, daily)
        XCTAssertTrue(window.firstResponder === input)
        XCTAssertNil(composer.draft.settingDay(nil).repetition)
        XCTAssertTrue(composer.editor.openDate())
        let datePanel = try await sheet()
        try await render(CaptureDatePanel(day: day, today: day, firstWeekday: session.firstWeekday, russian: false,
                                          cancel: {}, commit: { _ in }, repeatOwner: composer.editor),
                         name: "repeat-picker", widths: [340], fittingHeight: 250...490)
        try await send(datePanel, text: "\u{1b}", key: 53)
        XCTAssertFalse(composer.editor.showingDate)
        XCTAssertEqual(composer.draft.repetition, daily)
        try await capturePanel(composer, "repeat-window")
        composer.submit()
        try await waitForIdle(initial)
        XCTAssertNil(initial.globalCapture, composer.error ?? initial.status)
        initial.capture = CaptureDraft("Weekly radio check").settingDay(day)
        initial.capture.repetition = weekly
        initial.add()
        try await waitForIdle(initial)
        initial.syncNow()
        try await waitForIdle(initial)
        let prepared = try XCTUnwrap(initial.workspace)
        XCTAssertTrue(prepared.state.pending.isEmpty, initial.status)
        XCTAssertEqual(prepared.state.drafts, 0)
        XCTAssertEqual(prepared.state.records.count, session.state.records.count + 2)
        let second = try XCTUnwrap(prepared.inboxTasks.first { $0.title == "Weekly radio check" })
        XCTAssertEqual(second.occurrence?.rule, weekly)
        XCTAssertNil(second.occurrence?.remaining)
        func launch(_ service: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in service })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        // The previous process remains alive in this test. Its delayed offline
        // sync must never use the next launch’s network or count as a replay.
        let offline = try await launch(SearchReplayTransport(origin: session.profile.origin))
        let task = try XCTUnwrap(offline.visibleRows.first { $0.record.title == title }?.record)
        let occurrence = try XCTUnwrap(task.occurrence)
        XCTAssertEqual(occurrence.rule, daily)
        XCTAssertEqual(occurrence.remaining, 3)
        XCTAssertEqual(task.content, text)
        XCTAssertNil(offline.workspace?.state.records[task.key])
        XCTAssertFalse(prepared.canEditTitle(task))
        offline.selection = task.key
        offline.toggleCompletion(task, action: .abandon)
        XCTAssertNil(offline.operation)
        XCTAssertTrue(offline.workspace?.state.pending.isEmpty == true)
        let presentation = AccountDetailPresentation()
        try await render(AccountPanel(model: offline, presentation: presentation, openLocal: {}),
                         name: "repeat-head", widths: [1140, 400]) { view, _ in
            presentation.show()
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertFalse(presentation.hidden)
            XCTAssertEqual(offline.selection, task.key)
        }
        let control = NSHostingView(rootView: AccountCompletionButton(model: offline, item: task, identifier: "advance-head"))
        let host = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 44, height: 44), styleMask: [.titled],
                            backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.contentView = control
        host.makeKeyAndOrderFront(nil)
        defer { host.close() }
        func button(_ view: NSView) -> NSButton? {
            if let b = view as? NSButton, b.accessibilityIdentifier() == "advance-head" { return b }
            for child in view.subviews { if let b = button(child) { return b } }
            return nil
        }
        try await Task.sleep(for: .milliseconds(90))
        let completion = try XCTUnwrap(button(control))
        XCTAssertTrue(host.makeFirstResponder(completion))
        let space = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                    timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: host.windowNumber, context: nil,
                                                    characters: " ", charactersIgnoringModifiers: " ",
                                                    isARepeat: false, keyCode: 49))
        host.sendEvent(space)
        XCTAssertNotNil(offline.operation)
        offline.toggleCompletion(task)
        try await waitForIdle(offline)
        host.orderOut(nil)
        let pending = try XCTUnwrap(offline.workspace)
        XCTAssertEqual(pending.state.pending, [occurrence.series])
        let history = try XCTUnwrap(pending.state.records[task.key])
        XCTAssertTrue(history.isCompleted)
        XCTAssertNil(history.occurrence)
        let successor = try XCTUnwrap(pending.inboxTasks.first { $0.title == title })
        XCTAssertEqual(successor.occurrence?.index, 1)
        XCTAssertEqual(successor.occurrence?.remaining, 2)
        XCTAssertEqual(successor.payload["schedule"]?["start"], .string("2028-03-01"))
        XCTAssertEqual(offline.selection, successor.key)
        let service = SearchReplayTransport(origin: session.profile.origin)
        let restart = try await launch(service)
        XCTAssertEqual(restart.workspace?.state.records[task.key]?.payload, history.payload)
        XCTAssertEqual(restart.workspace?.state.pending, [occurrence.series])
        await service.connect(dropping: true)
        restart.syncNow()
        try await waitForIdle(restart)
        XCTAssertEqual(restart.workspace?.state.pending, [occurrence.series])
        let replay = SearchReplayTransport(origin: session.profile.origin)
        await replay.connect(dropping: false)
        let final = try await launch(replay)
        final.syncNow()
        try await waitForIdle(final)
        let requests = await service.changes + replay.changes
        let replies = await service.replies + replay.replies
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(Set(requests).count, 1)
        XCTAssertEqual(replies.count, 2)
        XCTAssertEqual(replies.first?["results"], replies.last?["results"])
        let changes = try XCTUnwrap(WireValue.parse(XCTUnwrap(requests.first))["mutations"]?.array)
        XCTAssertEqual(changes.count, 1)
        XCTAssertEqual(changes.first?["operation"], .string("completeOccurrence"))
        XCTAssertEqual(changes.first?["payload"]?["occurrenceKey"], .string("0"))
        let synced = try XCTUnwrap(final.workspace)
        XCTAssertTrue(synced.state.pending.isEmpty, final.status)
        XCTAssertEqual(synced.state.drafts, 0)
        XCTAssertEqual(synced.state.records.count, session.state.records.count + 3)
        XCTAssertEqual(synced.state.records[occurrence.series]?.version, 2)
        XCTAssertEqual(synced.state.records[task.key]?.payload, history.payload)
        XCTAssertEqual(synced.state.records.values.filter { $0.title == title }.map(\.key), [task.key])
        XCTAssertEqual(synced.inboxTasks.first { $0.title == title }?.payload, successor.payload)
        XCTAssertNil(synced.state.records[successor.key])
        final.selection = successor.key
        try await render(AccountPanel(model: final, openLocal: {}), name: "repeat-next", widths: [1140, 510])
        final.signOut()
        try await waitForIdle(final)
        signedOut = true
    }

    func testTaskZoneShiftSearchDurationAndOfflineRelaunch() async throws {
        let (root, initial, session) = try await populatedAccount(dates: true)
        let ny = "America/New_York"
        let service = SearchReplayTransport(origin: session.profile.origin)
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-07T08:30:00Z"))
        func launch(_ connection: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in connection })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        func edit(_ model: MacAccount, _ id: String) throws -> AccountTaskDateEditor {
            let task = try XCTUnwrap(model.visibleRows.first { $0.id == id }?.record)
            model.selection = task.key
            model.chooseTaskDate(task, now: date, zone: .gmt)
            return try XCTUnwrap(model.taskDateEditor, model.status)
        }
        func save(_ model: MacAccount, _ editor: AccountTaskDateEditor, start: String, end: String,
                  zone: String?) async throws -> AccountRecord {
            model.saveTaskDate(editor)
            try await waitForIdle(model)
            XCTAssertNil(model.taskDateEditor, editor.error ?? model.status)
            let key = editor.task.key
            let result = try XCTUnwrap(model.workspace?.state.records[key])
            let schedule = try XCTUnwrap(result.payload["schedule"])
            XCTAssertEqual(schedule["start"], .string(start))
            XCTAssertEqual(schedule["due"], .string(end))
            XCTAssertEqual(schedule["timeZone"], zone.map(WireValue.string) ?? .null)
            var wanted = try XCTUnwrap(editor.task.payload.object)
            wanted["schedule"] = schedule
            if key.id == "D-zone" {
                wanted["reminders"] = .array([.object(["id": .string("ring"), "anchor": .string("start"),
                                                       "offsetMinutes": .integer(-15)])])
            }
            XCTAssertEqual(try result.payload.encoded(), try WireValue.object(wanted).encoded())
            return result
        }
        func capture(_ model: MacAccount, _ editor: AccountTaskDateEditor, _ name: String,
                     dark: Bool = false, ru: Bool = false) async throws {
            let panel = AccountTaskDatePanel(model: model, editor: editor)
                .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            try await render(panel, name: "zone-" + name, widths: [336], fittingHeight: 110...540, dark: dark)
        }

        // Inspect both offsets and save the zone from the time menu while offline.
        XCTAssertNotNil(initial.workspace)
        let offline = try await launch(SearchReplayTransport(origin: session.profile.origin))
        let offset = try edit(offline, "D-offset")
        offset.chooseZone(recent: [], ru: false)
        let from = try XCTUnwrap(offset.zoneChoice)
        from.query = "New York"
        XCTAssertEqual(from.summary(ru: false), "UTC−05:00 · 3/7/2026")
        offset.zoneChoice = nil
        offset.draft.selectEnd(true)
        offset.chooseZone(recent: [], ru: false)
        let to = try XCTUnwrap(offset.zoneChoice)
        to.query = "New York"
        XCTAssertEqual(to.summary(ru: false), "UTC−04:00 · 3/9/2026")
        to.query = "no matching zone"
        XCTAssertNil(to.selected)
        XCTAssertNil(to.summary(ru: false))
        offline.selectTaskZone(to, for: offset)
        XCTAssertTrue(offset.zoneChoice === to)
        try await capture(offline, offset, "empty")
        to.query = "  LOS angeles  "
        XCTAssertEqual(to.summary(ru: false), "UTC−07:00 · 3/9/2026")
        try await capture(offline, offset, "end", dark: true)
        offline.selectTaskZone(from, for: offset)
        XCTAssertEqual(offset.draft.zone, ny)
        offline.selectTaskZone(to, for: offset)
        XCTAssertNil(offset.zoneChoice)
        let losAngeles = "America/Los_Angeles"
        let saved = try await save(offline, offset, start: "2026-03-07T17:00:00Z", end: "2026-03-09T16:00:00Z", zone: losAngeles)
        XCTAssertEqual(offline.workspace?.state.pending, [saved.key])
        let restarted = try await launch(SearchReplayTransport(origin: session.profile.origin))
        XCTAssertEqual(restarted.navigation?.taskZones, [losAngeles])
        XCTAssertEqual(restarted.workspace?.state.records[saved.key]?.payload, saved.payload)
        XCTAssertEqual(restarted.workspace?.state.pending, [saved.key])
        // An earlier simulated process must never reconnect using this device's
        // refresh credential when the new process comes online.
        await service.connect(dropping: false)
        let model = try await launch(service)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true, model.status)
        XCTAssertEqual(model.workspace?.state.records[saved.key]?.version, offset.task.version + 1)

        let shift = try edit(model, "D-zone")
        shift.options()
        shift.adjust(.shift)
        func preview() throws -> String {
            let draft = try shift.draft.adjusted(by: XCTUnwrap(shift.adjustment))
            return TaskDateText.preview(draft, ru: false)
        }
        XCTAssertEqual(try preview(), "Start · 3/8/2026 1:30 AM · UTC−05:00\nDue · 3/8/2026 3:15 AM · UTC−04:00")
        try await capture(model, shift, "shift")
        shift.adjustment?.preset = nil
        shift.adjustment?.amount = "0"
        XCTAssertThrowsError(try preview())
        XCTAssertThrowsError(try shift.applyAdjustment())
        XCTAssertNotNil(shift.adjustment)
        try await capture(model, shift, "invalid")
        shift.adjustment?.amount = "2"
        XCTAssertTrue(try preview().contains("3/9/2026 2:15 AM · UTC−04:00"))
        shift.adjustment = nil
        XCTAssertEqual(shift.draft.start?.day.value, "2026-03-07")
        XCTAssertEqual(model.workspace?.state.records[shift.task.key]?.payload, shift.task.payload)
        shift.adjust(.shift)
        try shift.applyAdjustment()
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        try await capture(model, shift, "options", dark: true, ru: true)
        let zoned = try await save(model, shift, start: "2026-03-08T06:30:00Z", end: "2026-03-08T07:15:00Z", zone: ny)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.records[zoned.key]?.version, shift.task.version + 1)
        let change = try edit(model, "D-zone")
        change.options()
        change.chooseZone(recent: model.navigation?.taskZones ?? [], ru: false)
        let list = try XCTUnwrap(change.zoneChoice)
        XCTAssertEqual(Array(list.rows.prefix(3).map(\.id)), ["GMT", ny, losAngeles])
        list.step(1)
        XCTAssertEqual(list.selected, losAngeles)
        try await capture(model, change, "recent", dark: true)
        XCTAssertEqual(list.selected, losAngeles)
        list.query = "Europe/London"
        XCTAssertEqual(list.selected, "Europe/London")
        try await capture(model, change, "london")
        model.selectTaskZone(list, for: change)
        let london = try await save(model, change, start: "2026-03-08T01:30:00Z", end: "2026-03-08T03:15:00Z", zone: "Europe/London")
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.records[london.key]?.version, shift.task.version + 2)

        let day = try edit(model, "D-day")
        day.options()
        day.adjust(.shift)
        try day.applyAdjustment()
        day.adjust(.duration)
        day.adjustment?.preset = nil
        day.adjustment?.days = "0"
        XCTAssertThrowsError(try day.applyAdjustment()) { error in
            XCTAssertEqual((error as? PersonalTaskAdjustment.Invalid)?.range, 1...3652059)
        }
        day.adjustment?.days = "3"
        try await capture(model, day, "inclusive")
        try day.applyAdjustment()
        let inclusive = try await save(model, day, start: "2026-03-08", end: "2026-03-10", zone: ny)
        XCTAssertEqual(inclusive.payload["schedule"]?["mode"], .string("allDay"))
        let due = try edit(model, "D-due")
        due.options()
        due.chooseZone(recent: [], ru: false)
        XCTAssertNil(due.zoneChoice)
        due.adjust(.duration)
        due.adjustment?.preset = nil
        due.adjustment?.minutes = "45"
        try await capture(model, due, "duration", dark: true)
        try due.applyAdjustment()
        due.adjust(.shift)
        due.adjustment?.advance = true
        due.adjustment?.preset = nil
        due.adjustment?.unit = .weeks
        due.adjustment?.amount = "2"
        try await capture(model, due, "advance", ru: true)
        try due.applyAdjustment()
        let floating = try await save(model, due, start: "2026-12-16T22:45:00", end: "2026-12-17T00:30:00", zone: nil)
        model.syncNow()
        try await waitForIdle(model)
        let final = try await launch(SearchReplayTransport(origin: session.profile.origin))
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true, final.status)
        XCTAssertEqual(final.navigation?.taskZones, ["Europe/London", losAngeles])
        for record in [saved, london, inclusive, floating] {
            XCTAssertEqual(final.workspace?.state.records[record.key]?.payload, record.payload)
        }
        let reopened = try edit(final, "D-due")
        reopened.options()
        reopened.adjust(.duration)
        XCTAssertEqual(reopened.adjustment?.hours, "1")
        XCTAssertEqual(reopened.adjustment?.minutes, "45")
        final.cancelTaskDate(reopened)
        let restored = try edit(final, "D-zone")
        restored.options()
        XCTAssertEqual(TaskDateText.preview(restored.draft, ru: false),
                       "Start · 3/8/2026 1:30 AM · UTC+00:00\nDue · 3/8/2026 3:15 AM · UTC+00:00")
        try await capture(final, restored, "restored")
        final.cancelTaskDate(restored)
        let presentation = AccountDetailPresentation()
        try await render(AccountPanel(model: final, presentation: presentation, openLocal: {}),
                         name: "zone-detail", widths: [1140, 510]) { view, _ in
            presentation.show()
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(final.selection, london.key)
        }
        final.signOut()
        try await waitForIdle(final)
        XCTAssertNil(final.workspace)
    }

    func testTaskRangeClockEntryFocusCancelOfflineSaveReplayAndClearTime() async throws {
        let (root, initial, session) = try await populatedAccount(range: true)
        var signedOut = false
        defer { if !signedOut { initial.signOut() } }
        let http = SearchReplayTransport(origin: session.profile.origin)
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-29T10:00:00Z"))
        func launch(_ connection: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: DeviceKeychain(root: root)) { _ in connection }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: session.profile.origin))
        let night = try XCTUnwrap(model.visibleRows.first { $0.id == "R-night" }?.record)
        model.selection = night.key
        model.chooseTaskDate(night, now: date, zone: .gmt)
        let editor = try XCTUnwrap(model.taskDateEditor)
        XCTAssertFalse(editor.showsCalendar)
        XCTAssertTrue(editor.showsTimes)
        XCTAssertEqual(editor.next(.start, backwards: false), .startTime)
        XCTAssertEqual(editor.next(.endTime, backwards: false), .time)
        XCTAssertEqual(editor.next(.time, backwards: true), .endTime)
        let panel = AccountTaskDatePanel(model: model, editor: editor).environment(\.locale, Locale(identifier: "en_US"))
        try await render(panel, name: "range-saved", widths: [336], fittingHeight: 225...370)
        let content = NSHostingView(rootView: panel.frame(width: 336, height: 610, alignment: .top)
            .background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 336, height: 610), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.contentView = content
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(260))
        var recipient = window
        func key(_ text: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) async throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: recipient.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
            recipient.sendEvent(event)
            try await Task.sleep(for: .milliseconds(115))
        }
        func replaceSelection(_ text: String) throws {
            let field = try XCTUnwrap(window.firstResponder as? NSTextView)
            XCTAssertTrue(field.isFieldEditor)
            XCTAssertEqual(field.selectedRange(), NSRange(location: 0, length: field.string.utf16.count))
            field.insertText(text, replacementRange: field.selectedRange())
        }
        func capture(_ value: String) throws {
            guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
            let rect = content.bounds
            let rep = try XCTUnwrap(content.bitmapImageRepForCachingDisplay(in: rect))
            content.cacheDisplay(in: rect, to: rep)
            let bytes = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try bytes.write(to: URL(filePath: path).appending(path: "range-" + value + ".png"), options: .withoutOverwriting)
        }
        for _ in 0..<3 { try await key("\t", 48) }
        try await key(" ", 49)
        let end = try XCTUnwrap(editor.clockEntry)
        XCTAssertEqual(end.field, .endTime)
        XCTAssertEqual(end.text, "12:45 AM")
        try capture("clock")
        try replaceSelection("27:15")
        try await key("\r", 36)
        XCTAssertTrue(editor.clockEntry === end)
        XCTAssertTrue(end.invalid)
        XCTAssertFalse(editor.draft.editingEnd)
        XCTAssertEqual(editor.draft.due?.second, 2700)
        try capture("invalid")
        model.saveTaskDate(editor, clear: true)
        XCTAssertTrue(model.taskDateEditor === editor)
        XCTAssertNil(model.operation)
        try replaceSelection("01:15")
        XCTAssertFalse(end.invalid)
        try await key("\r", 36)
        XCTAssertNil(editor.clockEntry)
        XCTAssertEqual(editor.draft.due?.second, 4500)
        XCTAssertTrue(editor.draft.editingEnd)
        XCTAssertFalse(editor.showsCalendar)
        try await key("\t", 48)
        try await key("\t", 48, .shift)
        try await key(" ", 49)
        XCTAssertEqual(editor.clockEntry?.text, "1:15 AM")
        try await key("\u{1b}", 53)
        XCTAssertNil(editor.clockEntry)
        try await key("\t", 48, .shift)
        try await key("\t", 48, .shift)
        try await key(" ", 49)
        let start = try XCTUnwrap(editor.clockEntry)
        XCTAssertEqual(start.field, .startTime)
        XCTAssertEqual(start.text, "11:30 PM")
        try replaceSelection("1:55 PM")
        try await key("\u{1b}", 53)
        XCTAssertNil(editor.clockEntry)
        XCTAssertTrue(editor.draft.editingEnd)
        XCTAssertEqual(editor.draft.start?.second, 84600)
        try await key(" ", 49)
        XCTAssertEqual(editor.clockEntry?.field, .startTime)
        try await key("\u{1b}", 53)
        try await key("\t", 48)
        try await key(" ", 49)
        XCTAssertTrue(editor.showsCalendar)
        XCTAssertEqual(editor.pivot.value, "2026-11-30")
        try capture("expanded")
        try await key("\u{1b}", 53)
        XCTAssertNil(model.taskDateEditor)
        XCTAssertEqual(model.workspace?.state.records[night.key]?.payload, night.payload)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        window.orderOut(nil)
        model.chooseTaskDate(night, now: date, zone: .gmt)
        let save = try XCTUnwrap(model.taskDateEditor)
        save.editTime(.startTime, ru: true)
        let precise = try XCTUnwrap(save.clockEntry)
        XCTAssertEqual(precise.text, "23:30")
        precise.text = "23:30:17"
        save.closeTime(precise, save: true)
        XCTAssertEqual(save.draft.start?.second, 84617)
        save.editTime(.time, ru: true)
        let fine = try XCTUnwrap(save.clockEntry)
        XCTAssertEqual(fine.text, "23:30:17")
        fine.text = "23:30"
        save.closeTime(fine, save: true)
        save.editTime(.endTime, ru: false)
        let adjusted = try XCTUnwrap(save.clockEntry)
        adjusted.text = "1:15 AM"
        save.closeTime(adjusted, save: true)
        XCTAssertEqual(save.draft.due?.second, 4500)
        save.closeTime(start, save: true)
        XCTAssertEqual(save.draft.start?.second, 84600)
        let ru = Locale(identifier: "ru_RU")
        try await render(AccountTaskDatePanel(model: model, editor: save).environment(\.locale, ru), name: "range-timed",
                         widths: [336], fittingHeight: 225...370, dark: true)
        model.saveTaskDate(save)
        try await waitForIdle(model)
        XCTAssertNil(model.taskDateEditor)
        let timed = try XCTUnwrap(model.workspace?.state.records[night.key])
        var expected = try XCTUnwrap(night.payload.object)
        let timing = WireValue.object(["mode": .string("floating"), "timeZone": .null,
                                       "start": .string("2026-11-29T23:30:00"), "due": .string("2026-11-30T01:15:00")])
        expected["schedule"] = timing
        XCTAssertEqual(timed.payload, .object(expected))
        XCTAssertEqual(model.workspace?.state.pending, [night.key])
        let offline = try await launch(SearchReplayTransport(origin: session.profile.origin))
        let cached = try XCTUnwrap(offline.workspace)
        XCTAssertEqual(cached.state.records[night.key]?.payload, timed.payload)
        let day = try XCTUnwrap(AccountDay("2026-11-30"))
        let agenda = AccountCalendarPage(cached, containing: day, clock: AccountClock(zone: .gmt), timeline: .init(.agenda))
        let entry = try XCTUnwrap(agenda.entries.first { $0.id == night.key })
        XCTAssertEqual(entry.schedule.start.second, 84600)
        XCTAssertEqual(entry.schedule.due?.second, 4500)
        XCTAssertEqual(entry.schedule.lastDay, day)
        offline.showCalendar(on: day, timeline: .init(.agenda))
        offline.openCalendarTask(timed)
        XCTAssertEqual(offline.calendarTask?.key, night.key)
        try await render(AccountPanel(model: offline, openLocal: {}), name: "range-agenda", widths: [1140, 510])
        offline.navigate(to: session.inbox)
        offline.selection = night.key
        try await waitForIdle(offline)
        XCTAssertEqual(offline.workspace?.state.pending, [night.key])
        let retry = SearchReplayTransport(origin: session.profile.origin)
        await retry.connect(dropping: true)
        let sending = try await launch(retry)
        for _ in 0..<250 {
            if await !retry.replies.isEmpty { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        try await waitForIdle(sending)
        XCTAssertEqual(sending.workspace?.state.pending, [night.key])
        let lost = await retry.changes
        let accepted = await retry.replies
        XCTAssertEqual(lost.count, 1)
        XCTAssertEqual(accepted.count, 1)
        XCTAssertEqual(accepted.first?["results"]?.array?.first?["status"], .string("accepted"), sending.status)
        await http.connect(dropping: false)
        let online = try await launch(http)
        online.syncNow()
        try await waitForIdle(online)
        let changes = await http.changes
        let receipts = await http.replies
        XCTAssertEqual(changes.count, 1)
        XCTAssertEqual(receipts.count, 1)
        XCTAssertEqual(lost, changes)
        XCTAssertEqual(accepted.first?["results"], receipts.first?["results"])
        let confirmed = try XCTUnwrap(online.workspace?.state.records[night.key])
        XCTAssertEqual(confirmed.version, night.version + 1)
        XCTAssertEqual(confirmed.payload, timed.payload)
        online.selection = night.key
        let frame = try XCTUnwrap(NSScreen.main).visibleFrame
        let parent = NSWindow(contentRect: NSRect(x: frame.maxX - 250, y: frame.minY + 8, width: 244, height: 66),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.contentView = NSHostingView(rootView: AccountTaskDateButton(model: online, item: confirmed).padding(10))
        parent.makeKeyAndOrderFront(nil)
        defer { parent.close() }
        try await Task.sleep(for: .milliseconds(120))
        let visible = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        online.chooseTaskDate(confirmed, now: date, zone: .gmt)
        let allDay = try XCTUnwrap(online.taskDateEditor)
        XCTAssertTrue(allDay.showsTimes)
        XCTAssertEqual(allDay.draft.due?.second, 4500)
        func popup() -> NSWindow? {
            NSApp.windows.first { $0.isVisible && !visible.contains(ObjectIdentifier($0)) &&
                $0.frame.width >= 330 && $0.frame.height >= 220 }
        }
        for _ in 0..<70 where popup() == nil { try await Task.sleep(for: .milliseconds(15)) }
        recipient = try XCTUnwrap(popup())
        try await Task.sleep(for: .milliseconds(280))
        XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(recipient.frame))
        for _ in 0..<3 { try await key("\t", 48) }
        try await key(" ", 49)
        XCTAssertEqual(allDay.clockEntry?.field, .endTime)
        try await Task.sleep(for: .milliseconds(220))
        XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(recipient.frame))
        try await key("\u{1b}", 53)
        try await Task.sleep(for: .milliseconds(220))
        XCTAssertNil(allDay.clockEntry)
        XCTAssertTrue(online.taskDateEditor === allDay)
        try await key("\t", 48)
        try await key("\u{7f}", 51)
        XCTAssertTrue(allDay.draft.allDay)
        XCTAssertFalse(allDay.showsCalendar)
        XCTAssertFalse(allDay.showsTimes)
        XCTAssertEqual(allDay.next(.start, backwards: false), .end)
        allDay.editTime(.endTime, ru: true)
        XCTAssertNil(allDay.clockEntry)
        try await render(AccountTaskDatePanel(model: online, editor: allDay).environment(\.locale, ru), name: "range-all",
                         widths: [336], fittingHeight: 200...355, dark: true)
        online.saveTaskDate(allDay)
        try await waitForIdle(online)
        online.syncNow()
        try await waitForIdle(online)
        let result = try XCTUnwrap(online.workspace?.state.records[night.key])
        XCTAssertEqual(result.version, night.version + 2)
        expected["schedule"] = .object(["mode": .string("allDay"), "timeZone": .null,
                                        "start": .string("2026-11-29"), "due": .string("2026-11-30")])
        XCTAssertEqual(result.payload, .object(expected))
        XCTAssertTrue(online.workspace?.state.pending.isEmpty == true)
        online.signOut()
        try await waitForIdle(online)
        signedOut = true
    }

    func testTaskDateYearBoundaryStagingLostReplyAndClear() async throws {
        let (directory, initial, session) = try await populatedAccount(dates: true)
        let item = try XCTUnwrap(initial.visibleRows.first { $0.id == "D-range" }?.record)
        let probe = try XCTUnwrap(initial.visibleRows.first { $0.id == "D-probe" }?.record)
        let note = try XCTUnwrap(initial.visibleRows.first { $0.id == "D-note" }?.record)
        let end = try XCTUnwrap(AccountDay("2027-01-01"))
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-30T09:32:00Z"))
        let http = SearchReplayTransport(origin: session.profile.origin)
        func launch() -> MacAccount {
            MacAccount(client: AccountClient(root: directory, vault: DeviceKeychain(root: directory)) { _ in http })
        }
        let model = launch()
        model.restore()
        try await waitForIdle(model)
        model.selection = note.key
        model.chooseTaskDate(note, now: date, zone: .gmt)
        let noteDate = try XCTUnwrap(model.taskDateEditor)
        XCTAssertTrue(noteDate.draft.note)
        noteDate.beginDuration(now: date)
        XCTAssertFalse(noteDate.draft.duration)
        try await render(AccountTaskDatePanel(model: model, editor: noteDate), name: "task-date-note",
                         widths: [336], fittingHeight: 340...540)
        model.cancelTaskDate(noteDate)
        model.selection = probe.key
        model.chooseTaskDate(probe, now: date, zone: .gmt)
        let defaults = try XCTUnwrap(model.taskDateEditor)
        defaults.beginDuration(now: date)
        XCTAssertEqual(defaults.draft.start?.second, 36000)
        XCTAssertEqual(defaults.draft.due?.second, 41400)
        XCTAssertEqual(defaults.draft.offsets, [-5])
        defaults.draft.clearTime()
        XCTAssertTrue(defaults.draft.allDay)
        XCTAssertEqual(defaults.draft.reminderCount, 0)
        model.cancelTaskDate(defaults)

        model.selection = item.key
        model.chooseTaskDate(item, now: date, zone: .gmt)
        let cancel = try XCTUnwrap(model.taskDateEditor)
        XCTAssertEqual(cancel.pivot.value, "2026-12-31")
        XCTAssertEqual(cancel.days.first??.weekday, 1)
        XCTAssertTrue(cancel.days.contains(end))
        try await render(AccountTaskDatePanel(model: model, editor: cancel), name: "task-date-december",
                         widths: [336], fittingHeight: 340...540)
        cancel.step(1)
        XCTAssertEqual(cancel.pivot, end)
        XCTAssertEqual(cancel.draft.current.day.value, "2026-12-31")
        XCTAssertEqual(cancel.next(.day, backwards: false), .time)
        XCTAssertEqual(cancel.next(.time, backwards: true), .day)
        XCTAssertEqual(cancel.next(.clear, backwards: false), .date)
        XCTAssertEqual(cancel.next(.date, backwards: true), .clear)
        try await render(AccountTaskDatePanel(model: model, editor: cancel),
                         name: "task-date-january", widths: [336], fittingHeight: 340...540, dark: true)
        cancel.select(end)
        XCTAssertEqual(cancel.draft.current.day, end)
        model.cancelTaskDate(cancel)
        model.saveTaskDate(cancel, clear: true)
        XCTAssertEqual(model.selection, item.key)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(model.workspace?.state.records[item.key]?.payload, item.payload)
        model.chooseTaskDate(item, now: date, zone: .gmt)
        let edit = try XCTUnwrap(model.taskDateEditor)
        edit.beginDuration(now: date)
        edit.draft.selectEnd(true)
        edit.select(end)
        try edit.draft.setTime(minute: 15 * 60)
        edit.draft.selectEnd(false)
        try edit.draft.setTime(minute: 9 * 60)
        edit.draft.removeReminders()
        edit.draft.toggleReminder(-15)
        try await render(AccountTaskDatePanel(model: model, editor: edit), name: "task-date-overnight",
                         widths: [336], fittingHeight: 340...540)
        try await render(AccountTaskDatePanel(model: model, editor: edit).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "task-date-ru", widths: [336], fittingHeight: 340...540, dark: true)
        model.saveTaskDate(edit)
        try await waitForIdle(model)
        XCTAssertNil(model.taskDateEditor)
        let saved = try XCTUnwrap(model.workspace?.state.records[item.key])
        let range = WireValue.object(["mode": .string("floating"), "timeZone": .null,
                                      "start": .string("2026-12-31T09:00:00"), "due": .string("2027-01-01T15:00:00")])
        XCTAssertEqual(saved.payload["schedule"], range)
        let rules = try XCTUnwrap(saved.payload["reminders"]?.array)
        XCTAssertEqual(rules.count, 1)
        XCTAssertEqual(rules.first?["offsetMinutes"], .integer(-15))
        XCTAssertEqual(rules.first?["anchor"], .string("start"))
        XCTAssertNotNil(rules.first?["id"]?.string)
        XCTAssertEqual(model.workspace?.state.pending, [item.key])
        model.chooseTaskDate(item, now: date, zone: .gmt)
        XCTAssertNil(model.taskDateEditor)
        model.syncNow()
        try await waitForIdle(model)
        let restarted = launch()
        restarted.restore()
        try await waitForIdle(restarted)
        XCTAssertEqual(restarted.selection, item.key)
        let cached = try XCTUnwrap(restarted.workspace)
        XCTAssertEqual(cached.state.records[item.key]?.payload, saved.payload)
        let calendar = AccountWeek(cached, containing: end, clock: AccountClock(zone: .gmt))
        let span = try XCTUnwrap(calendar.spans.first { $0.id == item.key })
        XCTAssertEqual(span.columns, 3...4)
        XCTAssertEqual(span.entry.schedule.lastDay, end)
        let presentation = AccountDetailPresentation()
        try await render(AccountPanel(model: restarted, presentation: presentation, openLocal: {}),
                         name: "task-date-detail", widths: [1140, 510, 400]) { view, _ in
            presentation.show()
            try await Task.sleep(for: .milliseconds(90))
            view.layoutSubtreeIfNeeded()
            XCTAssertFalse(presentation.hidden)
            XCTAssertEqual(restarted.selection, item.key)
        }
        restarted.showCalendar(on: end)
        try await render(AccountPanel(model: restarted, openLocal: {}), name: "task-date-calendar", widths: [1140, 510])
        restarted.navigate(to: session.inbox)
        restarted.selection = item.key
        restarted.chooseTaskDate(saved, now: date, zone: .gmt)
        let unchanged = try XCTUnwrap(restarted.taskDateEditor)
        XCTAssertTrue(unchanged.draft.duration)
        unchanged.page(1)
        restarted.cancelTaskDate(unchanged)
        XCTAssertEqual(restarted.selection, item.key)
        await http.connect(dropping: true)
        restarted.syncNow()
        try await waitForIdle(restarted)
        XCTAssertEqual(restarted.workspace?.state.pending, [item.key])
        let final = launch()
        await http.connect(dropping: false)
        final.restore()
        try await waitForIdle(final)
        final.syncNow()
        try await waitForIdle(final)
        let changes = await http.changes
        let replies = await http.replies
        XCTAssertEqual(changes.count, 2)
        XCTAssertEqual(Set(changes).count, 1)
        XCTAssertEqual(replies.count, 2)
        XCTAssertEqual(replies.first?["results"], replies.last?["results"])
        let confirmed = try XCTUnwrap(final.workspace?.state.records[item.key])
        XCTAssertEqual(confirmed.version, item.version + 1)
        XCTAssertEqual(try confirmed.payload.encoded(), try saved.payload.encoded())
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true)
        final.selection = item.key
        final.chooseTaskDate(confirmed, now: date, zone: .gmt)
        let clear = try XCTUnwrap(final.taskDateEditor)
        final.saveTaskDate(clear, clear: true)
        try await waitForIdle(final)
        final.syncNow()
        try await waitForIdle(final)
        let empty = try XCTUnwrap(final.workspace?.state.records[item.key])
        XCTAssertEqual(empty.version, item.version + 2)
        XCTAssertEqual(empty.payload["schedule"], .null)
        XCTAssertEqual(empty.payload["reminders"], .array([]))
        final.chooseTaskDate(empty, now: date, zone: .gmt)
        let quick = try XCTUnwrap(final.taskDateEditor)
        XCTAssertTrue(quick.quick(try XCTUnwrap(quick.today.adding(days: 1))))
        final.saveTaskDate(quick)
        try await waitForIdle(final)
        final.syncNow()
        try await waitForIdle(final)
        XCTAssertNil(final.taskDateEditor)
        let changed = try XCTUnwrap(final.workspace?.state.records[item.key])
        XCTAssertEqual(changed.version, item.version + 3)
        XCTAssertEqual(try changed.payload.encoded(), try item.payload.encoded())
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true, final.status)
        XCTAssertEqual(final.workspace?.state.drafts, 0)
        for (key, source) in session.state.records where key != item.key {
            XCTAssertEqual(try final.workspace?.state.records[key]?.payload.encoded(), try source.payload.encoded())
        }
        final.signOut()
        try await waitForIdle(final)
        XCTAssertNil(final.workspace)
    }

    func testAssignedToMeKeepsScopedSelectionAndForgetsRemovedAccessOffline() async throws {
        let owner = try await SharedSearchDevice.register()
        addTeardownBlock { try await owner.logout() }
        let viewer = try await SharedSearchDevice.register()
        addTeardownBlock { try await viewer.logout() }
        let root = try directory()
        let origin = try ServerOrigin("http://127.0.0.1:55433")
        let http = SharedSearchTransport(origin)
        let vault = DeviceKeychain(root: root)
        func launch() async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch()
        model.server = origin.value
        model.email = viewer.email
        model.password = viewer.password
        model.authenticate(register: false)
        try await waitForIdle(model)
        let initial = try XCTUnwrap(model.workspace, model.status)
        XCTAssertTrue(initial.supportsTeamFilters)
        XCTAssertTrue(initial.supportsSmartRanks)
        XCTAssertFalse(model.smartSidebar.contains(.assigned))
        model.showSmart(.assigned)
        XCTAssertNil(model.navigation?.smartView)
        let east = "Read east gauge", west = "Walk west pier"
        model.navigate(to: initial.inbox)
        model.title = east
        model.add()
        try await waitForIdle(model)
        model.sync()
        try await waitForIdle(model)
        let personal = try XCTUnwrap(model.visibleRows.first { $0.record.title == east }?.record, model.status)
        let task = personal.key.id
        let scopes = (0...1).map { _ in UUID().uuidString.lowercased() }.sorted(by: >)
        let keys = scopes.map { "shared/" + $0 + "/" + task }
        for (index, id) in scopes.enumerated() {
            try await owner.command(id, "create", ["name": .string(index == 0 ? "Shore watch east" : "Shore watch west")])
            try await owner.command(id, "invite", ["email": .string(viewer.email), "permission": .string("write")])
        }
        model.sync()
        try await waitForIdle(model)
        XCTAssertFalse(model.smartSidebar.contains(.assigned))
        XCTAssertEqual(model.lists?.smart?.count(.assigned), 0)
        let pending = await http.details
        XCTAssertTrue(pending.isEmpty)
        for (index, id) in scopes.enumerated() {
            try await viewer.command(id, "respond", ["accept": .bool(true)])
            try await owner.command(id, "capture", [
                "taskId": .string(task), "payload": owner.taskPayload(id, title: index == 0 ? east : west),
                "assigneeId": .string(viewer.account), "recurrence": .null
            ])
        }
        try await owner.command(scopes[1], "capture", [
            "taskId": .string(UUID().uuidString.lowercased()), "payload": owner.taskPayload(scopes[1], title: "Inspect the spare radio"),
            "assigneeId": .string(owner.account), "recurrence": .null
        ])
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.smartSidebar.contains(.assigned), model.status)
        model.displaySmart(.tasks(.assigned), as: .show)
        try await cycleSmartSidebar(model, from: .week, to: .assigned, capture: "assigned-sidebar")
        model.showSmart(.assigned)
        XCTAssertEqual(model.visibleRows.map(\.id), keys.reversed())
        XCTAssertEqual(model.lists?.smart?.count(.assigned), 2)
        XCTAssertNil(model.inlineDefaultList)
        model.title = "Never add here"
        model.add()
        XCTAssertFalse(model.adding)
        model.title = ""
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        try await render(AccountPanel(model: model, openLocal: {}).frame(width: 1440, height: 1000),
                         name: "assigned-two-scopes", widths: [1440], fittingHeight: 1000...1000)
        model.editViewOrder()
        let edit = try XCTUnwrap(model.viewOrderEditor)
        edit.draft.sort = .title
        model.saveViewOrder(edit)
        try await waitForIdle(model)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true, model.status)
        XCTAssertEqual(model.visibleRows.map(\.id), keys)
        XCTAssertEqual(model.visibleRows.map(\.joinedList), ["Shore watch east", "Shore watch west"])
        try await render(AccountPanel(model: model, openLocal: {}).frame(width: 1024, height: 768),
                         name: "assigned-compact", widths: [1024], fittingHeight: 768...768)
        let first = try XCTUnwrap(model.visibleRows.first?.record)
        let second = try XCTUnwrap(model.visibleRows.last?.record)
        for row in [second, first] {
            model.selection = row.key
            XCTAssertEqual(model.navigation?.selected, row.key.searchID)
            XCTAssertEqual(model.selection, row.key)
            XCTAssertFalse(model.workspace?.canEditTitle(row) == true)
            XCTAssertFalse(model.workspace?.canToggleCompletion(row) == true)
            model.changeTitle("Denied", of: row)
            XCTAssertNil(model.detailDraft)
        }
        XCTAssertEqual(first.title, east)
        XCTAssertEqual(second.title, west)
        XCTAssertEqual(first.content, "**Chart 4**")
        model.selection = personal.key
        XCTAssertEqual(model.selection, first.key)
        try await render(AccountPanel(model: model, openLocal: {}), name: "assigned-east", widths: [1140, 400])
        func assign(_ index: Int, to person: String, version: String) async throws {
            try await owner.command(scopes[index], "assign", [
                "taskId": .string(task), "baseVersion": .string(version), "accountId": .string(person)
            ])
            model.syncNow()
            try await waitForIdle(model)
        }
        try await assign(0, to: owner.account, version: "1")
        XCTAssertEqual(model.visibleRows.map(\.id), [keys[1]])
        XCTAssertNil(model.selection)
        XCTAssertEqual(model.lists?.smart?.count(.assigned), 1)
        try await assign(1, to: owner.account, version: "1")
        XCTAssertTrue(model.visibleRows.isEmpty)
        XCTAssertEqual(model.lists?.smart?.count(.assigned), 0)
        try await render(AccountPanel(model: model, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "assigned-empty", widths: [1024], dark: true)
        try await assign(1, to: viewer.account, version: "2")
        try await assign(0, to: viewer.account, version: "2")
        XCTAssertEqual(model.visibleRows.map(\.id), keys)
        model.selection = first.key
        model.editViewOrder()
        let stale = try XCTUnwrap(model.viewOrderEditor)
        stale.draft.move(keys[1], up: true)
        try await owner.command(scopes[0], "remove", ["accountId": .string(viewer.account)])
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertNil(model.viewOrderEditor)
        model.saveViewOrder(stale)
        XCTAssertNil(model.selection)
        XCTAssertEqual(model.visibleRows.map(\.id), [keys[1]])
        XCTAssertEqual(model.lists?.smart?.count(.assigned), 1)
        model.selection = first.key
        XCTAssertNil(model.selection)
        XCTAssertEqual(model.smartOrder?.sort, .title)
        // These are independent sessions. Check the server after the stale
        // move, before restoring the Mac from its local cache.
        let snapshot = try await viewer.read("snapshot")
        let images = try XCTUnwrap(snapshot["entities"]?.array)
        let tasks = images.filter { $0["kind"] == .string("task") }
        XCTAssertEqual(tasks.count, 1)
        XCTAssertEqual(tasks.first?["entityId"], .string(task))
        XCTAssertEqual(tasks.first?["payload"], personal.payload)
        let sorts = images.filter { $0["kind"] == .string("viewSort") }
        XCTAssertEqual(sorts.count, 1)
        XCTAssertEqual(sorts.first?["entityId"], .string(digest("assigned/")))
        XCTAssertEqual(sorts.first?["version"], .string("1"))
        XCTAssertEqual(sorts.first?["payload"], .object([
            "view": .string("assigned"), "targetId": .null, "orderBy": .string("title"),
            "groupBy": .string("none"), "direction": .string("ascending"), "manualOrder": .array([])
        ]))
        let joined = try await viewer.read("sharing")
        XCTAssertEqual(try SharedReview.joined(joined), [scopes[1]: .write])
        let westData = try await owner.read("shared/" + scopes[1])
        let retained = try XCTUnwrap(westData["tasks"]?.array?.first { $0["id"] == .string(task) })
        XCTAssertEqual(retained["assigneeId"], .string(viewer.account))
        XCTAssertEqual(retained["payload"], owner.taskPayload(scopes[1], title: west))
        let eastData = try await owner.read("shared/" + scopes[0])
        XCTAssertEqual(eastData["tasks"]?.array?.first?["payload"], owner.taskPayload(scopes[0], title: east))
        let writes = await http.writes
        XCTAssertEqual(writes, 0)
        await http.disconnect(true)
        let offline = try await launch()
        XCTAssertEqual(offline.navigation?.smartView, .assigned)
        XCTAssertEqual(offline.visibleRows.map(\.id), [keys[1]])
        XCTAssertEqual(offline.smartOrder?.sort, .title)
        XCTAssertEqual(offline.lists?.smart?.count(.assigned), 1)
        XCTAssertNil(offline.selection)
        offline.selection = second.key
        XCTAssertEqual(offline.selection, second.key)
        try await render(AccountPanel(model: offline, openLocal: {}), name: "assigned-retained", widths: [1140, 581, 400], dark: true)
        let restored = try XCTUnwrap(offline.workspace)
        XCTAssertEqual(restored.state.sharedReviews.map(\.project), ["shared/" + scopes[1]])
        XCTAssertEqual(restored.state.records[personal.key]?.payload, personal.payload)
        XCTAssertTrue(restored.state.pending.isEmpty)
        offline.navigate(to: initial.inbox)
        XCTAssertEqual(offline.visibleRows.map(\.id), [task])
        XCTAssertNil(offline.selection)
        await http.disconnect(false)
        offline.signOut()
        try await waitForIdle(offline)
        XCTAssertNil(offline.workspace)
    }

    func testNestedTagColorValidationCancellationAndUnionAfterOfflineReplay() async throws {
        let device = try await SharedSearchDevice.register()
        addTeardownBlock { try await device.logout() }
        let root = try directory()
        let origin = try ServerOrigin("http://127.0.0.1:55433")
        let vault = DeviceKeychain(root: root)
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: vault) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let first = SearchReplayTransport(origin: origin)
        await first.connect(dropping: false)
        let model = try await launch(first)
        model.server = origin.value
        model.email = device.email
        model.password = device.password
        model.authenticate(register: false)
        try await waitForIdle(model)
        let owner = try XCTUnwrap(model.workspace, model.status)
        let id = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + id.uuidString
        addTeardownBlock { try vault.remove(credential) }
        await first.disconnect()
        try await render(AccountPanel(model: model, openLocal: {}), name: "tags-empty", widths: [1024])
        func add(_ name: String, parent: AccountRecord? = nil, color: String? = nil) async throws -> AccountRecord {
            model.editTag(parent: parent)
            let editor = try XCTUnwrap(model.tagEditor)
            XCTAssertEqual(editor.draft.parent, parent?.key.id)
            XCTAssertEqual(editor.draft.issue, .empty)
            editor.draft.name = name
            editor.draft.color = color
            model.saveTag(editor)
            try await waitForIdle(model)
            XCTAssertNil(model.tagEditor, editor.error ?? model.status)
            return try XCTUnwrap(model.workspace?.state.records[editor.draft.key])
        }
        let parent = try await add(" Harbor ")
        let buoy = try await add("Buoys", parent: parent, color: "#4CA1FF")
        let sounding = try await add("Soundings", parent: parent)
        let top = try await add("Navigation")
        XCTAssertEqual(model.lists?.tags.map(\.key), [parent.key, buoy.key, sounding.key, top.key])
        model.editTag(parent: buoy)
        XCTAssertNil(model.tagEditor)
        model.editTag(parent)
        let rootTag = try XCTUnwrap(model.tagEditor)
        XCTAssertFalse(rootTag.draft.allowsParent)
        rootTag.draft.parent = top.key.id
        XCTAssertEqual(rootTag.draft.issue, .depth)
        model.saveTag(rootTag)
        XCTAssertTrue(model.tagEditor === rootTag)
        model.cancelTag(rootTag)
        model.editTag(buoy)
        let change = try XCTUnwrap(model.tagEditor)
        XCTAssertEqual(change.draft.color, "#4CA1FF")
        XCTAssertEqual(change.draft.parents.map(\.key), [parent.key, top.key])
        try await render(AccountTagSheet(model: model, editor: change), name: "tags-edit",
                         widths: [364], fittingHeight: 160...310)
        change.draft.name = "hArBoR"
        XCTAssertEqual(change.draft.issue, .duplicate)
        model.saveTag(change)
        XCTAssertTrue(model.tagEditor === change)
        try await render(AccountTagSheet(model: model, editor: change), name: "tags-duplicate",
                         widths: [364], fittingHeight: 160...310)
        change.draft.name = "No spaces"
        XCTAssertEqual(change.draft.issue, .invalidName)
        try await render(AccountTagSheet(model: model, editor: change).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "tags-invalid", widths: [364], fittingHeight: 160...340, dark: true)
        change.draft.name = "Discarded"
        func press(_ editor: AccountTagEditor, cancel: Bool) async throws {
            let host = NSHostingView(rootView: AccountTagSheet(model: model, editor: editor))
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(210))
            XCTAssertTrue(editableFields(in: host).contains { $0.currentEditor() != nil })
            let text = cancel ? "\u{1b}" : "\r"
            let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                     timestamp: ProcessInfo.processInfo.systemUptime,
                                                     windowNumber: window.windowNumber, context: nil,
                                                     characters: text, charactersIgnoringModifiers: text,
                                                     isARepeat: false, keyCode: cancel ? 53 : 36))
            window.sendEvent(key)
            try await Task.sleep(for: .milliseconds(165))
            try await waitForIdle(model)
            XCTAssertNil(model.tagEditor, editor.error ?? (cancel ? "Escape" : "Return"))
        }
        try await press(change, cancel: true)
        XCTAssertEqual(model.workspace?.state.records[buoy.key]?.payload, buoy.payload)
        model.editTag(sounding)
        let tint = try XCTUnwrap(model.tagEditor)
        tint.draft.name = "Depths"
        tint.draft.color = "#35D870"
        try await press(tint, cancel: false)
        XCTAssertEqual(model.workspace?.state.records[sounding.key]?.payload["sortOrder"], sounding.payload["sortOrder"])
        model.showTag(buoy.key)
        XCTAssertTrue(model.visibleRows.isEmpty)
        let context = try XCTUnwrap(model.inlineTag)
        let tag = try XCTUnwrap(model.workspace?.captureTags.first { $0.key == parent.key })
        let current = try XCTUnwrap(model.workspace)
        model.capture = CaptureDraft("Check the desk").togglingTag(tag, in: current, context: context)
        model.add()
        try await waitForIdle(model)
        let task = try XCTUnwrap(model.visibleRows.first?.record, model.status)
        XCTAssertEqual(task.payload["tagIds"], .array([.string(buoy.key.id), .string(parent.key.id)]))
        model.showTag(parent.key)
        XCTAssertEqual(model.visibleRows.map(\.id), [task.key.id])
        model.toggleTags()
        XCTAssertTrue(model.navigation?.tagsExpanded == false)
        model.toggleTags()
        try await render(AccountPanel(model: model, openLocal: {}).frame(width: 1440, height: 1000),
                         name: "tags-parent", widths: [1440], fittingHeight: 1000...1000)
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        XCTAssertEqual(restored.navigation?.tag, parent.key.id)
        XCTAssertEqual(restored.visibleRows.map(\.id), [task.key.id])
        try await render(AccountPanel(model: restored, openLocal: {}), name: "tags-offline", widths: [1024, 400], dark: true)
        try await settleOfflineRefresh(restored, transport: retry)
        await retry.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let original = await retry.replies
        XCTAssertEqual(original.count, 1)
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let final = try await launch(http)
        final.syncNow()
        try await waitForIdle(final)
        let firstAttempt = await retry.changes, replay = await http.changes
        XCTAssertEqual(firstAttempt.first, replay.first)
        let finished = try XCTUnwrap(final.workspace)
        XCTAssertTrue(finished.state.pending.isEmpty, final.status)
        XCTAssertEqual(finished.state.drafts, 0)
        XCTAssertEqual(final.navigation?.tag, parent.key.id)
        XCTAssertEqual(final.visibleRows.map(\.id), [task.key.id])
        final.showTag(sounding.key)
        XCTAssertTrue(final.visibleRows.isEmpty)
        final.showTag(buoy.key)
        XCTAssertEqual(final.visibleRows.map(\.id), [task.key.id])
        let snapshot = try await device.read("snapshot")
        let images = try XCTUnwrap(snapshot["entities"]?.array)
        XCTAssertEqual(images.count, owner.state.records.count + 5)
        for record in [parent, buoy, top, task] + Array(owner.state.records.values) {
            let value = try XCTUnwrap(images.first { $0["entityId"] == .string(record.key.id) })
            XCTAssertEqual(value["payload"], record.payload)
        }
        let edited = try XCTUnwrap(images.first { $0["entityId"] == .string(sounding.key.id) })
        var fields = try XCTUnwrap(sounding.payload.object)
        fields["name"] = .string("Depths")
        fields["color"] = .string("#35D870")
        XCTAssertEqual(edited["payload"], .object(fields))
        try await render(AccountPanel(model: final, openLocal: {}), name: "tags-synced", widths: [1140, 581])
        final.signOut()
        try await waitForIdle(final)
        XCTAssertNil(final.workspace)
    }

    func testTaskTagPickerDetailCreateBatchAddBoardSelectiveRemovalAndRestart() async throws {
        let (root, initial, session) = try await populatedAccount(tagPicker: true)
        let origin = session.profile.origin
        let vault = DeviceKeychain(root: root)
        let id = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + session.profile.account.uuidString + "/" + id.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: vault) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        let list = "B-survey"
        model.navigate(to: list)
        if model.navigation?.showsDetails != true { model.toggleListDetails() }
        XCTAssertEqual(model.visibleRows.map(\.id), ["B-green", "B-red"])
        let first = try XCTUnwrap(model.visibleRows.first?.record)
        let second = try XCTUnwrap(model.visibleRows.last?.record)
        let buoy = "B-buoys"
        XCTAssertFalse(first.supportsDescriptionEdit)
        XCTAssertEqual(second.payload["checklist"]?.array?.count, 1)
        XCTAssertEqual(model.visibleRows.map(\.tagSummary), ["Buoys", "Buoys"])
        model.selection = first.key
        func more() async throws {
            let menu = AccountTaskMenu(model: model, task: first)
            let host = NSHostingView(rootView: menu)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 42, height: 32),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(150))
            func control(_ view: NSView) -> AccountTaskMenu.Control? {
                if let button = view as? AccountTaskMenu.Control { return button }
                return view.subviews.lazy.compactMap(control).first
            }
            let options = try XCTUnwrap(control(host)?.menu)
            let choices = try XCTUnwrap(options.items.first { $0.accessibilityIdentifier() == "ReadingTags" }?.submenu)
            XCTAssertEqual(choices.items.first?.state, .on)
            XCTAssertEqual(choices.items[1].state, .off)
            let index = try XCTUnwrap(choices.items.firstIndex { $0.accessibilityIdentifier() == "EditReadingTags" })
            choices.performActionForItem(at: index)
        }
        try await more()
        let cancel = try XCTUnwrap(model.taskTags)
        cancel.query = " Bu "
        XCTAssertEqual(cancel.draft.matches(cancel.query).map(\.key.id), [buoy])
        cancel.draft.toggle(buoy)
        XCTAssertTrue(cancel.draft.checked.isEmpty)
        try await render(AccountTaskTags(model: model, picker: cancel), name: "membership-search",
                         widths: [336], fittingHeight: 220...370) { host, _ in
            XCTAssertTrue(self.editableFields(in: host).contains { $0.currentEditor() != nil })
        }
        func pressSpace() async throws {
            let host = NSHostingView(rootView: AccountTaskTags(model: model, picker: cancel))
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(210))
            XCTAssertTrue(editableFields(in: host).contains { $0.currentEditor() != nil })
            for (code, text) in [(48, "\t"), (49, " ")] {
                let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: UInt16(code)))
                window.sendEvent(key)
                try await Task.sleep(for: .milliseconds(130))
            }
            XCTAssertEqual(cancel.draft.checked, [buoy], String(describing: window.firstResponder))
            XCTAssertEqual(model.workspace?.state.records[first.key]?.payload, first.payload)
        }
        try await pressSpace()
        try await render(AccountTaskTags(model: model, picker: cancel), name: "membership-search-checked",
                         widths: [336], fittingHeight: 220...370, dark: true)
        cancel.query = "Buoys"
        XCTAssertFalse(cancel.draft.offersCreation(cancel.query))
        cancel.query = "Signal flags"
        model.createTaskTag(cancel)
        XCTAssertNil(cancel.creation)
        cancel.query = "DeckLights"
        model.createTaskTag(cancel)
        model.cancelTag(try XCTUnwrap(cancel.creation))
        let cancelHost = NSHostingView(rootView: AccountTaskTags(model: model, picker: cancel))
        let cancelWindow = NSWindow(contentRect: NSRect(origin: .zero, size: cancelHost.fittingSize),
                                    styleMask: [.titled], backing: .buffered, defer: false)
        cancelWindow.isReleasedWhenClosed = false
        cancelWindow.contentView = cancelHost
        cancelWindow.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(210))
        let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                    timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: cancelWindow.windowNumber, context: nil,
                                                    characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                                    isARepeat: false, keyCode: 53))
        cancelWindow.sendEvent(escape)
        try await Task.sleep(for: .milliseconds(120))
        cancelWindow.close()
        XCTAssertNil(model.taskTags)
        model.applyTaskTags(cancel)
        XCTAssertNil(model.taskTags)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(model.workspace?.state.records[first.key]?.payload, first.payload)
        model.chooseTaskTags(first, toggle: "B-sound")
        try await waitForIdle(model)
        XCTAssertEqual(model.visibleRows.first?.tagSummary, "Buoys · Soundings")
        model.chooseTaskTags(try XCTUnwrap(model.visibleRows.first?.record), toggle: "B-sound")
        try await waitForIdle(model)
        XCTAssertEqual(model.visibleRows.first?.tagSummary, "Buoys")
        model.chooseTaskTags(first)
        let back = try XCTUnwrap(model.taskTags)
        back.query = "Lookout"
        model.createTaskTag(back)
        let lookout = try XCTUnwrap(back.creation)
        model.saveTag(lookout)
        try await waitForIdle(model)
        XCTAssertEqual(back.draft.checked, [buoy, lookout.draft.key.id])
        model.cancelTaskTags(back)
        XCTAssertEqual(model.workspace?.state.records[lookout.draft.key]?.tagName, "Lookout")
        XCTAssertEqual(model.workspace?.state.records[first.key]?.payload, first.payload)
        model.chooseTaskTags(first)
        let detail = try XCTUnwrap(model.taskTags)
        detail.query = " DeckLights "
        model.createTaskTag(detail)
        let create = try XCTUnwrap(detail.creation)
        XCTAssertEqual(create.draft.name, "DeckLights")
        model.saveTag(create)
        try await waitForIdle(model)
        let deck = create.draft.key.id
        XCTAssertTrue(model.taskTags === detail)
        XCTAssertNil(detail.creation)
        XCTAssertEqual(detail.query, "")
        XCTAssertEqual(detail.draft.checked, [buoy, deck])
        XCTAssertEqual(model.workspace?.state.records[first.key]?.payload, first.payload)
        try await render(AccountTaskTags(model: model, picker: detail), name: "membership-created",
                         widths: [336], fittingHeight: 220...370, dark: true)
        model.applyTaskTags(detail)
        model.applyTaskTags(detail)
        try await waitForIdle(model)
        XCTAssertNil(model.taskTags, detail.error ?? model.status)
        let both = "Buoys · DeckLights"
        XCTAssertEqual(model.visibleRows.map(\.tagSummary), [both, "Buoys"])
        func shiftDown() async throws {
            let rows = AccountTaskList(model: model, workspace: try XCTUnwrap(model.workspace),
                                       navigation: try XCTUnwrap(model.navigation), showDetail: {})
            let host = NSHostingView(rootView: rows)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 340),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(245))
            let down = String(Unicode.Scalar(NSDownArrowFunctionKey)!)
            let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .shift,
                                                     timestamp: ProcessInfo.processInfo.systemUptime,
                                                     windowNumber: window.windowNumber, context: nil,
                                                     characters: down, charactersIgnoringModifiers: down,
                                                     isARepeat: false, keyCode: 125))
            window.sendEvent(key)
            try await Task.sleep(for: .milliseconds(120))
        }
        try await shiftDown()
        XCTAssertEqual(model.selectionGroup?.keys, [first.key, second.key])
        try await render(AccountPanel(model: model, openLocal: {}), name: "membership-selection", widths: [1440, 1024, 400, 340])
        model.chooseGroupTags()
        let partial = try XCTUnwrap(model.taskTags)
        partial.query = "Deck"
        XCTAssertEqual(partial.draft.checked, [buoy])
        XCTAssertEqual(partial.draft.matches(partial.query).map(\.key.id), [deck])
        try await render(AccountTaskTags(model: model, picker: partial), name: "membership-partial",
                         widths: [336], fittingHeight: 220...370)
        partial.draft.toggle(deck)
        model.applyTaskTags(partial)
        try await waitForIdle(model)
        XCTAssertEqual(model.visibleRows.map(\.tagSummary), [both, both])
        model.chooseGroupTags()
        let all = try XCTUnwrap(model.taskTags)
        XCTAssertEqual(all.draft.checked, [buoy, deck])
        try await render(AccountTaskTags(model: model, picker: all), name: "membership-all",
                         widths: [336], fittingHeight: 220...370, dark: true)
        all.query = "Beacon"
        model.createTaskTag(all)
        let beacon = try XCTUnwrap(all.creation)
        model.saveTag(beacon)
        try await waitForIdle(model)
        XCTAssertNil(model.taskTags, all.error ?? model.status)
        XCTAssertEqual(model.visibleRows.map(\.tagSummary), [both + " · Beacon", both + " · Beacon"])
        model.chooseGroupTags()
        let clear = try XCTUnwrap(model.taskTags)
        clear.draft.toggle(beacon.draft.key.id)
        model.applyTaskTags(clear)
        try await waitForIdle(model)
        XCTAssertEqual(model.visibleRows.map(\.tagSummary), [both, both])
        model.extendSelection(to: first.key, range: false)
        XCTAssertNil(model.selectionGroup)
        XCTAssertEqual(model.selection, second.key)
        model.selection = nil
        func layout(_ view: PersonalListDraft.Layout, in model: MacAccount) async throws {
            let row = try XCTUnwrap(model.lists?.projectsByID[list])
            model.editList(row)
            let edit = try XCTUnwrap(model.listEditor)
            edit.draft.layout = view
            model.saveList(edit)
            try await waitForIdle(model)
            XCTAssertNil(model.listEditor, model.status)
            XCTAssertEqual(model.lists?.boards[list] != nil, view == .board)
        }
        try await layout(.board, in: model)
        XCTAssertEqual(model.visibleRows.map(\.tagSummary), [both, both])
        try await render(AccountPanel(model: model, openLocal: {}), name: "membership-board", widths: [1140, 581])
        try await layout(.list, in: model)
        model.selection = first.key
        model.chooseTaskTags(try XCTUnwrap(model.visibleRows.first?.record))
        let remove = try XCTUnwrap(model.taskTags)
        remove.query = "Deck"
        remove.draft.toggle(deck)
        model.applyTaskTags(remove)
        try await waitForIdle(model)
        model.selection = nil
        XCTAssertEqual(model.visibleRows.map(\.tagSummary), ["Buoys", both])
        let retry = SearchReplayTransport(origin: origin)
        let restored = try await launch(retry)
        XCTAssertEqual(restored.visibleRows.map(\.tagSummary), ["Buoys", both])
        try await render(AccountPanel(model: restored, openLocal: {}), name: "membership-removed", widths: [1140, 400], dark: true)
        await retry.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let receipts = await retry.replies
        XCTAssertEqual(receipts.count, 1)
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let final = try await launch(http)
        final.syncNow()
        try await waitForIdle(final)
        let sent = await retry.changes, replay = await http.changes
        XCTAssertNotNil(sent.first)
        XCTAssertEqual(sent.first, replay.first)
        let state = try XCTUnwrap(final.workspace?.state)
        XCTAssertTrue(state.pending.isEmpty, final.status)
        XCTAssertEqual(state.drafts, 0)
        XCTAssertEqual(final.visibleRows.map(\.tagSummary), ["Buoys", both])
        for item in session.state.records.values {
            var fields = try XCTUnwrap(item.payload.object)
            if item.key == second.key { fields["tagIds"] = .array([.string(buoy), .string(deck)]) }
            XCTAssertEqual(try state.records[item.key]?.payload.encoded(), try WireValue.object(fields).encoded())
        }
        try await layout(.board, in: final)
        try await render(AccountPanel(model: final, openLocal: {}), name: "membership-synced", widths: [1140, 400])
        try await layout(.list, in: final)
        final.syncNow()
        try await waitForIdle(final)
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true, final.status)
        final.signOut()
        try await waitForIdle(final)
        XCTAssertNil(final.workspace)
        XCTAssertEqual(initial.workspace?.session, session.session)
    }

    func testTagMergeCancelConfirmNestedReferencesAndOfflineReplay() async throws {
        let (root, initial, session) = try await populatedAccount(tagMerge: true)
        let origin = session.profile.origin
        let vault = DeviceKeychain(root: root)
        let id = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + session.profile.account.uuidString + "/" + id.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: vault) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        let source = try XCTUnwrap(model.lists?.tags.first { $0.key.id == "M-harbor" })
        let target = try XCTUnwrap(model.lists?.tags.first { $0.key.id == "M-nav" })
        model.showTag(source.key)
        model.chooseTagMerge(source)
        let cancel = try XCTUnwrap(model.tagMerge)
        XCTAssertEqual(cancel.draft.candidates.map(\.key.id), ["M-nav", "M-lookout"])
        model.confirmTagMerge(cancel)
        XCTAssertTrue(model.tagMerge === cancel)
        try await render(AccountTagMergeSheet(model: model, prompt: cancel), name: "merge-disabled",
                         widths: [364], fittingHeight: 160...310)
        func exercise(_ prompt: AccountTagMerge, accept: Bool) async throws {
            let panel = AccountTagMergeSheet(model: model, prompt: prompt)
            let host = NSHostingView(rootView: panel)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(260))
            let field = try XCTUnwrap(window.firstResponder as? AccountChoiceField.Control)
            XCTAssertEqual(field.accessibilityIdentifier(), "MergeTarget")
            XCTAssertEqual(field.numberOfItems, 3)
            func press(_ code: UInt16, _ characters: String) async throws {
                let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil,
                                                        characters: characters, charactersIgnoringModifiers: characters,
                                                        isARepeat: false, keyCode: code))
                window.sendEvent(key)
                try await Task.sleep(for: .milliseconds(120))
            }
            if accept {
                try await press(125, "\u{f701}")
                XCTAssertTrue(prompt.draft.destination != nil)
                XCTAssertEqual(prompt.draft.target, target.key.id)
                try await press(126, "\u{f700}")
                XCTAssertFalse(prompt.draft.destination != nil)
                try await press(125, "\u{f701}")
                XCTAssertTrue(prompt.draft.destination != nil)
                try await press(36, "\r")
            } else {
                try await press(53, "\u{1b}")
            }
            try await waitForIdle(model)
            XCTAssertNil(model.tagMerge)
        }
        cancel.draft.target = "M-nav"
        try await render(AccountTagMergeSheet(model: model, prompt: cancel), name: "merge-ready",
                         widths: [364], fittingHeight: 160...310)
        try await exercise(cancel, accept: false)
        model.confirmTagMerge(cancel)
        XCTAssertEqual(model.navigation?.tag, source.key.id)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.chooseTagMerge(source)
        let prompt = try XCTUnwrap(model.tagMerge)
        try await render(AccountTagMergeSheet(model: model, prompt: prompt).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "merge-russian", widths: [364], fittingHeight: 160...335, dark: true)
        try await exercise(prompt, accept: true)
        let saved = try XCTUnwrap(model.workspace?.state)
        XCTAssertEqual(saved.pending, [source.key])
        XCTAssertTrue(saved.records[source.key]?.deleted == true)
        XCTAssertEqual(model.navigation?.tag, target.key.id)
        let pending = try XCTUnwrap(model.lists?.tags.first { $0.key.id == "M-buoys" })
        XCTAssertEqual(pending.tagParent, target.key.id)
        XCTAssertEqual(model.visibleRows.filter { $0.id == "M-green" }.count, 1)
        XCTAssertEqual(model.visibleRows.filter { $0.id == "M-red" }.count, 1)
        let titles = ["Check the desk", "Daily watch", "Survey the green buoy", "Survey the red buoy"]
        XCTAssertEqual(model.visibleRows.compactMap { $0.record.title }, titles)
        try await render(AccountPanel(model: model, openLocal: {}), name: "merge-local", widths: [1440, 400])
        let retry = SearchReplayTransport(origin: origin)
        let reopened = try await launch(retry)
        let local = try XCTUnwrap(reopened.workspace)
        XCTAssertEqual(reopened.navigation?.tag, target.key.id)
        XCTAssertEqual(try local.state.records.mapValues { try $0.payload.encoded() },
                       try saved.records.mapValues { try $0.payload.encoded() })
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "merge-offline", widths: [1024, 581], dark: true)
        try await waitForIdle(reopened)
        await retry.connect(dropping: true)
        reopened.syncNow()
        try await waitForIdle(reopened)
        let writes = await retry.changes, receipts = await retry.replies
        XCTAssertEqual(receipts.count, 1)
        let operations = try XCTUnwrap(WireValue.parse(XCTUnwrap(writes.first))["mutations"]?.array)
        XCTAssertEqual(operations.count, 1)
        XCTAssertEqual(operations.first?["operation"], .string("mergeTag"))
        XCTAssertEqual(operations.first?["entityId"], .string(source.key.id))
        XCTAssertEqual(operations.first?["payload"], .object(["targetId": .string(target.key.id)]))
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let final = try await launch(http)
        final.syncNow()
        try await waitForIdle(final)
        let replay = await http.changes
        XCTAssertEqual(writes.first, replay.first)
        let state = try XCTUnwrap(final.workspace?.state)
        XCTAssertTrue(state.pending.isEmpty, final.status)
        XCTAssertEqual(state.drafts, 0)
        XCTAssertEqual(final.navigation?.tag, target.key.id)
        for (key, record) in local.state.records {
            XCTAssertEqual(try (state.records[key]?.payload ?? .null).encoded(), try record.payload.encoded(), key.id)
        }
        try await render(AccountPanel(model: final, openLocal: {}), name: "merge-saved", widths: [1140, 400])
        XCTAssertEqual(final.visibleRows.compactMap { $0.record.title }, titles)
        let finalRows = final.visibleRows.map(\.id)
        final.signOut()
        try await waitForIdle(final)
        XCTAssertNil(final.workspace)
        XCTAssertEqual(initial.workspace?.session, session.session)
        let (_, clean, snapshot) = try await populatedAccount(tagMerge: true)
        clean.showTag(target.key)
        XCTAssertEqual(clean.navigation?.tag, target.key.id)
        XCTAssertNil(snapshot.state.records[source.key])
        XCTAssertEqual(clean.visibleRows.map(\.id), finalRows)
        clean.signOut()
        try await waitForIdle(clean)
    }

    func testTagRemovalSiblingKeyboardDragCancelAndDeletionAfterFreshDownload() async throws {
        let (root, initial, session) = try await populatedAccount(tagRemoval: true)
        let origin = session.profile.origin
        func launch(_ root: URL, _ service: SearchReplayTransport) async throws -> MacAccount {
            let vault = DeviceKeychain(root: root)
            let id = try Installation(root: root).device(for: origin, create: false)
            let credential = origin.directory + "/" + session.profile.account.uuidString + "/" + id.uuidString
            addTeardownBlock { try vault.remove(credential) }
            let client = AccountClient(root: root, vault: vault) { _ in service }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let service = SearchReplayTransport(origin: origin)
        let model = try await launch(root, service)
        let parent = try XCTUnwrap(model.lists?.tags.first { $0.key.id == "D-parent" })
        let left = try XCTUnwrap(model.lists?.tags.first { $0.key.id == "D-left" })
        let right = try XCTUnwrap(model.lists?.tags.first { $0.key.id == "D-right" })
        let original = ["D-parent", "D-left", "D-right", "D-root"]
        let moved = ["D-parent", "D-right", "D-left", "D-root"]
        model.showTag(right.key)
        func reorder() async throws {
            var dismissed = false
            let view = NSHostingView(rootView: AccountSidebar(model: model, compact: true, requestRemoval: { _ in }, close: { dismissed = true })
                .frame(width: 244, height: 660).background(Color(nsColor: .windowBackgroundColor)))
            let host = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 244, height: 660),
                                styleMask: [.titled], backing: .buffered, defer: false)
            host.isReleasedWhenClosed = false
            host.contentView = view
            host.makeKeyAndOrderFront(nil)
            defer { host.close() }
            try await Task.sleep(for: .milliseconds(260))
            func capture(_ name: String) throws {
                guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
                let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: rep)
                let bytes = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                try bytes.write(to: URL(filePath: path).appending(path: "siblings-" + name + ".png"), options: .withoutOverwriting)
            }
            func key(_ text: String, _ code: UInt16, mods: NSEvent.ModifierFlags = []) async throws {
                let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods,
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: host.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
                host.sendEvent(event)
                try await Task.sleep(for: .milliseconds(160))
                try await waitForIdle(model)
            }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) async throws {
                let point = view.convert(CGPoint(x: 100, y: view.isFlipped ? y : view.bounds.height - y), to: nil)
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                            timestamp: ProcessInfo.processInfo.systemUptime,
                                                            windowNumber: host.windowNumber, context: nil,
                                                            eventNumber: 1, clickCount: 1, pressure: 1))
                host.sendEvent(event)
                try await Task.sleep(for: .milliseconds(110))
            }
            try capture("initial")
            try await key("\u{f700}", 126, mods: [.command, .option])
            XCTAssertEqual(model.lists?.tags.map(\.key.id), moved)
            try capture("up")
            // In this compact fixture Filters has one 32 pt heading and one
            // 37 pt row above Tags. Grab Mechanical, drop below Electrical.
            XCTAssertEqual(model.savedFilters.map(\.name), ["Electrical inspections"])
            let mechanical: CGFloat = 300
            let electrical: CGFloat = 346
            try await mouse(.leftMouseDown, mechanical)
            try await mouse(.leftMouseDragged, mechanical + 12)
            try await mouse(.leftMouseDragged, electrical)
            try capture("preview")
            try await key("\u{1b}", 53)
            try await mouse(.leftMouseUp, electrical)
            try await waitForIdle(model)
            XCTAssertEqual(model.lists?.tags.map(\.key.id), moved)
            XCTAssertFalse(dismissed)
            try capture("cancel")
            try await mouse(.leftMouseDown, mechanical)
            try await mouse(.leftMouseDragged, mechanical + 12)
            try await mouse(.leftMouseDragged, electrical)
            try await mouse(.leftMouseUp, electrical)
            try await waitForIdle(model)
            XCTAssertEqual(model.lists?.tags.map(\.key.id), original)
            try capture("drop")
        }
        XCTAssertEqual(model.lists?.tags.map(\.key.id), original)
        try await reorder()
        let current = try XCTUnwrap(model.workspace?.state.records[right.key])
        model.moveListEntry(try XCTUnwrap(PersonalListMove(moving: current, down: false)))
        try await waitForIdle(model)
        XCTAssertEqual(model.lists?.tags.map(\.key.id), moved)
        await service.connect(dropping: false)
        model.syncNow()
        try await waitForIdle(model)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true, model.status)
        XCTAssertEqual(model.workspace?.state.records[right.key]?.version, 4)
        XCTAssertEqual(model.workspace?.state.records[right.key]?.tagParent, parent.key.id)
        model.signOut()
        try await waitForIdle(model)
        XCTAssertNil(model.workspace)
        XCTAssertEqual(initial.workspace?.session, session.session)
        let (nextRoot, _, pulled) = try await populatedAccount(tagRemoval: true)
        let retry = SearchReplayTransport(origin: origin)
        let local = try await launch(nextRoot, retry)
        XCTAssertEqual(local.lists?.tags.map(\.key.id), moved)
        local.showTag(parent.key)
        XCTAssertEqual(local.visibleRows.map(\.id), ["D-panel", "D-voltage"])
        let electrical = try XCTUnwrap(pulled.state.records[left.key])
        local.requestTagRemoval(electrical)
        let cancel = try XCTUnwrap(local.tagRemoval)
        try await render(AccountTagRemovalSheet(model: local, prompt: cancel), name: "siblings-confirm",
                         widths: [350], fittingHeight: 115...185)
        local.cancelTagRemoval(cancel)
        local.confirmTagRemoval(cancel)
        XCTAssertTrue(local.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(local.lists?.tags.map(\.key.id), moved)
        local.requestTagRemoval(electrical)
        let prompt = try XCTUnwrap(local.tagRemoval)
        try await render(AccountTagRemovalSheet(model: local, prompt: prompt).environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "siblings-russian", widths: [350], fittingHeight: 115...205, dark: true)
        local.confirmTagRemoval(prompt)
        local.confirmTagRemoval(prompt)
        try await waitForIdle(local)
        XCTAssertNil(local.tagRemoval, prompt.error ?? local.status)
        XCTAssertEqual(local.visibleRows.map(\.id), ["D-panel"])
        XCTAssertEqual(local.visibleRows.first?.tagSummary, "Mechanical")
        try await render(AccountPanel(model: local, openLocal: {}), name: "siblings-removed", widths: [1024, 400])
        try await waitForIdle(local)
        await retry.connect(dropping: true)
        local.syncNow()
        try await waitForIdle(local)
        let requests = await retry.changes, receipts = await retry.replies
        XCTAssertEqual(receipts.count, 1)
        let operations = try XCTUnwrap(WireValue.parse(XCTUnwrap(requests.first))["mutations"]?.array)
        XCTAssertEqual(operations.count, 1)
        XCTAssertEqual(operations.first?["operation"], .string("delete"))
        XCTAssertEqual(operations.first?["entityId"], .string(left.key.id))
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let restored = try await launch(nextRoot, http)
        restored.syncNow()
        try await waitForIdle(restored)
        let replay = await http.changes
        XCTAssertEqual(replay.first, requests.first)
        XCTAssertTrue(restored.workspace?.state.pending.isEmpty == true, restored.status)
        XCTAssertEqual(restored.workspace?.state.drafts, 0)
        restored.signOut()
        try await waitForIdle(restored)
        let (_, clean, snapshot) = try await populatedAccount(tagRemoval: true)
        clean.showTag(parent.key)
        XCTAssertEqual(clean.lists?.tags.map(\.key.id), ["D-parent", "D-right", "D-root"])
        XCTAssertEqual(clean.visibleRows.map(\.id), ["D-panel"])
        XCTAssertNil(snapshot.state.records[left.key])
        for (key, row) in pulled.state.records {
            if key == left.key || key.kind == "viewSort" { continue }
            var fields = try XCTUnwrap(row.payload.object)
            if key.id == "D-panel" { fields["tagIds"] = .array([.string(right.key.id)]) }
            if key.id == "D-voltage" { fields["tagIds"] = .array([]) }
            XCTAssertEqual(try snapshot.state.records[key]?.payload.encoded(), try WireValue.object(fields).encoded())
        }
        try await render(AccountPanel(model: clean, openLocal: {}), name: "siblings-reloaded", widths: [1140, 581])
        clean.signOut()
        try await waitForIdle(clean)
    }

    func testBoardDisplayLocalOptionsDatesDraftsAndIndependentDownload() async throws {
        let (root, first, owner) = try await populatedAccount(boardOptions: true)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        XCTAssertEqual(first.workspace?.session, owner.session)
        let http = SearchReplayTransport(origin: origin)
        let day = try XCTUnwrap(AccountDay("2026-03-02"))
        let now = try XCTUnwrap(Calendar(identifier: .gregorian).date(from:
            DateComponents(timeZone: .current, year: 2026, month: 3, day: 2, hour: 9)))
        func launch() async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.localNow = { now }
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch()
        let defaults = AccountBoardDisplay()
        let saved = AccountBoardDisplay(size: .small, countdown: true, showsInput: true)
        XCTAssertEqual(model.boardDisplay, defaults)
        model.editBoardOptions()
        XCTAssertNil(model.boardOptions)
        model.navigate(to: "O-log")
        let lanes = try XCTUnwrap(model.lists?.boards["O-log"]?.lanes)
        let en = Locale(identifier: "en_US"), ru = Locale(identifier: "ru_RU")
        let clock = AccountClock(zone: .current)
        func schedule(_ id: String) throws -> AccountSchedule {
            let row = try XCTUnwrap(lanes.flatMap(\.cards).first { $0.id == id })
            return try XCTUnwrap(row.record.schedule(clock: clock))
        }
        let range = try schedule("O-early")
        let due = try schedule("O-due")
        let timed = try schedule("O-timed")
        XCTAssertEqual(defaults.caption(range, today: day, locale: en), "3/5/2026")
        XCTAssertEqual(defaults.caption(timed, today: day, locale: ru), "03.03.2026 00:00")
        XCTAssertEqual(saved.caption(range, today: day, locale: en), "+3 d")
        XCTAssertEqual(saved.caption(range, today: day, locale: ru), "+3 дн.")
        XCTAssertEqual(saved.caption(timed, today: day, locale: en), "Tomorrow")
        XCTAssertEqual(saved.caption(due, today: day, locale: en), "Today")
        XCTAssertEqual(saved.caption(due, today: timed.listDate.day, locale: ru), "Вчера")
        XCTAssertEqual(saved.caption(due, today: range.listDate.day, locale: en), "-3 d")
        func frame(_ account: MacAccount, _ name: String, _ width: Int, _ height: Int,
                   _ expected: CGFloat, dark: Bool = false) async throws {
            let panel = AccountPanel(model: account, openLocal: {}).frame(width: CGFloat(width), height: CGFloat(height))
                .environment(\.locale, dark ? ru : en)
            try await render(panel, name: "options-" + name, widths: [width], fittingHeight: height...height, dark: dark) { view, _ in
                for lane in lanes {
                    let box = try XCTUnwrap(account.boardDrop.frames[.lane(lane.target)])
                    XCTAssertEqual(box.width, expected, accuracy: 0.5)
                }
                let inputs = self.editableFields(in: view).filter {
                    $0.accessibilityIdentifier().hasPrefix("board-input-")
                }
                XCTAssertEqual(inputs.count, account.boardDisplay.showsInput ? 2 : 0)
            }
        }
        try await frame(model, "medium", 1440, 900, 282)
        model.editBoardOptions()
        let options = try XCTUnwrap(model.boardOptions)
        let panel = AccountBoardOptions(model: model, owner: options).environment(\.locale, en)
        try await render(panel, name: "options-initial", widths: [472], fittingHeight: 240...260)
        try await operateBoardOptions(model, options)
        XCTAssertNil(model.boardOptions)
        XCTAssertEqual(model.boardDisplay, saved)
        model.setBoardDisplay(defaults, owner: options)
        XCTAssertEqual(model.boardDisplay, saved)
        try await frame(model, "small", 1024, 768, 242)
        let reopened = try await launch()
        XCTAssertEqual(reopened.currentBoard, "O-log")
        XCTAssertEqual(reopened.boardDisplay, saved)
        XCTAssertFalse(reopened.navigationError)
        try await frame(reopened, "reopened", 1024, 768, 242)
        try await frame(reopened, "compact", 400, 400, 242, dark: true)
        reopened.editBoardOptions()
        let next = try XCTUnwrap(reopened.boardOptions)
        let restored = AccountBoardOptions(model: reopened, owner: next).environment(\.locale, ru)
        try await render(restored, name: "options-saved", widths: [472], fittingHeight: 240...260, dark: true)
        reopened.setBoardDisplay(defaults, owner: options)
        XCTAssertEqual(reopened.boardDisplay, saved)
        reopened.setBoardDisplay(.init(size: .large), owner: next)
        reopened.closeBoardOptions(next)
        reopened.toggleListDetails()
        try await frame(reopened, "large", 1440, 900, 342)
        let large = try await launch()
        XCTAssertEqual(large.boardDisplay, AccountBoardDisplay(size: .large))
        try await frame(large, "large-ru", 1024, 768, 342, dark: true)
        try await checkBoardInputs(large)
        let snapshot = try XCTUnwrap(large.workspace).state
        XCTAssertTrue(snapshot.pending.isEmpty)
        XCTAssertEqual(snapshot.records.count, 10)
        for (key, before) in owner.state.records {
            XCTAssertEqual(snapshot.records[key]?.version, before.version)
            XCTAssertEqual(try snapshot.records[key]?.payload.encoded(), try before.payload.encoded())
        }
        let writes = await http.changes
        XCTAssertTrue(writes.isEmpty)
        await http.connect(dropping: false)
        large.signOut()
        try await waitForIdle(large)
        let (_, clean, independent) = try await populatedAccount(boardOptions: true)
        XCTAssertEqual(independent.profile, owner.profile)
        XCTAssertEqual(clean.boardDisplay, defaults)
        XCTAssertTrue(independent.state.pending.isEmpty)
        clean.signOut()
        try await waitForIdle(clean)
    }

    private func operateBoardOptions(_ model: MacAccount, _ owner: BoardOptionsOwner) async throws {
        let panel = AccountBoardOptions(model: model, owner: owner).environment(\.locale, Locale(identifier: "en_US"))
        let view = NSHostingView(rootView: panel)
        let host = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                            styleMask: [.titled], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.contentView = view
        host.makeKeyAndOrderFront(nil)
        defer { host.close() }
        try await Task.sleep(for: .milliseconds(180))
        func popup(_ view: NSView, _ name: String) -> AccountChoiceField.Control? {
            if let button = view as? AccountChoiceField.Control, button.accessibilityIdentifier() == name { return button }
            return view.subviews.lazy.compactMap { popup($0, name) }.first
        }
        func key(_ value: String, _ code: UInt16) async throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: host.windowNumber, context: nil,
                characters: value, charactersIgnoringModifiers: value, isARepeat: false, keyCode: code))
            host.sendEvent(event)
            try await Task.sleep(for: .milliseconds(100))
        }
        let size = try XCTUnwrap(popup(view, "BoardSize"))
        let date = try XCTUnwrap(popup(view, "BoardShowDateBy"))
        XCTAssertTrue(host.makeFirstResponder(size))
        try await key("\u{f729}", 115)
        XCTAssertEqual(size.titleOfSelectedItem, "Small")
        XCTAssertTrue(host.makeFirstResponder(date))
        try await key("\u{f72b}", 119)
        XCTAssertEqual(date.titleOfSelectedItem, "Countdown")
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: 58, y: 44),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: host.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            host.sendEvent(event)
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertTrue(model.boardDisplay.showsInput)
        try await key(" ", 49)
        XCTAssertFalse(model.boardDisplay.showsInput)
        try await key(" ", 49)
        XCTAssertTrue(model.boardDisplay.showsInput)
        try await key("\u{1b}", 53)
    }

    private func checkBoardInputs(_ model: MacAccount) async throws {
        let workspace = try XCTUnwrap(model.workspace)
        let board = try XCTUnwrap(model.lists?.boards["O-log"])
        let view = NSHostingView(rootView: AccountBoard(model: model, workspace: workspace, board: board, showDetail: {}))
        let host = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 520),
                            styleMask: [.titled], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.contentView = view
        host.makeKeyAndOrderFront(nil)
        defer { host.close() }
        func change(_ visible: Bool) async throws {
            model.editBoardOptions()
            let owner = try XCTUnwrap(model.boardOptions)
            var display = model.boardDisplay
            display.showsInput = visible
            model.setBoardDisplay(display, owner: owner)
            model.closeBoardOptions(owner)
            try await Task.sleep(for: .milliseconds(130))
        }
        func field(_ suffix: String) throws -> NSTextField {
            try XCTUnwrap(editableFields(in: view).first { $0.accessibilityIdentifier() == "board-input-O-" + suffix })
        }
        try await change(true)
        for (suffix, draft) in [("watch", "Leave unfinished"), ("next", "Discard this")] {
            let title = try field(suffix)
            XCTAssertTrue(host.makeFirstResponder(title))
            let input = try XCTUnwrap(title.currentEditor() as? NSTextView)
            input.insertText(draft, replacementRange: input.selectedRange())
            try await Task.sleep(for: .milliseconds(100))
        }
        try await change(false)
        XCTAssertTrue(editableFields(in: view).isEmpty)
        try await change(true)
        XCTAssertEqual(try field("watch").stringValue, "Leave unfinished")
        let other = try field("next")
        XCTAssertEqual(other.stringValue, "Discard this")
        XCTAssertTrue(host.makeFirstResponder(other))
        let input = try XCTUnwrap(other.currentEditor() as? NSTextView)
        input.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertEqual(try field("next").stringValue, "")
        XCTAssertEqual(try field("watch").stringValue, "Leave unfinished")
    }

    func testBoardColumnRenameCancellationValidationAndIndependentDownload() async throws {
        let (root, initial, session) = try await populatedAccount(boardColumns: true)
        let origin = session.profile.origin
        let vault = DeviceKeychain(root: root)
        let id = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + session.profile.account.uuidString + "/" + id.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: vault) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        let list = "B-log"
        model.navigate(to: list)
        let view = NSHostingView(rootView: AccountPanel(model: model, openLocal: {}).background(Color(nsColor: .windowBackgroundColor)))
        let host = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900),
                            styleMask: [.titled], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.contentView = view
        host.appearance = NSAppearance(named: .aqua)
        host.makeKeyAndOrderFront(nil)
        defer { host.close() }
        func settle() async throws {
            try await Task.sleep(for: .milliseconds(150))
            try await waitForIdle(model)
            view.layoutSubtreeIfNeeded()
        }
        func input(_ name: String) async throws {
            try await settle()
            let field = try XCTUnwrap(editableFields(in: view).first { $0.currentEditor() != nil })
            let text = try XCTUnwrap(field.currentEditor() as? NSTextView)
            text.selectAll(nil)
            text.insertText(name, replacementRange: text.selectedRange())
            try await settle()
            XCTAssertEqual(model.sectionEditor?.draft.name, name)
        }
        func press(_ text: String, _ code: UInt16) async throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: host.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
            host.sendEvent(event)
            try await settle()
        }
        func capture(_ name: String) async throws {
            try await settle()
            guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try data.write(to: URL(filePath: path).appending(path: "column-" + name + ".png"), options: .withoutOverwriting)
        }
        try await settle()
        let before = try XCTUnwrap(model.lists?.boards[list]?.lanes.first)
        let column = try XCTUnwrap(before.target.column)
        XCTAssertEqual(before.cards.map(\.id), ["B-early", "B-later", "B-move"])
        XCTAssertEqual(before.name, "On watch")
        try await capture("before")
        func heading(_ view: NSView) -> NSView? {
            if view is BoardHeadingInput.Caption, view.toolTip == "On watch" { return view }
            return view.subviews.lazy.compactMap(heading).first
        }
        let title = try XCTUnwrap(heading(view))
        XCTAssertGreaterThan(title.bounds.width, 32)
        let center = title.convert(CGPoint(x: title.bounds.midX, y: title.bounds.midY), to: nil)
        let parent = try XCTUnwrap(view.superview)
        XCTAssertTrue(view.hitTest(parent.convert(center, from: nil)) === title)
        for count in 1...2 {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: center,
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: host.windowNumber,
                    context: nil, eventNumber: count, clickCount: count, pressure: 1))
                host.sendEvent(event)
                try await Task.sleep(for: .milliseconds(30))
            }
        }
        try await settle()
        let editor = try XCTUnwrap(model.sectionEditor)
        XCTAssertEqual(editor.draft.key, column)
        XCTAssertTrue(editor.draft.isBoardRename)
        XCTAssertEqual(editor.draft.name, before.name)
        try await input("Discarded rename")
        try await capture("cancel")
        try await press("\u{1b}", 53)
        XCTAssertNil(model.sectionEditor)
        XCTAssertTrue(try XCTUnwrap(model.workspace).state.pending.isEmpty)
        model.renameColumn(before)
        try await input("   ")
        try await press("\r", 36)
        XCTAssertEqual(model.sectionEditor?.issue, .empty)
        try await input("Next watch")
        try await press("\r", 36)
        XCTAssertEqual(model.sectionEditor?.issue, .duplicate)
        try await capture("duplicate")
        try await input("Shift/2")
        try await press("\r", 36)
        XCTAssertEqual(model.sectionEditor?.issue, .invalidName)
        host.setContentSize(NSSize(width: 400, height: 500))
        host.appearance = NSAppearance(named: .darkAqua)
        try await capture("invalid")
        try await input("  Morning watch  ")
        try await press("\r", 36)
        XCTAssertNil(model.sectionEditor)
        let renamed = try XCTUnwrap(model.lists?.boards[list]?.lanes.first)
        XCTAssertEqual(renamed.name, "Morning watch")
        XCTAssertEqual(renamed.id, before.id)
        XCTAssertEqual(renamed.cards.map(\.id), before.cards.map(\.id))
        XCTAssertEqual(try XCTUnwrap(model.workspace).state.pending, [column])
        try await capture("saved")
        model.renameColumn(before)
        XCTAssertNil(model.sectionEditor)
        host.orderOut(nil)
        model.chooseSectionDestination(column, fromList: false)
        let picker = try XCTUnwrap(model.sectionTransfer)
        picker.search = "missing"
        XCTAssertTrue(picker.options.isEmpty)
        picker.search = "Inbox"
        XCTAssertEqual(picker.options.map(\.key.id), [session.inbox])
        model.closeSectionTransfer(picker)
        model.transferSection(picker, to: try XCTUnwrap(picker.options.first?.key))
        XCTAssertNil(model.sectionTransfer)
        model.requestSectionRemoval(column, fromList: false)
        let removal = try XCTUnwrap(model.sectionRemoval)
        XCTAssertEqual(removal.draft.choices, [.trashBoard, .move])
        model.cancelSectionRemoval(removal)
        model.confirmSectionRemoval(removal)
        XCTAssertNil(model.sectionRemoval)
        func check(_ model: MacAccount) throws {
            let state = try XCTUnwrap(model.workspace?.state)
            XCTAssertEqual(state.records.count, session.state.records.count)
            for (key, record) in session.state.records {
                if key == column {
                    var fields = try XCTUnwrap(record.payload.object)
                    fields["name"] = .string("Morning watch")
                    XCTAssertEqual(try state.records[key]?.payload.encoded(), try WireValue.object(fields).encoded())
                } else {
                    XCTAssertEqual(state.records[key]?.version, record.version)
                    XCTAssertEqual(try state.records[key]?.payload.encoded(), try record.payload.encoded())
                }
            }
        }
        try check(model)
        let retry = SearchReplayTransport(origin: origin)
        let reopened = try await launch(retry)
        try check(reopened)
        XCTAssertEqual(try XCTUnwrap(reopened.workspace).state.pending, [column])
        await retry.connect(dropping: true)
        reopened.syncNow()
        try await waitForIdle(reopened)
        let writes = await retry.changes, receipts = await retry.replies
        XCTAssertEqual(receipts.count, 1)
        let online = SearchReplayTransport(origin: origin)
        await online.connect(dropping: false)
        let final = try await launch(online)
        final.syncNow()
        try await waitForIdle(final)
        let replay = await online.changes
        XCTAssertEqual(writes, replay)
        XCTAssertEqual(replay.count, 1)
        try check(final)
        XCTAssertTrue(try XCTUnwrap(final.workspace).state.pending.isEmpty, final.status)
        XCTAssertEqual(final.workspace?.state.drafts, 0)
        final.signOut()
        try await waitForIdle(final)
        let (_, clean, _) = try await populatedAccount(boardColumns: true)
        clean.navigate(to: list)
        try check(clean)
        XCTAssertEqual(clean.workspace?.state.records[column]?.version, 2)
        XCTAssertEqual(clean.visibleRows.map(\.id), before.cards.map(\.id))
        try await render(AccountPanel(model: clean, openLocal: {}), name: "column-clean", widths: [1440, 1024, 400])
        clean.signOut()
        try await waitForIdle(clean)
        XCTAssertEqual(initial.workspace?.session, session.session)
    }

    func testListSectionNameKeyboardRejectFoldRenameBoardAndRetry() async throws {
        let (root, initial, session) = try await populatedAccount(sectionNames: true)
        let origin = session.profile.origin
        let vault = DeviceKeychain(root: root)
        let id = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + session.profile.account.uuidString + "/" + id.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: vault) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        let list = "H-log"
        model.navigate(to: list)
        func order() throws -> PersonalListOrder { try XCTUnwrap(model.lists?.orders[list]) }
        var rows = ["H-plan", "H-sign", "H-list"]
        XCTAssertEqual(model.visibleRows.map(\.id), rows)
        let view = NSHostingView(rootView: AccountPanel(model: model, openLocal: {}).background(Color(nsColor: .windowBackgroundColor)))
        let host = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900),
                            styleMask: [.titled], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.contentView = view
        host.appearance = NSAppearance(named: .aqua)
        host.makeKeyAndOrderFront(nil)
        defer { host.close() }
        func settle() async throws {
            try await Task.sleep(for: .milliseconds(150))
            try await waitForIdle(model)
            view.layoutSubtreeIfNeeded()
        }
        func input(_ name: String) async throws {
            try await settle()
            let field = try XCTUnwrap(editableFields(in: view).first { $0.currentEditor() != nil })
            let text = try XCTUnwrap(field.currentEditor() as? NSTextView)
            text.selectAll(nil)
            text.insertText(name, replacementRange: text.selectedRange())
            try await settle()
            XCTAssertEqual(model.sectionEditor?.draft.name, name)
        }
        func press(_ text: String, _ code: UInt16) async throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: host.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
            host.sendEvent(event)
            try await settle()
        }
        func capture(_ name: String) async throws {
            try await settle()
            guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try data.write(to: URL(filePath: path).appending(path: "heading-" + name + ".png"), options: .withoutOverwriting)
        }
        try await settle()
        model.editSection(try order())
        try await input("Discarded section")
        try await capture("cancel")
        try await press("\u{1b}", 53)
        XCTAssertNil(model.sectionEditor)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.editSection(try order())
        try await input("  ")
        model.navigate(to: session.inbox)
        try await settle()
        XCTAssertNil(model.sectionEditor)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.navigate(to: list)
        try await settle()
        host.setContentSize(NSSize(width: 1024, height: 768))
        model.editSection(try order())
        try await settle()
        try await press("\r", 36)
        XCTAssertEqual(model.sectionEditor?.issue, .empty)
        try await input("Deck")
        XCTAssertNil(model.sectionEditor?.issue)
        try await press("\r", 36)
        XCTAssertEqual(model.sectionEditor?.issue, .duplicate)
        try await capture("duplicate")
        try await input("Bad/name")
        try await press("\r", 36)
        XCTAssertEqual(model.sectionEditor?.issue, .invalidName)
        host.setContentSize(NSSize(width: 400, height: 400))
        host.appearance = NSAppearance(named: .darkAqua)
        try await capture("invalid")
        try await input(" Desk inspections ")
        let added = try XCTUnwrap(model.sectionEditor?.draft.key)
        try await capture("draft")
        try await press("\r", 36)
        XCTAssertNil(model.sectionEditor)
        XCTAssertEqual(try order().columns.map(\.key.id), ["H-desk", "H-deck", added.id])
        host.setContentSize(NSSize(width: 1024, height: 768))
        try await capture("added")
        model.moveSection(try order(), id: added.id, beside: "H-deck", after: false)
        try await settle()
        let ids = ["H-desk", added.id, "H-deck"]
        XCTAssertEqual(try order().columns.map(\.key.id), ids)
        model.editSection(try order(), editing: "H-desk")
        try await input("  ")
        try await press("\r", 36)
        XCTAssertEqual(model.sectionEditor?.issue, .empty)
        XCTAssertEqual(try order().columns.first?.payload["name"], .string("Desk"))
        try await capture("blank")
        try await input("Dock inspections")
        XCTAssertTrue(host.makeFirstResponder(nil))
        try await settle()
        XCTAssertNil(model.sectionEditor)
        XCTAssertEqual(try order().columns.first?.payload["name"], .string("Dock inspections"))
        model.addInSection(.column(added.id))
        try await settle()
        XCTAssertEqual(model.sectionCapture?.target.column, added)
        let discarded = try XCTUnwrap(host.firstResponder as? NSTextView)
        discarded.insertText("Cancelled inspection", replacementRange: discarded.selectedRange())
        try await press("\u{1b}", 53)
        XCTAssertEqual(model.title, "")
        XCTAssertNil(model.sectionCapture)
        model.addInSection(.column("H-desk"))
        try await settle()
        XCTAssertEqual(model.sectionCapture?.target.column?.id, "H-desk")
        try await press("\u{1b}", 53)
        XCTAssertNil(model.sectionCapture)
        model.addInSection(.column(added.id))
        try await settle()
        let quick = try XCTUnwrap(host.firstResponder as? NSTextView)
        quick.insertText("Read voltmeter", replacementRange: quick.selectedRange())
        try await capture("capture")
        XCTAssertEqual(model.title, "Read voltmeter")
        try await press("\r", 36)
        XCTAssertNil(model.sectionCapture)
        XCTAssertEqual(model.title, "")
        let meter = try XCTUnwrap(model.visibleRows.first { $0.record.title == "Read voltmeter" })
        XCTAssertEqual(meter.record.taskSectionID, added.id)
        rows.insert(meter.id, at: 2)
        model.toggleSection(.column("H-desk"))
        try await capture("folded")
        XCTAssertEqual(model.visibleRows.map(\.id), [meter.id, "H-list"])
        model.toggleSection(.column("H-desk"))
        try await settle()
        XCTAssertEqual(model.visibleRows.map(\.id), rows)
        host.orderOut(nil)
        func layout(_ view: PersonalListDraft.Layout) async throws {
            model.editList(try XCTUnwrap(model.lists?.projectsByID[list]))
            let edit = try XCTUnwrap(model.listEditor)
            edit.draft.layout = view
            model.saveList(edit)
            try await waitForIdle(model)
            XCTAssertNil(model.listEditor, model.status)
        }
        try await layout(.board)
        let board = try XCTUnwrap(model.lists?.boards[list])
        let names = ["Dock inspections", "Desk inspections", "Deck"]
        XCTAssertEqual(board.lanes.map(\.id), ids)
        XCTAssertEqual(board.lanes.compactMap(\.name), names)
        XCTAssertEqual(Set(board.lanes.flatMap { $0.cards.map(\.id) }), Set(rows))
        try await render(AccountPanel(model: model, openLocal: {}), name: "heading-board", widths: [1140, 581])
        try await layout(.list)
        XCTAssertEqual(try order().columns.map(\.key.id), ids)
        XCTAssertEqual(model.visibleRows.map(\.id), rows)
        model.toggleSection(.column("H-desk"))
        try await waitForIdle(model)
        let saved = try XCTUnwrap(model.workspace?.state)
        XCTAssertEqual(Set(saved.pending.map(\.id)), [added.id, "H-desk", list, meter.id])
        let retry = SearchReplayTransport(origin: origin)
        let reopened = try await launch(retry)
        XCTAssertEqual(reopened.visibleRows.map(\.id), [meter.id, "H-list"])
        reopened.toggleSection(.column("H-desk"))
        XCTAssertEqual(reopened.visibleRows.map(\.id), rows)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "heading-offline", widths: [1440, 400])
        try await waitForIdle(reopened)
        await retry.connect(dropping: true)
        reopened.syncNow()
        try await waitForIdle(reopened)
        let writes = await retry.changes, receipts = await retry.replies
        XCTAssertEqual(receipts.count, 1)
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let final = try await launch(http)
        final.syncNow()
        try await waitForIdle(final)
        let replay = await http.changes
        XCTAssertEqual(writes.first, replay.first)
        let state = try XCTUnwrap(final.workspace?.state)
        XCTAssertTrue(state.pending.isEmpty, final.status)
        XCTAssertEqual(state.drafts, 0)
        XCTAssertEqual(final.lists?.orders[list]?.columns.map(\.key.id), ids)
        XCTAssertEqual(final.visibleRows.map(\.id), rows)
        for (key, record) in session.state.records where key.id != "H-desk" {
            XCTAssertEqual(try state.records[key]?.payload.encoded(), try record.payload.encoded(), key.id)
        }
        try await render(AccountPanel(model: final, openLocal: {}), name: "heading-synced", widths: [1024, 400])
        final.signOut()
        try await waitForIdle(final)
        XCTAssertNil(final.workspace)
        XCTAssertEqual(initial.workspace?.session, session.session)
    }
    func testSectionTransferKeyboardSearchCancellationListToBoardReturnAndReplay() async throws {
        let (root, initial, session) = try await populatedAccount(sectionTransfer: true)
        let origin = session.profile.origin
        let vault = DeviceKeychain(root: root)
        let id = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + session.profile.account.uuidString + "/" + id.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: vault) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        XCTAssertTrue(session.supportsSectionTransfers)
        let start = session.state
        func row(_ id: String, in current: MacAccount) throws -> AccountRecord {
            try XCTUnwrap(current.workspace?.state.records.values.first { $0.key.id == id })
        }
        let source = try row("J-harbor", in: model)
        let target = try row("J-sounding", in: model)
        let section = try row("J-section", in: model)
        model.navigate(to: source.key.id)
        model.toggleSection(.column(section.key.id))
        XCTAssertEqual(model.visibleRows.map(\.id), ["J-pin"])
        model.toggleSection(.column(section.key.id))
        XCTAssertTrue(model.visibleRows.contains { $0.id == "J-child" })
        try await render(AccountPanel(model: model, openLocal: {}), name: "transfer-source", widths: [1440, 400])

        func exercise(_ picker: AccountSectionTransfer, accept: Bool) async throws {
            let form = AccountSectionDestination(model: model, picker: picker)
            let view = NSHostingView(rootView: form.background(Color(nsColor: .windowBackgroundColor)))
            let host = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                                styleMask: [.titled], backing: .buffered, defer: false)
            host.contentView = view
            host.isReleasedWhenClosed = false
            host.appearance = NSAppearance(named: picker.draft.fromList ? .aqua : .darkAqua)
            host.makeKeyAndOrderFront(nil)
            defer { host.close() }
            func settle() async throws {
                try await Task.sleep(for: .milliseconds(130))
                host.setContentSize(view.fittingSize)
                view.layoutSubtreeIfNeeded()
            }
            func key(_ text: String, _ code: UInt16) async throws {
                let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: host.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
                host.sendEvent(event)
                try await settle()
                try await waitForIdle(model)
            }
            func input(_ query: String) async throws {
                let editor = try XCTUnwrap(host.firstResponder as? NSTextView)
                editor.selectAll(nil)
                editor.insertText(query, replacementRange: editor.selectedRange())
                try await settle()
                XCTAssertEqual(picker.search, query)
            }
            func capture(_ name: String) throws {
                guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
                let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: rep)
                let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                try data.write(to: URL(filePath: path).appending(path: "transfer-" + name + ".png"), options: .withoutOverwriting)
            }
            try await settle()
            XCTAssertTrue(host.firstResponder is NSTextView)
            if !accept {
                XCTAssertEqual(picker.options.map(\.key.id), [session.inbox, target.key.id])
                try capture("open")
                try await key("\r", 36)
                XCTAssertNotNil(model.sectionTransfer)
                try await key("\u{f701}", 125)
                XCTAssertFalse(host.firstResponder is NSTextView)
                try await key("\u{f701}", 125)
                try capture("second")
                try await key("\u{f700}", 126)
                try await key("\u{f700}", 126)
                try await input("Harbor office")
                XCTAssertTrue(picker.options.isEmpty)
                try await key("\r", 36)
                XCTAssertNotNil(model.sectionTransfer)
                try capture("empty")
                try await input("Sounding")
                XCTAssertEqual(picker.options.map(\.key), [target.key])
                try await key("\u{1b}", 53)
            } else {
                if !picker.draft.fromList { try capture("board-current") }
                try await input(picker.draft.fromList ? "Sounding desk" : "harbor office")
                try capture(picker.draft.fromList ? "one" : "return")
                try await key("\r", 36)
            }
            XCTAssertNil(model.sectionTransfer)
        }
        model.chooseSectionDestination(section.key, fromList: true)
        let cancel = try XCTUnwrap(model.sectionTransfer)
        try await exercise(cancel, accept: false)
        model.transferSection(cancel, to: target.key)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.chooseSectionDestination(section.key, fromList: true)
        try await exercise(try XCTUnwrap(model.sectionTransfer), accept: true)
        XCTAssertEqual(try row("J-section", in: model).projectID, target.key.id)
        for id in ["J-staff", "J-child"] {
            XCTAssertEqual(try row(id, in: model).projectID, target.key.id)
            XCTAssertEqual(try row(id, in: model).taskSectionID, section.key.id)
        }
        for id in ["J-pin", "J-done"] {
            XCTAssertEqual(try row(id, in: model).projectID, source.key.id)
            XCTAssertNil(try row(id, in: model).taskSectionID)
        }
        model.navigate(to: target.key.id)
        let lane = try XCTUnwrap(model.lists?.boards[target.key.id]?.lanes.first)
        XCTAssertEqual(lane.id, section.key.id)
        XCTAssertEqual(Set(lane.cards.map(\.id)), ["J-staff", "J-child"])
        try await render(AccountPanel(model: model, openLocal: {}), name: "transfer-board", widths: [1140, 581])
        model.chooseSectionDestination(section.key, fromList: false)
        try await exercise(try XCTUnwrap(model.sectionTransfer), accept: true)
        XCTAssertEqual(try row("J-section", in: model).projectID, source.key.id)
        model.navigate(to: source.key.id)
        let retry = SearchReplayTransport(origin: origin)
        let reopened = try await launch(retry)
        XCTAssertEqual(reopened.workspace?.state.pending, [section.key])
        XCTAssertEqual(try row("J-child", in: reopened).taskSectionID, section.key.id)
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "transfer-restarted", widths: [1024, 400])
        try await waitForIdle(reopened)
        await retry.connect(dropping: true)
        reopened.syncNow()
        try await waitForIdle(reopened)
        let writes = await retry.changes, receipts = await retry.replies
        XCTAssertEqual(receipts.count, 1)
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let final = try await launch(http)
        final.syncNow()
        try await waitForIdle(final)
        let replay = await http.changes
        XCTAssertEqual(writes.first, replay.first)
        XCTAssertEqual(replay.count, 2)
        for (index, request) in replay.enumerated() {
            let mutations = try XCTUnwrap(WireValue.parse(request)["mutations"]?.array)
            XCTAssertEqual(mutations.count, 1)
            XCTAssertEqual(mutations.first?["operation"], .string("moveSection"))
            XCTAssertEqual(mutations.first?["payload"]?["view"], .string(index == 0 ? "list" : "board"))
        }
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true, final.status)
        XCTAssertEqual(final.workspace?.state.drafts, 0)
        final.signOut()
        try await waitForIdle(final)
        XCTAssertEqual(initial.workspace?.session, session.session)
        let (_, clean, snapshot) = try await populatedAccount(sectionTransfer: true)
        clean.navigate(to: source.key.id)
        for (key, old) in start.records {
            var fields = try XCTUnwrap(old.payload.object)
            switch key.id {
            case "J-section": fields["sortOrder"] = .string("268435456")
            case "J-pin", "J-done": fields["columnId"] = .null
            case "J-child": fields["columnId"] = .string(section.key.id)
            default: break
            }
            XCTAssertEqual(try snapshot.state.records[key]?.payload.encoded(), try WireValue.object(fields).encoded(), key.id)
        }
        try await render(AccountPanel(model: clean, openLocal: {}), name: "transfer-saved", widths: [1140, 400])
        clean.signOut()
        try await waitForIdle(clean)
    }
    func testSectionRemovalChoicesCancelTrashOpenAllBoardAndMoveSurviveReplay() async throws {
        let (root, initial, session) = try await populatedAccount(sectionRemoval: true)
        let origin = session.profile.origin
        let vault = DeviceKeychain(root: root)
        let id = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + session.profile.account.uuidString + "/" + id.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: vault) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        XCTAssertTrue(session.supportsSectionActions)
        let start = session.state
        func row(_ id: String, in current: MacAccount) throws -> AccountRecord {
            try XCTUnwrap(current.workspace?.state.records.values.first { $0.key.id == id })
        }
        let list = "K-shifts", board = "K-board"
        model.navigate(to: list)
        let morning = try row("K-morning", in: model).key
        let archive = try row("K-archive", in: model).key
        let evening = try row("K-evening", in: model).key
        let late = try row("K-last", in: model).key
        model.requestSectionRemoval(evening, fromList: false)
        XCTAssertNil(model.sectionRemoval)
        model.requestSectionRemoval(morning, fromList: true)
        let cancel = try XCTUnwrap(model.sectionRemoval)
        XCTAssertEqual(cancel.draft.choices, [.trashOpen, .trashAll, .move])
        XCTAssertEqual(cancel.draft.targets.map(\.key.id), ["K-archive", "K-unchanged"])
        func present(_ prompt: AccountSectionRemoval, _ name: String, russian: Bool = false) async throws {
            let form = AccountSectionRemovalSheet(model: model, prompt: prompt)
                .environment(\.locale, Locale(identifier: russian ? "ru" : "en"))
            let view = NSHostingView(rootView: form.background(Color(nsColor: .windowBackgroundColor)))
            let host = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                                styleMask: [.titled], backing: .buffered, defer: false)
            host.contentView = view
            host.isReleasedWhenClosed = false
            host.appearance = NSAppearance(named: !russian ? .aqua : .darkAqua)
            host.makeKeyAndOrderFront(nil)
            defer { host.close() }
            func settle() async throws {
                try await Task.sleep(for: .milliseconds(130))
                host.setContentSize(view.fittingSize)
                view.layoutSubtreeIfNeeded()
            }
            func key(_ text: String, _ code: UInt16) async throws {
                let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: host.windowNumber, context: nil,
                                                        characters: text, charactersIgnoringModifiers: text,
                                                        isARepeat: false, keyCode: code))
                host.sendEvent(event)
                try await settle()
                try await waitForIdle(model)
            }
            func capture(_ name: String) throws {
                guard let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] else { return }
                let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: rep)
                let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                try data.write(to: URL(filePath: path).appending(path: "discard-" + name + ".png"), options: .withoutOverwriting)
            }
            try await settle()
            try capture(name)
            if name == "cancel" {
                try await key("\u{1b}", 53)
                XCTAssertNil(model.sectionRemoval)
                return
            }
            if name == "board" {
                try await key("\u{f701}", 125)
                XCTAssertEqual(prompt.draft.choice, .move)
                try capture("unassigned")
                prompt.draft.target = "K-destination"
                try await settle()
                try capture("destination")
            }
            model.confirmSectionRemoval(prompt)
            model.confirmSectionRemoval(prompt)
            try await waitForIdle(model)
            XCTAssertNil(model.sectionRemoval, model.status)
        }
        try await present(cancel, "cancel")
        model.confirmSectionRemoval(cancel)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        model.requestSectionRemoval(morning, fromList: true)
        let options = try XCTUnwrap(model.sectionRemoval)
        XCTAssertEqual(options.draft.choice, .trashOpen)
        try await present(options, "mixed", russian: true)
        XCTAssertTrue(try row(morning.id, in: model).deleted)
        XCTAssertNil(try row("K-closed", in: model).taskSectionID)
        XCTAssertEqual(try row("K-closed", in: model).payload["parentId"], .null)
        XCTAssertFalse(try row("K-pin", in: model).isTrashed)
        XCTAssertTrue(try row("K-wharf", in: model).isTrashed)
        model.requestSectionRemoval(archive, fromList: true)
        let previous = try XCTUnwrap(model.sectionRemoval)
        previous.draft.choice = .trashAll
        try await present(previous, "previous")
        XCTAssertTrue(try row("K-done", in: model).isTrashed)
        XCTAssertFalse(try row("K-safety", in: model).isTrashed)
        try await render(AccountPanel(model: model, openLocal: {}), name: "discard-list", widths: [1140, 400])
        model.navigate(to: board)
        model.requestSectionRemoval(evening, fromList: false)
        let move = try XCTUnwrap(model.sectionRemoval)
        XCTAssertEqual(move.draft.choices, [.trashBoard, .move])
        try await present(move, "board")
        XCTAssertEqual(try row("K-log", in: model).taskSectionID, "K-destination")
        model.requestSectionRemoval(late, fromList: false)
        let last = try XCTUnwrap(model.sectionRemoval)
        XCTAssertEqual(last.draft.choice, .trashBoard)
        try await present(last, "pinned", russian: true)
        XCTAssertTrue(try row("K-lastpin", in: model).isTrashed)
        let retry = SearchReplayTransport(origin: origin)
        let reopened = try await launch(retry)
        let removed = Set([morning, archive, evening, late])
        XCTAssertEqual(reopened.workspace?.state.pending, removed)
        reopened.navigate(to: board)
        let lane = try XCTUnwrap(reopened.lists?.boards[board]?.lanes.first)
        XCTAssertEqual(lane.id, "K-destination")
        XCTAssertEqual(Set(lane.cards.map(\.id)), ["K-log", "K-read"])
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "discard-restarted", widths: [1024, 400])
        try await waitForIdle(reopened)
        await retry.connect(dropping: true)
        reopened.syncNow()
        try await waitForIdle(reopened)
        let writes = await retry.changes, receipts = await retry.replies
        XCTAssertEqual(receipts.count, 1)
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let final = try await launch(http)
        final.syncNow()
        try await waitForIdle(final)
        let replay = await http.changes
        XCTAssertEqual(writes.first, replay.first)
        let requests = try replay.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(requests.count, 4)
        XCTAssertTrue(requests.allSatisfy { $0["operation"] == .string("removeSection") })
        XCTAssertEqual(requests.map { $0["payload"]?["action"]?.string }, ["trashOpen", "trashAll", "move", "trashBoard"])
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true, final.status)
        XCTAssertEqual(final.workspace?.state.drafts, 0)
        final.signOut()
        try await waitForIdle(final)
        XCTAssertEqual(initial.workspace?.session, session.session)
        let (_, clean, snapshot) = try await populatedAccount(sectionRemoval: true)
        clean.navigate(to: list)
        for (key, old) in start.records {
            if removed.contains(key) {
                XCTAssertNil(snapshot.state.records[key])
            } else {
                let predicted = try XCTUnwrap(reopened.workspace?.state.records[key])
                XCTAssertEqual(try snapshot.state.records[key]?.payload.encoded(), try predicted.payload.encoded(), old.key.id)
            }
        }
        try await render(AccountPanel(model: clean, openLocal: {}), name: "discard-saved", widths: [1140, 400])
        clean.signOut()
        try await waitForIdle(clean)
    }
    func testRestoreSeriesFromSectionTrashBeforeSyncAndRecoverBothReceipts() async throws {
        let (root, initial, session) = try await populatedAccount(sectionRestore: true)
        let origin = session.profile.origin
        let vault = DeviceKeychain(root: root)
        let id = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + session.profile.account.uuidString + "/" + id.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let client = AccountClient(root: root, vault: vault) { _ in http }
            let model = MacAccount(client: client)
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let model = try await launch(SearchReplayTransport(origin: origin))
        XCTAssertTrue(session.supportsSectionActions)
        let start = session.state
        func row(_ id: String, in current: MacAccount) throws -> AccountRecord {
            try XCTUnwrap(current.workspace?.state.records.values.first { $0.key.id == id })
        }
        let list = "K-shifts"
        model.navigate(to: list)
        let morning = try row("K-morning", in: model).key
        let wharf = try row("K-wharf", in: model)
        let series = try XCTUnwrap(start.records.values.first {
            $0.key.kind == "series" && $0.payload["linkedTaskId"] == .string(wharf.key.id)
        })
        model.requestSectionRemoval(morning, fromList: true)
        let prompt = try XCTUnwrap(model.sectionRemoval)
        XCTAssertEqual(prompt.draft.choice, .trashOpen)
        model.confirmSectionRemoval(prompt)
        try await waitForIdle(model)
        model.showHistory(.trash)
        let item = try XCTUnwrap(model.visibleRows.first { $0.record.key == wharf.key }?.record)
        XCTAssertEqual(item.occurrence?.series, series.key)
        XCTAssertTrue(item.isTrashed)
        model.selection = item.key
        model.requestTaskPurge(item)
        XCTAssertNil(model.taskRemovalPrompt)
        try await render(AccountPanel(model: model, openLocal: {}), name: "revive-trash", widths: [1440, 400])
        model.restoreTask(item, to: "missing")
        try await waitForIdle(model)
        XCTAssertEqual(model.selection, item.key)
        XCTAssertEqual(model.workspace?.state.pending, [morning])
        XCTAssertTrue(try row(wharf.key.id, in: model).isTrashed)
        model.restoreTask(item, to: list)
        model.restoreTask(item, to: list)
        try await waitForIdle(model)
        XCTAssertNil(model.selection)
        XCTAssertFalse(model.visibleRows.contains { $0.record.key == wharf.key })
        XCTAssertTrue(model.visibleRows.contains { $0.id == "K-note" })
        let retry = SearchReplayTransport(origin: origin)
        let reopened = try await launch(retry)
        XCTAssertEqual(reopened.workspace?.state.pending, [morning, series.key])
        reopened.navigate(to: list)
        let active = try XCTUnwrap(reopened.visibleRows.first { $0.record.key == wharf.key }?.record)
        XCTAssertEqual(active.occurrence?.series, series.key)
        XCTAssertEqual(active.occurrence?.index, 0)
        XCTAssertNil(active.taskSectionID)
        XCTAssertFalse(active.isTrashed)
        reopened.selection = active.key
        try await render(AccountPanel(model: reopened, openLocal: {}), name: "revive-restarted", widths: [1140, 400])
        try await waitForIdle(reopened)
        await retry.connect(dropping: true)
        reopened.syncNow()
        try await waitForIdle(reopened)
        let writes = await retry.changes, receipts = await retry.replies
        XCTAssertEqual(receipts.count, 1)
        let http = SearchReplayTransport(origin: origin)
        await http.connect(dropping: false)
        let final = try await launch(http)
        final.syncNow()
        try await waitForIdle(final)
        let replay = await http.changes
        XCTAssertEqual(writes.first, replay.first)
        XCTAssertEqual(replay.count, 2)
        let requests = try replay.flatMap { try XCTUnwrap(WireValue.parse($0)["mutations"]?.array) }
        XCTAssertEqual(requests.map { $0["operation"]?.string }, ["removeSection", "restoreRepeatingTask"])
        XCTAssertEqual(requests.last?["entityId"], .string(series.key.id))
        XCTAssertEqual(requests.last?["baseVersion"], .string("2"))
        XCTAssertEqual(requests.last?["payload"], .object(["projectId": .string(list)]))
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true, final.status)
        XCTAssertEqual(final.workspace?.state.drafts, 0)
        final.signOut()
        try await waitForIdle(final)
        XCTAssertEqual(initial.workspace?.session, session.session)
        let (_, clean, snapshot) = try await populatedAccount(sectionRestore: true)
        clean.navigate(to: list)
        let restored = try XCTUnwrap(clean.visibleRows.first { $0.record.key == wharf.key }?.record)
        XCTAssertEqual(restored.occurrence, active.occurrence)
        XCTAssertEqual(try restored.payload.encoded(), try active.payload.encoded())
        for (key, expected) in try XCTUnwrap(reopened.workspace?.state.records) where key != morning {
            XCTAssertEqual(try snapshot.state.records[key]?.payload.encoded(), try expected.payload.encoded(), key.id)
        }
        try await render(AccountPanel(model: clean, openLocal: {}), name: "revive-saved", widths: [1140, 400])
        clean.signOut()
        try await waitForIdle(clean)
    }
    func testJoinedSearchSelectionOfflineNamedFacetAndRevocation() async throws {
        let owner = try await SharedSearchDevice.register()
        addTeardownBlock { try await owner.logout() }
        let viewer = try await SharedSearchDevice.register()
        addTeardownBlock { try await viewer.logout() }
        let root = try directory()
        let origin = try ServerOrigin("http://127.0.0.1:55433")
        let http = SharedSearchTransport(origin)
        let vault = DeviceKeychain(root: root)
        func launch() -> MacAccount {
            MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
        }
        let task = UUID().uuidString.lowercased()
        let ids = (0...1).map { _ in UUID().uuidString.lowercased() }.sorted()
        let keys = ids.map { "shared/" + $0 + "/" + task }
        try await owner.seed(ids[0], name: "Harbour", task: task, invitee: viewer)
        try await owner.seed(ids[1], name: "Estuary", task: task, invitee: viewer)
        let model = launch()
        model.restore()
        try await waitForIdle(model)
        model.server = origin.value
        model.email = viewer.email
        model.password = viewer.password
        model.authenticate(register: false)
        try await waitForIdle(model)
        let session = try XCTUnwrap(model.workspace, model.status)
        XCTAssertTrue(session.state.sharedReviews.isEmpty)
        let pendingRequests = await http.details
        XCTAssertTrue(pendingRequests.isEmpty)
        for (index, id) in ids.enumerated() {
            try await viewer.command(id, "respond", ["accept": .bool(true)])
            try await owner.command(id, "assign", ["taskId": .string(task), "baseVersion": .string("1"),
                                                   "accountId": .string(index == 1 ? viewer.account : owner.account)])
        }
        model.sync()
        try await waitForIdle(model)
        let joined = try XCTUnwrap(model.workspace)
        let index = AccountSearch(joined)
        let hits = index.results("mooring")
        XCTAssertEqual(hits.map(\.id.searchID), keys, model.status)
        XCTAssertEqual(index.results("soundings").map(\.id.searchID), keys)
        XCTAssertEqual(index.results("Estuary.txt").map(\.id.searchID), [keys[1]])
        XCTAssertTrue(index.results("Harbour.txt Estuary.txt").isEmpty)
        XCTAssertEqual(index.members.count, 2)
        let choice = try XCTUnwrap(hits.last)
        XCTAssertFalse(joined.canEditTitle(choice.record))
        XCTAssertFalse(joined.canToggleCompletion(choice.record))
        model.present(.search)
        let picker = try XCTUnwrap(model.picker)
        picker.change("mooring")
        XCTAssertEqual(picker.rows.prefix(2).map(\.id), hits.map { .task($0.id) })
        XCTAssertNil(picker.rows.first?.project)
        try await render(AccountPickerView(model: model, picker: picker, width: 364, height: 335),
                         name: "joined-suggestions", widths: [364])
        model.choose(.task(choice.id), from: picker)
        XCTAssertEqual(model.navigation?.searchSelection, keys[1])
        model.changeTitle("Denied", of: choice.record)
        XCTAssertNil(model.detailDraft)
        model.openSearchFilters()
        let editor = try XCTUnwrap(model.searchEditor)
        editor.filters.assignee = "others"
        XCTAssertEqual(editor.matches.map(\.id.searchID), [keys[0]])
        editor.filters.assignee = "assigned"
        XCTAssertEqual(editor.matches.count, 2)
        editor.filters.assignee = "me"
        XCTAssertEqual(editor.matches.map(\.id.searchID), [keys[1]])
        editor.filters.project = choice.project
        editor.filters.priority = .high
        XCTAssertTrue(editor.matches.isEmpty)
        editor.filters.priority = .medium
        editor.filters.status = .open
        try await render(AccountSearchSheet(model: model, editor: editor, width: 558, height: 458),
                         name: "joined-members", widths: [558]) { view, _ in
            @MainActor func facet(_ view: NSView) -> AccountChoiceField.Control? {
                if let field = view as? AccountChoiceField.Control, field.accessibilityIdentifier() == "AssigneeFacet" {
                    return field
                }
                return view.subviews.lazy.compactMap(facet).first
            }
            let menu = try XCTUnwrap(facet(view))
            XCTAssertEqual(menu.numberOfItems, 7)
            let option = try XCTUnwrap(menu.itemTitles.firstIndex(of: viewer.email))
            menu.selectItem(at: option)
            menu.selectValue()
            XCTAssertEqual(editor.filters.assignee, viewer.account)
            XCTAssertEqual(editor.matches.map(\.id.searchID), [keys[1]])
        }
        model.closeSearchFilters(editor, apply: true)
        XCTAssertEqual(model.navigation?.searchSelection, keys[1])
        try await render(AccountPanel(model: model, openLocal: {}), name: "joined-readonly", widths: [1140, 400])
        await http.disconnect(true)
        let offline = launch()
        offline.restore()
        try await waitForIdle(offline)
        XCTAssertEqual(offline.navigation?.searchSelection, keys[1])
        XCTAssertEqual(offline.navigation?.filters.assignee, viewer.account)
        offline.openSearchFilters()
        let clear = try XCTUnwrap(offline.searchEditor)
        clear.filters = .init()
        offline.closeSearchFilters(clear, apply: true)
        XCTAssertEqual(offline.navigation?.searchSelection, keys[1])
        XCTAssertEqual(offline.workspace?.state.sharedReviews.count, 2)
        await http.disconnect(false)
        try await owner.command(ids[1], "permission", ["accountId": .string(viewer.account), "permission": .string("comment")])
        offline.sync()
        try await waitForIdle(offline)
        XCTAssertEqual(offline.workspace?.state.sharedReviews.last?.permission, .comment)
        XCTAssertEqual(offline.navigation?.searchSelection, keys[1])

        // The overview revokes the selection. Even a failed detail GET
        // for the remaining membership must not bring the selection back.
        offline.openSearchFilters()
        let open = try XCTUnwrap(offline.searchEditor)
        open.filters.project = choice.project
        try await owner.command(ids[1], "remove", ["accountId": .string(viewer.account)])
        await http.intercept { throw URLError(.networkConnectionLost) }
        offline.sync()
        try await waitForIdle(offline)
        XCTAssertNil(offline.navigation?.searchSelection)
        XCTAssertTrue(open.matches.isEmpty)
        XCTAssertNil(open.selected)
        XCTAssertFalse(open.index.projects.contains { $0.id == choice.project })
        XCTAssertEqual(open.index.results("mooring").map(\.id.searchID), [keys[0]])
        XCTAssertTrue(open.index.results("Estuary.txt").isEmpty)
        try await render(AccountSearchSheet(model: offline, editor: open, width: 364, height: 335),
                         name: "joined-removed", widths: [364])
        offline.closeSearchFilters(open)
        offline.present(.search)
        let remaining = try XCTUnwrap(offline.picker)
        remaining.change("mooring")
        let last = try XCTUnwrap(remaining.rows.first?.id)
        // The other membership disappears after GET sharing and before
        // GET shared/{list}. The server returns shared_list_unavailable.
        await http.intercept {
            try await owner.command(ids[0], "remove", ["accountId": .string(viewer.account)])
        }
        offline.sync()
        try await waitForIdle(offline)
        XCTAssertEqual(offline.status, "Up to date")
        XCTAssertTrue(remaining.rows.isEmpty)
        offline.choose(last, from: remaining)
        XCTAssertTrue(offline.picker === remaining)
        offline.dismissPicker(remaining)
        XCTAssertTrue(try XCTUnwrap(offline.workspace).state.sharedReviews.isEmpty)
        let writes = await http.writes
        XCTAssertEqual(writes, 0)
        await http.disconnect(true)
        let final = launch()
        final.restore()
        try await waitForIdle(final)
        let restored = try XCTUnwrap(final.workspace)
        XCTAssertTrue(restored.state.sharedReviews.isEmpty)
        XCTAssertTrue(restored.state.pending.isEmpty)
        XCTAssertEqual(restored.state.sequence, session.state.sequence)
        XCTAssertNil(final.navigation?.searchSelection)
        XCTAssertTrue(AccountSearch(restored).members.isEmpty)
        XCTAssertEqual(restored.state.records.mapValues(\.payload), session.state.records.mapValues(\.payload))
        await http.disconnect(false)
        final.signOut()
        try await waitForIdle(final)
        XCTAssertNil(final.workspace)
    }

    func testFullSearchFiltersSelectionAndDateRangeAcrossSyncAndReopen() async throws {
        let (directory, model, session) = try await populatedAccount(search: true)
        XCTAssertTrue(session.supportsTeamFilters)
        let index = AccountSearch(session)
        XCTAssertEqual(index.results("check the desk").map(\.id.id), ["F-a", "F-b", "F-other"])
        let task = try XCTUnwrap(index.results("desk").first { $0.id.id == "F-a" }?.record)
        model.showResults("desk", selected: "F-b")
        let initial = try XCTUnwrap(model.navigation)
        model.openSearchFilters()
        let cancel = try XCTUnwrap(model.searchEditor)
        XCTAssertEqual(cancel.matches.first?.id.id, "F-note")
        cancel.move(-1)
        XCTAssertEqual(cancel.selected?.id, "F-note")
        cancel.move(1)
        XCTAssertEqual(cancel.selected?.id, "F-a")
        cancel.filters.type = .note
        XCTAssertEqual(cancel.selected?.id, "F-note")
        model.closeSearchFilters(cancel)
        XCTAssertEqual(model.navigation, initial)
        model.openSearchFilters()
        let editor = try XCTUnwrap(model.searchEditor)
        model.closeSearchFilters(cancel, apply: true)
        XCTAssertTrue(model.searchEditor === editor)
        editor.filters.project = "F-log"
        editor.filters.tag = "A-childTag"
        editor.filters.status = .open
        editor.filters.priority = .medium
        editor.filters.type = .task
        editor.filters.assignee = "unassigned"
        XCTAssertEqual(editor.matches.map(\.id.id), ["F-a", "F-b", "F-later", "F-span"])
        try await render(AccountSearchSheet(model: model, editor: editor, width: 558, height: 458),
                         name: "search-filters", widths: [558]) { view, _ in
            @MainActor func choices(_ view: NSView) -> [AccountChoiceField.Control] {
                if let field = view as? AccountChoiceField.Control { return [field] }
                return view.subviews.flatMap(choices)
            }
            let all = choices(view)
            XCTAssertEqual(all.count, 7)
            let status = try XCTUnwrap(all.first { $0.accessibilityIdentifier() == "StatusFacet" })
            XCTAssertEqual(status.indexOfSelectedItem, 1)
            status.selectItem(at: 2)
            status.selectValue()
            XCTAssertEqual(editor.filters.status, .completed)
            XCTAssertTrue(editor.matches.isEmpty)
            status.selectItem(at: 1)
            status.selectValue()
            XCTAssertEqual(editor.matches.count, 4)
            let field = try XCTUnwrap(self.editableFields(in: view).first)
            let textView = (field.currentEditor() as? NSTextView) ?? NSTextView()
            let delegate = try XCTUnwrap(field.delegate)
            XCTAssertTrue(delegate.control?(field, textView: textView, doCommandBy: #selector(NSResponder.moveDown(_:))) == true)
            XCTAssertEqual(editor.selected?.id, "F-b")
            XCTAssertFalse(delegate.control?(field, textView: textView, doCommandBy: #selector(NSResponder.insertTab(_:))) == true)
            XCTAssertTrue(delegate.control?(field, textView: textView, doCommandBy: #selector(NSResponder.insertNewline(_:))) == true)
        }
        XCTAssertNil(model.searchEditor)
        XCTAssertEqual(model.navigation?.searchSelection, "F-b")
        XCTAssertEqual(model.navigation?.filters, editor.filters)
        try await render(AccountPanel(model: model, openLocal: {}), name: "search-filtered", widths: [1140, 945, 400])
        model.openSearchFilters()
        let narrow = try XCTUnwrap(model.searchEditor)
        narrow.filters.period = .custom
        narrow.filters.from = "2026-03-04"
        model.closeSearchFilters(narrow, apply: true)
        XCTAssertTrue(model.searchEditor === narrow)
        narrow.filters.through = "2026-03-02"
        XCTAssertEqual(narrow.filters.issue, .reversed)
        try await render(AccountSearchSheet(model: model, editor: narrow, width: 364, height: 335),
                         name: "search-date-error", widths: [364])
        narrow.filters.through = "2026-03-05"
        XCTAssertEqual(narrow.matches.map(\.id.id), ["F-later", "F-span"])
        try await render(AccountSearchSheet(model: model, editor: narrow, width: 364, height: 335),
                         name: "search-date", widths: [364])
        model.closeSearchFilters(narrow, apply: true)
        XCTAssertNil(model.navigation?.searchSelection)
        XCTAssertEqual(model.workspace?.state.pending, [])
        XCTAssertEqual(model.navigation?.history, [])
        model.openSearchFilters()
        let preview = try XCTUnwrap(model.searchEditor)
        preview.query = "range"
        model.openFilterResult(try XCTUnwrap(preview.matches.first), from: preview)
        XCTAssertNil(model.searchEditor)
        XCTAssertEqual(model.navigation?.history, ["range"])
        XCTAssertEqual(model.navigation?.searchQuery, "desk")
        let http = SearchReplayTransport(origin: session.profile.origin)
        func launch() -> MacAccount {
            MacAccount(client: AccountClient(root: directory, vault: DeviceKeychain(root: directory)) { _ in http })
        }
        let restarted = launch()
        restarted.restore()
        try await waitForIdle(restarted)
        XCTAssertEqual(restarted.navigation?.filters, narrow.filters)
        XCTAssertNil(restarted.navigation?.searchSelection)
        restarted.present(.search)
        let history = try XCTUnwrap(restarted.picker)
        restarted.choose(.history("range"), from: history)
        XCTAssertEqual(history.text, "range")
        let spanKey = try RecordKey(profile: session.profile, scope: .personal, kind: "task", id: "F-span")
        XCTAssertTrue(history.rows.contains { $0.id == .task(spanKey) })
        history.change("")
        restarted.clearSearchHistory(history)
        restarted.dismissPicker(history)
        XCTAssertEqual(restarted.navigation?.history, [])
        restarted.openSearchFilters()
        let clear = try XCTUnwrap(restarted.searchEditor)
        clear.filters = .init()
        restarted.closeSearchFilters(clear, apply: true)
        XCTAssertNil(restarted.navigation?.searchSelection)
        XCTAssertEqual(restarted.navigation?.filters, .init())
        restarted.showResults("desk", selected: task.key.id)
        restarted.changeTitle("  ", of: task)
        restarted.openSearchFilters()
        try await waitForIdle(restarted)
        XCTAssertNil(restarted.searchEditor)
        XCTAssertNotNil(restarted.detailDraft?.error)
        restarted.cancelDetail()
        restarted.changeTitle("Check the desk again", of: task)
        restarted.navigate(to: session.inbox)
        try await waitForIdle(restarted)
        XCTAssertNil(restarted.navigation?.searchQuery)
        restarted.syncNow()
        try await waitForIdle(restarted)
        XCTAssertEqual(restarted.workspace?.state.pending, [task.key])
        await http.connect(dropping: true)
        restarted.syncNow()
        try await waitForIdle(restarted)
        XCTAssertEqual(restarted.workspace?.state.pending, [task.key])
        let final = launch()
        await http.connect(dropping: false)
        final.restore()
        try await waitForIdle(final)
        final.syncNow()
        try await waitForIdle(final)
        let changes = await http.changes
        // A resumed session attempts refresh before it can send a frozen write.
        let refreshes = await http.offlineRefreshes
        let replies = await http.replies
        XCTAssertGreaterThan(refreshes, 0)
        XCTAssertEqual(replies.count, 2)
        XCTAssertEqual(replies.first?["results"], replies.last?["results"])
        XCTAssertEqual(replies.first?["changes"]?.array?.count, 1)
        XCTAssertEqual(changes.count, 2)
        XCTAssertEqual(Set(changes).count, 1)
        XCTAssertEqual(final.navigation?.history, [])
        let current = try XCTUnwrap(final.workspace?.state.records[task.key])
        var expected = try XCTUnwrap(task.payload.object)
        expected["title"] = .string("Check the desk again")
        XCTAssertEqual(try current.payload.encoded(), try WireValue.object(expected).encoded())
        XCTAssertTrue(final.workspace?.state.pending.isEmpty == true, final.status)
        XCTAssertEqual(current.version, task.version + 1)
        XCTAssertEqual(final.workspace?.state.drafts, 0)
        for (key, initial) in session.state.records where key != task.key {
            XCTAssertEqual(try final.workspace?.state.records[key]?.payload.encoded(), try initial.payload.encoded())
        }
        final.signOut()
        try await waitForIdle(final)
        XCTAssertNil(final.workspace)
    }

    func testSearchSuggestionKeyboardSelectionWrapsThroughNoSelection() async throws {
        let (_, model, _) = try await populatedAccount()
        model.present(.search)
        let picker = try XCTUnwrap(model.picker)
        picker.change("Inspection")
        XCTAssertEqual(picker.rows.prefix(2).map(\.title), ["Inspection 1", "Inspection 2"])
        try await render(AccountPickerView(model: model, picker: picker, width: 364, height: 335),
                         name: "search-single-selection", widths: [364]) { view, _ in
            let field = try XCTUnwrap(self.editableFields(in: view).first)
            let editor = (field.currentEditor() as? NSTextView) ?? NSTextView()
            let delegate = try XCTUnwrap(field.delegate)
            @MainActor func send(_ selector: Selector) {
                XCTAssertTrue(delegate.control?(field, textView: editor, doCommandBy: selector) == true)
            }
            XCTAssertNil(picker.selected)
            for (index, row) in picker.rows.enumerated() {
                send(index == 1 ? #selector(NSResponder.insertTab(_:)) : #selector(NSResponder.moveDown(_:)))
                XCTAssertEqual(picker.selected, row.id)
            }
            send(#selector(NSResponder.moveDown(_:)))
            XCTAssertNil(picker.selected)
            send(#selector(NSResponder.insertBacktab(_:)))
            XCTAssertEqual(picker.selected, picker.rows.last?.id)
            for row in picker.rows.dropLast().reversed() {
                send(#selector(NSResponder.moveUp(_:)))
                XCTAssertEqual(picker.selected, row.id)
            }
            try await Task.sleep(for: .milliseconds(55))
            view.layoutSubtreeIfNeeded()
            send(#selector(NSResponder.insertNewline(_:)))
        }
        XCTAssertNil(model.picker)
        XCTAssertEqual(model.navigation?.searchSelection, "A-slot0")
        model.signOut()
        try await waitForIdle(model)
    }

    func testCommandMenuAndSearchRouteOwnership() async throws {
        let (root, model, session) = try await populatedAccount()
        let task = try XCTUnwrap(session.inboxTasks.first { $0.key.id == "A-due" })
        model.selection = task.key
        model.changeTitle("  ", of: task)
        model.present(.commands)
        try await waitForIdle(model)
        XCTAssertNil(model.picker)
        XCTAssertNotNil(model.detailDraft?.error)
        model.cancelDetail()
        model.present(.commands)
        let commands = try XCTUnwrap(model.picker)
        model.present(.commands)
        XCTAssertTrue(model.picker === commands)
        XCTAssertEqual(commands.enter, .tasks)
        commands.move(-1)
        XCTAssertEqual(commands.selected, .inbox)
        commands.move(1)
        XCTAssertEqual(commands.selected, .tasks)
        try await render(AccountPickerView(model: model, picker: commands), name: "menu-default", widths: [600])
        commands.change("  CaLenDAr ")
        XCTAssertNil(commands.selected)
        XCTAssertEqual(commands.rows.map { $0.id }, [.calendar, .results])
        XCTAssertEqual(commands.enter, .results)
        commands.move(1)
        XCTAssertEqual(commands.enter, .calendar)
        commands.refresh(session, projects: PersonalLists(session), history: [])
        XCTAssertEqual(commands.selected, .calendar)
        try await render(AccountPickerView(model: model, picker: commands), name: "menu-calendar", widths: [600]) { view, _ in
            let field = try XCTUnwrap(self.editableFields(in: view).first)
            XCTAssertEqual(field.stringValue, commands.text)
            let editor = (field.currentEditor() as? NSTextView) ?? NSTextView()
            let delegate = try XCTUnwrap(field.delegate)
            XCTAssertTrue(delegate.control?(field, textView: editor, doCommandBy: #selector(NSResponder.moveDown(_:))) == true)
            XCTAssertEqual(commands.selected, .results)
            XCTAssertTrue(delegate.control?(field, textView: editor, doCommandBy: #selector(NSResponder.moveUp(_:))) == true)
            XCTAssertEqual(commands.selected, .calendar)
        }
        commands.change("no-such-route-qq")
        XCTAssertEqual(commands.rows.map { $0.id }, [.results])
        try await render(AccountPickerView(model: model, picker: commands, width: 364, height: 335),
                         name: "menu-unmatched", widths: [364]) { view, _ in
            let field = try XCTUnwrap(self.editableFields(in: view).first)
            let editor = (field.currentEditor() as? NSTextView) ?? NSTextView()
            let delegate = try XCTUnwrap(field.delegate)
            XCTAssertTrue(delegate.control?(field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))) == true)
        }
        XCTAssertNil(model.picker)
        XCTAssertEqual(model.selection, task.key)
        model.present(.commands)
        let next = try XCTUnwrap(model.picker)
        model.choose(.calendar, from: commands)
        XCTAssertFalse(try XCTUnwrap(model.navigation).inCalendar)
        next.change("calendar")
        next.move(1)
        try await render(AccountPickerView(model: model, picker: next, width: 364, height: 335),
                         name: "menu-enter", widths: [364]) { view, _ in
            let field = try XCTUnwrap(self.editableFields(in: view).first)
            let editor = (field.currentEditor() as? NSTextView) ?? NSTextView()
            let delegate = try XCTUnwrap(field.delegate)
            XCTAssertTrue(delegate.control?(field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))) == true)
        }
        XCTAssertTrue(try XCTUnwrap(model.navigation).inCalendar)
        XCTAssertNil(model.picker)
        model.navigate(to: session.inbox)
        model.choose(.calendar, from: next)
        XCTAssertFalse(try XCTUnwrap(model.navigation).inCalendar)
        model.present(.commands)
        let click = try XCTUnwrap(model.picker)
        model.choose(.calendar, from: click)
        XCTAssertTrue(try XCTUnwrap(model.navigation).inCalendar)

        model.present(.commands)
        let fallback = try XCTUnwrap(model.picker)
        fallback.change("field notes")
        model.choose(fallback.enter, from: fallback)
        XCTAssertEqual(model.navigation?.searchQuery, "field notes")
        XCTAssertNil(model.navigation?.searchSelection)
        XCTAssertEqual(model.navigation?.history, [])
        model.present(.commands)
        model.choose(.search, from: try XCTUnwrap(model.picker))
        let search = try XCTUnwrap(model.picker)
        search.change("field notes")
        XCTAssertEqual(search.rows.count, 2)
        search.move(-1)
        XCTAssertEqual(search.selected, search.rows.last?.id)
        search.move(1)
        XCTAssertNil(search.selected)
        search.move(1)
        try await render(AccountPickerView(model: model, picker: search), name: "search-hits", widths: [600])
        model.choose(search.enter, from: search)
        XCTAssertEqual(model.navigation?.searchSelection, "A-root")
        XCTAssertEqual(model.navigation?.history, ["field notes"])
        try await render(AccountPanel(model: model, openLocal: {}), name: "search-detail", widths: [1140, 581, 400])
        XCTAssertEqual(model.navigation?.searchSelection, "A-root")
        model.present(.search)
        let absent = try XCTUnwrap(model.picker)
        absent.change(" no-such-task-qq ")
        XCTAssertTrue(absent.rows.isEmpty)
        try await render(AccountPickerView(model: model, picker: absent), name: "search-absent", widths: [600])
        model.choose(absent.enter, from: absent)
        XCTAssertEqual(model.navigation?.searchQuery, "no-such-task-qq")
        XCTAssertNil(model.navigation?.searchSelection)
        try await render(AccountPanel(model: model, openLocal: {}), name: "search-empty", widths: [945, 400])
        try await waitForIdle(model)
        let reopened = MacAccount(client: AccountClient(root: root))
        reopened.restore()
        try await waitForIdle(reopened)
        XCTAssertEqual(reopened.navigation?.searchQuery, "no-such-task-qq")
        XCTAssertNil(reopened.navigation?.searchSelection)
        reopened.navigate(to: session.inbox)
        XCTAssertNil(reopened.navigation?.searchQuery)
        reopened.present(.search)
        let recalled = try XCTUnwrap(reopened.picker)
        XCTAssertEqual(recalled.rows.map { $0.title }, ["no-such-task-qq", "field notes"])
        reopened.choose(.history("field notes"), from: recalled)
        XCTAssertEqual(recalled.text, "field notes")
        let owner = try XCTUnwrap(recalled.rows.first?.project)
        reopened.choose(.project(owner), from: recalled)
        XCTAssertEqual(reopened.navigation?.project, owner)
        XCTAssertNil(reopened.navigation?.searchQuery)
        XCTAssertNil(reopened.selection)
        reopened.present(.search)
        let final = try XCTUnwrap(reopened.picker)
        XCTAssertEqual(final.rows.map { $0.title }, ["field notes", "no-such-task-qq"])
        reopened.clearSearchHistory(final)
        XCTAssertTrue(final.rows.isEmpty)
        XCTAssertTrue(AccountNavigation.restore(try XCTUnwrap(reopened.workspace)).history.isEmpty)
        XCTAssertEqual(reopened.workspace?.state.pending, [])
        reopened.dismissPicker(final)
        reopened.signOut()
        try await waitForIdle(reopened)
    }

    func testDraftPanelShowsUnmodifiedTextAtBothSheetSizes() async throws {
        let raw = "**Trail**\r\nПодготовить 🌊\n\n[Map](https://example.invalid)"
        let image = WireValue.object(["payload": .object([
            "title": .string("Meeting point"), "content": .string(raw), "unknown": .string("Preserve me")
        ])])
        let draft = try ParkedDraft(row: [.text(UUID().uuidString), .text(UUID().uuidString), .text("task"),
                                         .text("A-Inbox"), .number(9), .blob(try image.encoded()), .null,
                                         .text("sync_generation_changed"), .null, .null, .null, .null, .null, .null,
                                         .null, .null, .null, .null, .null])
        XCTAssertFalse(draft.savedFields.contains("moveSection"))
        XCTAssertFalse(draft.savedFields.contains("mergeTag"))
        XCTAssertEqual(Array(draft.content.utf8), Array(raw.utf8))
        XCTAssertTrue(draft.savedFields.contains("Preserve me"))
        XCTAssertNil(draft.createdAt)
        try await render(ParkedDraftContents(drafts: [draft]), name: "draft", widths: [540, 340])
        try await render(ParkedDraftContents(drafts: []), name: "no-drafts", widths: [340])
    }

    func editableFields(in view: NSView) -> [NSTextField] {
        if let field = view as? NSTextField, field.isEditable { return [field] }
        return view.subviews.flatMap(editableFields)
    }

    func render<V: View>(_ panel: V, name: String, widths: [Int] = [1140, 946, 945, 582, 581, 400],
                                 fittingHeight: ClosedRange<Int>? = nil, dark: Bool = false,
                                 check: (NSView, Int) async throws -> Void = { _, _ in }) async throws {
        _ = NSApplication.shared
        let view = NSHostingView(rootView: panel.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1140, height: 780), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.contentView = view
        window.isReleasedWhenClosed = false
        defer { window.close() }
        for width in widths {
            let height: Int
            switch panel {
            case _ where fittingHeight != nil:
                height = Int(view.fittingSize.height.rounded(.up))
                XCTAssertTrue(try XCTUnwrap(fittingHeight).contains(height))
            case is AccountParentSheet: height = 388
            case is AccountChecklistDateSheet:
                height = Int(view.fittingSize.height.rounded(.up))
                XCTAssertTrue((280...475).contains(height))
            case is AccountCompletionDateSheet:
                height = Int(view.fittingSize.height.rounded(.up))
                XCTAssertTrue((230...355).contains(height))
            case is AccountTaskTrashSheet, is AccountChecklistTransferSheet:
                height = Int(view.fittingSize.height.rounded(.up))
                XCTAssertTrue((110...260).contains(height))
            case is AccountChecklistWarning:
                height = Int(view.fittingSize.height.rounded(.up))
                XCTAssertTrue((100...230).contains(height))
            case is AccountTaskCopySheet:
                height = Int(view.fittingSize.height.rounded(.up))
                XCTAssertTrue((150...265).contains(height))
            case is AccountTaskMoveSheet:
                height = Int(view.fittingSize.height.rounded(.up))
                XCTAssertTrue((180...240).contains(height))
            case is AccountTaskPropertiesSheet:
                // The progress field takes focus after the sheet appears.
                // Measure the same focused state that the bitmap captures.
                window.appearance = NSAppearance(named: .aqua)
                for _ in 0..<50 where !editableFields(in: view).contains(where: { $0.currentEditor() != nil }) {
                    try await Task.sleep(for: .milliseconds(10))
                }
                XCTAssertTrue(editableFields(in: view).contains { $0.currentEditor() != nil })
                view.layoutSubtreeIfNeeded()
                height = Int(view.fittingSize.height.rounded(.up))
                XCTAssertTrue((160...220).contains(height))
            case is AccountPriorityChoices: height = 148
            case let choices as AccountCaptureSuggestions: height = min(5, choices.menu.choices.count) * 34 + 10
            case let sheet as AccountSearchSheet: height = Int(sheet.height)
            case let sheet as AccountDefaultsSheet: height = Int(sheet.height)
            case let sheet as AccountListSheet: height = Int(sheet.height)
            case let sheet as AccountArchiveSheet: height = Int(sheet.contentHeight)
            case let sheet as AccountCopySheet: height = Int(sheet.contentHeight)
            case let icons as AccountListIconPicker: height = icons.query.isEmpty ? 363 : 323
            case let picker as AccountPickerView: height = Int(picker.contentHeight)
            default: height = [340: 280, 385: 330, 400: 400, 460: 370, 540: 420][width] ?? 780
            }
            let size = CGSize(width: width, height: height)
            window.appearance = NSAppearance(named: dark || [581, 340, 364, 385].contains(width) ? .darkAqua : .aqua)
            window.setContentSize(size)
            try await Task.sleep(for: .milliseconds(45))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(view.bounds.size, size)
            try await check(view, width)
            try capture(view, name: name, width: width)
        }
    }

    func capture(_ view: NSView, name: String, width: Int) throws {
        if let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] {
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            let bytes = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            let file = URL(filePath: path).appending(path: "\(name)-\(width).png")
            try bytes.write(to: file, options: .withoutOverwriting)
        }
    }
}
