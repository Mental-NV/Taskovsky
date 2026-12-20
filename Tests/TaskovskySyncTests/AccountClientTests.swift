import Foundation
import XCTest
@testable import TaskovskySync

private final class MemoryVault: CredentialVault, @unchecked Sendable {
    private var values: [String: String] = [:]
    private let lock = NSLock()
    func read(_ key: String) -> String? { lock.withLock { values[key] } }
    func save(_ secret: String, for key: String) { lock.withLock { values[key] = secret } }
    func remove(_ key: String) { lock.withLock { values[key] = nil } }
    var secrets: [String] { lock.withLock { Array(values.values) } }
}

private actor InterruptedTransport: ServerTransport {
    let real: DirectTransport
    var offline = false
    var dropped = false
    var expired = false
    var refreshes = 0
    var mode = Readiness.ready
    var checks = 0
    var revocations = 0
    enum Readiness { case ready, unavailable, delayed, invalid }
    func simulate(_ mode: Readiness) { self.mode = mode }
    var posted = [Data]()

    init(_ origin: ServerOrigin) { real = DirectTransport(origin: origin) }
    func interrupt() { offline = true }
    func reconnect() { offline = false }
    func expire() { expired = true }
    func loseResponse() { dropped = true }

    func send(_ method: String, path: String, body: Data?, access: String?, expected: Int) async throws -> Data {
        if offline { throw URLError(.notConnectedToInternet) }
        if path == "/v1/sessions/refresh" { refreshes += 1 }
        if path == "/health/ready" {
            XCTAssertNil(access)
            XCTAssertNil(body)
            XCTAssertEqual(method, "GET")
            checks += 1
            switch mode {
            case .unavailable: throw ServerError.response(status: 503, code: "unavailable", retryAfter: nil)
            case .delayed: try await Task.sleep(for: .seconds(20))
            case .invalid: return Data(#"{"status":"live"}"#.utf8)
            case .ready: break
            }
        }
        if path.hasSuffix("/sync"), let body {
            posted.append(body)
            if expired {
                expired = false
                throw ServerError.response(status: 401, code: "invalid_session", retryAfter: nil)
            }
        }
        let data = try await real.send(method, path: path, body: body, access: access, expected: expected)
        if path == "/v1/sessions/current" && method == "DELETE" { revocations += 1 }
        if dropped && path.hasSuffix("/sync") {
            dropped = false
            throw URLError(.networkConnectionLost)
        }
        return data
    }
}

private actor DelayedLogin: ServerTransport {
    var started = false
    func send(_ method: String, path: String, body: Data?, access: String?, expected: Int) async throws -> Data {
        started = true
        try await Task.sleep(for: .seconds(20))
        throw ServerError.invalidResponse
    }
}

final class AccountClientTests: XCTestCase {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let email = UUID().uuidString.lowercased() + "@example.invalid"
    let password = " " + UUID().uuidString + " 🌲 "
    private let vault = MemoryVault()

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    func testInvalidCredentialsAndCancellationCannotPublish() async throws {
        let http = DelayedLogin()
        let origin = try ServerOrigin("https://sample.example.invalid")
        let client = AccountClient(root: root, vault: vault) { _ in http }
        for (mail, secret) in [("a..b@host.test", password), ("a@-example.org", password), (email, "tiny")] {
            do { _ = try await client.signIn(origin: origin, email: mail, password: secret, register: false); XCTFail() }
            catch WireError.unsupported {}
        }
        let started = await http.started
        XCTAssertFalse(started)
        let work = Task { try await client.signIn(origin: origin, email: email, password: password, register: false) }
        while await !http.started { await Task.yield() }
        do { _ = try await client.resume(); XCTFail() } catch ServerError.inProgress {}
        work.cancel()
        do { _ = try await work.value; XCTFail() } catch is CancellationError {}
        let restored = try await client.resume()
        XCTAssertNil(restored)
        XCTAssertTrue(vault.secrets.isEmpty)
    }

    func testInstallationIdentityIsScopedAndCannotBeRecreatedOnResume() throws {
        let store = Installation(root: root)
        let one = try ServerOrigin("https://one.example.invalid")
        let two = try ServerOrigin("https://two.example.invalid")
        XCTAssertThrowsError(try store.device(for: one, create: false))
        let id = try store.device(for: one, create: true)
        XCTAssertEqual(try store.device(for: one, create: false), id)
        XCTAssertNotEqual(try store.device(for: two, create: true), id)
    }

    func testRegistrationRotationLostReplyAndOfflineSignOut() async throws {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Requires a disposable loopback PostgreSQL fixture")
        }
        let origin = try ServerOrigin("http://127.0.0.1:55433")
        let http = InterruptedTransport(origin)
        func open() -> AccountClient { AccountClient(root: root, vault: vault) { _ in http } }
        let local = root.appending(path: "workspace.json")
        let legacy = Data(#"{"futureText":[{"span":"keep me"}]}"#.utf8)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try legacy.write(to: local)
        let client = open()
        let initial = try await client.signIn(origin: origin, email: "  " + email + " ", password: password, register: true)
        XCTAssertEqual(initial.state.schema, 3)
        XCTAssertTrue(initial.inboxTasks.isEmpty)
        let token = try XCTUnwrap(vault.secrets.first)
        await http.interrupt()
        let pending = try await client.createInboxTask(session: initial.session, title: "  Подготовить 🌲  ")
        XCTAssertEqual(pending.state.pending.count, 1)
        let rebooted = open()
        let restored = try await rebooted.resume()
        let cached = try XCTUnwrap(restored)
        XCTAssertEqual(cached.inboxTasks.first?.title, "Подготовить 🌲")
        XCTAssertEqual(cached.inboxTasks.first?.projectID, initial.inbox)
        do { _ = try await rebooted.synchronize(session: cached.session); XCTFail() } catch is URLError {}
        await http.reconnect()
        await http.loseResponse()
        do { _ = try await rebooted.synchronize(session: cached.session); XCTFail() } catch is URLError {}
        XCTAssertNotEqual(vault.secrets.first, token)
        await http.expire()
        let confirmed = try await rebooted.synchronize(session: cached.session)
        let posts = await http.posted
        XCTAssertEqual(Set(posts.suffix(3)).count, 1)
        XCTAssertEqual(confirmed.inboxTasks.count, 1)
        XCTAssertTrue(confirmed.state.pending.isEmpty)
        let rotations = await http.refreshes
        XCTAssertEqual(rotations, 2)
        await http.interrupt()
        _ = try await rebooted.createInboxTask(session: cached.session, title: "Later")
        try await rebooted.signOut(session: cached.session)
        XCTAssertTrue(vault.secrets.isEmpty)
        let signedOut = try await open().resume()
        XCTAssertNil(signedOut)
        await http.reconnect()
        let otherEmail = UUID().uuidString + "@example.invalid"
        let other = try await rebooted.signIn(origin: origin, email: otherEmail, password: password, register: true)
        XCTAssertTrue(other.inboxTasks.isEmpty)
        do { _ = try await rebooted.parkedDrafts(session: cached.session); XCTFail() }
        catch ReplicaError.staleRequest {}
        let drafts = try await rebooted.parkedDrafts(session: other.session)
        XCTAssertTrue(drafts.isEmpty)
        do { _ = try await rebooted.createInboxTask(session: cached.session, title: "stale"); XCTFail() }
        catch ReplicaError.staleRequest {}
        try await rebooted.signOut(session: other.session)
        let original = try await rebooted.signIn(origin: origin, email: email, password: password, register: false)
        XCTAssertEqual(original.profile, initial.profile)
        XCTAssertEqual(original.inboxTasks.count, 2)
        XCTAssertTrue(original.state.pending.isEmpty)
        XCTAssertEqual(try Data(contentsOf: local), legacy)
        try await rebooted.signOut(session: original.session)
    }

    func testExistingAccountNeedsExplicitUpgradeAndResumedSignOutRevokesSession() async throws {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Requires a disposable loopback PostgreSQL fixture")
        }
        let origin = try ServerOrigin("http://127.0.0.1:55433")
        let http = InterruptedTransport(origin)
        func open() -> AccountClient { AccountClient(root: root, vault: vault) { _ in http } }
        let client = open()
        let request = try WireValue.object(["email": .string(email), "password": .string(password)]).encoded()
        _ = try await http.send("POST", path: "/v1/accounts", body: request, access: nil, expected: 201)
        do {
            _ = try await client.signIn(origin: origin, email: email, password: password, register: true)
            XCTFail("existing account registered again")
        } catch ServerError.response(409, "email_exists", _) {}
        do {
            _ = try await client.signIn(origin: origin, email: email, password: UUID().uuidString, register: false)
            XCTFail("wrong password accepted")
        } catch ServerError.response(401, "invalid_credentials", _) {}
        XCTAssertTrue(vault.secrets.isEmpty)
        let user = try await client.signIn(origin: origin, email: email, password: password, register: false)
        XCTAssertEqual(user.state.schema, 1)
        _ = try await client.createInboxTask(session: user.session, title: "Before upgrade")
        let second = try await client.upgrade(session: user.session)
        XCTAssertEqual(second.state.schema, 2)
        XCTAssertTrue(second.state.pending.isEmpty)
        XCTAssertEqual(second.inboxTasks.first?.title, "Before upgrade")
        let third = try await client.upgrade(session: user.session)
        XCTAssertEqual(third.state.schema, 3)
        XCTAssertEqual(third.inboxTasks.map(\.key), second.inboxTasks.map(\.key))
        let restarted = open()
        let resumed = try await restarted.resume()
        let session = try XCTUnwrap(resumed?.session)
        try await restarted.signOut(session: session)
        let revocations = await http.revocations
        XCTAssertEqual(revocations, 1)
        XCTAssertTrue(vault.secrets.isEmpty)
    }

    func testReadinessDoesNotSendCredentialsOrChangePendingWork() async throws {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Requires a disposable loopback PostgreSQL fixture")
        }
        let origin = try ServerOrigin("http://127.0.0.1:55433")
        let http = InterruptedTransport(origin)
        let client = AccountClient(root: root, vault: vault) { _ in http }
        let user = try await client.signIn(origin: origin, email: email, password: password, register: true)
        let id = user.session
        let before = try await client.createInboxTask(session: id, title: "Offline")
        await http.simulate(.delayed)
        let check = Task { try await client.checkReadiness(session: id) }
        while await http.checks == 0 { await Task.yield() }
        check.cancel()
        do { _ = try await check.value; XCTFail() } catch is CancellationError {}
        await http.simulate(.unavailable)
        let unavailable = try await client.checkReadiness(session: id)
        XCTAssertFalse(unavailable)
        await http.simulate(.invalid)
        do { _ = try await client.checkReadiness(session: id); XCTFail() } catch ServerError.invalidResponse {}
        await http.interrupt()
        do { _ = try await client.checkReadiness(session: id); XCTFail() } catch is URLError {}
        await http.reconnect()
        await http.simulate(.ready)
        let ready = try await client.checkReadiness(session: id)
        XCTAssertTrue(ready)
        let after = try await client.localWorkspace(session: id)
        XCTAssertEqual(after.state.pending, before.state.pending)
        XCTAssertEqual(after.state.sequence, before.state.sequence)
        try await client.signOut(session: id)
    }

    #if os(macOS)
    func testIsolatedKeychainRoundTrip() throws {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Explicit disposable test run only")
        }
        let keychain = DeviceKeychain(root: root)
        let key = UUID().uuidString
        defer { try? keychain.remove(key) }
        let first = UUID().uuidString
        try keychain.save(first, for: key)
        XCTAssertEqual(try keychain.read(key), first)
        let second = UUID().uuidString
        try keychain.save(second, for: key)
        XCTAssertEqual(try keychain.read(key), second)
        try keychain.remove(key)
        XCTAssertNil(try keychain.read(key))
    }
    #endif
}
