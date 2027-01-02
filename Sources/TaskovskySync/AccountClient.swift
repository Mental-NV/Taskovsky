import Foundation

public struct AccountWorkspace: Sendable {
    public let session: UUID
    public let profile: ProfileID
    public let email: String
    public let inbox: String
    public let state: ReplicaSnapshot
    public let profileDirectory: URL
    public internal(set) var supportsTeamFilters = false
    public internal(set) var supportsSmartRanks = false
    public internal(set) var supportsMatrixFilters = false
    public internal(set) var supportsMatrixPresentation = false
    public internal(set) var supportsFilterEditor = false
    public internal(set) var supportsListPresentation = false
    public internal(set) var supportsSectionActions = false
    public internal(set) var supportsSectionTransfers = false
    public internal(set) var supportsPlacement = false
    public internal(set) var supportsChecklistTransfers = false
    public internal(set) var supportsCaptureDateMode = false
    public internal(set) var supportsAllWeekStarts = false
    public internal(set) var supportsAlternateCalendar = false

    public var defaultPriority: CapturePriority {
        guard let key = try? RecordKey(profile: profile, scope: .personal, kind: "preference", id: "defaultPriority"),
              let value = state.records[key]?.payload["value"]?.integer else { return .none }
        return CapturePriority(rawValue: value) ?? .none
    }

    public func canEditTitle(_ item: AccountRecord) -> Bool {
        guard !state.paused, item.occurrence == nil, item.calendarStep == nil, item.key.profile == profile, item.key.scope == .personal,
              item.key.kind == "task", let current = state.records[item.key],
              current.payload["lifecycle"] == .string("active"),
              current.payload["status"] == .string("open") || current.schema == 3 && current.isClosed,
              let project = current.projectID,
              let list = try? RecordKey(profile: profile, scope: .personal, kind: "project", id: project),
              state.records[list]?.payload["archived"] == .bool(false) else { return false }
        return !state.records.values.contains { record in
            record.key.kind == "series" && record.payload["linkedTaskId"]?.string == item.key.id
        }
    }

    public func canToggleCompletion(_ item: AccountRecord) -> Bool {
        state.schema == 3 && item.payload["itemType"] == .string("task") && canEditTitle(item)
    }

    public var inboxTasks: [AccountRecord] {
        state.planningRecords.filter { item in
            item.key.kind == "task" && item.projectID == inbox && item.payload["lifecycle"] == .string("active")
                && item.payload["status"] == .string("open") && item.payload["parentId"]?.string == nil
        }.sorted {
            if $0.payload["pinned"] != $1.payload["pinned"] { return $0.payload["pinned"] == .bool(true) }
            let lhs = $0.payload["siblingOrder"]?.string.flatMap(Int64.init) ?? $0.rank ?? 0
            let rhs = $1.payload["siblingOrder"]?.string.flatMap(Int64.init) ?? $1.rank ?? 0
            return lhs == rhs ? $0.key.id < $1.key.id : lhs < rhs
        }
    }
}

/// One owner per installation. A worker owns the transport across awaits.
/// Local commits use the replica actor and may proceed while a pull is pending.
public actor AccountClient {
    private let installation: Installation
    private let vault: any CredentialVault
    private let injected: (@Sendable (ServerOrigin) -> any ServerTransport)?
    private var active: Session?
    private var busy = false
    private var upgrading = false

    public init(root: URL) {
        installation = Installation(root: root)
        vault = DeviceKeychain(root: root)
        injected = nil
    }

    init(root: URL, vault: any CredentialVault, transport: @escaping @Sendable (ServerOrigin) -> any ServerTransport) {
        installation = Installation(root: root)
        self.vault = vault
        injected = transport
    }

    private final class Session {
        let id = UUID()
        let replica: ProfileReplica
        let email: String
        var http: any ServerTransport
        var access: String?
        var supportsTeamFilters = false
        var supportsSmartRanks = false
        var supportsMatrixFilters = false
        var supportsMatrixPresentation = false
        var supportsFilterEditor = false
        var supportsListPresentation = false
        var supportsSectionActions = false
        var supportsSectionTransfers = false
        var supportsPlacement = false
        var supportsChecklistTransfers = false
        var supportsCaptureDateMode = false
        var supportsAllWeekStarts = false
        var supportsAlternateCalendar = false
        var needsLogin = false
        var secretToSave: String?
        var key: String {
            replica.profile.origin.directory + "/" + replica.profile.account.uuidString + "/" + replica.device.uuidString
        }

        init(replica: ProfileReplica, email: String, http: any ServerTransport) {
            self.replica = replica
            self.email = email
            self.http = http
        }

        func view() async throws -> AccountWorkspace {
            try await AccountWorkspace(session: id, profile: replica.profile, email: email,
                                       inbox: replica.inbox, state: replica.snapshot(), profileDirectory: replica.directory,
                                       supportsTeamFilters: supportsTeamFilters, supportsSmartRanks: supportsSmartRanks,
                                       supportsMatrixFilters: supportsMatrixFilters, supportsMatrixPresentation: supportsMatrixPresentation,
                                       supportsFilterEditor: supportsFilterEditor, supportsListPresentation: supportsListPresentation,
                                       supportsSectionActions: supportsSectionActions,
                                       supportsSectionTransfers: supportsSectionTransfers,
                                       supportsPlacement: supportsPlacement, supportsChecklistTransfers: supportsChecklistTransfers,
                                       supportsCaptureDateMode: supportsCaptureDateMode,
                                       supportsAllWeekStarts: supportsAllWeekStarts, supportsAlternateCalendar: supportsAlternateCalendar)
        }
    }

    private func begin() throws {
        guard !busy else { throw ServerError.inProgress }
        busy = true
    }

    private func current(_ id: UUID) throws -> Session {
        guard let active, active.id == id else { throw ReplicaError.staleRequest }
        return active
    }

    public func resume() async throws -> AccountWorkspace? {
        try begin()
        defer { busy = false }
        if let active { return try await active.view() }
        guard FileManager.default.fileExists(atPath: installation.marker.path) else { return nil }
        let marker = try WireValue.parse(Data(contentsOf: installation.marker))
        guard let raw = marker["origin"]?.string, let account = marker["account"] else { throw ServerError.identity }
        let origin = try ServerOrigin(raw)
        let device = try installation.device(for: origin, create: false)
        let session = try open(account, origin: origin, device: device, http: transport(origin), resuming: true)
        session.supportsAllWeekStarts = marker["weekStartAllDays"] == .bool(true)
        session.supportsAlternateCalendar = marker["alternateCalendar"] == .bool(true)
        session.supportsCaptureDateMode = marker["captureDateMode"] == .bool(true)
        session.supportsTeamFilters = marker["teamFilters"] == .bool(true)
        session.supportsSmartRanks = marker["smartListRanks"] == .bool(true)
        session.supportsSectionActions = marker["sectionActions"] == .bool(true)
        session.supportsSectionTransfers = marker["moveSections"] == .bool(true)
        session.supportsMatrixFilters = marker["matrixFilters"] == .bool(true)
        session.supportsMatrixPresentation = marker["matrixPresentation"] == .bool(true)
        session.supportsFilterEditor = marker["filterEditor"] == .bool(true)
        session.supportsListPresentation = marker["listPresentation"] == .bool(true)
        session.supportsPlacement = marker["capturePlacement"] == .bool(true)
        session.supportsChecklistTransfers = marker["checklistBranchMoves"] == .bool(true)
        guard try vault.read(session.key) != nil else { throw ServerError.reauthenticate }
        let workspace = try await session.view()
        active = session
        return workspace
    }

    private func open(_ account: WireValue, origin: ServerOrigin, device: UUID, http: any ServerTransport,
                      resuming: Bool = false) throws -> Session {
        try Contract.load(1).validate("Account", account)
        guard let uuid = account["accountId"]?.string.flatMap(UUID.init(uuidString:)),
              let inbox = account["inboxId"]?.string, let email = account["email"]?.string else { throw ServerError.identity }
        let owner = ProfileID(origin: origin, account: uuid)
        if resuming {
            let file = installation.root.appending(path: "Profiles").appending(path: origin.directory)
                .appending(path: uuid.uuidString.lowercased()).appending(path: "account.sqlite")
            guard FileManager.default.fileExists(atPath: file.path) else { throw ReplicaError.notReady }
        }
        let replica = try ProfileReplica(root: installation.root, profile: owner, device: device, inbox: inbox)
        return Session(replica: replica, email: email, http: http)
    }

    public func signIn(origin: ServerOrigin, email: String, password: String, register: Bool) async throws -> AccountWorkspace {
        try begin()
        defer { busy = false }
        guard active == nil else { throw ServerError.inProgress }
        let trimmed = email.trimmingCharacters(in: CharacterSet(charactersIn: " "))
        let contract = try Contract.load(1)
        try contract.validate("Email", .string(trimmed))
        try contract.validate("Password", .string(password))
        let device = try installation.device(for: origin, create: true)
        let http = try transport(origin)
        var fields: [String: WireValue] = ["email": .string(trimmed), "password": .string(password)]
        var registered: WireValue?
        if register {
            let body = try WireValue.object(fields).encoded()
            let data = try await http.send("POST", path: "/v1/accounts", body: body, access: nil, expected: 201)
            let account = try WireValue.parse(data)
            try contract.validate("Account", account)
            registered = account
        }
        try Task.checkCancellation()
        fields["deviceId"] = .string(device.uuidString.lowercased())
        let data = try await http.send("POST", path: "/v1/sessions", body: WireValue.object(fields).encoded(), access: nil, expected: 200)
        let result = try WireValue.parse(data)
        try contract.validate("Session", result)
        guard let account = result["account"], account["email"]?.string == trimmed.lowercased(),
              registered == nil || registered == account, result["deviceId"] == fields["deviceId"] else { throw ServerError.identity }
        let session = try open(account, origin: origin, device: device, http: http)
        do {
            try persist(result, session)
            let me = try await authorized(session, path: "/v1/me")
            guard try WireValue.parse(me) == account else { throw ServerError.identity }
            let stored = try await session.replica.storedContract()
            var version = try await bootstrap(session, startingAt: stored)
            if register {
                while version < 3 {
                    version = try await upgradeOnce(session, from: version)
                }
            }
            try await pull(session)
            if try await session.replica.storedContract() == 3 { try await synchronizeSharing(session) }
            let view = try await session.view()
            try Task.checkCancellation()
            try activate(session)
            active = session
            return view
        } catch {
            try? vault.remove(session.key)
            throw error
        }
    }

    private func activate(_ session: Session) throws {
        let owner = session.replica.profile
        let account = WireValue.object(["accountId": .string(owner.account.uuidString.lowercased()),
                                        "inboxId": .string(session.replica.inbox), "email": .string(session.email)])
        let marker = try WireValue.object(["origin": .string(owner.origin.value), "account": account,
                              "weekStartAllDays": .bool(session.supportsAllWeekStarts),
                              "alternateCalendar": .bool(session.supportsAlternateCalendar),
                              "captureDateMode": .bool(session.supportsCaptureDateMode),
                              "checklistBranchMoves": .bool(session.supportsChecklistTransfers),
                              "teamFilters": .bool(session.supportsTeamFilters),
                              "smartListRanks": .bool(session.supportsSmartRanks),
                              "matrixFilters": .bool(session.supportsMatrixFilters),
                              "matrixPresentation": .bool(session.supportsMatrixPresentation),
                              "filterEditor": .bool(session.supportsFilterEditor),
                              "listPresentation": .bool(session.supportsListPresentation),
                              "sectionActions": .bool(session.supportsSectionActions),
                              "moveSections": .bool(session.supportsSectionTransfers),
                              "capturePlacement": .bool(session.supportsPlacement)]).encoded()
        if (try? Data(contentsOf: installation.marker)) != marker {
            try marker.write(to: installation.marker, options: .atomic)
        }
    }

    private func synchronizeSharing(_ session: Session) async throws {
        let data = try await authorized(session, path: "/v3/me/sharing")
        let overview = try WireValue.parse(data)
        let flags = overview["capabilities"] ?? .array([])
        guard let values = flags.array, values.allSatisfy({ $0.string != nil }) else { throw ServerError.invalidResponse }
        let joined = try SharedReview.joined(overview)
        try Task.checkCancellation()
        session.supportsAllWeekStarts = values.contains(.string("weekStartAllDays"))
        session.supportsAlternateCalendar = values.contains(.string("alternateCalendar"))
        session.supportsCaptureDateMode = values.contains(.string("captureDateMode"))
        session.supportsTeamFilters = values.contains(.string("teamFilters"))
        session.supportsSmartRanks = values.contains(.string("smartListRanks"))
        session.supportsSectionActions = values.contains(.string("sectionActions"))
        session.supportsSectionTransfers = values.contains(.string("moveSections"))
        session.supportsMatrixFilters = values.contains(.string("matrixFilters"))
        session.supportsMatrixPresentation = values.contains(.string("matrixPresentation"))
        session.supportsFilterEditor = values.contains(.string("filterEditor"))
        session.supportsListPresentation = values.contains(.string("listPresentation"))
        session.supportsPlacement = values.contains(.string("capturePlacement"))
        session.supportsChecklistTransfers = values.contains(.string("checklistBranchMoves"))
        try await session.replica.retainReviews(session.supportsTeamFilters ? joined : [:])
        guard session.supportsTeamFilters else { return }
        for id in joined.keys.sorted() {
            do {
                let detail = try await authorized(session, path: "/v3/me/shared/" + id)
                try Task.checkCancellation()
                try await session.replica.receiveReview(WireValue.parse(detail), id: id)
            } catch ServerError.response(_, "shared_list_unavailable", _) {
                try await session.replica.removeReview(id)
            }
        }
    }

    private func persist(_ result: WireValue, _ session: Session) throws {
        try Contract.load(1).validate("Session", result)
        guard result["deviceId"]?.string == session.replica.device.uuidString.lowercased(),
              result["account"]?["accountId"]?.string == session.replica.profile.account.uuidString.lowercased(),
              result["account"]?["inboxId"]?.string == session.replica.inbox,
              result["account"]?["email"]?.string == session.email,
              let refresh = result["refreshToken"]?.string, let access = result["accessToken"]?.string else {
            session.needsLogin = true
            throw ServerError.identity
        }
        session.access = access
        session.secretToSave = refresh
        try vault.save(refresh, for: session.key)
        session.secretToSave = nil
    }

    private func refresh(_ session: Session) async throws {
        guard !session.needsLogin, let refresh = try vault.read(session.key) else { throw ServerError.reauthenticate }
        let body = try WireValue.object(["deviceId": .string(session.replica.device.uuidString.lowercased()),
                                        "refreshToken": .string(refresh)]).encoded()
        let http = session.http
        // A successful rotation invalidates the stored token even if the UI
        // canceled. Finish this request and persist it before releasing the worker.
        let rotation = Task.detached {
            for attempt in 0...1 {
                do {
                    return try await http.send("POST", path: "/v1/sessions/refresh", body: body, access: nil, expected: 200)
                } catch let error as URLError where attempt == 0 && [.timedOut, .networkConnectionLost].contains(error.code) {
                    continue
                }
            }
            throw ServerError.reauthenticate
        }
        do {
            let reply = try await rotation.value
            try persist(WireValue.parse(reply), session)
        } catch ServerError.response(let status, _, _) where status == 401 || status == 403 {
            session.needsLogin = true
            throw ServerError.reauthenticate
        }
    }

    private func authorized(_ session: Session, path: String, method: String = "GET", body: Data? = nil,
                            expected: Int = 200) async throws -> Data {
        try Task.checkCancellation()
        guard !session.needsLogin else { throw ServerError.reauthenticate }
        if let secret = session.secretToSave {
            try vault.save(secret, for: session.key)
            session.secretToSave = nil
        }
        if session.access == nil { try await refresh(session) }
        for attempt in 0...1 {
            try Task.checkCancellation()
            do {
                return try await session.http.send(method, path: path, body: body, access: session.access, expected: expected)
            } catch ServerError.response(401, "invalid_session", _) {
                if attempt > 0 {
                    session.needsLogin = true
                    throw ServerError.reauthenticate
                }
                try await refresh(session)
            }
        }
        throw ServerError.reauthenticate
    }

    @discardableResult
    private func bootstrap(_ session: Session, startingAt initial: Int64) async throws -> Int64 {
        var version = initial
        var token: String?
        var restarted = false
        repeat {
            var suffix = ""
            if let token {
                let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
                guard let escaped = token.addingPercentEncoding(withAllowedCharacters: allowed) else {
                    throw ServerError.invalidResponse
                }
                suffix = "?pageToken=" + escaped
            }
            do {
                let page = try await authorized(session, path: "/v\(version)/me/snapshot" + suffix)
                try Task.checkCancellation()
                token = try await session.replica.stage(page, schema: version, requestedToken: token)
                if token == nil { return version }
            } catch ServerError.response(409, "unsupported_schema", _) where version < 3 {
                token = nil
                version += 1
            } catch ServerError.response(_, let code, _) where !restarted && token != nil &&
                ["snapshot_expired", "sync_generation_changed"].contains(code) {
                token = nil
                restarted = true
            }
        } while true
    }

    private func upgradeOnce(_ session: Session, from version: Int64) async throws -> Int64 {
        let target = version + 1
        let data: Data
        do {
            try await session.replica.prepareForUpgrade()
        } catch {
            if version == 2 { try await session.replica.setMatrixUpgrade(false) }
            throw error
        }
        do {
            data = try await authorized(session, path: "/v\(target)/me/upgrade", method: "POST", body: Data("{}".utf8))
        } catch {
            // Preserve the intent across a lost response or a failed snapshot
            // fetch. A definitive server rejection cannot authorize migration.
            if version == 2, case ServerError.response = error { try await session.replica.setMatrixUpgrade(false) }
            throw error
        }
        let reply = try WireValue.parse(data)
        guard reply.object?.count == 2, reply["schemaVersion"] == .integer(target),
              let epoch = reply["epoch"], try Contract.load(1).accepts("Uuid", epoch) else { throw ServerError.invalidResponse }
        return try await bootstrap(session, startingAt: target)
    }

    public func upgrade(session id: UUID) async throws -> AccountWorkspace {
        try begin()
        upgrading = true
        defer { busy = false; upgrading = false }
        let session = try current(id)
        let version = try await session.replica.storedContract()
        guard version < 3 else { throw ServerError.invalidResponse }
        if version == 2 { try await session.replica.setMatrixUpgrade(true) }
        do { try await pull(session) }
        catch {
            if version == 2 { try await session.replica.setMatrixUpgrade(false) }
            throw error
        }
        if try await session.replica.storedContract() == version {
            _ = try await upgradeOnce(session, from: version)
            try await pull(session)
        }
        if try await session.replica.storedContract() == 3 {
            try await synchronizeSharing(session)
            try activate(session)
        }
        return try await session.view()
    }

    private func pull(_ session: Session) async throws {
        var restarted = false
        while true {
            var batch = try await session.replica.prepare()
            do {
                if !batch.files.isEmpty {
                    var verified = Set<CopiedFile>()
                    for file in batch.files {
                        let status = try await authorized(session, path: file.path)
                        if try file.ready(status) { verified.insert(file) } else {
                            try await session.replica.parkMissingFile(file, batch: batch)
                        }
                    }
                    batch = try await session.replica.prepare(verified: verified)
                    if !batch.files.isEmpty { continue }
                }
                let data = try await authorized(session, path: "/v\(batch.schema)/me/sync", method: "POST", body: batch.body)
                try Task.checkCancellation()
                let more = try await session.replica.apply(data, to: batch)
                if !more, try await !session.replica.hasPending() { return }
            } catch ServerError.response(_, let code, _) where !restarted &&
                ["cursor_expired", "sync_generation_changed", "unsupported_schema"].contains(code) {
                restarted = true
                try await bootstrap(session, startingAt: batch.schema)
            }
        }
    }

    public func parkedDrafts(session id: UUID) async throws -> [ParkedDraft] {
        let saved = try await current(id).replica.parkedDrafts()
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return saved
    }

    public func localWorkspace(session id: UUID) async throws -> AccountWorkspace {
        let view = try await current(id).view()
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return view
    }

    public func synchronize(session id: UUID) async throws -> AccountWorkspace {
        try begin()
        defer { busy = false }
        let session = try current(id)
        try await pull(session)
        if try await session.replica.storedContract() == 3 {
            try await synchronizeSharing(session)
            try activate(session)
        }
        return try await session.view()
    }

    public func changeList(session id: UUID, generation: String, list: AccountRecord,
                           change: PersonalListChange) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        if case .layout = change, list.isInbox && !session.supportsListPresentation { throw ReplicaError.staleRecord }
        try await session.replica.changeList(list, generation: generation, change: change)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func removeFolder(session id: UUID, generation: String, folder: AccountRecord) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.removeFolder(folder, generation: generation)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func moveListEntry(session id: UUID, generation: String, move: PersonalListMove) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.move(move, generation: generation)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func createFolder(session id: UUID, generation: String, draft: PersonalFolderDraft) async throws
        -> (workspace: AccountWorkspace, folder: String) {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        let key = try await session.replica.createFolder(draft, generation: generation)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return (try await session.view(), key.id)
    }

    public func duplicateList(session id: UUID, generation: String, source: AccountRecord, policy: ListCopyPolicy) async throws
        -> (workspace: AccountWorkspace, project: String) {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        let key = try await session.replica.duplicate(source, generation: generation, policy: policy)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return (try await session.view(), key.id)
    }

    public func createList(session id: UUID, generation: String, draft: PersonalListDraft) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        _ = try await session.replica.createList(draft, generation: generation)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func convertTasks(_ change: PersonalTaskConversion, undo: Bool = false) async throws -> AccountWorkspace {
        let session = try current(change.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.convertTasks(change, undo: undo)
        guard active?.id == change.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func applyBatch(_ value: PersonalBatchSelection.Edit, to selection: PersonalBatchSelection) async throws -> AccountWorkspace {
        let session = try current(selection.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.applyBatch(value, to: selection)
        guard active?.id == selection.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func shiftTasks(_ change: PersonalBatchShift.Change, undo: Bool) async throws -> AccountWorkspace {
        let session = try current(change.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.shiftTasks(change, undo: undo)
        guard active?.id == change.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func saveTaskTags(_ draft: PersonalTaskTags) async throws -> AccountWorkspace {
        let session = try current(draft.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.saveTaskTags(draft)
        guard active?.id == draft.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func deleteTag(session id: UUID, generation: String, source: AccountRecord) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.deleteTag(source, generation: generation)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func mergeTag(_ draft: PersonalTagMerge) async throws -> AccountWorkspace {
        let session = try current(draft.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.mergeTag(draft)
        guard active?.id == draft.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func createMatrixTask(_ title: String, level: Int, rules: PersonalMatrixRules,
                                 clock: AccountClock, now: Date) async throws -> AccountWorkspace {
        let session = try current(rules.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.createMatrixTask(title, level: level, rules: rules, clock: clock, now: now)
        guard active?.id == rules.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func applyMatrix(_ action: PersonalMatrixRules.Action, to rules: PersonalMatrixRules) async throws -> AccountWorkspace {
        let session = try current(rules.session)
        guard !upgrading else { throw ServerError.inProgress }
        let filters = rules.schema == 3 && session.supportsMatrixFilters
        if rules.filtersEnabled != filters {
            switch action {
            case .edit: throw ReplicaError.staleRecord
            case .move(let placement) where placement.transfer != nil: throw ReplicaError.staleRecord
            default: break
            }
        }
        guard rules.supports(action, presentation: session.supportsMatrixPresentation),
              rules.supported(filters: session.supportsMatrixFilters, presentation: session.supportsMatrixPresentation) else {
            throw ReplicaError.staleRecord
        }
        try await session.replica.applyMatrix(action, to: rules)
        guard active?.id == rules.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func deleteFilter(_ removal: PersonalFilterRemoval) async throws -> AccountWorkspace {
        let session = try current(removal.session)
        guard !upgrading else { throw ServerError.inProgress }
        guard session.supportsFilterEditor else { throw ReplicaError.staleRecord }
        try await session.replica.deleteFilter(removal)
        guard active?.id == removal.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func saveFilter(_ draft: PersonalFilterDraft) async throws -> (AccountWorkspace, Bool) {
        let session = try current(draft.session)
        guard !upgrading else { throw ServerError.inProgress }
        guard session.supportsFilterEditor, !draft.rule.usesTeam || session.supportsTeamFilters else {
            throw ReplicaError.staleRecord
        }
        let matched = try await session.replica.saveFilter(draft)
        guard active?.id == draft.session else { throw ReplicaError.staleRequest }
        return (try await session.view(), matched)
    }

    public func saveTag(_ draft: PersonalTag) async throws -> AccountWorkspace {
        let session = try current(draft.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.saveTag(draft)
        guard active?.id == draft.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func createCaptureTag(session id: UUID, generation: String, name: String) async throws
        -> (workspace: AccountWorkspace, tag: CaptureReference) {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        let tag = try await session.replica.createCaptureTag(name: name, generation: generation)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return (try await session.view(), tag)
    }

    public func setCalendarPreference(_ choice: AccountCalendarPreference, in owner: AccountWorkspace) async throws -> AccountWorkspace {
        let session = try current(owner.session)
        guard !upgrading else { throw ServerError.inProgress }
        _ = try choice.value(allDays: session.supportsAllWeekStarts, additional: session.supportsAlternateCalendar)
        try await session.replica.setCalendarPreference(choice, in: owner)
        guard active?.id == owner.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func saveCaptureDefaults(_ draft: CaptureDefaults) async throws -> AccountWorkspace {
        let session = try current(draft.session)
        guard !upgrading else { throw ServerError.inProgress }
        guard session.supportsPlacement == draft.supportsPlacement,
              session.supportsCaptureDateMode == draft.supportsDateMode else { throw CaptureDefaults.Issue.stale }
        try await session.replica.saveCaptureDefaults(draft)
        guard active?.id == draft.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func insertRelativeTask(session id: UUID, insert: PersonalRelativeTask, title: String) async throws
        -> (workspace: AccountWorkspace, key: RecordKey) {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        let key = try await session.replica.insertRelativeTask(insert, title: title)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await (session.view(), key)
    }

    public func createInboxTask(session id: UUID, title: String, content: String = "",
                                priority: CapturePriority? = nil, day: AccountDay? = nil,
                                moment: CaptureMoment = CaptureMoment(), references: [CaptureReference] = [], ignoresDefaultDay: Bool = false,
                                excludedTags: Set<RecordKey> = [], contextTag: CaptureReference? = nil, alarm: Bool? = nil,
                                board: PersonalBoard.Target? = nil, section: PersonalListSection.Capture? = nil,
                                repetition: PersonalTaskRepeat? = nil) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = try await session.replica.createInboxTask(title: title, content: content, priority: priority, day: day,
                                                     moment: moment, references: references, placement: session.supportsPlacement ? .top : nil,
                                                     ignoresDefaultDay: ignoresDefaultDay, excludedTags: excludedTags, contextTag: contextTag, alarm: alarm,
                                                     board: board, section: section, repetition: repetition)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func saveTaskTitle(session id: UUID, generation: String, original: AccountRecord,
                              title: String) async throws -> AccountWorkspace {
        var text = PersonalTaskText(original)
        text.title = title
        return try await saveTaskText(session: id, generation: generation, original: original, text: text)
    }

    public func saveTaskText(session id: UUID, generation: String, original: AccountRecord,
                             text: PersonalTaskText) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.saveTaskText(original, generation: generation, text: text)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func saveChecklistDate(session id: UUID, generation: String, original: AccountRecord,
                                  date: ChecklistDate) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        var text = PersonalTaskText(original)
        guard text.checklist != nil else { throw ReplicaError.staleRecord }
        try text.checklist?.schedule(date)
        try await session.replica.saveTaskText(original, generation: generation, text: text, parkChanged: false)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func duplicateTask(session id: UUID, copy: PersonalTaskCopy, keep: Bool, suffix: String) async throws
        -> (workspace: AccountWorkspace, key: RecordKey) {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        let key = try await session.replica.duplicateTask(copy, keep: keep, suffix: suffix)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await (session.view(), key)
    }

    public func changeLifecycle(session id: UUID, command: PersonalTaskLifecycle) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        if command.task.occurrence != nil && !session.supportsSectionActions { throw ReplicaError.staleRequest }
        try await session.replica.changeLifecycle(command)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func moveTask(session id: UUID, generation: String, move: PersonalTaskMove) async throws
        -> (workspace: AccountWorkspace, changed: Bool) {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        let changed = try await session.replica.moveTask(move, generation: generation)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await (session.view(), changed)
    }

    public func saveViewOrder(session id: UUID, draft: PersonalViewOrderDraft) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        guard session.supportsListPresentation == draft.supportsLists,
              draft.scope != .smart(.tasks(.assigned)) || session.supportsTeamFilters && session.supportsSmartRanks else { throw ReplicaError.staleRecord }
        try await session.replica.saveViewOrder(draft)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func removeSection(_ draft: PersonalSectionRemoval) async throws -> AccountWorkspace {
        let session = try current(draft.session)
        guard !upgrading else { throw ServerError.inProgress }
        guard session.supportsSectionActions else { throw ReplicaError.staleRequest }
        try await session.replica.removeSection(draft)
        guard active?.id == draft.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func moveSection(_ draft: PersonalSectionTransfer, to target: RecordKey) async throws -> AccountWorkspace {
        let session = try current(draft.session)
        guard !upgrading else { throw ServerError.inProgress }
        guard session.supportsSectionTransfers else { throw ReplicaError.staleRequest }
        try await session.replica.moveSection(draft, to: target)
        guard active?.id == draft.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func saveSection(session id: UUID, draft: PersonalListSection) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        guard draft.isBoardRename || draft.isTimeline || session.supportsListPresentation else { throw ReplicaError.staleRecord }
        try await session.replica.saveSection(draft)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func changeOrder(session id: UUID, _ order: PersonalListOrder,
                            to choice: PersonalListOrder.Choice) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        guard session.supportsListPresentation == order.supportsSections else { throw ReplicaError.staleRecord }
        try await session.replica.changeOrder(order, to: choice)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func linkParent(_ link: PersonalParentLink, to target: RecordKey?, flatten: Bool) async throws
        -> (workspace: AccountWorkspace, changed: Bool) {
        let session = try current(link.session)
        guard !upgrading else { throw ServerError.inProgress }
        let changed = try await session.replica.linkParent(link, to: target, flatten: flatten)
        guard active?.id == link.session else { throw ReplicaError.staleRequest }
        return try await (session.view(), changed)
    }

    public func moveBoardCard(session id: UUID, move: PersonalBoardMove) async throws
        -> (workspace: AccountWorkspace, changed: Bool) {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        let changed = try await session.replica.moveBoardCard(move)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await (session.view(), changed)
    }

    public func moveBranch(session id: UUID, branch: PersonalTaskBranch, to point: PersonalTaskBranch.Position) async throws
        -> (workspace: AccountWorkspace, changed: Bool) {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        let changed = try await session.replica.moveBranch(branch, to: point)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await (session.view(), changed)
    }

    public func transferToChecklist(_ change: PersonalChecklistTransfer) async throws -> AccountWorkspace {
        let session = try current(change.session)
        guard !upgrading else { throw ServerError.inProgress }
        guard session.supportsChecklistTransfers else { throw PersonalChecklistTransfer.Issue.unavailable }
        try await session.replica.transferToChecklist(change)
        guard active?.id == change.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func convertChecklist(session id: UUID, change: PersonalChecklistConversion,
                                 clearDates: Bool = false) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.convertChecklist(change, clearDates: clearDates)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func recordHabit(_ selection: PersonalHabitDay, action: PersonalHabitDay.Action,
                            now: Date = Date()) async throws -> AccountWorkspace {
        let session = try current(selection.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.recordHabit(selection, action: action, now: now)
        guard active?.id == selection.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func saveCalendarEvent(_ change: PersonalCalendarEvent) async throws -> AccountWorkspace {
        let session = try current(change.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.saveCalendarEvent(change)
        guard active?.id == change.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func changeTask(session id: UUID, generation: String, task: AccountRecord,
                           change: PersonalTaskChange) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        if case .timelinePlacement(let source, _) = change, source.session != id { throw ReplicaError.staleRequest }
        try await session.replica.changeTask(task, generation: generation, change: change)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func startTaskRepeat(session id: UUID, generation: String, task: AccountRecord, date: PersonalTaskDate,
                                rule: PersonalTaskRepeat) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.startTaskRepeat(task, generation: generation, date: date, rule: rule)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func editOccurrence(_ edit: PersonalOccurrenceEdit, scope: PersonalOccurrenceEdit.Scope) async throws -> AccountWorkspace {
        let session = try current(edit.target.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.editOccurrence(edit, scope: scope, now: Date())
        guard active?.id == session.id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func skipOccurrence(_ skip: PersonalOccurrenceSkip) async throws -> AccountWorkspace {
        let session = try current(skip.session)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.skipOccurrence(skip, now: Date())
        guard active?.id == skip.session else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func completeOccurrence(session id: UUID, generation: String, task: AccountRecord) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.completeOccurrence(task, generation: generation, now: Date())
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    public func toggleCompletion(session id: UUID, generation: String, task: AccountRecord,
                                 action: PersonalTaskCompletion.Action = .toggle, zone: TimeZone = .current) async throws
        -> (workspace: AccountWorkspace, undo: PersonalTaskCompletion) {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        let change = try await session.replica.toggleCompletion(task, generation: generation, action: action, zone: zone)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await (session.view(), change)
    }

    public func undoCompletion(session id: UUID, change: PersonalTaskCompletion) async throws -> AccountWorkspace {
        let session = try current(id)
        guard !upgrading else { throw ServerError.inProgress }
        try await session.replica.undoCompletion(change)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return try await session.view()
    }

    private var connections: ConnectionStore { ConnectionStore(root: installation.root, vault: vault) }

    private func transport(_ origin: ServerOrigin) throws -> any ServerTransport {
        if let injected { return injected(origin) }
        return try origin.connection(connections.read(origin, initialize: true))
    }

    private func validateOwner(_ origin: ServerOrigin, _ id: UUID?) throws {
        guard active?.id == id, active == nil || active?.replica.profile.origin == origin else {
            throw ReplicaError.staleRequest
        }
    }

    public func connectionSettings(origin: ServerOrigin, session: UUID?) throws -> ConnectionSettings {
        try validateOwner(origin, session)
        return try connections.read(origin)
    }

    public func testConnection(_ input: ConnectionSettings, origin: ServerOrigin, session: UUID?) async throws -> Bool {
        try validateOwner(origin, session)
        // A readiness probe never shares the worker's cookies or credentials.
        let ready = try await origin.connection(input).ready()
        try Task.checkCancellation()
        try validateOwner(origin, session)
        return ready
    }

    public func applyConnection(_ input: ConnectionSettings, origin: ServerOrigin, session: UUID?) async throws {
        try validateOwner(origin, session)
        // Serialize replacement with the entire request, including refresh
        // rotation. Recheck ownership after every suspension.
        while busy {
            try await Task.sleep(for: .milliseconds(40))
            try validateOwner(origin, session)
        }
        try Task.checkCancellation()
        let settings = try input.validated(for: origin)
        let replacement = try origin.connection(settings)
        try connections.save(settings, for: origin)
        active?.http = replacement
    }

    public func checkReadiness(session id: UUID) async throws -> Bool {
        try begin()
        defer { busy = false }
        return try await current(id).http.ready()
    }

    public func claimTaskAlerts(session id: UUID, generation: String, now: Date, zone: TimeZone) async throws -> TaskAlertSweep {
        let session = try current(id)
        let claimed = try await session.replica.claimTaskAlerts(generation: generation, now: now, zone: zone)
        guard active?.id == id else { throw ReplicaError.staleRequest }
        return claimed
    }

    public func dismissTaskAlert(_ alert: PersonalTaskAlert, session id: UUID, generation: String) async throws {
        let session = try current(id)
        try await session.replica.dismissTaskAlert(alert, generation: generation)
    }

    public func signOut(session id: UUID) async throws {
        try begin()
        defer { busy = false }
        let session = try current(id)
        let refresh = session.access == nil && !session.needsLogin ? try? vault.read(session.key) : nil
        try FileManager.default.removeItem(at: installation.marker)
        active = nil
        try vault.remove(session.key)
        // Resume may only have a refresh token. Attempt revocation for up to
        // three seconds without ever writing a new credential on sign-out.
        let http = session.http
        let access = session.access
        let device = session.replica.device.uuidString.lowercased()
        let owner = session.replica.profile.account.uuidString.lowercased()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { try? await Task.sleep(for: .seconds(3)) }
            group.addTask {
                do {
                    var token = access
                    if token == nil, let refresh {
                        let body = try WireValue.object(["deviceId": .string(device), "refreshToken": .string(refresh)]).encoded()
                        let data = try await http.send("POST", path: "/v1/sessions/refresh", body: body, access: nil, expected: 200)
                        let pair = try WireValue.parse(data)
                        try Contract.load(1).validate("Session", pair)
                        guard pair["deviceId"]?.string == device, pair["account"]?["accountId"]?.string == owner else { return }
                        token = pair["accessToken"]?.string
                    }
                    if let token {
                        _ = try await http.send("DELETE", path: "/v1/sessions/current", body: nil, access: token, expected: 204)
                    }
                } catch { /* Local sign-out also works offline. */ }
            }
            await group.next()
            group.cancelAll()
        }
    }
}

extension ProfileReplica {
    func storedContract() throws -> Int64 {
        try db.rows("SELECT contract FROM profile").first?.first?.number ?? 1
    }

    func prepareForUpgrade() throws {
        guard try !hasPending() else { throw ReplicaError.staleRecord }
        try db.backup()
    }

    func hasPending() throws -> Bool {
        try !db.rows("SELECT 1 FROM outbox LIMIT 1").isEmpty
    }
}
