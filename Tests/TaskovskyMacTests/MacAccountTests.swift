import AppKit
import SwiftUI
@testable import TaskovskySync
import XCTest
@testable import Taskovsky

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

    private func waitForIdle(_ m: MacAccount) async throws {
        for _ in 0..<500 {
            if m.operation == nil && !m.adding && !m.syncing { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("Timed out waiting for account operation")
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

    func testDraftPanelShowsUnmodifiedTextAtBothSheetSizes() async throws {
        let raw = "**Trail**\r\nПодготовить 🌊\n\n[Map](https://example.invalid)"
        let image = WireValue.object(["payload": .object([
            "title": .string("Meeting point"), "content": .string(raw), "unknown": .string("Preserve me")
        ])])
        let draft = try ParkedDraft(row: [.text(UUID().uuidString), .text(UUID().uuidString), .text("task"),
                                         .text("A-Inbox"), .number(9), .blob(try image.encoded()), .null,
                                         .text("sync_generation_changed"), .null, .null, .null, .null, .null])
        XCTAssertEqual(Array(draft.content.utf8), Array(raw.utf8))
        XCTAssertTrue(draft.savedFields.contains("Preserve me"))
        XCTAssertNil(draft.createdAt)
        try await render(ParkedDraftContents(drafts: [draft]), name: "draft", widths: [540, 340])
        try await render(ParkedDraftContents(drafts: []), name: "no-drafts", widths: [340])
    }

    private func render<V: View>(_ panel: V, name: String, widths: [Int] = [1140, 946, 945, 582, 581, 400]) async throws {
        _ = NSApplication.shared
        let view = NSHostingView(rootView: panel.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1140, height: 780), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.contentView = view
        window.isReleasedWhenClosed = false
        defer { window.close() }
        for width in widths {
            let height = [340: 280, 385: 330, 400: 400, 460: 370, 540: 420][width] ?? 780
            let size = CGSize(width: width, height: height)
            window.appearance = NSAppearance(named: [581, 340, 385].contains(width) ? .darkAqua : .aqua)
            window.setContentSize(size)
            try await Task.sleep(for: .milliseconds(45))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(view.bounds.size, size)
            if let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] {
                let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: rep)
                let bytes = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                let file = URL(filePath: path).appending(path: "\(name)-\(width).png")
                try bytes.write(to: file, options: .withoutOverwriting)
            }
        }
    }
}
