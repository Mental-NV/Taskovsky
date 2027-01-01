import Foundation

/// The UI can only see committed images and their pending replacements.
/// An incomplete snapshot is never part of this read.
public struct ReplicaSnapshot: Sendable {
    public let generation: String
    public let sequence: Int64
    public let schema: Int64
    public let paused: Bool
    public let records: [RecordKey: AccountRecord]
    public let pending: Set<RecordKey>
    public let drafts: Int
    var recentCreations: [RecordKey] = []
    var sharedReviews: [SharedReview] = []
    var localMatrix: WireValue?
}

public actor ProfileReplica {
    public nonisolated let profile: ProfileID
    public nonisolated let device: UUID
    public nonisolated let inbox: String
    nonisolated let directory: URL
    let db: ProfileDatabase
    typealias Value = ProfileDatabase.Value

    public init(root: URL, profile: ProfileID, device: UUID, inbox: String) throws {
        self.profile = profile
        self.device = device
        self.inbox = inbox
        db = try ProfileDatabase(root: root, profile: profile, device: device, inbox: inbox)
        directory = db.file.deletingLastPathComponent()
    }

    struct Position {
        let schema: Int64
        let generation: String
        let sequence: Int64
        let cursor: String
        let paused: Bool
        let draining: Bool
    }

    func position() throws -> Position {
        guard let row = try db.rows("SELECT contract,generation,sequence,cursor,paused,draining FROM profile").first,
              let schema = row[0].number, let generation = row[1].text, let sequence = row[2].number,
              let cursor = row[3].text else { throw ReplicaError.notReady }
        return Position(schema: schema, generation: generation, sequence: sequence, cursor: cursor,
                        paused: row[4] != .null, draining: row[5] == .number(1))
    }

    private func clearStage() throws {
        try db.run("DELETE FROM stage")
        try db.run("DELETE FROM stage_header")
        try db.run("DELETE FROM tokens")
    }

    /// A future shape blocks writes until a complete supported snapshot replaces it.
    func validating<T>(_ action: () throws -> T) throws -> T {
        do { return try action() }
        catch WireError.unsupported(let name) {
            try db.run("UPDATE profile SET paused='unsupported_schema'")
            throw WireError.unsupported(name)
        }
    }

    /// Pass the exact continuation used for this request. A nil input begins
    /// a completely new stage, including after expiry or an interrupted launch.
    @discardableResult
    func stage(_ bytes: Data, schema: Int64, requestedToken: String? = nil) throws -> String? {
        try validating {
            let contract = try Contract.load(schema)
            let page = try WireValue.parse(bytes)
            try contract.validate("Snapshot", page)
            guard let generation = page["generation"]?.string, let cursor = page["cursor"]?.string,
                  let sequence = page["asOfSequence"]?.string.flatMap(Int64.init),
                  let images = page["entities"]?.array else { throw ReplicaError.invalidPage }
            let next = page["nextPageToken"]?.string
            let header: [Value] = [.number(schema), .text(generation), .number(sequence), .text(cursor)]
            if requestedToken == nil, let previous = try db.rows("SELECT contract FROM profile").first?.first?.number,
               previous < schema {
                try db.backup()
            }
            return try db.transaction {
                if let requestedToken {
                    guard try db.rows("SELECT contract,generation,sequence,cursor,token FROM stage_header") ==
                            [header + [.text(requestedToken)]] else { throw ReplicaError.invalidPage }
                } else {
                    try clearStage()
                    try db.run("INSERT INTO stage_header VALUES(1,?,?,?,?,NULL)", header)
                }
                for image in images {
                    let row = try AccountRecord(image: image, profile: profile, contract: contract)
                    try db.run("INSERT INTO stage VALUES(?,?,?,?)", [
                        .text(row.key.kind), .text(row.key.id), .number(row.version), .blob(try image.encoded())
                    ])
                }
                if let next {
                    guard !images.isEmpty else { throw ReplicaError.invalidPage }
                    try db.run("INSERT INTO tokens VALUES(?)", [.text(next)])
                    try db.run("UPDATE stage_header SET token=?", [.text(next)])
                    return next
                }
                guard let old = try db.rows("SELECT contract,generation,sequence FROM profile").first else {
                    throw ReplicaError.wrongProfile
                }
                if let previous = old[0].number, previous > schema { throw ReplicaError.invalidPage }
                if old[1].text == generation {
                    guard old[2].number ?? 0 <= sequence else { throw WireError.invalidPosition }
                } else if old[1] != .null {
                    try park(reason: "sync_generation_changed")
                }
                try db.run("DELETE FROM shared_reviews")
                try db.run("DELETE FROM confirmed")
                try db.run("INSERT INTO confirmed SELECT * FROM stage")
                try verifyInbox(contract)
                try db.run("""
                    UPDATE profile SET contract=?,generation=?,sequence=?,cursor=?,paused=NULL,draining=0
                    """, header)
                try retire(through: sequence)
                if old[0].number == 2, schema == 3, let previous = old[1].text {
                    try importLocalMatrix(from: previous)
                }
                try clearStage()
                return nil
            }
        }
    }

    func verifyInbox(_ contract: Contract) throws {
        let rows = try db.rows("SELECT image FROM confirmed WHERE kind='project'")
        let projects = try rows.map { try record($0[0], contract) }
        let matches = projects.filter(\.isInbox)
        guard matches.count == 1, matches[0].key.id == inbox, matches[0].payload["archived"] == .bool(false) else {
            throw ReplicaError.invalidInbox
        }
    }

    func record(_ data: Value, _ contract: Contract) throws -> AccountRecord {
        guard let bytes = data.data else { throw ReplicaError.incompatibleDatabase }
        return try AccountRecord(image: WireValue.parse(bytes), profile: profile, contract: contract)
    }

    public func snapshot() throws -> ReplicaSnapshot {
        try db.transaction {
            var state = try readSnapshot()
            if state.schema == 3 && !state.paused { state.sharedReviews = try sharedReviews() }
            return state
        }
    }

    func readSnapshot() throws -> ReplicaSnapshot {
        let p = try position()
        let contract = try Contract.load(p.schema)
        var records: [RecordKey: AccountRecord] = [:]
        for row in try db.rows("SELECT image FROM confirmed") {
            let entity = try record(row[0], contract)
            records[entity.key] = entity
        }
        var pending = Set<RecordKey>()
        var created = [RecordKey]()
        for row in try db.rows("SELECT desired,related FROM overlays ORDER BY ordinal") {
            let entity = try record(row[0], contract)
            if entity.key.kind == "task", records[entity.key] == nil { created.append(entity.key) }
            records[entity.key] = entity
            if row[1].number == 0 { pending.insert(entity.key) }
        }
        let drafts = try db.rows("SELECT COUNT(*) FROM drafts").first?.first?.number ?? 0
        return ReplicaSnapshot(generation: p.generation, sequence: p.sequence, schema: p.schema, paused: p.paused,
                               records: records, pending: pending, drafts: Int(drafts), recentCreations: created.reversed(),
                               localMatrix: p.schema == 2 ? try localMatrix(in: p.generation) : nil)
    }

    func park(id: String? = nil, reason: String, receipt: WireValue? = nil) throws {
        let filter = id == nil ? "" : """
             WHERE uid IN (
                WITH RECURSIVE affected(uid) AS (
                    SELECT ? UNION SELECT o.uid FROM outbox o JOIN affected a ON o.predecessor=a.uid OR o.dependency=a.uid
                )
                SELECT uid FROM affected
             )
            """
        let target: [Value] = id.map { [.text($0)] } ?? []
        let outcome = try receipt.map { Value.blob(try $0.encoded()) } ?? .null
        try db.run("""
            INSERT INTO drafts (uid,generation,kind,id,base,desired,frozen,reason,receipt,created_at,accepted_sequence,accepted_version,predecessor,dependency,series_source,checklist_move,repeat_command,tag_merge,section_action)
            SELECT uid,generation,kind,id,base,desired,frozen,?,?,strftime('%Y-%m-%dT%H:%M:%fZ','now'),accepted_sequence,accepted_version,predecessor,dependency,series_source,checklist_move,repeat_command,tag_merge,section_action
            FROM outbox
            """ + filter + " ORDER BY ordinal", [.text(reason), outcome] + target)
        try db.run("DELETE FROM outbox" + filter, target)
    }

    func retire(through sequence: Int64) throws {
        let parents = try db.rows("""
            SELECT o.uid,o.accepted_version,c.version,child.uid,e.desired,c.image,
                   o.kind=child.kind AND o.id=child.id
            FROM outbox o JOIN outbox child ON child.predecessor=o.uid
            LEFT JOIN confirmed c ON c.kind=child.kind AND c.id=child.id
            LEFT JOIN local_effects e ON e.uid=o.uid AND e.kind=child.kind AND e.id=child.id
            WHERE o.accepted_sequence<=? ORDER BY o.ordinal,child.ordinal
            """, [.number(sequence)])
        try db.run("DELETE FROM outbox WHERE accepted_sequence<=?", [.number(sequence)])
        for row in parents {
            guard let parent = row[0].text, let version = row[1].number, let child = row[3].text else {
                throw ReplicaError.incompatibleDatabase
            }
            // A dependent list uses its own confirmed version, never the
            // deleted folder's version. Compare the entire projected payload.
            let matches: Bool
            if row[6] == .number(1) {
                matches = row[2].number == version
            } else if let expected = row[4].data, let actual = row[5].data {
                let payload = try WireValue.parse(expected)["payload"]
                matches = try payload?.encoded() == WireValue.parse(actual)["payload"]?.encoded()
            } else { matches = false }
            if matches, let base = row[2].number {
                try db.run("UPDATE outbox SET base=?,predecessor=NULL WHERE uid=?", [.number(base), .text(child)])
            } else {
                try park(id: child, reason: "intervening_version", receipt: .object([
                    "mutationId": .string(parent), "acceptedVersion": .string(String(version)),
                    "currentVersion": row[2].number.map { .string(String($0)) } ?? .null
                ]))
            }
        }
    }
}
