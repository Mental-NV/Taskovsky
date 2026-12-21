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
        let key = try await first.createInboxTask(title: "Field report", content: "🌲\r\n**Съёмка**", priority: .high,
                                                  day: try XCTUnwrap(AccountDay("2026-03-08")), placement: .top)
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
        XCTAssertEqual(other.records[key]?.payload["priority"], .integer(5))
        let schedule = WireValue.object(["mode": .string("allDay"), "start": .string("2026-03-08"), "due": .null, "timeZone": .null])
        XCTAssertEqual(other.records[key]?.payload["schedule"], schedule)
        try await second.retitle(XCTUnwrap(other.records[key]), generation: other.generation, title: "Revised")
        try await sync(second, secondAccess)
        try await restarted.retitle(XCTUnwrap(applied.records[key]), generation: applied.generation, title: "Late")
        try await sync(restarted, access)
        let after = try await restarted.snapshot()
        XCTAssertEqual(after.drafts, 1)
        XCTAssertEqual(after.records[key]?.title, "Revised")
        XCTAssertEqual(after.records[key]?.priority, .high)
        XCTAssertEqual(after.records[key]?.payload["schedule"], schedule)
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
        let raw = "**raw**\r\ne\u{301} 🌊\n[map](https://example.invalid)"
        let late = try await restarted.createInboxTask(title: "After page one", content: raw)
        let pageOne = try await restarted.prepare()
        _ = try await post(pageOne, access) // response lost before applying it
        let local = try await restarted.snapshot()
        try await restarted.retitle(XCTUnwrap(local.records[late]), generation: local.generation, title: "После перезапуска")
        let retryAfterEdit = try await client(device).prepare()
        XCTAssertEqual(retryAfterEdit.body, pageOne.body)
        let pageOneBytes = try await post(retryAfterEdit, access)
        let more = try await restarted.apply(pageOneBytes, to: retryAfterEdit)
        XCTAssertTrue(more)
        let covered = try await restarted.snapshot()
        XCTAssertEqual(covered.pending, [late])
        XCTAssertEqual(covered.records[late]?.title, "После перезапуска")
        XCTAssertEqual(covered.sequence, fresh.sequence + 200)
        let drain = try await client(device).prepare()
        XCTAssertTrue(drain.ids.isEmpty)
        try await sync(client(device), access)
        let successor = try await client(device).prepare()
        let edit = try XCTUnwrap(WireValue.parse(successor.body)["mutations"]?.array?.first)
        XCTAssertEqual(edit["baseVersion"], .string("1"))
        XCTAssertNotEqual(successor.ids, pageOne.ids)
        try await sync(client(device), access)
        let done = try await restarted.snapshot()
        XCTAssertTrue(done.pending.isEmpty)
        XCTAssertEqual(done.sequence, fresh.sequence + 202)
        let empty = try client(UUID())
        _ = try await login(empty)
        let reloaded = try await empty.snapshot()
        XCTAssertEqual(reloaded.records.count, fresh.records.count + 201)
        XCTAssertEqual(reloaded.sequence, done.sequence)
        let final = try XCTUnwrap(reloaded.records[late])
        XCTAssertEqual(final.version, 2)
        XCTAssertEqual(final.title, "После перезапуска")
        XCTAssertEqual(final.content.map { Array($0.utf8) }, Array(raw.utf8))
        XCTAssertEqual(try final.payload.encoded(), try XCTUnwrap(local.records[late]).retitled("После перезапуска").payload.encoded())

        // The list dialog offers three layouts for task and mixed lists,
        // and two for notes. Lose one successful batch, then reopen by ID.
        var folderDraft = PersonalFolderDraft()
        folderDraft.name = "Dockyard"
        folderDraft.icon = "⚓"
        let group = try await restarted.createFolder(folderDraft, generation: done.generation)
        var lists = [RecordKey: PersonalListDraft]()
        for kind in PersonalListDraft.Kind.allCases {
            var draft = PersonalListDraft(folder: kind == .task ? group.id : "A-folder")
            draft.kind = kind
            draft.color = "#35D870"
            draft.showInSmartLists = false
            for layout in PersonalListDraft.Layout.allCases where draft.allows(layout) {
                draft.name = "Поле 🌿 \(lists.count + 1)"
                draft.layout = layout
                draft.emoji = ["👩🏽‍💻", "🏳️‍🌈", "⛷️", "", "👨🏿‍🏫", "🔱", "⚓", "🌍"][lists.count]
                if lists.isEmpty { draft.name = "" }
                let id = try await restarted.createList(draft, generation: done.generation)
                lists[id] = draft
            }
        }
        XCTAssertEqual(lists.count, 8)
        let listBatch = try await client(device).prepare()
        XCTAssertEqual(listBatch.ids.count, 9)
        _ = try await post(listBatch, access)
        let listRetry = try await client(device).prepare()
        XCTAssertEqual(listRetry.body, listBatch.body)
        try await sync(client(device), access)
        let settled = try await restarted.snapshot()
        XCTAssertTrue(settled.pending.isEmpty)
        XCTAssertEqual(settled.sequence, done.sequence + 9)
        let reader = try client(UUID())
        _ = try await login(reader)
        let pulled = try await reader.snapshot()
        XCTAssertEqual(pulled.records.count, reloaded.records.count + 9)
        XCTAssertEqual(pulled.records[group]?.version, 1)
        XCTAssertEqual(pulled.records[group]?.payload["name"], .string("⚓Dockyard"))
        XCTAssertEqual(pulled.records[group]?.payload, settled.records[group]?.payload)
        for (id, draft) in lists {
            let item = try XCTUnwrap(pulled.records[id])
            XCTAssertEqual(item.version, 1)
            XCTAssertEqual(item.payload["name"], .string(draft.name.isEmpty ? draft.emoji : draft.name))
            XCTAssertEqual(item.payload["emoji"], .string(draft.name.isEmpty ? "" : draft.emoji))
            XCTAssertEqual(item.payload["emoji"]?.string.map { Array($0.utf8) },
                           Array((draft.name.isEmpty ? "" : draft.emoji).utf8))
            XCTAssertEqual(item.payload["color"], .string("#35D870"))
            XCTAssertEqual(item.payload["groupId"], .string(draft.kind == .task ? group.id : "A-folder"))
            XCTAssertEqual(item.payload["layout"], .string(draft.layout.rawValue))
            XCTAssertEqual(item.payload["listType"], .string(draft.kind.rawValue))
            XCTAssertEqual(item.payload["showInSmartLists"], .bool(false))
            XCTAssertEqual(item.payload, settled.records[id]?.payload)
        }
        for (id, record) in reloaded.records { XCTAssertEqual(pulled.records[id]?.payload, record.payload) }

        // Queue the return move before the first placement is acknowledged.
        let board = try XCTUnwrap(pulled.records.values.first { $0.key.id == "A-board" })
        let loose = try XCTUnwrap(pulled.records.values.first { $0.key.id == "A-empty" })
        let firstFolder = try XCTUnwrap(pulled.records.values.first { $0.key.id == "A-folder" })
        let nextFolder = try XCTUnwrap(pulled.records[group])
        let out = try XCTUnwrap(PersonalListMove(moving: board, relativeTo: loose, after: true))
        try await restarted.move(out, generation: pulled.generation)
        let outside = try await client(device).snapshot()
        XCTAssertEqual(outside.records[board.key]?.payload["groupId"], .null)
        let again = try XCTUnwrap(outside.records[board.key])
        let back = try XCTUnwrap(PersonalListMove(moving: again, relativeTo: firstFolder, after: true))
        try await restarted.move(back, generation: pulled.generation)
        let reorder = try XCTUnwrap(PersonalListMove(moving: nextFolder, down: true))
        try await restarted.move(reorder, generation: pulled.generation)
        let moved = try await client(device).snapshot()
        XCTAssertEqual(moved.pending, [board.key, group])
        let placed = try await restarted.prepare()
        XCTAssertEqual(placed.ids.count, 1)
        _ = try await post(placed, access)
        let placedRetry = try await client(device).prepare()
        XCTAssertEqual(placed.body, placedRetry.body)
        try await sync(client(device), access)
        try await sync(client(device), access)
        let drained = try await restarted.snapshot()
        XCTAssertTrue(drained.pending.isEmpty)
        let finalReader = try client(UUID())
        _ = try await login(finalReader)
        let lastRead = try await finalReader.snapshot()
        XCTAssertEqual(lastRead.records.count, pulled.records.count)
        XCTAssertEqual(lastRead.records[board.key]?.version, board.version + 2)
        XCTAssertEqual(lastRead.records[group]?.version, nextFolder.version + 1)
        XCTAssertEqual(lastRead.records[group]?.rank, 268_435_456)
        XCTAssertEqual(lastRead.records[board.key]?.rank, 268_435_458)
        for (id, record) in moved.records { XCTAssertEqual(lastRead.records[id]?.payload, record.payload) }

        // The server generates ungrouping and folder-view retirement in one
        // change group. Never send replacement projects for those effects.
        let viewID = digest("folder/" + group.id)
        let view = try RecordKey(profile: owner, scope: .personal, kind: "viewSort", id: viewID)
        let sort = try Mutation(key: view, schema: 3, base: nil, operation: .put, payload: .object([
            "view": .string("folder"), "targetId": .string(group.id), "orderBy": .string("manual"),
            "direction": .string("ascending"), "groupBy": .string("none"), "manualOrder": .array([])
        ]))
        let position = try await restarted.prepare()
        var body = try XCTUnwrap(WireValue.parse(position.body).object)
        body["mutations"] = .array([try WireValue.parse(sort.bytes)])
        let reply = try await transport.send("POST", path: "/v3/me/sync", body: WireValue.object(body).encoded(), access: access)
        XCTAssertEqual(try WireValue.parse(reply)["results"]?.array?.first?["status"], .string("accepted"))
        try await sync(restarted, access)
        let beforeDelete = try await restarted.snapshot()
        let currentGroup = try XCTUnwrap(beforeDelete.records[group])
        try await restarted.removeFolder(currentGroup, generation: beforeDelete.generation)
        let projected = try await client(device).snapshot()
        XCTAssertTrue(try XCTUnwrap(projected.records[view]).deleted)
        let members = beforeDelete.records.values.filter { $0.payload["groupId"] == .string(group.id) }
        XCTAssertEqual(members.count, 3)
        let removal = try await restarted.prepare()
        XCTAssertEqual(removal.ids.count, 1)
        let response = try WireValue.parse(await post(removal, access))
        XCTAssertEqual(response["changes"]?.array?.first?["entities"]?.array?.count, members.count + 2)
        let retryRemoval = try await client(device).prepare()
        XCTAssertEqual(removal.body, retryRemoval.body)
        try await sync(client(device), access)
        let completedRemoval = try await restarted.snapshot()
        XCTAssertTrue(completedRemoval.pending.isEmpty)
        XCTAssertEqual(completedRemoval.sequence, beforeDelete.sequence + 1)
        let afterReader = try client(UUID())
        _ = try await login(afterReader)
        let afterDelete = try await afterReader.snapshot()
        XCTAssertNil(afterDelete.records[group])
        XCTAssertNil(afterDelete.records[view])
        XCTAssertEqual(afterDelete.records.count, beforeDelete.records.count - 2)
        for (key, item) in projected.records {
            XCTAssertEqual(completedRemoval.records[key]?.payload, item.payload)
            if !item.deleted { XCTAssertEqual(afterDelete.records[key]?.payload, item.payload) }
        }
        for item in members {
            XCTAssertEqual(afterDelete.records[item.key]?.version, item.version + 1)
            XCTAssertEqual(afterDelete.records[item.key]?.payload["groupId"], .null)
        }

        guard let source = afterDelete.records.values.first(where: { $0.key.id == "C-project" }) else { return }
        var keys = [RecordKey]()
        for policy in ListCopyPolicy.allCases {
            keys.append(try await restarted.duplicate(source, generation: afterDelete.generation, policy: policy))
        }
        let offline = try await client(device).snapshot()
        try checkCopies(keys, in: offline)
        var lost = false
        for _ in 0..<20 {
            let replica = try client(device)
            if try await !replica.hasPending() { break }
            var batch = try await replica.prepare()
            if !batch.files.isEmpty {
                for file in batch.files {
                    let status = try await transport.send("GET", path: file.path, access: access)
                    XCTAssertTrue(try file.ready(status))
                }
                batch = try await replica.prepare(verified: batch.files)
            }
            let changes = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
            XCTAssertFalse(changes.isEmpty)
            if !lost, changes.contains(where: { $0["operation"] == .string("copySeries") }) {
                _ = try await post(batch, access)
                let retry = try await client(device).prepare()
                XCTAssertEqual(retry.body, batch.body)
                lost = true
            }
            let data = try await post(batch, access)
            _ = try await replica.apply(data, to: batch)
        }
        XCTAssertTrue(lost)
        let synced = try await restarted.snapshot()
        XCTAssertTrue(synced.pending.isEmpty)
        XCTAssertEqual(synced.drafts, offline.drafts)
        let copyReader = try client(UUID())
        let copyAccess = try await login(copyReader)
        let confirmedCopies = try await copyReader.snapshot()
        try checkCopies(keys, in: confirmedCopies)
        for (key, expected) in offline.records where !expected.deleted {
            XCTAssertEqual(try confirmedCopies.records[key]?.payload.encoded(), try expected.payload.encoded(), key.id)
            if key.kind == "attachment", offline.pending.contains(key) {
                for i in [0, 1] {
                    let path = "/v3/me/attachments/\(key.id)/chunks/\(i)"
                    let bytes = try WireValue.parse(await transport.send("GET", path: path, access: copyAccess))
                    XCTAssertEqual(bytes["data"]?.string, Data(repeating: 65, count: i == 0 ? 262144 : 37).base64EncodedString())
                }
            }
        }

        // The replacement is its own action. Losing the archive response
        // must never turn predicted reminder edits into separate writes.
        let alternate = try XCTUnwrap(confirmedCopies.records.values.first { $0.key.id == "C-next" })
        let originalTask = try XCTUnwrap(confirmedCopies.records.values.first { $0.key.id == "C-parent" })
        let generation = confirmedCopies.generation
        try await restarted.changeList(source, generation: generation, change: .pin(true))
        let pinnedState = try await restarted.snapshot()
        let pinned = try XCTUnwrap(pinnedState.records[source.key])
        try await restarted.changeList(pinned, generation: generation, change: .makeDefault(replacing: inbox))
        try await restarted.changeList(alternate, generation: generation, change: .makeDefault(replacing: source.key.id))
        try await restarted.changeList(pinned, generation: generation, change: .archive(true))
        let projectedArchive = try await client(device).snapshot()
        let sleeping = try XCTUnwrap(projectedArchive.records[source.key])
        let reminder = try XCTUnwrap(projectedArchive.records[originalTask.key]?.payload["reminders"]?.array?.first)
        var expectedReminder = try XCTUnwrap(originalTask.payload["reminders"]?.array?.first?.object)
        XCTAssertNotNil(expectedReminder.removeValue(forKey: "snooze"))
        XCTAssertEqual(reminder, .object(expectedReminder))
        XCTAssertEqual(sleeping.payload["pinned"], .bool(true))
        XCTAssertEqual(sleeping.payload["archived"], .bool(true))
        for _ in 0..<3 { try await sync(client(device), access) }
        let archive = try await restarted.prepare()
        let action = try XCTUnwrap(WireValue.parse(archive.body)["mutations"]?.array)
        XCTAssertEqual(action.count, 1)
        XCTAssertEqual(action.first?["entityId"], .string(source.key.id))
        let result = try WireValue.parse(await post(archive, access))
        XCTAssertEqual(result["changes"]?.array?.first?["entities"]?.array?.count, 2)
        let retryArchive = try await client(device).prepare()
        XCTAssertEqual(retryArchive.body, archive.body)
        try await sync(restarted, access)
        let archivedReader = try client(UUID())
        _ = try await login(archivedReader)
        let remoteArchive = try await archivedReader.snapshot()
        let preference = try XCTUnwrap(remoteArchive.records.values.first { $0.key.id == "captureDefaults" })
        XCTAssertEqual(preference.payload["value"]?["projectId"], .string(alternate.key.id))
        XCTAssertEqual(remoteArchive.records[originalTask.key]?.payload, projectedArchive.records[originalTask.key]?.payload)
        XCTAssertEqual(remoteArchive.records[source.key]?.payload, sleeping.payload)
        try await restarted.changeList(sleeping, generation: generation, change: .archive(false))
        try await restarted.changeList(pinned, generation: generation, change: .pin(false))
        let inboxRecord = try XCTUnwrap(remoteArchive.records.values.first { $0.isInbox })
        try await restarted.changeList(inboxRecord, generation: generation, change: .makeDefault(replacing: alternate.key.id))
        try await sync(restarted, access)
        try await sync(restarted, access)
        let activeReader = try client(UUID())
        _ = try await login(activeReader)
        let active = try await activeReader.snapshot()
        XCTAssertEqual(active.records[source.key]?.payload, source.payload)
        XCTAssertEqual(active.records[preference.key]?.payload["value"]?["projectId"], .string(inbox))
        XCTAssertEqual(active.records[originalTask.key]?.payload, projectedArchive.records[originalTask.key]?.payload)
        XCTAssertEqual(active.records[originalTask.key]?.version, originalTask.version + 1)

        // Edit only the original project and Inbox. An unrelated empty list
        // is deleted in the same frozen batch, never through an extra cleanup.
        var rename = PersonalListDraft(editing: source)
        rename.name = "Harbor safety"
        var blue = PersonalListDraft(editing: inboxRecord)
        blue.color = "#4CA1FF"
        try await restarted.changeList(source, generation: generation, change: .edit(rename))
        try await restarted.changeList(inboxRecord, generation: generation, change: .edit(blue))
        try await restarted.changeList(alternate, generation: generation, change: .delete)
        let offlineEdits = try await client(device).snapshot()
        XCTAssertTrue(try XCTUnwrap(offlineEdits.records[alternate.key]).deleted)
        let edits = try await restarted.prepare()
        let submitted = try XCTUnwrap(WireValue.parse(edits.body)["mutations"]?.array)
        XCTAssertEqual(submitted.count, 3)
        _ = try await post(edits, access)
        let editReplay = try await client(device).prepare()
        XCTAssertEqual(editReplay.body, edits.body)
        try await sync(restarted, access)
        let clean = try await restarted.snapshot()
        XCTAssertTrue(clean.pending.isEmpty)
        XCTAssertEqual(clean.drafts, offlineEdits.drafts)
        let readBack = try client(UUID())
        _ = try await login(readBack)
        let latest = try await readBack.snapshot()
        XCTAssertNotEqual(latest.records[alternate.key]?.deleted, false)
        XCTAssertEqual(latest.records[source.key]?.payload["name"], .string("Harbor safety"))
        XCTAssertEqual(latest.records[inboxRecord.key]?.payload["color"], .string("#4CA1FF"))
        for (key, row) in active.records where !row.deleted && key != alternate.key {
            let actual = try XCTUnwrap(latest.records[key])
            var expected = try XCTUnwrap(row.payload.object)
            if key == source.key { expected["name"] = .string("Harbor safety") }
            if key == inboxRecord.key { expected["color"] = .string("#4CA1FF") }
            XCTAssertEqual(try actual.payload.encoded(), try WireValue.object(expected).encoded())
            XCTAssertEqual(actual.version, row.version + (key == source.key || key == inboxRecord.key ? 1 : 0))
        }

        // The tag is committed at acceptance. The task then uses both the
        // new tag and a nested tag without replacing the original tag image.
        let nestedTag = try XCTUnwrap(latest.records.values.first { $0.key.id == "A-childTag" })
        let nestedRef = try XCTUnwrap(CaptureReference(nestedTag, generation: latest.generation, russian: false))
        let targetList = try XCTUnwrap(latest.records[source.key])
        let target = try XCTUnwrap(CaptureReference(targetList, generation: latest.generation, russian: false))
        let createdTag = try await restarted.createCaptureTag(name: "watchkeeping", generation: latest.generation)
        let address = origin.value + "/webapp/#p/inbox/tasks/A-Inbox"
        let linkedTitle = "Review [Survey route](" + address + ")"
        let capture = try await restarted.createInboxTask(title: linkedTitle, references: [target, nestedRef, createdTag],
                                                          placement: .top)
        let pendingTag = try await restarted.prepare()
        XCTAssertEqual(pendingTag.ids.count, 2)
        _ = try await post(pendingTag, access)
        let retryTag = try await client(device).prepare()
        XCTAssertEqual(retryTag.body, pendingTag.body)
        try await sync(restarted, access)
        let captureReader = try client(UUID())
        _ = try await login(captureReader)
        let delivered = try await captureReader.snapshot()
        XCTAssertEqual(delivered.records.count, latest.records.count + 2)
        XCTAssertEqual(delivered.records[createdTag.key]?.version, 1)
        XCTAssertEqual(delivered.records[capture]?.version, 1)
        XCTAssertEqual(delivered.records[capture]?.title, linkedTitle)
        XCTAssertEqual(delivered.records[capture]?.projectID, targetList.key.id)
        XCTAssertEqual(delivered.records[capture]?.payload["tagIds"], .array([.string(nestedTag.key.id), .string(createdTag.key.id)]))
        for (key, old) in latest.records {
            XCTAssertEqual(try delivered.records[key]?.payload.encoded(), try old.payload.encoded())
            XCTAssertEqual(delivered.records[key]?.version, old.version)
        }

        // Copy the task itself. A completed child needs an open creation
        // followed by a status edit before its own child and the direct file.
        func checkTaskCopy() async throws {
            let original = try XCTUnwrap(delivered.records[originalTask.key])
            let copy = try PersonalTaskCopy(original, in: delivered)
            let newRoot = try await restarted.duplicateTask(copy, keep: true, suffix: "Copy")
            let projection = try await restarted.snapshot()
            XCTAssertEqual(projection.pending.count, 4)
            let attachment = try XCTUnwrap(projection.pending.first { $0.kind == "attachment" })
            let projected = try XCTUnwrap(projection.records[newRoot])
            XCTAssertTrue(projected.content?.hasSuffix("[Read](attachment:\(attachment.id)) Literal C-doc") == true)
            XCTAssertNotEqual(projected.payload["reminders"]?.array?.first?["id"], original.payload["reminders"]?.array?.first?["id"])
            XCTAssertNil(projected.payload["reminders"]?.array?.first?["snooze"])
            let create = try await restarted.prepare()
            XCTAssertEqual(create.ids.count, 2)
            _ = try await post(create, access)
            let frozen = try await client(device).prepare()
            XCTAssertEqual(create.body, frozen.body)
            try await sync(restarted, access)
            try await sync(restarted, access)
            let checkFile = try await restarted.prepare()
            let file = try XCTUnwrap(checkFile.files.first)
            let status = try await transport.send("GET", path: file.path, access: access)
            XCTAssertTrue(try file.ready(status))
            let publish = try await restarted.prepare(verified: [file])
            _ = try await post(publish, access)
            let fileReplay = try await client(device).prepare()
            XCTAssertEqual(publish.body, fileReplay.body)
            try await sync(restarted, access)
            let copied = try await restarted.snapshot()
            XCTAssertTrue(copied.pending.isEmpty)
            XCTAssertEqual(copied.drafts, projection.drafts)
            let observer = try client(UUID())
            let observerAccess = try await login(observer)
            let observed = try await observer.snapshot()
            XCTAssertEqual(observed.records.count, delivered.records.count + 4)
            for (key, expected) in projection.records where !expected.deleted {
                XCTAssertEqual(try observed.records[key]?.payload.encoded(), try expected.payload.encoded())
                if let old = delivered.records[key] { XCTAssertEqual(observed.records[key]?.version, old.version) }
            }
            for i in [0, 1] {
                let path = "/v3/me/attachments/\(attachment.id)/chunks/\(i)"
                let bytes = try WireValue.parse(await transport.send("GET", path: path, access: observerAccess))
                XCTAssertEqual(bytes["data"]?.string, Data(repeating: 65, count: i == 0 ? 262144 : 37).base64EncodedString())
            }
        }
        try await checkTaskCopy()
    }

    private func checkCopies(_ keys: [RecordKey], in state: ReplicaSnapshot) throws {
        let records = state.records.values
        let source = try XCTUnwrap(records.first { $0.key.id == "C-parent" })
        let titles = ["Field log Copy", "Field log Copy 2", "Field log Copy 3"]
        var identities = Set<String>()
        for (index, key) in keys.enumerated() {
            let project = try XCTUnwrap(state.records[key])
            XCTAssertEqual(project.payload["name"], .string(titles[index]))
            XCTAssertEqual(project.rank, 134_217_728 >> index)
            let entries = records.filter { $0.projectID == key.id }
            let tasks = entries.filter { $0.key.kind == "task" }
            let column = try XCTUnwrap(entries.first { $0.key.kind == "column" })
            XCTAssertEqual(tasks.count, index == 0 ? 3 : 5)
            XCTAssertTrue(tasks.allSatisfy { $0.payload["columnId"] == .string(column.key.id) })
            let parent = try XCTUnwrap(tasks.first { $0.title == "Inventory" })
            XCTAssertEqual(parent.payload["progress"], .integer(50))
            XCTAssertNotNil(source.payload["reminders"]?.array?.first?["snooze"])
            XCTAssertNil(parent.payload["reminders"]?.array?.first?["snooze"])
            for field in ["checklist", "reminders"] {
                let item = try XCTUnwrap(parent.payload[field]?.array?.first?["id"]?.string)
                XCTAssertNotEqual(.string(item), source.payload[field]?.array?.first?["id"])
                XCTAssertTrue(identities.insert(item).inserted)
            }
            XCTAssertEqual(parent.payload["checklist"]?.array?.first?["completed"], .bool(index != 2))
            let child = try XCTUnwrap(tasks.first { $0.title == "Nested" })
            let head = try XCTUnwrap(tasks.first { $0.title == "Evening inventory" })
            var order: [WireValue] = [.string(head.key.id)]
            if index == 0 {
                XCTAssertEqual(child.payload["parentId"], .string(parent.key.id))
            } else {
                let done = try XCTUnwrap(tasks.first { $0.title == "Finished branch" })
                let abandoned = try XCTUnwrap(tasks.first { $0.title == "Dropped" })
                order.append(.string(done.key.id))
                XCTAssertEqual(child.payload["parentId"], .string(done.key.id))
                XCTAssertEqual(done.payload["status"], .string(index == 1 ? "completed" : "open"))
                XCTAssertEqual(abandoned.payload["status"], .string(index == 1 ? "abandoned" : "open"))
                XCTAssertEqual(done.payload["progress"], .integer(index == 1 ? 80 : 0))
            }
            let view = try XCTUnwrap(records.first { $0.key.id == digest("project/" + key.id) })
            XCTAssertEqual(view.payload["manualOrder"], .array(order + [.string(parent.key.id), .string(child.key.id)]))
            let series = entries.filter { $0.key.kind == "series" }
            XCTAssertEqual(series.count, 2)
            XCTAssertTrue(series.contains { $0.payload["linkedTaskId"] == .string(head.key.id) })
            let morning = try XCTUnwrap(series.first { $0.payload["linkedTaskId"]?.string == nil })
            XCTAssertEqual(morning.payload["excludedIndexes"], .array([.integer(1)]))
            XCTAssertEqual(morning.payload["template"]?["columnId"], .string(column.key.id))
            for owner in [parent, morning] {
                let files = records.filter { $0.key.kind == "attachment" && $0.payload["taskId"] == .string(owner.key.id) }
                XCTAssertEqual(files.count, 1)
                let file = try XCTUnwrap(files.first)
                XCTAssertEqual(file.payload["commentId"], .null)
                if owner.key.kind == "task" {
                    let expected = source.content?.replacingOccurrences(of: "(attachment:C-doc)", with: "(attachment:\(file.key.id))")
                    XCTAssertEqual(parent.content.map { Data($0.utf8) }, expected.map { Data($0.utf8) })
                } else { XCTAssertEqual(file.payload["ownerKind"], .string("series")) }
            }
            XCTAssertFalse(records.contains { $0.key.kind == "comment" && $0.payload["taskId"] == .string(parent.key.id) })
        }
    }
}
