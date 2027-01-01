import Foundation
import SQLite3

public enum ReplicaError: Error, Equatable, Sendable {
    case database(Int32), wrongProfile, incompatibleDatabase, notReady, paused
    case staleRecord, staleRequest, invalidPage, invalidInbox, invalidReceipt
}

/// Confined to one ProfileReplica. Bind every wire string by value and bind
/// JSON as a blob so no SQL conversion can change a counter or body.
final class ProfileDatabase {
    enum Value: Equatable {
        case text(String), number(Int64), blob(Data), null
        var text: String? { if case .text(let s) = self { return s }; return nil }
        var number: Int64? { if case .number(let n) = self { return n }; return nil }
        var data: Data? { if case .blob(let data) = self { return data }; return nil }
    }

    private let handle: OpaquePointer
    let file: URL

    init(root: URL, profile: ProfileID, device: UUID, inbox: String) throws {
        try Contract.load(1).validate("EntityId", .string(inbox))
        let account = profile.account.uuidString.lowercased()
        let directory = root.appending(path: "Profiles").appending(path: profile.origin.directory).appending(path: account)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        file = directory.appending(path: "account.sqlite")
        let existing = FileManager.default.fileExists(atPath: file.path)
        var db: OpaquePointer?
        let status = sqlite3_open_v2(file.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil)
        guard status == SQLITE_OK, let db else {
            sqlite3_close_v2(db)
            throw ReplicaError.database(status)
        }
        handle = db
        sqlite3_busy_timeout(handle, 3000)
        let identity: [Value] = [.text(profile.origin.value), .text(account), .text(device.uuidString.lowercased()), .text(inbox)]
        guard let version = try rows("PRAGMA user_version").first?.first,
              existing ? [.number(1), .number(2), .number(3), .number(4), .number(5), .number(6), .number(7), .number(8), .number(9), .number(10), .number(11), .number(12)].contains(version) : version == .number(0) else {
            throw ReplicaError.incompatibleDatabase
        }
        if existing {
            guard try rows("SELECT origin,account,device,inbox FROM profile") == [identity] else { throw ReplicaError.wrongProfile }
        }
        try run("PRAGMA foreign_keys=ON")
        guard try rows("PRAGMA journal_mode=WAL") == [[.text("wal")]] else { throw ReplicaError.incompatibleDatabase }
        try run("PRAGMA synchronous=FULL")
        if existing && version != .number(12) {
            try backup()
            try transaction {
                let current = try rows("PRAGMA user_version").first?.first
                if current == .number(12) { return }
                guard current == version, let format = current?.number else { throw ReplicaError.incompatibleDatabase }
                if format < 4 { try migrateToFourthFormat(from: current) }
                if format < 5 { try addCopyFields() }
                if format < 6 { try addChecklistMove() }
                if format < 7 { try addSharedReviews() }
                if format < 8 { try addTaskAlerts() }
                if format < 9 { try addRepeatCommands() }
                if format < 10 { try addTagMerges() }
                if format < 11 { try addSectionActions() }
                try addLocalMatrix()
            }
        } else if !existing {
            try transaction {
                try run("""
                    CREATE TABLE profile (
                        singleton INTEGER PRIMARY KEY CHECK(singleton=1), origin TEXT NOT NULL, account TEXT NOT NULL,
                        device TEXT NOT NULL, inbox TEXT NOT NULL, contract INTEGER, generation TEXT,
                        sequence INTEGER NOT NULL DEFAULT 0, cursor TEXT, paused TEXT, draining INTEGER NOT NULL DEFAULT 0
                    )
                    """)
                try run("INSERT INTO profile(singleton,origin,account,device,inbox) VALUES(1,?,?,?,?)", identity)
                try run("""
                    CREATE TABLE stage_header (
                        singleton INTEGER PRIMARY KEY CHECK(singleton=1), contract INTEGER NOT NULL,
                        generation TEXT NOT NULL, sequence INTEGER NOT NULL, cursor TEXT NOT NULL, token TEXT
                    )
                    """)
                try run("CREATE TABLE tokens (token TEXT PRIMARY KEY)")
                for table in ["confirmed", "stage"] {
                    try run("""
                        CREATE TABLE \(table) (
                            kind TEXT NOT NULL, id TEXT NOT NULL, version INTEGER NOT NULL, image BLOB NOT NULL,
                            PRIMARY KEY(kind,id)
                        ) WITHOUT ROWID
                        """)
                }
                try createOutbox()
                try run("""
                    CREATE TABLE drafts (
                        uid TEXT PRIMARY KEY, generation TEXT NOT NULL, kind TEXT NOT NULL, id TEXT NOT NULL,
                        base INTEGER, desired BLOB NOT NULL, frozen BLOB, reason TEXT NOT NULL, receipt BLOB,
                        created_at TEXT, accepted_sequence INTEGER, accepted_version INTEGER, predecessor TEXT
                    )
                    """)
                try addCopyFields()
                try addChecklistMove()
                try addSharedReviews()
                try addTaskAlerts()
                try addRepeatCommands()
                try addTagMerges()
                try addSectionActions()
                try addLocalMatrix()
            }
        }
    }

    private func addLocalMatrix() throws {
        try run("""
            CREATE TABLE local_matrix (
                singleton INTEGER PRIMARY KEY CHECK(singleton=1), generation TEXT NOT NULL,
                payload BLOB NOT NULL, migrating INTEGER NOT NULL DEFAULT 0
            )
            """)
        try run("PRAGMA user_version=12")
    }

    private func addSectionActions() throws {
        for table in ["outbox", "drafts"] {
            try run("ALTER TABLE \(table) ADD COLUMN section_action BLOB")
        }
        try run("PRAGMA user_version=11")
    }

    private func addTagMerges() throws {
        for table in ["outbox", "drafts"] {
            try run("ALTER TABLE \(table) ADD COLUMN tag_merge BLOB")
        }
        try run("PRAGMA user_version=10")
    }

    private func addRepeatCommands() throws {
        for table in ["outbox", "drafts"] {
            try run("ALTER TABLE \(table) ADD COLUMN repeat_command BLOB")
        }
        try run("PRAGMA user_version=9")
    }

    private func addTaskAlerts() throws {
        try run("""
            CREATE TABLE task_alerts (
                identity TEXT PRIMARY KEY, state TEXT NOT NULL CHECK(state IN ('fired','dismissed','missed'))
            ) WITHOUT ROWID
            """)
        try run("PRAGMA user_version=8")
    }

    private func addSharedReviews() throws {
        try run("CREATE TABLE shared_reviews (list_id TEXT PRIMARY KEY, permission TEXT NOT NULL, review BLOB NOT NULL) WITHOUT ROWID")
        try run("PRAGMA user_version=7")
    }

    private func addChecklistMove() throws {
        for table in ["outbox", "drafts"] {
            try run("ALTER TABLE \(table) ADD COLUMN checklist_move BLOB")
        }
        try run("PRAGMA user_version=6")
    }

    deinit { sqlite3_close_v2(handle) }

    private func addCopyFields() throws {
        for table in ["outbox", "drafts"] {
            try run("ALTER TABLE \(table) ADD COLUMN dependency TEXT")
            try run("ALTER TABLE \(table) ADD COLUMN series_source TEXT")
        }
        try run("CREATE INDEX outbox_dependency ON outbox(dependency)")
        try run("PRAGMA user_version=5")
    }

    private func migrateToFourthFormat(from current: Value?) throws {
        if current == .number(1) {
            // Leave missing clocks and receipt metadata unknown.
            try run("ALTER TABLE drafts ADD COLUMN created_at TEXT")
            try run("ALTER TABLE drafts ADD COLUMN accepted_sequence INTEGER")
            try run("ALTER TABLE drafts ADD COLUMN accepted_version INTEGER")
        }
        // v3 permits one successor per mutation. A folder delete
        // can have an independent successor on every affected list.
        if current == .number(3) {
            try run("DROP INDEX outbox_heads")
            try run("DROP INDEX outbox_history")
        } else {
            try run("ALTER TABLE drafts ADD COLUMN predecessor TEXT")
        }
        try run("ALTER TABLE outbox RENAME TO previous_edits")
        try createOutbox()
        let columns = "ordinal,uid,generation,kind,id,base,desired,frozen,accepted_sequence,accepted_version"
            + (current == .number(3) ? ",predecessor" : "")
        try run("INSERT INTO outbox(\(columns)) SELECT \(columns) FROM previous_edits ORDER BY ordinal")
        try run("DROP TABLE previous_edits")
    }

    private func createOutbox() throws {
        // Only the first mutation in each chain can be frozen. A deferred
        // reference lets retirement remove it and release the child atomically.
        try run("""
            CREATE TABLE outbox (
                ordinal INTEGER PRIMARY KEY AUTOINCREMENT, uid TEXT UNIQUE NOT NULL, generation TEXT NOT NULL,
                kind TEXT NOT NULL, id TEXT NOT NULL, base INTEGER, desired BLOB NOT NULL, frozen BLOB,
                accepted_sequence INTEGER, accepted_version INTEGER,
                predecessor TEXT REFERENCES outbox(uid) DEFERRABLE INITIALLY DEFERRED,
                UNIQUE(predecessor,kind,id),
                CHECK(predecessor IS NULL OR (frozen IS NULL AND accepted_sequence IS NULL))
            )
            """)
        try run("CREATE UNIQUE INDEX outbox_heads ON outbox(kind,id) WHERE predecessor IS NULL")
        try run("CREATE INDEX outbox_history ON outbox(kind,id,ordinal)")
        try run("""
            CREATE TABLE local_effects (
                uid TEXT NOT NULL REFERENCES outbox(uid) ON DELETE CASCADE,
                kind TEXT NOT NULL, id TEXT NOT NULL, desired BLOB NOT NULL,
                PRIMARY KEY(uid,kind,id)
            ) WITHOUT ROWID
            """)
        try run("CREATE INDEX effects_by_entity ON local_effects(kind,id)")
        try run("""
            CREATE VIEW overlays AS
                SELECT uid,ordinal,kind,id,desired,0 AS related FROM outbox
                UNION ALL
                SELECT o.uid,o.ordinal,e.kind,e.id,e.desired,1 FROM local_effects e JOIN outbox o ON o.uid=e.uid
            """)
    }

    func transaction<T>(_ action: () throws -> T) throws -> T {
        try run("BEGIN IMMEDIATE")
        do {
            let result = try action()
            try run("COMMIT")
            return result
        } catch {
            try? run("ROLLBACK")
            throw error
        }
    }

    func run(_ sql: String, _ bindings: [Value] = []) throws {
        _ = try rows(sql, bindings)
    }

    func rows(_ sql: String, _ bindings: [Value] = []) throws -> [[Value]] {
        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard prepared == SQLITE_OK, let statement else { throw ReplicaError.database(prepared) }
        defer { sqlite3_finalize(statement) }
        let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard bindings.count == sqlite3_bind_parameter_count(statement) else { throw ReplicaError.database(SQLITE_RANGE) }
        for (offset, value) in bindings.enumerated() {
            let i = Int32(offset + 1)
            let status: Int32
            switch value {
            case .null: status = sqlite3_bind_null(statement, i)
            case .number(let n): status = sqlite3_bind_int64(statement, i, n)
            case .text(let s): status = sqlite3_bind_text(statement, i, s, -1, copy)
            case .blob(let data):
                status = data.withUnsafeBytes { sqlite3_bind_blob(statement, i, $0.baseAddress, Int32($0.count), copy) }
            }
            guard status == SQLITE_OK else { throw ReplicaError.database(status) }
        }
        var result = [[Value]]()
        while true {
            let status = sqlite3_step(statement)
            if status == SQLITE_DONE { return result }
            guard status == SQLITE_ROW else { throw ReplicaError.database(status) }
            let row: [Value] = try (0..<sqlite3_column_count(statement)).map { i in
                switch sqlite3_column_type(statement, i) {
                case SQLITE_INTEGER: return .number(sqlite3_column_int64(statement, i))
                case SQLITE_TEXT:
                    guard let text = sqlite3_column_text(statement, i) else { throw ReplicaError.database(SQLITE_NOMEM) }
                    return .text(String(cString: text))
                case SQLITE_BLOB:
                    guard let blob = sqlite3_column_blob(statement, i) else { throw ReplicaError.incompatibleDatabase }
                    return .blob(Data(bytes: blob, count: Int(sqlite3_column_bytes(statement, i))))
                case SQLITE_NULL: return .null
                default: throw ReplicaError.incompatibleDatabase
                }
            }
            result.append(row)
        }
    }

    func backup() throws {
        let target = file.deletingLastPathComponent().appending(path: "before-upgrade-\(UUID().uuidString).sqlite")
        var copy: OpaquePointer?
        let opened = sqlite3_open_v2(target.path, &copy, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        defer { sqlite3_close_v2(copy) }
        guard opened == SQLITE_OK, let copy else { throw ReplicaError.database(opened) }
        guard let job = sqlite3_backup_init(copy, "main", handle, "main") else { throw ReplicaError.database(sqlite3_errcode(copy)) }
        let result = sqlite3_backup_step(job, -1)
        let finished = sqlite3_backup_finish(job)
        guard result == SQLITE_DONE else { throw ReplicaError.database(result) }
        guard finished == SQLITE_OK else { throw ReplicaError.database(finished) }
    }
}
