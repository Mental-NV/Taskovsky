import Foundation
import XCTest
@testable import TaskovskySync

/// Explicitly opt in only with the path to a fresh seed-parity-fixture.mjs account.
/// An external server or credentials supplied by the app are never accepted.
final class ServiceTests: XCTestCase {
    func testOfflineReplayConflictAndIndependentPull() async throws {
        guard let folder = ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] else {
            throw XCTSkip("Requires a disposable loopback PostgreSQL fixture")
        }
        let root = URL(fileURLWithPath: folder).appending(path: UUID().uuidString)
        let file = URL(fileURLWithPath: folder).appending(path: "account.json")
        let config = try WireValue.parse(Data(contentsOf: file))
        let origin = try ServerOrigin("http://127.0.0.1:55433")
        let email = try XCTUnwrap(config["email"]?.string)
        guard config["origin"]?.string == origin.value, email.hasSuffix("@example.invalid"),
              UUID(uuidString: String(email.prefix(36))) != nil else { return XCTFail("Expected a synthetic account") }
        let owner = ProfileID(origin: origin, account: try XCTUnwrap(config["accountId"]?.string.flatMap(UUID.init(uuidString:))))
        let inbox = try XCTUnwrap(config["inboxId"]?.string)
        let transport = DirectTransport(origin: origin)
        let device = UUID()
        func client(_ id: UUID) throws -> ProfileReplica {
            try ProfileReplica(root: root.appending(path: id.uuidString), profile: owner, device: id, inbox: inbox)
        }
        func login(_ replica: ProfileReplica) async throws -> String {
            let body = WireValue.object(["email": .string(email), "password": try XCTUnwrap(config["password"]),
                                         "deviceId": .string(replica.device.uuidString.lowercased())])
            let reply = try await transport.send("POST", path: "/v1/sessions", body: body.encoded())
            let session = try WireValue.parse(reply)
            try Contract.load(1).validate("Session", session)
            let access = try XCTUnwrap(session["accessToken"]?.string)
            var next: String?
            repeat {
                let path = "/v3/me/snapshot" + (next.map { "?pageToken=" + $0 } ?? "")
                let page = try await transport.send("GET", path: path, access: access)
                next = try await replica.stage(page, schema: 3, requestedToken: next)
                if next != nil {
                    do { _ = try await replica.snapshot(); XCTFail("Published an unfinished snapshot") }
                    catch ReplicaError.notReady {}
                }
            } while next != nil
            return access
        }
        func post(_ batch: SyncBatch, _ access: String) async throws -> Data {
            try await transport.send("POST", path: "/v3/me/sync", body: batch.body, access: access)
        }
        func sync(_ replica: ProfileReplica, _ access: String) async throws {
            let batch = try await replica.prepare()
            let response = try await post(batch, access)
            let more = try await replica.apply(response, to: batch)
            XCTAssertFalse(more)
        }
        let first = try client(device)
        let access = try await login(first)
        let before = try await first.snapshot()
        XCTAssertEqual(Set(before.records.keys.map(\.kind)).count, 19)
        let key = try await first.createInboxTask(title: "Field report", content: "🌲\r\n**Съёмка**", placement: .top)
        let frozen = try await client(device).prepare()
        _ = try await post(frozen, access) // lose the successful response
        let restarted = try client(device)
        let retry = try await restarted.prepare()
        XCTAssertEqual(retry.body, frozen.body)
        try await sync(restarted, access)
        let applied = try await restarted.snapshot()
        XCTAssertEqual(applied.sequence, before.sequence + 1)
        XCTAssertEqual(applied.records.count, before.records.count + 1)
        XCTAssertTrue(applied.pending.isEmpty)
        let second = try client(UUID())
        let secondAccess = try await login(second)
        let other = try await second.snapshot()
        XCTAssertEqual(other.records[key]?.projectID, inbox)
        try await second.retitle(XCTUnwrap(other.records[key]), generation: other.generation, title: "Revised")
        try await sync(second, secondAccess)
        try await restarted.retitle(XCTUnwrap(applied.records[key]), generation: applied.generation, title: "Late")
        try await sync(restarted, access)
        let after = try await restarted.snapshot()
        XCTAssertEqual(after.drafts, 1)
        XCTAssertEqual(after.records[key]?.title, "Revised")
        XCTAssertEqual(after.records[key]?.version, 2)
        XCTAssertEqual(after.records[key]?.content, "🌲\r\n**Съёмка**")
        let third = try client(UUID())
        let thirdAccess = try await login(third)
        let fresh = try await third.snapshot()
        XCTAssertEqual(fresh.sequence, after.sequence)
        XCTAssertEqual(fresh.records[key]?.title, "Revised")
        XCTAssertEqual(fresh.records.count, applied.records.count)
        for (key, prior) in before.records {
            XCTAssertEqual(try prior.payload.encoded(), try fresh.records[key]?.payload.encoded())
        }

        // Push a full 200-image page past the idle device, then let that
        // device receive a receipt beyond the end of its delivered page.
        for index in 0..<200 {
            _ = try await third.createInboxTask(title: "Batch \(index)")
        }
        for _ in 0..<2 {
            let batch = try await third.prepare()
            XCTAssertEqual(batch.ids.count, 100)
            try await sync(third, thirdAccess)
        }
        let late = try await restarted.createInboxTask(title: "After page one")
        let pageOne = try await restarted.prepare()
        let pageOneBytes = try await post(pageOne, access)
        let more = try await restarted.apply(pageOneBytes, to: pageOne)
        XCTAssertTrue(more)
        let covered = try await restarted.snapshot()
        XCTAssertEqual(covered.pending, [late])
        XCTAssertEqual(covered.sequence, fresh.sequence + 200)
        try await sync(client(device), access)
        let done = try await restarted.snapshot()
        XCTAssertTrue(done.pending.isEmpty)
        XCTAssertEqual(done.sequence, fresh.sequence + 201)
        let empty = try client(UUID())
        _ = try await login(empty)
        let reloaded = try await empty.snapshot()
        XCTAssertEqual(reloaded.records.count, fresh.records.count + 201)
        XCTAssertEqual(reloaded.sequence, done.sequence)
        XCTAssertEqual(reloaded.records[late]?.title, "After page one")
    }
}
