import Foundation
import XCTest
@testable import TaskovskySync

final class ReplicaTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let account = UUID()
    private let device = UUID()

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private func open(_ device: UUID? = nil, account: UUID? = nil, inbox: String = "Inbox_A") throws -> ProfileReplica {
        let owner = try ProfileID(origin: ServerOrigin("https://test.example.invalid"), account: account ?? self.account)
        return try ProfileReplica(root: root, profile: owner, device: device ?? self.device, inbox: inbox)
    }

    private func page(_ edit: (inout [String: WireValue]) throws -> Void) throws -> Data {
        var fields = try XCTUnwrap(WireValue.parse(fixture("populated")).object)
        try edit(&fields)
        return try WireValue.object(fields).encoded()
    }

    func testProjectedListOrderHierarchyAndFoldsLeaveStoredRecordsIntact() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let workspace = AccountWorkspace(session: UUID(), profile: replica.profile, email: "qa@example.invalid",
                                         inbox: replica.inbox, state: state, profileDirectory: replica.directory)
        let projection = PersonalLists(workspace)
        XCTAssertEqual(projection.entries.map(\.id), ["Inbox_A", "A-empty", "A-hidden", "A-board", "A-line", "A-archive"])
        XCTAssertEqual(projection.entries[3].folderName, "Field trips")
        XCTAssertEqual(projection.entries.last?.archived, true)
        XCTAssertEqual(projection.rows(in: "A-empty", folded: []).count, 0)
        let rows = projection.rows(in: "A-board", folded: [])
        let branch = try XCTUnwrap(rows.firstIndex { $0.id == "A-root" })
        XCTAssertEqual(rows.dropFirst(branch).prefix(5).map(\.depth), [0, 1, 2, 3, 4])
        let collapsed = projection.rows(in: "A-board", folded: ["A-level1"])
        XCTAssertEqual(collapsed.first(where: { $0.id == "A-level1" })?.expanded, false)
        XCTAssertEqual(collapsed.count + 3, rows.count)
        let inbox = projection.rows(in: "Inbox_A", folded: [])
        XCTAssertFalse(inbox.contains { ["A-completed", "A-abandoned", "A-trash"].contains($0.id) })
        XCTAssertEqual(rows.filter(\.isNote).map(\.id), ["A-note"])
        XCTAssertFalse(inbox.contains(where: \.isNote))
        let after = try await replica.snapshot()
        XCTAssertEqual(after.sequence, state.sequence)
        XCTAssertEqual(after.records.mapValues(\.payload), state.records.mapValues(\.payload))
        XCTAssertTrue(after.pending.isEmpty)
    }

    func testCaptureUsesSavedPriorityAndPlacementFromTheSameProjection() async throws {
        let replica = try open()
        let defaults = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            func preference(_ name: String, _ value: WireValue) -> WireValue {
                .object(["entityId": .string(name), "kind": .string("preference"), "schemaVersion": .integer(3),
                         "version": .string("1"), "deleted": .bool(false),
                         "payload": .object(["key": .string(name), "value": value])])
            }
            images.append(preference("defaultPriority", .integer(5)))
            images.append(preference("captureDefaults", .object([
                "projectId": .null, "date": .string("none"), "durationMinutes": .null, "timedReminder": .null,
                "allDayReminder": .null, "tagIds": .array([]), "recognizeDate": .bool(true), "placement": .string("bottom")
            ])))
            page["entities"] = .array(images)
        }
        try await replica.stage(defaults, schema: 3)
        let one = try await replica.createInboxTask(title: "First", placement: .top)
        let two = try await replica.createInboxTask(title: "Second", placement: .top)
        let state = try await open().snapshot()
        XCTAssertEqual(state.records[one]?.payload["priority"], .integer(5))
        XCTAssertGreaterThan(try XCTUnwrap(state.records[two]?.rank), try XCTUnwrap(state.records[one]?.rank))
        XCTAssertEqual(state.pending, [one, two])
    }

    func testEveryContractReopensAndBacksUpOnUpgrade() async throws {
        for (name, schema) in [("v1", Int64(1)), ("v2", 2), ("populated", 3)] {
            let replica = try open()
            try await replica.stage(fixture(name), schema: schema)
            let state = try await open().snapshot()
            XCTAssertEqual(state.schema, schema)
            XCTAssertEqual(state.records.values.filter(\.isInbox).map(\.key.id), ["Inbox_A"])
            XCTAssertEqual(state.records.count, schema == 3 ? 41 : 1)
        }
        let files = try XCTUnwrap(FileManager.default.enumerator(atPath: root.path)?.allObjects as? [String])
        XCTAssertEqual(files.filter { $0.contains("before-upgrade") }.count, 2)
        XCTAssertThrowsError(try open(UUID()))
        XCTAssertThrowsError(try open(inbox: "other"))
        do { _ = try await open(account: UUID()).snapshot(); XCTFail("foreign account exposed") }
        catch ReplicaError.notReady {}
    }

    func testStageRejectsReorderedRepeatedAndInconsistentPagesAndRegression() async throws {
        let replica = try open()
        try await replica.stage(fixture("v1"), schema: 1)
        let first = try page { fields in
            fields["entities"] = .array(Array(try XCTUnwrap(fields["entities"]?.array).prefix(20)))
            fields["nextPageToken"] = .string("more")
        }
        let second = try page { fields in
            fields["entities"] = .array(Array(try XCTUnwrap(fields["entities"]?.array).dropFirst(20)))
        }
        let token = try await replica.stage(first, schema: 3)
        XCTAssertEqual(token, "more")
        let before = try await open().snapshot()
        XCTAssertEqual(before.schema, 1)
        let changed = try page { $0["cursor"] = .string("different") }
        let cycle = try page { fields in
            fields["entities"] = .array(Array(try XCTUnwrap(fields["entities"]?.array).dropFirst(20)))
            fields["nextPageToken"] = .string("more")
        }
        for (data, token) in [(second, "unknown"), (first, "more"), (changed, "more"), (cycle, "more")] {
            do { try await replica.stage(data, schema: 3, requestedToken: token); XCTFail("invalid page installed") }
            catch {}
            let current = try await replica.snapshot()
            XCTAssertEqual(current.records.count, 1)
            XCTAssertEqual(current.sequence, before.sequence)
        }
        try await open().stage(second, schema: 3, requestedToken: token)
        let installed = try await replica.snapshot()
        XCTAssertEqual(installed.records.count, 41)
        do { try await replica.stage(page { $0["asOfSequence"] = .string("0") }, schema: 3); XCTFail() }
        catch WireError.invalidPosition {}
        do { try await replica.stage(page { $0["entities"] = .array([]) }, schema: 3); XCTFail() }
        catch ReplicaError.invalidInbox {}
        let final = try await replica.snapshot()
        XCTAssertEqual(final.sequence, installed.sequence)
        XCTAssertEqual(final.records.count, 41)
    }

    func testUnknownShapePausesAndPreservesPendingUntilVerifiedSnapshot() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let task = try await replica.createInboxTask(title: "Offline", placement: .top)
        let frozen = try await replica.prepare()
        let unknown = try page { fields in
            var items = try XCTUnwrap(fields["entities"]?.array)
            var image = try XCTUnwrap(items[0].object)
            var payload = try XCTUnwrap(image["payload"]?.object)
            payload["future"] = .bool(false)
            image["payload"] = .object(payload)
            items[0] = .object(image)
            fields["entities"] = .array(items)
        }
        do { try await replica.stage(unknown, schema: 3); XCTFail() }
        catch WireError.unsupported {}
        let reopened = try open()
        let state = try await reopened.snapshot()
        XCTAssertTrue(state.paused)
        XCTAssertEqual(state.pending, [task])
        XCTAssertEqual(state.records[task]?.title, "Offline")
        XCTAssertEqual(state.records[task]?.rank, -268435457)
        do { _ = try await reopened.prepare(); XCTFail() } catch ReplicaError.paused {}
        do { _ = try await reopened.createInboxTask(title: "blocked"); XCTFail() } catch ReplicaError.paused {}
        try await reopened.stage(fixture("populated"), schema: 3)
        let replay = try await reopened.prepare()
        XCTAssertEqual(replay.body, frozen.body)
        let reset = try page { $0["generation"] = .string(UUID().uuidString.lowercased()) }
        try await reopened.stage(reset, schema: 3)
        let restored = try await reopened.snapshot()
        XCTAssertEqual(restored.drafts, 1)
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertNil(restored.records[task])
        do { _ = try await reopened.apply(Data(), to: replay); XCTFail() } catch ReplicaError.staleRequest {}
    }

    private func response(_ batch: SyncBatch, results: [WireValue], groups: [WireValue], through: Int64, more: Bool) throws -> Data {
        try WireValue.object([
            "generation": .string(batch.generation), "nextCursor": .string("cursor-\(through)"),
            "throughSequence": .string(String(through)), "hasMore": .bool(more),
            "results": .array(results), "changes": .array(groups)
        ]).encoded()
    }

    func testReceiptAheadOfFeedSurvivesRestartAndPartialApplyRollsBack() async throws {
        let replica = try open()
        try await replica.stage(fixture("v1"), schema: 1)
        let key = try await replica.createInboxTask(title: "March")
        let request = try await replica.prepare()
        let body = try WireValue.parse(request.body)
        let mutation = try XCTUnwrap(body["mutations"]?.array?.first)
        let receipt = WireValue.object(["status": .string("accepted"), "mutationId": try XCTUnwrap(mutation["mutationId"]),
                                        "sequence": .string("3"), "version": .string("1")])
        func group(_ n: Int, _ id: String) throws -> WireValue {
            let image = WireValue.object(["kind": .string("task"), "entityId": .string(id), "version": .string("1"),
                                         "schemaVersion": .integer(1), "deleted": .bool(false), "payload": try XCTUnwrap(mutation["payload"])])
            return .object(["sequence": .string(String(n)), "entities": .array([image])])
        }
        let broken = try response(request, results: [receipt], groups: [group(2, "a"), group(4, "b")], through: 4, more: false)
        do { _ = try await replica.apply(broken, to: request); XCTFail() } catch WireError.invalidPosition {}
        let unchanged = try await replica.snapshot()
        XCTAssertEqual(unchanged.records.count, 2)
        XCTAssertEqual(unchanged.sequence, 1)
        let retry = try await open().prepare()
        XCTAssertEqual(retry.body, request.body)
        let first = try response(request, results: [receipt], groups: [group(2, "a")], through: 2, more: true)
        let more = try await replica.apply(first, to: request)
        XCTAssertTrue(more)
        let before = try await open().snapshot()
        XCTAssertEqual(before.pending, [key])
        XCTAssertEqual(before.sequence, 2)
        let drain = try await open().prepare()
        XCTAssertTrue(drain.ids.isEmpty)
        let last = try response(drain, results: [], groups: [group(3, key.id)], through: 3, more: false)
        let again = try await replica.apply(last, to: drain)
        XCTAssertFalse(again)
        let final = try await replica.snapshot()
        XCTAssertTrue(final.pending.isEmpty)
        XCTAssertEqual(final.sequence, 3)
        XCTAssertEqual(final.records.count, 3)
        XCTAssertEqual(final.records[key]?.title, "March")
    }

    func testParkedDraftMigrationPreservesUnknownTextOrderAndFrozenBytes() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let text = "**A**\r\ne\u{301} 🌊\n[map](https://example.invalid)"
        let one = try await replica.createInboxTask(title: "Same", content: text)
        let two = try await replica.createInboxTask(title: "Same", content: "second")
        let batch = try await replica.prepare()
        let reset = try page { $0["generation"] = .string(UUID().uuidString.lowercased()) }
        try await replica.stage(reset, schema: 3)
        let prior = try await replica.parkedDrafts()
        XCTAssertEqual(prior.map(\.id), batch.ids)
        XCTAssertNotNil(prior.first?.createdAt)
        let before = try await replica.convertToFirstDraftFormat()
        let upgraded = try open()
        let drafts = try await upgraded.parkedDrafts()
        XCTAssertEqual(drafts.map(\.id), batch.ids)
        XCTAssertEqual(drafts.map(\.title), ["Same", "Same"])
        XCTAssertNil(drafts.first?.createdAt)
        XCTAssertEqual(Array(drafts[0].content.utf8), Array(text.utf8))
        XCTAssertEqual(drafts[1].content, "second")
        XCTAssertEqual(drafts[0].reason, "sync_generation_changed")
        let mutations = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        for (i, key) in [one, two].enumerated() {
            let fields = try WireValue.parse(Data(drafts[i].savedFields.utf8))
            XCTAssertEqual(fields["id"], .string(key.id))
            XCTAssertEqual(fields["frozen"], mutations[i])
            XCTAssertEqual(fields["desired"]?["payload"], mutations[i]["payload"])
            XCTAssertNil(fields["createdAt"])
        }
        let after = try await upgraded.rawDrafts()
        XCTAssertEqual(after, before)
        let untouched = try await upgraded.prepare()
        XCTAssertTrue(untouched.ids.isEmpty)
        let again = try await open().parkedDrafts()
        XCTAssertEqual(again.map(\.id), batch.ids)
        let files = try XCTUnwrap(FileManager.default.enumerator(atPath: root.path)?.allObjects as? [String])
        XCTAssertEqual(files.filter { $0.contains("before-upgrade") }.count, 1)
    }

    func testInvalidEditAndStaleGenerationNeverWriteAndConflictParksText() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let record = try XCTUnwrap(state.records.values.first { $0.key.id == "A-root" })
        do { try await replica.retitle(record, generation: "stale", title: "x"); XCTFail() }
        catch ReplicaError.staleRecord {}
        do { _ = try await replica.createInboxTask(title: "  "); XCTFail() }
        catch WireError.unsupported {}
        let before = try await replica.prepare()
        XCTAssertTrue(before.ids.isEmpty)
        try await replica.retitle(record, generation: state.generation, title: "Preserve me")
        let request = try await replica.prepare()
        let receipt = WireValue.object(["status": .string("conflict"), "mutationId": .string(try XCTUnwrap(request.ids.first)), "current": .null])
        let data = try response(request, results: [receipt], groups: [], through: state.sequence, more: false)
        _ = try await replica.apply(data, to: request)
        let after = try await open().snapshot()
        XCTAssertTrue(after.pending.isEmpty)
        XCTAssertEqual(after.drafts, 1)
        XCTAssertEqual(after.records[record.key]?.title, record.title)
        let drafts = try await replica.parkedDrafts()
        let draft = try XCTUnwrap(drafts.first)
        XCTAssertEqual(draft.title, "Preserve me")
        XCTAssertEqual(draft.content, record.content)
        let fields = try WireValue.parse(Data(draft.savedFields.utf8))
        XCTAssertEqual(fields["evidence"], receipt)
        XCTAssertEqual(fields["baseVersion"], .string(String(record.version)))
    }
}

private extension ProfileReplica {
    func convertToFirstDraftFormat() throws -> [[ProfileDatabase.Value]] {
        try db.transaction {
            try db.run("ALTER TABLE drafts DROP COLUMN created_at")
            try db.run("ALTER TABLE drafts DROP COLUMN accepted_sequence")
            try db.run("ALTER TABLE drafts DROP COLUMN accepted_version")
            try db.run("PRAGMA user_version=1")
        }
        return try rawDrafts()
    }

    func rawDrafts() throws -> [[ProfileDatabase.Value]] {
        try db.rows("SELECT uid,generation,kind,id,base,desired,frozen,reason,receipt FROM drafts ORDER BY rowid")
    }
}
