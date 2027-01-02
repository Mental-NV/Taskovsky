import Foundation
import XCTest
@testable import TaskovskySync

final class BatchPriorityTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private func fixtureAccount() async throws -> (ProfileReplica, AccountWorkspace) {
        let replica = try ProfileReplica(root: root, profile: profile(), device: UUID(), inbox: "Inbox_A")
        try await replica.stage(fixture("populated"), schema: 3)
        let owner = try await AccountWorkspace(session: UUID(), profile: replica.profile, email: "qa@example.invalid",
                                               inbox: replica.inbox, state: replica.snapshot(), profileDirectory: root)
        return (replica, owner)
    }

    private func rows(_ owner: AccountWorkspace, _ ids: String...) throws -> [AccountRecord] {
        try ids.map { id in try XCTUnwrap(owner.state.records.values.first { $0.key.id == id }, id) }
    }

    func testBatchPriorityTargetsOnlyOrdinaryTasksAndSkipsUnchangedImages() async throws {
        let (replica, owner) = try await fixtureAccount()
        let rows = try rows(owner, "A-root", "A-note", "A-completed", "A-journal", "A-abandoned", "A-trash", "A-due")
        let group = try XCTUnwrap(PersonalBatchPriority(owner, selection: rows))
        XCTAssertEqual(group.keys.count, 7)
        XCTAssertEqual(group.eligible, [rows[0].key, rows[2].key, rows[4].key, rows[6].key])
        XCTAssertNil(group.common)
        let expected = Set([rows[2].key, rows[4].key, rows[6].key])
        try await replica.setPriority(.medium, for: group)
        let written = try await replica.snapshot()
        XCTAssertEqual(written.pending, expected)
        XCTAssertEqual(written.records.count, owner.state.records.count)
        for (key, original) in owner.state.records {
            var payload = original.payload
            if expected.contains(key) {
                var fields = try XCTUnwrap(payload.object)
                fields["priority"] = .integer(3)
                payload = .object(fields)
            }
            XCTAssertEqual(try written.records[key]?.payload.encoded(), try payload.encoded(), key.id)
        }
    }

    func testBatchPriorityChecksEveryImageBeforeEnqueueingAndRetainsEarlierWrites() async throws {
        let (replica, owner) = try await fixtureAccount()
        let selected = try rows(owner, "A-root", "A-note", "A-completed")
        let original = try XCTUnwrap(PersonalBatchPriority(owner, selection: selected))
        let pair = try XCTUnwrap(PersonalBatchPriority(owner, selection: Array(selected.dropFirst())))
        XCTAssertEqual(pair.common, CapturePriority.none)
        try await replica.setPriority(.none, for: pair)
        let unchanged = try await replica.snapshot()
        XCTAssertTrue(unchanged.pending.isEmpty)
        try await replica.setPriority(.low, for: pair)
        do {
            try await replica.setPriority(.high, for: original)
            XCTFail("A stale second task must reject the whole selection")
        } catch ReplicaError.staleRecord {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, [selected[2].key])
        XCTAssertEqual(after.records[selected[2].key]?.priority, .low)
        XCTAssertEqual(after.records[selected[0].key]?.priority, .medium)
    }

    func testBatchPriorityRejectsInvalidSelectionAndPermissions() async throws {
        let (replica, owner) = try await fixtureAccount()
        let items = try rows(owner, "A-note", "A-trash", "A-journal")
        XCTAssertNil(PersonalBatchPriority(owner, selection: [items[0]]))
        XCTAssertNil(PersonalBatchPriority(owner, selection: items + [items[0]]))
        let disabled = try XCTUnwrap(PersonalBatchPriority(owner, selection: items))
        XCTAssertTrue(disabled.eligible.isEmpty)
        do {
            try await replica.setPriority(.high, for: disabled)
            XCTFail("No writable task")
        } catch ReplicaError.staleRecord {}
        let mixed = try rows(owner, "A-root", "A-note")
        let allowed = try XCTUnwrap(PersonalBatchPriority(owner, selection: mixed))
        let source = owner.state
        let list = try rows(owner, "A-board")[0]
        var records = source.records
        var archived = try XCTUnwrap(list.payload.object)
        archived["archived"] = .bool(true)
        let entities = try XCTUnwrap(WireValue.parse(fixture("populated"))["entities"]?.array)
        var image = try XCTUnwrap(entities.first { $0["entityId"]?.string == list.key.id }?.object)
        image["payload"] = .object(archived)
        records[list.key] = try AccountRecord(image: .object(image), profile: owner.profile, contract: Contract.load(3))
        for (generation, schema, paused, map) in [(source.generation, source.schema, false, records),
                                               ("replacement", 3, false, source.records),
                                               (source.generation, 2, false, source.records),
                                               (source.generation, 3, true, source.records)] {
            let state = ReplicaSnapshot(generation: generation, sequence: source.sequence, schema: schema, paused: paused,
                                        records: map, pending: [], drafts: 0)
            XCTAssertThrowsError(try allowed.changes(in: state, priority: .medium))
        }
        let current = try await replica.snapshot()
        XCTAssertTrue(current.pending.isEmpty)
    }
}
