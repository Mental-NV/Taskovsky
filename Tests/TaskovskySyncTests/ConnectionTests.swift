import Foundation
import XCTest
@testable import TaskovskySync

private final class TestConnectionVault: CredentialVault, @unchecked Sendable {
    private let lock = NSLock()
    private var entries = [String: String]()
    private var blocked = false

    func read(_ key: String) -> String? { lock.withLock { entries[key] } }
    func save(_ secret: String, for key: String) throws {
        try lock.withLock {
            if blocked { throw ServerError.credentials }
            entries[key] = secret
        }
    }
    func remove(_ key: String) { lock.withLock { entries[key] = nil } }
    func failSaves() { lock.withLock { blocked = true } }
    func loseCredentials() { lock.withLock { entries.removeAll() } }
}

final class ConnectionTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private func manual() -> ConnectionSettings {
        var value = ConnectionSettings()
        value.mode = .manual
        value.address = "127.0.0.1"
        value.port = "3158"
        value.user = "sample"
        value.domain = "test"
        value.password = " preserve whitespace "
        return value
    }

    func testManualProxyValidationAndOriginRestrictions() throws {
        let web = try ServerOrigin("https://example.invalid")
        let local = try ServerOrigin("http://127.0.0.1:55433")
        for invalid in ["", ":8080", "a:81", "host/path", "a b", "https://example.invalid", "name@host",
                        "name?query", "-bad", "two..dots", "127.0.0.1:9", "[::1]:80", "1#two", "%65", "a\\b"] {
            var form = manual()
            form.address = invalid
            XCTAssertThrowsError(try form.validated(for: web), invalid)
        }
        for invalid in ["0", "-1", "+1", "65536", "", "3 4", "6.2"] {
            var form = manual()
            form.port = invalid
            XCTAssertThrowsError(try form.validated(for: local))
        }
        for host in ["::1", "[::1]", " LOCALHOST ", "127.0.0.1"] {
            var form = manual()
            form.address = host
            XCTAssertNoThrow(try form.validated(for: local))
        }
        var form = manual()
        form.address = " Proxy.example.invalid "
        XCTAssertThrowsError(try form.validated(for: local)) { XCTAssertEqual($0 as? ConnectionError, .localProxyRequired) }
        XCTAssertEqual(try form.validated(for: web).address, "proxy.example.invalid")
        form.user = " "
        XCTAssertThrowsError(try form.validated(for: web))
        form.password = ""
        XCTAssertThrowsError(try form.validated(for: web))
        form.domain = ""
        XCTAssertNoThrow(try form.validated(for: web))
        form.mode = .system
        form.port = "not active"
        XCTAssertNoThrow(try form.validated(for: local))
    }

    func testSettingsPersistenceRejectsLostSecretAndKeepsLastConnectionOnFailedSave() throws {
        let vault = TestConnectionVault()
        let store = ConnectionStore(root: root, vault: vault)
        let one = try ServerOrigin("https://example.invalid")
        let same = try ServerOrigin("HTTPS://EXAMPLE.invalid:443/")
        let two = try ServerOrigin("https://example.invalid:444")
        XCTAssertEqual(try store.read(one).mode, .none)
        try store.save(manual(), for: one)
        XCTAssertEqual(try store.read(same), manual())
        XCTAssertEqual(try store.read(two).mode, .none)
        let marker = root.appending(path: "Connections").appending(path: one.directory)
        let raw = try String(contentsOf: marker, encoding: .utf8)
        XCTAssertFalse(raw.contains(manual().user))
        XCTAssertFalse(raw.contains(manual().password))
        vault.failSaves()
        var update = manual()
        update.password = "uncommitted"
        XCTAssertThrowsError(try store.save(update, for: one))
        XCTAssertEqual(try store.read(one), manual())
        vault.loseCredentials()
        XCTAssertThrowsError(try store.read(one)) { XCTAssertEqual($0 as? ServerError, .credentials) }
        XCTAssertEqual(try store.read(two).mode, .none)
    }

    #if os(macOS)
    func testProxyRestartAndLostReply() async throws {
        guard let port = ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_PROXY"],
              let secret = ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_PROXY_SECRET"] else {
            throw XCTSkip("Use scripts/test-parity-proxy.mjs with the disposable service")
        }
        let origin = try ServerOrigin("http://127.0.0.1:55433")
        let other = try ServerOrigin("http://localhost:55433")
        let client = AccountClient(root: root)
        var form = manual()
        form.port = port
        form.password = secret
        form.user = "reader"
        form.domain = "QA"
        let bad = manualWithWrongPassword(form)
        do { _ = try await client.testConnection(bad, origin: origin, session: nil); XCTFail("proxy bypass") }
        catch ServerError.response(407, _, _) {}
        let ready = try await client.testConnection(form, origin: origin, session: nil)
        XCTAssertTrue(ready)
        let initial = try await client.connectionSettings(origin: origin, session: nil)
        XCTAssertEqual(initial.mode, .none)
        try await client.applyConnection(form, origin: origin, session: nil)
        defer { try? ConnectionStore(root: root, vault: DeviceKeychain(root: root)).save(ConnectionSettings(), for: origin) }
        let email = UUID().uuidString + "@example.invalid"
        let user = try await client.signIn(origin: origin, email: email, password: UUID().uuidString, register: true)
        defer {
            let suffix = (try? Installation(root: root).device(for: origin, create: false))?.uuidString ?? ""
            try? DeviceKeychain(root: root).remove(origin.directory + "/" + user.profile.account.uuidString + "/" + suffix)
        }
        do { try await client.applyConnection(form, origin: other, session: user.session); XCTFail() }
        catch ReplicaError.staleRequest {}
        let pending = try await client.createInboxTask(session: user.session, title: "Crossing")
        XCTAssertEqual(pending.state.pending.count, 1)
        do { _ = try await client.synchronize(session: user.session); XCTFail("expected lost reply") }
        catch let error as URLError { XCTAssertEqual(error.code, .networkConnectionLost) }
        let rebooted = AccountClient(root: root)
        let restored = try await rebooted.resume()
        let cached = try XCTUnwrap(restored)
        XCTAssertEqual(cached.state.pending, pending.state.pending)
        let saved = try await rebooted.connectionSettings(origin: origin, session: cached.session)
        XCTAssertEqual(saved, form)
        // The server has already rotated the token. Cancelling a preference
        // change here must leave both the refresh and replay on the old route.
        let barrier = URL(filePath: try XCTUnwrap(ProcessInfo.processInfo.environment["TASKOVSKY_PROXY_BARRIER"]))
        let sync = Task { try await rebooted.synchronize(session: cached.session) }
        for _ in 0..<250 where !FileManager.default.fileExists(atPath: barrier.appending(path: "held").path) {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: barrier.appending(path: "held").path))
        let change = Task { try await rebooted.applyConnection(bad, origin: origin, session: cached.session) }
        try await Task.sleep(for: .milliseconds(120))
        change.cancel()
        do { try await change.value; XCTFail("changed an active route during refresh") }
        catch is CancellationError {}
        let unchanged = try await rebooted.connectionSettings(origin: origin, session: cached.session)
        XCTAssertEqual(unchanged, form)
        try Data().write(to: barrier.appending(path: "release"), options: .withoutOverwriting)
        let final = try await sync.value
        XCTAssertTrue(final.state.pending.isEmpty)
        XCTAssertEqual(final.inboxTasks.map(\.title), ["Crossing"])
        XCTAssertEqual(final.inboxTasks.first?.version, 1)
        try await rebooted.applyConnection(bad, origin: origin, session: cached.session)
        do { _ = try await rebooted.checkReadiness(session: cached.session); XCTFail("bypass") }
        catch ServerError.response(407, _, _) {}
        try await rebooted.applyConnection(form, origin: origin, session: cached.session)
        try await rebooted.signOut(session: cached.session)
        let unrelated = try await rebooted.connectionSettings(origin: other, session: nil)
        XCTAssertEqual(unrelated, ConnectionSettings())
        let direct = try await rebooted.testConnection(unrelated, origin: other, session: nil)
        XCTAssertTrue(direct)
    }

    private func manualWithWrongPassword(_ settings: ConnectionSettings) -> ConnectionSettings {
        var form = settings
        form.password = "wrong"
        return form
    }
    #endif
}
