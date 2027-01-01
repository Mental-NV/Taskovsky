import Foundation

/// Shared IDs in ReviewEntities have a prefix outside the personal EntityId
/// alphabet. The wire record itself always keeps the original IDs.
extension RecordKey {
    public var searchID: String {
        switch scope {
        case .personal: return id
        case .shared(let list): return "shared/" + list.uuidString.lowercased() + "/" + id
        }
    }
}

/// Read-only search and assignment projection. A joined list is never inserted into the personal
/// snapshot, overlays or outbox. Cache no invitation links or activity.
struct SharedReview: Sendable {
    enum Permission: String, Sendable { case owner, write, comment, read }
    struct TaskEntry: Sendable {
        let task: AccountRecord
        let assignee: String?
        let text: [String]
    }

    let project: String
    let name: String
    let rank: Int64
    let folder: String?
    let showInSmartLists: Bool
    let permission: Permission
    let members: [String: String]
    let tasks: [TaskEntry]

    static func uuid(_ value: WireValue?) throws -> UUID {
        guard let id = value?.string, let result = UUID(uuidString: id),
              result.uuidString.lowercased() == id else { throw ServerError.invalidResponse }
        return result
    }

    static func joined(_ overview: WireValue) throws -> [String: Permission] {
        guard let rows = overview["lists"]?.array, overview["assigned"]?.array != nil,
              overview["notifications"]?.array != nil, overview["unread"]?.integer != nil else {
            throw ServerError.invalidResponse
        }
        var result = [String: Permission]()
        var seen = Set<String>()
        for row in rows {
            let id = try uuid(row["id"]).uuidString.lowercased()
            guard seen.insert(id).inserted, case .bool(let joined) = row["joined"],
                  let role = row["permission"]?.string.flatMap(Permission.init) else { throw ServerError.invalidResponse }
            if joined { result[id] = role }
        }
        return result
    }

    static func projection(_ detail: WireValue) throws -> WireValue {
        guard let rows = detail["members"]?.array, detail["activity"]?.array != nil,
              let tasks = detail["tasks"]?.array, let comments = detail["comments"]?.array,
              let files = detail["files"]?.array else { throw ServerError.invalidResponse }
        func fields(_ value: WireValue, _ keys: [String]) -> WireValue {
            .object((value.object ?? [:]).filter { keys.contains($0.key) })
        }
        var result = fields(detail, ["id", "name", "permission"]).object ?? [:]
        result["rank"] = detail["workspace"]?["project"]?["sortOrder"] ?? .string("0")
        // SharedLists supplies the source folder only to its source owner.
        result["groupId"] = detail["workspace"]?["project"]?["groupId"]
        result["showInSmartLists"] = detail["workspace"]?["project"]?["showInSmartLists"] ?? .bool(true)
        result["members"] = .array(rows.filter { $0["joined"] != .bool(false) }.map {
            fields($0, ["joined", "accountId", "email", "permission"])
        })
        result["tasks"] = .array(tasks.map { fields($0, ["id", "version", "assigneeId", "payload"]) })
        result["comments"] = .array(comments.map { fields($0, ["taskId", "body", "createdAt", "modifiedAt"]) })
        result["files"] = .array(files.map { fields($0, ["taskId", "name"]) })
        return .object(result)
    }

    init(_ data: WireValue, id: String, profile: ProfileID) throws {
        let list = try Self.uuid(data["id"])
        guard list.uuidString.lowercased() == id, let name = data["name"]?.string, !name.isEmpty,
              let rank = data["rank"]?.string.flatMap(Int64.init),
              let role = data["permission"]?.string.flatMap(Permission.init),
              let people = data["members"]?.array, let rows = data["tasks"]?.array,
              let comments = data["comments"]?.array, let files = data["files"]?.array else {
            throw ServerError.invalidResponse
        }
        project = "shared/" + id
        self.name = name
        self.rank = rank
        if let value = data["groupId"], value != .null {
            guard try Contract.load(3).accepts("EntityId", value) else { throw ServerError.invalidResponse }
            folder = value.string
        } else {
            folder = nil
        }
        // Older caches predate smart-list visibility. Wait for a detailed
        // membership refresh before exposing these rows in Assigned to Me.
        showInSmartLists = data["showInSmartLists"] == .bool(true)
        permission = role

        var joined = [String: String]()
        for member in people {
            let key = try Self.uuid(member["accountId"])
            guard member["joined"] == .bool(true), let email = member["email"]?.string, !email.isEmpty,
                  let permission = member["permission"]?.string.flatMap(Permission.init),
                  key != profile.account || permission == role,
                  joined.updateValue(email, forKey: key.uuidString.lowercased()) == nil else {
                throw ServerError.invalidResponse
            }
        }
        guard joined[profile.account.uuidString.lowercased()] != nil else { throw ServerError.invalidResponse }
        members = joined

        var text = [String: [String]]()
        for row in comments.sorted(by: Self.newestFirst) {
            guard let task = row["taskId"]?.string, let body = row["body"]?.string else { throw ServerError.invalidResponse }
            text[task, default: []].append(body)
        }
        for file in files {
            if file["taskId"] == .null { continue }
            guard let task = file["taskId"]?.string, let name = file["name"]?.string else { throw ServerError.invalidResponse }
            text[task, default: []].append(name)
        }
        let contract = try Contract.load(3)
        var seen = Set<String>()
        tasks = try rows.map { row in
            guard let task = row["id"]?.string, seen.insert(task).inserted,
                  let version = row["version"], let payload = row["payload"], payload["projectId"] == .string(id),
                  let assignee = row["assigneeId"], assignee == .null || assignee.string.flatMap({ joined[$0] }) != nil
            else { throw ServerError.invalidResponse }
            let image = WireValue.object(["kind": .string("task"), "entityId": .string(task), "schemaVersion": .integer(3),
                                          "deleted": .bool(false), "version": version, "payload": payload])
            let record = try AccountRecord(image: image, profile: profile, contract: contract, scope: .shared(list: list))
            return TaskEntry(task: record, assignee: assignee.string, text: text[task] ?? [])
        }
    }

    private static func newestFirst(_ a: WireValue, _ b: WireValue) -> Bool {
        if a["createdAt"] != b["createdAt"] { return (a["createdAt"]?.string ?? "") > (b["createdAt"]?.string ?? "") }
        return (a["modifiedAt"]?.string ?? "") > (b["modifiedAt"]?.string ?? "")
    }
}

extension ProfileReplica {
    // Commit revocations before fetching any detail. A later network error
    // must not restore an inaccessible list on the next offline launch.
    func retainReviews(_ joined: [String: SharedReview.Permission]) throws {
        try db.transaction {
            for row in try db.rows("SELECT list_id,permission FROM shared_reviews") {
                guard let id = row[0].text else { throw ReplicaError.incompatibleDatabase }
                if joined[id]?.rawValue != row[1].text { try removeReview(id) }
            }
        }
    }

    func removeReview(_ id: String) throws {
        try db.run("DELETE FROM shared_reviews WHERE list_id=?", [.text(id)])
    }

    func receiveReview(_ detail: WireValue, id: String) throws {
        let fields = try SharedReview.projection(detail)
        let view = try SharedReview(fields, id: id, profile: profile)
        try db.run("""
            INSERT INTO shared_reviews VALUES(?,?,?)
            ON CONFLICT(list_id) DO UPDATE SET permission=excluded.permission,review=excluded.review
            WHERE review<>excluded.review
            """, [.text(id), .text(view.permission.rawValue), .blob(try fields.encoded())])
    }

    func sharedReviews() throws -> [SharedReview] {
        try db.rows("SELECT list_id,review FROM shared_reviews ORDER BY list_id").map { row in
            guard let id = row[0].text, let data = row[1].data else { throw ReplicaError.incompatibleDatabase }
            return try SharedReview(WireValue.parse(data), id: id, profile: profile)
        }
    }
}

extension ReplicaSnapshot {
    func assignedRows(_ profile: ProfileID) -> [PersonalLists.Row] {
        let me = profile.account.uuidString.lowercased()
        var rows = [PersonalLists.Row]()
        guard schema == 3, !paused else { return [] }
        for list in sharedReviews where list.showInSmartLists && list.members[me] != nil {
            for entry in list.tasks where entry.assignee == me {
                let task = entry.task
                guard task.key.profile == profile, case .shared(let scope) = task.key.scope,
                      list.project == "shared/" + scope.uuidString.lowercased(),
                      task.payload["lifecycle"] == .string("active"), !task.isAbandoned else { continue }
                var row = PersonalLists.Row.flat(task, tags: [:])
                row.joinedList = list.name
                rows.append(row)
            }
        }
        return rows.sorted { a, b in
            let lhs = a.record.rank ?? 0, rhs = b.record.rank ?? 0
            return lhs == rhs ? a.id.utf16.lexicographicallyPrecedes(b.id.utf16) : lhs < rhs
        }
    }
}
