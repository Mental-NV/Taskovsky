import Foundation

struct SyncBatch: Sendable {
    let owner: ProfileID
    let device: UUID
    let schema: Int64
    let generation: String
    let cursor: String
    let ids: [String]
    let body: Data
    let files: Set<CopiedFile>
}

extension ProfileReplica {
    private func visibleLists(_ contract: Contract, includeViews: Bool = false) throws -> [AccountRecord] {
        let kinds = includeViews ? "('project','listGroup','viewSort')" : "('project','listGroup')"
        return try visibleRecords(contract, kinds: kinds)
    }

    private func visibleRecords(_ contract: Contract, kinds: String) throws -> [AccountRecord] {
        try db.rows("""
            SELECT image FROM confirmed c WHERE kind IN \(kinds) AND NOT EXISTS
                (SELECT 1 FROM overlays o WHERE o.kind=c.kind AND o.id=c.id)
            UNION ALL SELECT desired FROM overlays o WHERE kind IN \(kinds) AND NOT EXISTS
                (SELECT 1 FROM overlays n WHERE n.kind=o.kind AND n.id=o.id AND n.ordinal>o.ordinal)
            """).map { try record($0[0], contract) }
    }

    private func predecessor(of key: RecordKey) throws -> String? {
        try db.rows("""
            SELECT uid FROM overlays WHERE kind=? AND id=? ORDER BY ordinal DESC LIMIT 1
            """, [.text(key.kind), .text(key.id)]).first?.first?.text
    }

    func removeFolder(_ folder: AccountRecord, generation: String) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == generation, p.schema == 3 else { throw ReplicaError.staleRequest }
            let contract = try Contract.load(p.schema)
            try verifyInbox(contract)
            let rows = try visibleLists(contract, includeViews: true)
            let key = folder.key
            guard key.kind == "listGroup", key.profile == profile, key.scope == .personal,
                  let current = rows.first(where: { $0.key == key }), !current.deleted,
                  try current.payload.encoded() == folder.payload.encoded() else { throw ReplicaError.staleRecord }
            let effects = try PersonalFolderRemoval.effects(for: key.id, in: rows)
            let deletion = try Mutation(key: key, schema: p.schema, base: current.version,
                                        operation: .delete, payload: .null)
            try enqueue(deletion, base: current.version, position: p, predecessor: predecessor(of: key))
            try predict(effects, for: deletion, position: p)
        }
    }

    private func predict(_ effects: [(AccountRecord, WireValue)], for mutation: Mutation, position p: Position) throws {
        for (record, payload) in effects {
            let image = try desiredImage(key: record.key, payload: payload, version: record.version, schema: p.schema)
            try db.run("INSERT INTO local_effects(uid,kind,id,desired) VALUES(?,?,?,?)",
                       [.text(mutation.id.uuidString.lowercased()), .text(record.key.kind), .text(record.key.id), .blob(image)])
        }
    }

    func changeList(_ original: AccountRecord, generation: String, change: PersonalListChange) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == generation, p.schema == 3 else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            let state = try readSnapshot()
            let key = original.key
            guard key.profile == profile, key.scope == .personal, key.kind == "project",
                  let current = state.records[key], var fields = current.payload.object,
                  try current.payload.encoded() == original.payload.encoded() else { throw ReplicaError.staleRecord }
            let preference = try RecordKey(profile: profile, scope: .personal, kind: "preference", id: "captureDefaults")
            let defaults = state.records[preference]
            let projects = state.records.values.filter { $0.key.kind == "project" }
            let previous = PersonalListChange.destination(defaults?.payload["value"]?["projectId"]?.string,
                among: Dictionary(uniqueKeysWithValues: projects.map { ($0.key.id, $0) }), inbox: inbox)
            var effects = [(AccountRecord, WireValue)]()
            var dependency: UUID?
            switch change {
            case .makeDefault(let expected):
                guard PersonalListChange.canCapture(current), previous == expected else { throw ReplicaError.staleRecord }
                if previous == key.id { return }
                let value = PersonalListChange.captureDefaults(defaults, target: key.id)
                let mutation = try Mutation(key: preference, schema: p.schema, base: defaults?.version,
                                            operation: .put, payload: value)
                try enqueue(mutation, base: defaults?.version, position: p, predecessor: predecessor(of: preference),
                            dependency: predecessor(of: key).flatMap(UUID.init(uuidString:)))
                return
            case .layout(let layout):
                guard current.version == original.version, fields["archived"] == .bool(false),
                      fields["listType"]?.string != nil else { throw ReplicaError.staleRecord }
                guard PersonalListDraft(editing: current).allows(layout) else { throw PersonalListDraft.Issue.invalidLayout }
                fields["layout"] = .string(layout.rawValue)
            case .pin(let value):
                guard PersonalListMove.allows(current) else { throw ReplicaError.staleRecord }
                fields["pinned"] = .bool(value)
            case .archive(let value):
                guard !current.isInbox else { throw ReplicaError.staleRecord }
                fields["archived"] = .bool(value)
            case .edit(let draft):
                let catalog = PersonalListCatalog(Array(state.records.values))
                let payload = try catalog.payload(draft, editing: current)
                guard let updated = payload.object else { throw ReplicaError.staleRecord }
                fields = updated
            case .delete:
                try PersonalListChange.checkDeletion(original, in: state)
                guard previous != key.id else { throw PersonalListChange.Issue.defaultList }
                let views = try PersonalListChange.deletionEffects(for: key.id, in: state)
                let deletion = try Mutation(key: key, schema: p.schema, base: current.version,
                                            operation: .delete, payload: .null)
                try enqueue(deletion, base: current.version, position: p, predecessor: predecessor(of: key),
                            dependency: predecessor(of: preference).flatMap(UUID.init(uuidString:)))
                try predict(views, for: deletion, position: p)
                return
            }
            if fields["archived"] == .bool(true) && current.payload["archived"] == .bool(false) {
                guard key.id != previous else { throw PersonalListChange.Issue.defaultList }
                dependency = try predecessor(of: preference).flatMap(UUID.init(uuidString:))
                effects = try PersonalListChange.archiveEffects(for: key.id, in: state)
            }
            guard try WireValue.object(fields).encoded() != current.payload.encoded() else { return }
            let mutation = try Mutation(key: key, schema: p.schema, base: current.version,
                                        operation: .put, payload: .object(fields))
            try enqueue(mutation, base: current.version, position: p, predecessor: predecessor(of: key), dependency: dependency)
            try predict(effects, for: mutation, position: p)
        }
    }

    func duplicate(_ source: AccountRecord, generation: String, policy: ListCopyPolicy) throws -> RecordKey {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == generation, p.schema == 3 else { throw ReplicaError.staleRequest }
            guard source.key.profile == profile else { throw ReplicaError.staleRecord }
            try verifyInbox(Contract.load(3))
            let plan = try PersonalListCopy(source, policy: policy, snapshot: readSnapshot())
            try updateLists(plan.updates, position: p)
            try enqueueCopies(plan.creations, newProject: plan.project, position: p)
            return plan.project
        }
    }

    func duplicateTask(_ copy: PersonalTaskCopy, keep: Bool, suffix: String) throws -> RecordKey {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == copy.generation, p.schema == 3 else { throw ReplicaError.staleRequest }
            guard copy.source.key.profile == profile else { throw ReplicaError.staleRecord }
            try verifyInbox(Contract.load(3))
            let creations = try copy.creations(in: readSnapshot(), keep: keep, suffix: suffix)
            guard let root = creations.first?.key else { throw ReplicaError.staleRecord }
            try enqueueCopies(creations, newProject: nil, position: p)
            return root
        }
    }

    private func enqueueCopies(_ creations: [CopyCreation], newProject project: RecordKey?, position p: Position) throws {
        var owners = [RecordKey: UUID]()
        for item in creations {
            let key = item.key
            let previous = owners[key]
            let base: Int64? = previous == nil ? nil : 1
            let dependency: UUID?
            if key.kind == "attachment" {
                guard let id = item.payload["taskId"]?.string else { throw ReplicaError.staleRecord }
                let owner = try RecordKey(profile: profile, scope: .personal,
                                          kind: item.payload["ownerKind"]?.string ?? "task", id: id)
                guard let ownerID = owners[owner] else { throw ReplicaError.staleRecord }
                dependency = ownerID
            } else if let project {
                dependency = owners[project]
            } else if let list = item.payload["projectId"]?.string {
                let parent = item.payload["parentId"]?.string
                let target = try RecordKey(profile: profile, scope: .personal,
                                           kind: parent == nil ? "project" : "task", id: parent ?? list)
                dependency = try predecessor(of: target).flatMap(UUID.init(uuidString:))
            } else {
                throw ReplicaError.staleRecord
            }
            let mutation = try Self.submission(key, base: base, payload: item.payload, schema: 3,
                                               dependency: dependency, source: item.seriesSource, id: UUID())
            try enqueue(mutation, base: base, position: p, predecessor: previous?.uuidString.lowercased(),
                        desired: item.payload, dependency: dependency, source: item.seriesSource)
            owners[key] = mutation.id
        }
    }

    private func updateLists(_ changes: [(AccountRecord, WireValue)], position p: Position) throws {
        for (row, payload) in changes {
            let mutation = try Mutation(key: row.key, schema: p.schema, base: row.version, operation: .put, payload: payload)
            try enqueue(mutation, base: row.version, position: p, predecessor: predecessor(of: row.key))
        }
    }

    func move(_ action: PersonalListMove, generation: String) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == generation, p.schema == 3 else { throw ReplicaError.staleRequest }
            let contract = try Contract.load(p.schema)
            try verifyInbox(contract)
            let rows = try action.movesTag ? visibleRecords(contract, kinds: "('tag')") : visibleLists(contract)
            let changes = try action.changes(in: rows)
            try updateLists(changes, position: p)
        }
    }

    func createList(_ draft: PersonalListDraft, generation: String) throws -> RecordKey {
        try createListRecord(kind: "project", generation: generation) { try $0.payload(draft) }
    }

    func createFolder(_ draft: PersonalFolderDraft, generation: String) throws -> RecordKey {
        try createListRecord(kind: "listGroup", generation: generation) { try $0.payload(draft) }
    }

    // FolderDialog commits before the parent project dialog. Both allocate
    // order from the same projection, including the other pending inserts.
    private func createListRecord(kind: String, generation: String,
                                  makePayload: (PersonalListCatalog) throws -> WireValue) throws -> RecordKey {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == generation else { throw ReplicaError.staleRequest }
            guard p.schema == 3 else { throw WireError.unsupported(kind == "project" ? "list creation" : "folder creation") }
            let contract = try Contract.load(p.schema)
            try verifyInbox(contract)
            let records = try visibleLists(contract)
            let payload = try makePayload(PersonalListCatalog(records))
            let key = try RecordKey(profile: profile, scope: .personal, kind: kind, id: UUID().uuidString.lowercased())
            let mutation = try Mutation(key: key, schema: p.schema, base: nil, operation: .put, payload: payload)
            try enqueue(mutation, base: nil, position: p)
            return key
        }
    }

    func convertTasks(_ change: PersonalTaskConversion, undo: Bool = false) throws {
        try db.transaction {
            let position = try writablePosition()
            guard position.schema == 3, change.keys.allSatisfy({ $0.profile == profile && $0.scope == .personal })
            else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            for (record, payload) in try change.changes(in: readSnapshot(), undo: undo) {
                try enqueueTaskReplacement(record, payload: payload, position: position)
            }
        }
    }

    func applyBatch(_ value: PersonalBatchSelection.Edit, to selection: PersonalBatchSelection) throws {
        try commitSelection(selection) { try selection.changes(in: $0, edit: value) }
    }

    func shiftTasks(_ change: PersonalBatchShift.Change, undo: Bool) throws {
        try commitSelection(change.selection) { try change.changes(in: $0, undo: undo) }
    }

    private func commitSelection(_ selection: PersonalBatchSelection,
                                 changes: (ReplicaSnapshot) throws -> [(AccountRecord, WireValue)]) throws {
        try db.transaction {
            let position = try writablePosition()
            guard position.schema == 3, selection.keys.allSatisfy({ $0.profile == profile }) else {
                throw ReplicaError.staleRequest
            }
            try verifyInbox(Contract.load(3))
            for (record, payload) in try changes(readSnapshot()) {
                try enqueueTaskReplacement(record, payload: payload, position: position)
            }
        }
    }

    /// The tag is its own user action. A subsequent title Undo or draft
    /// cancellation must leave the new tag available to other captures.
    func saveTaskTags(_ draft: PersonalTaskTags) throws {
        try db.transaction {
            let position = try writablePosition()
            guard position.schema == 3, draft.items.allSatisfy({ $0.key.profile == profile }) else {
                throw ReplicaError.staleRequest
            }
            try verifyInbox(Contract.load(3))
            for (record, payload) in try draft.changes(in: readSnapshot()) {
                try enqueueTaskReplacement(record, payload: payload, position: position)
            }
        }
    }

    private func enqueueTaskReplacement(_ record: AccountRecord, payload: WireValue, position: Position) throws {
        let edit = try Mutation(key: record.key, schema: 3, base: record.version, operation: .put, payload: payload)
        guard let project = record.projectID else { throw ReplicaError.staleRecord }
        let list = try RecordKey(profile: profile, scope: .personal, kind: "project", id: project)
        try enqueue(edit, base: record.version, position: position, predecessor: predecessor(of: record.key),
                    dependency: predecessor(of: list).flatMap(UUID.init(uuidString:)))
    }

    func deleteTag(_ source: AccountRecord, generation: String) throws {
        try db.transaction {
            let position = try writablePosition()
            let key = source.key
            guard key.profile == profile, key.scope == .personal, source.tagName != nil,
                  position.schema == 3, generation == position.generation else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            let state = try readSnapshot()
            guard let current = state.records[key], try current.payload.encoded() == source.payload.encoded() else {
                throw ReplicaError.staleRecord
            }
            let effects = try PersonalTagMerge.effects(source: key.id, target: nil, in: state)
            let mutation = try Mutation(key: key, schema: 3, base: current.version, operation: .delete, payload: .null)
            try enqueue(mutation, base: current.version, position: position, predecessor: predecessor(of: key))
            try predict(effects, for: mutation, position: position)
        }
    }

    func mergeTag(_ draft: PersonalTagMerge) throws {
        try db.transaction {
            let position = try writablePosition()
            let key = draft.source.key
            guard key.profile == profile, position.schema == 3 else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            let state = try readSnapshot()
            let effects = try draft.effects(in: state)
            guard let source = state.records[key], let destination = draft.destination else { throw ReplicaError.staleRecord }
            let request = WireValue.object(["targetId": .string(destination.key.id)])
            let mutation = try Mutation(key: key, schema: 3, base: source.version, operation: .mergeTag, payload: request)
            let dependency = try predecessor(of: destination.key).flatMap(UUID.init(uuidString:))
            try enqueue(mutation, base: source.version, position: position, predecessor: predecessor(of: key),
                        desired: .null, dependency: dependency, tagMerge: request.encoded())
            try predict(effects, for: mutation, position: position)
        }
    }

    func localMatrix(in generation: String, migrating: Bool = false) throws -> WireValue? {
        guard let row = try db.rows("SELECT payload,migrating FROM local_matrix WHERE generation=?", [.text(generation)]).first,
              !migrating || row[1].number == 1 else { return nil }
        guard let data = row[0].data else { throw ReplicaError.incompatibleDatabase }
        let payload = try WireValue.parse(data)
        guard try Contract.load(3).acceptsPayload("matrixSettings", payload) else { throw ReplicaError.incompatibleDatabase }
        return payload
    }

    // This intent survives a missing upgrade response. A passive upgrade on a
    // different device must never publish this device's private v2 settings.
    func setMatrixUpgrade(_ enabled: Bool) throws {
        try db.transaction {
            let position = try position()
            guard position.schema == 2 else { return }
            try db.run("UPDATE local_matrix SET migrating=? WHERE generation=?",
                       [.number(enabled ? 1 : 0), .text(position.generation)])
        }
    }

    // Called only inside installation of a complete v3 snapshot. Stage one
    // ordinary create in that transaction, or retain the server's rules.
    func importLocalMatrix(from generation: String) throws {
        guard let payload = try localMatrix(in: generation, migrating: true) else { return }
        let key = try RecordKey(profile: profile, scope: .personal, kind: "matrixSettings", id: "matrix")
        let current = try readSnapshot()
        if current.records[key] == nil {
            let mutation = try Mutation(key: key, schema: 3, base: nil, operation: .put, payload: payload)
            try enqueue(mutation, base: nil, position: writablePosition())
        }
        try db.run("UPDATE local_matrix SET migrating=0 WHERE generation=?", [.text(generation)])
    }

    @discardableResult
    func createMatrixTask(_ title: String, level: Int, rules: PersonalMatrixRules,
                          clock: AccountClock, now: Date) throws -> RecordKey {
        try db.transaction {
            let p = try writablePosition()
            guard rules.key.profile == profile, p.generation == rules.generation, p.schema == rules.schema else {
                throw ReplicaError.staleRequest
            }
            try verifyInbox(Contract.load(p.schema))
            let owner = AccountWorkspace(session: rules.session, profile: profile, email: "", inbox: inbox,
                                         state: try readSnapshot(), profileDirectory: directory)
            let row = try PersonalMatrix.create(in: owner, rules: rules, level: level, title: title, clock: clock, now: now)
            let mutation = try Mutation(key: row.key, schema: p.schema, base: nil, operation: .put, payload: row.payload)
            try enqueue(mutation, base: nil, position: p, predecessor: nil)
            return row.key
        }
    }

    private func stageMatrixTransfer(_ move: PersonalMatrixTransfer, placement: PersonalMatrixRules.Placement,
                                     owner: AccountWorkspace, position: Position) throws -> UUID? {
        let changes = try move.checked(placement, in: owner)
        var last: UUID?
        for change in changes {
            let item = change.before
            // A preceding project move may have predicted this child's
            // image. Retire that effect before assigning its next base.
            let previous = try predecessor(of: item.key)
            let mutation = try Mutation(key: item.key, schema: position.schema, base: item.version,
                                        operation: .put, payload: change.after)
            let list = try change.after["projectId"]?.string.map {
                try RecordKey(profile: profile, scope: .personal, kind: "project", id: $0)
            }
            let dependency = try list.flatMap { try predecessor(of: $0) }.flatMap(UUID.init(uuidString:))
            try enqueue(mutation, base: item.version, position: position, predecessor: previous, dependency: dependency)
            try predict(change.effects, for: mutation, position: position)
            last = mutation.id
        }
        return last
    }

    func applyMatrix(_ action: PersonalMatrixRules.Action, to rules: PersonalMatrixRules) throws {
        try db.transaction {
            let position = try writablePosition()
            guard rules.key.profile == profile, position.schema == rules.schema, position.schema >= 2,
                  position.generation == rules.generation else {
                throw ReplicaError.staleRequest
            }
            try verifyInbox(Contract.load(position.schema))
            let snapshot = try readSnapshot()
            let owner = AccountWorkspace(session: rules.session, profile: profile, email: "", inbox: inbox,
                                         state: snapshot, profileDirectory: directory)
            guard owner.matrixVisible else { throw ReplicaError.staleRecord }
            let current = snapshot.records[rules.key]
            let before = position.schema == 2 ? try localMatrix(in: position.generation) : current?.payload
            guard try before?.encoded() == rules.original?.encoded(), before != .null else {
                throw ReplicaError.staleRecord
            }
            let payload = try rules.applying(action)
            var dependency: UUID?
            if case let .move(placement) = action {
                try placement.validate(in: snapshot)
                if let transfer = placement.transfer {
                    var live = owner
                    live.supportsMatrixFilters = rules.filtersEnabled
                    live.supportsMatrixPresentation = rules.presentationEnabled
                    dependency = try stageMatrixTransfer(transfer, placement: placement, owner: live, position: position)
                    if !transfer.ranks { return }
                }
            }
            if position.schema == 2 {
                guard try payload.encoded() != before?.encoded() else { return }
                guard try Contract.load(3).acceptsPayload("matrixSettings", payload) else { throw ReplicaError.staleRecord }
                try db.run("INSERT OR REPLACE INTO local_matrix(singleton,generation,payload) VALUES(1,?,?)",
                           [.text(position.generation), .blob(try payload.encoded())])
                return
            }
            if case .arrange = action, rules.presentationEnabled, payload == rules.value { return }
            if try payload.encoded() == before?.encoded() { return }
            try rules.checkReferences(payload, in: snapshot)
            let mutation = try Mutation(key: rules.key, schema: 3, base: current?.version, operation: .put, payload: payload)
            try enqueue(mutation, base: current?.version, position: position, predecessor: predecessor(of: rules.key),
                        dependency: dependency)
        }
    }

    func deleteFilter(_ removal: PersonalFilterRemoval) throws {
        try db.transaction {
            let position = try writablePosition()
            let key = removal.item.key
            guard key.profile == profile, position.schema == 3, position.generation == removal.generation else {
                throw ReplicaError.staleRequest
            }
            try verifyInbox(Contract.load(3))
            let state = try readSnapshot()
            guard let current = removal.current(in: state) else { throw ReplicaError.staleRecord }
            let mutation = try Mutation(key: key, schema: 3, base: current.version, operation: .delete, payload: .null)
            try enqueue(mutation, base: current.version, position: position, predecessor: predecessor(of: key))
            // Sync.AffectedImages retires the matching viewSort in this same
            // change group. It must never travel as a second client write.
            let order = try RecordKey(profile: profile, scope: .personal, kind: "viewSort", id: digest("filter/" + key.id))
            if let sort = state.records[order], !sort.deleted, sort.payload["view"] == .string("filter"),
               sort.payload["targetId"] == .string(key.id) {
                try predict([(sort, .null)], for: mutation, position: position)
            }
        }
    }

    @discardableResult
    func saveFilter(_ draft: PersonalFilterDraft) throws -> Bool {
        try db.transaction {
            let position = try writablePosition()
            let key = draft.key
            guard key.profile == profile, position.schema == 3, position.generation == draft.generation else {
                throw ReplicaError.staleRequest
            }
            try verifyInbox(Contract.load(3))
            var state = try readSnapshot()
            let base = try db.rows("SELECT version FROM confirmed WHERE kind='savedFilter' AND id=?",
                                   [.text(key.id)]).first?.first?.number
            let pending = try predecessor(of: key)
            if let original = draft.original {
                let visible = state.records[key]?.payload ?? .null
                if try visible.encoded() != original.payload.encoded() {
                    let edit = try Mutation(key: key, schema: 3, base: base, operation: .put, payload: draft.proposedPayload())
                    try enqueue(edit, base: base, position: position, predecessor: pending)
                    try park(id: edit.id.uuidString.lowercased(), reason: "editor_base_changed",
                             receipt: .object(["expected": original.payload, "current": visible]))
                    return false
                }
            }
            if draft.rule.usesTeam { state.sharedReviews = try sharedReviews() }
            let payload = try draft.change(in: state)
            let mutation = try Mutation(key: key, schema: 3, base: base, operation: .put, payload: payload)
            try enqueue(mutation, base: base, position: position, predecessor: pending)
            return true
        }
    }

    func saveTag(_ draft: PersonalTag) throws {
        try db.transaction {
            let position = try writablePosition()
            guard draft.key.profile == profile, position.schema == 3 else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            guard let payload = try draft.change(in: readSnapshot()) else { return }
            let base = draft.original?.version
            let mutation = try Mutation(key: draft.key, schema: 3, base: base, operation: .put, payload: payload)
            let dependency = try draft.parent.flatMap { id in
                let key = try RecordKey(profile: profile, scope: .personal, kind: "tag", id: id)
                return try predecessor(of: key).flatMap(UUID.init(uuidString:))
            }
            try enqueue(mutation, base: base, position: position, predecessor: predecessor(of: draft.key), dependency: dependency)
        }
    }

    func createCaptureTag(name: String, generation: String) throws -> CaptureReference {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == generation, p.schema == 3 else { throw ReplicaError.staleRequest }
            guard CaptureReference.validNewTag(name) else { throw CaptureIssue.invalidTag }
            let contract = try Contract.load(p.schema)
            try verifyInbox(contract)
            let tags = try visibleRecords(contract, kinds: "('tag')").filter { !$0.deleted }
            if let match = tags.first(where: { $0.payload["name"]?.string?.caseInsensitiveCompare(name) == .orderedSame }),
               let ref = CaptureReference(match, generation: generation, russian: false) { return ref }
            let last = tags.compactMap { $0.rank }.max() ?? -1
            let payload = WireValue.object(["name": .string(name), "color": .null, "parentTagId": .null,
                                            "sortOrder": .string(String(last == .max ? last : last + 1))])
            let key = try RecordKey(profile: profile, scope: .personal, kind: "tag", id: UUID().uuidString.lowercased())
            let mutation = try Mutation(key: key, schema: p.schema, base: nil, operation: .put, payload: payload)
            try enqueue(mutation, base: nil, position: p)
            let image = try desiredImage(key: key, payload: payload, version: 1, schema: p.schema)
            guard let ref = try CaptureReference(record(.blob(image), contract), generation: generation, russian: false)
            else { throw CaptureIssue.invalidTag }
            return ref
        }
    }

    private func captureDestination(_ references: [CaptureReference], generation: String,
                                    contract: Contract) throws -> AccountRecord? {
        let lists = references.filter { !$0.isTag }
        guard let list = lists.first else { return nil }
        guard lists.count == 1, list.generation == generation, list.key.profile == profile,
              let record = try visibleLists(contract).first(where: { $0.key == list.key }),
              record.payload["archived"] == .bool(false) else { throw CaptureIssue.unavailableList }
        return record
    }

    func setCalendarPreference(_ choice: AccountCalendarPreference, in owner: AccountWorkspace) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.schema == 3, owner.profile == profile, p.generation == owner.state.generation,
                  !owner.state.paused else { throw ReplicaError.staleRequest }
            let value = try choice.value(allDays: owner.supportsAllWeekStarts, additional: owner.supportsAlternateCalendar)
            let key = try RecordKey(profile: profile, scope: .personal, kind: "preference", id: choice.key)
            let state = try readSnapshot()
            guard try state.records[key]?.payload.encoded() == owner.preferencePayload(choice.key)?.encoded() else {
                throw ReplicaError.staleRecord
            }
            if state.records[key]?.payload["value"] == value { return }
            let payload = WireValue.object(["key": .string(choice.key), "value": value])
            let base = state.records[key]?.version
            let mutation = try Mutation(key: key, schema: p.schema, base: base, operation: .put, payload: payload)
            try enqueue(mutation, base: base, position: p, predecessor: predecessor(of: key))
        }
    }

    func saveCaptureDefaults(_ draft: CaptureDefaults) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.schema == 3, p.generation == draft.generation, profile == draft.profile,
                  inbox == draft.inbox else { throw ReplicaError.staleRequest }
            let state = try readSnapshot()
            func key(_ kind: String, _ id: String) throws -> RecordKey {
                try RecordKey(profile: profile, scope: .personal, kind: kind, id: id)
            }
            let preference = try key("preference", "captureDefaults")
            let priority = try key("preference", "defaultPriority")
            guard try state.records[preference]?.payload.encoded() == draft.original?.encoded(),
                  try state.records[priority]?.payload.encoded() == draft.originalPriority?.encoded()
            else { throw CaptureDefaults.Issue.stale }
            let destination = try key("project", draft.destination)
            guard let project = state.records[destination], PersonalListChange.canCapture(project) else {
                throw CaptureIssue.unavailableList
            }
            guard draft.tags.count <= 64 else { throw CaptureIssue.tooManyTags }
            guard Set(draft.tags).count == draft.tags.count else { throw CaptureIssue.invalidTag }
            for tag in draft.tags {
                guard try state.records[key("tag", tag)]?.deleted == false else { throw CaptureIssue.deletedTag }
            }
            func write(_ key: RecordKey, _ value: WireValue, dependsOn dependency: UUID? = nil) throws {
                let base = state.records[key]?.version
                let mutation = try Mutation(key: key, schema: p.schema, base: base, operation: .put, payload: value)
                try enqueue(mutation, base: base, position: p, predecessor: predecessor(of: key), dependency: dependency)
            }
            let payload = try draft.payload()
            if try payload.encoded() != draft.original?.encoded() {
                try write(preference, payload, dependsOn: predecessor(of: destination).flatMap(UUID.init(uuidString:)))
            }
            if draft.priority.rawValue != (draft.originalPriority?["value"]?.integer ?? 0) {
                try write(priority, .object(["key": .string("defaultPriority"), "value": .integer(draft.priority.rawValue)]))
            }
        }
    }

    private func captureTags(_ references: [CaptureReference], generation: String, contract: Contract,
                             defaults: WireValue?, excluding: Set<RecordKey>) throws -> WireValue {
        let explicit = references.filter { $0.isTag }
        let inherited = defaults?["tagIds"]?.array ?? []
        guard !explicit.isEmpty || !inherited.isEmpty else { return .array([]) }
        let live = try Set(visibleRecords(contract, kinds: "('tag')").filter { !$0.deleted }.map { $0.key.id })
        let removed = Set(excluding.filter { $0.profile == profile && $0.scope == .personal && $0.kind == "tag" }.map { $0.id })
        var tags = inherited.filter { $0.string.map { live.contains($0) && !removed.contains($0) } == true }
        for ref in explicit {
            guard ref.generation == generation, ref.key.profile == profile, live.contains(ref.key.id)
            else { throw CaptureIssue.deletedTag }
            if !tags.contains(.string(ref.key.id)) { tags.append(.string(ref.key.id)) }
        }
        guard tags.count <= 64 else { throw CaptureIssue.tooManyTags }
        return .array(tags)
    }

    /// Inbox capture. Read defaults and ranks in the same
    /// transaction as the put so a pull cannot invalidate the chosen edge.
    enum Placement { case top, bottom }

    func insertRelativeTask(_ insert: PersonalRelativeTask, title: String) throws -> RecordKey {
        try db.transaction {
            let p = try writablePosition()
            guard p.schema == 3, insert.anchor.key.profile == profile else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(p.schema))
            let plan = try insert.plan(title, in: readSnapshot())
            // Queue in rank order. Each re-spaced peer keeps its own predecessor.
            // A rejected anchor or rank edit must also park the new task.
            let dependency = try enqueueRankEdits(plan.edits, after: insert.anchor.key, position: p)
            let key = try RecordKey(profile: profile, scope: .personal, kind: "task", id: UUID().uuidString.lowercased())
            let mutation = try Mutation(key: key, schema: p.schema, base: nil, operation: .put, payload: plan.fields)
            try enqueue(mutation, base: nil, position: p, dependency: dependency)
            return key
        }
    }

    func createInboxTask(title: String, content: String = "", priority: CapturePriority? = nil,
                         day: AccountDay? = nil, moment: CaptureMoment = CaptureMoment(),
                         references: [CaptureReference] = [], placement: Placement? = nil,
                         ignoresDefaultDay: Bool = false, excludedTags: Set<RecordKey> = [], contextTag: CaptureReference? = nil, alarm: Bool? = nil,
                         board: PersonalBoard.Target? = nil, section: PersonalListSection.Capture? = nil,
                         repetition: PersonalTaskRepeat? = nil) throws -> RecordKey {
        try db.transaction {
            let p = try writablePosition()
            let contract = try Contract.load(p.schema)
            try verifyInbox(contract)
            var targets = references
            if let board {
                guard p.schema == 3, board.project.generation == p.generation,
                      board.project.key.profile == profile else { throw ReplicaError.staleRequest }
                if !targets.contains(where: { !$0.isTag }) { targets.append(board.project) }
            }
            if let section {
                guard board == nil, p.schema == 3, section.project.key.profile == profile,
                      section.project.generation == p.generation else { throw ReplicaError.staleRequest }
                if !targets.contains(where: { !$0.isTag }) { targets.append(section.project) }
            }
            let destination = try captureDestination(targets, generation: p.generation, contract: contract)
            let project = destination?.key.id ?? inbox
            // An explicit list token can redirect capture away from the heading.
            let column = section?.project.key.id == project ? section?.column : nil
            let note = destination?.payload["listType"] == .string("note")
            if repetition != nil && (p.schema != 3 || note || board != nil) { throw PersonalTaskRepeat.Issue.unsupported }
            let key = try RecordKey(profile: profile, scope: .personal, kind: repetition == nil ? "task" : "series",
                                    id: UUID().uuidString.lowercased())
            var fields: [String: WireValue] = [
                "projectId": .string(project), "title": .string(title), "content": .string(content),
                "priority": .integer(priority?.rawValue ?? 0), "status": .string("open"), "lifecycle": .string("active"),
                "sortOrder": .string("0"), "completedAt": .null, "schedule": .null,
                "checklist": .array([]), "reminders": .array([])
            ]
            let defaults = p.schema == 3 ? try preference("captureDefaults", contract: contract) : nil
            let fallback = repetition != nil ? moment.today : (ignoresDefaultDay ? nil : CaptureDefaults.day(defaults, today: moment.today))
            if let day = day ?? fallback {
                let schedule = try moment.schedule(day, defaults: defaults)
                fields["schedule"] = schedule.value
                fields["reminders"] = schedule.reminders
                if let alarm {
                    fields["reminders"] = .array(alarm ? [.object(["id": .string(UUID().uuidString.lowercased()),
                        "anchor": .string("start"), "offsetMinutes": .integer(0)])] : [])
                }
            } else if alarm == true { throw CaptureIssue.missingDate }
            if p.schema < 2 && references.contains(where: { $0.isTag }) { throw CaptureIssue.deletedTag }
            if p.schema >= 2 {
                if priority == nil, let priority = try preference("defaultPriority", contract: contract) {
                    fields["priority"] = priority
                }
                fields["columnId"] = .null
                fields["parentId"] = .null
                // In a tag view the context replaces the inherited tag set,
                // even when the user explicitly deselects that one tag.
                var tags = references
                if let contextTag {
                    guard contextTag.isTag else { throw CaptureIssue.invalidTag }
                    if !excludedTags.contains(contextTag.key) { tags.insert(contextTag, at: 0) }
                }
                fields["tagIds"] = try captureTags(tags, generation: p.generation, contract: contract,
                                                   defaults: contextTag == nil ? defaults : nil, excluding: excludedTags)
                fields["siblingOrder"] = .string("0")
                fields["cardOrder"] = .string("0")
            }
            if p.schema == 3 {
                fields["itemType"] = .string(note ? "note" : "task")
                if note {
                    fields["priority"] = .integer(0)
                    if var schedule = fields["schedule"]?.object {
                        schedule["due"] = .null
                        fields["schedule"] = .object(schedule)
                    }
                }
                fields["pinned"] = .bool(false)
                fields["progress"] = .integer(0)
                if let column {
                    let available = try visibleRecords(contract, kinds: "('column')")
                    guard available.contains(where: { $0.key == column && $0.projectID == project && !$0.deleted }) else {
                        throw CaptureIssue.missingSection
                    }
                    fields["columnId"] = .string(column.id)
                }
                var columns: PersonalBoard.Columns?
                if let board, board.project.key == destination?.key {
                    let sections = PersonalBoard.Columns(try visibleRecords(contract, kinds: "('column')"), project: project)
                    guard destination?.payload["layout"] == .string("board"),
                          board.column == nil ? sections.ordered.isEmpty : sections.ordered.contains(where: { $0.key == board.column })
                    else { throw ReplicaError.staleRecord }
                    if let id = board.column?.id { fields["columnId"] = .string(id) }
                    columns = sections
                }
                if placement != nil || columns != nil {
                    let bottom = placement != nil && (defaults?["placement"]?.string == "bottom" || placement == .bottom)
                    try place(&fields, bottom: bottom, siblings: placement != nil, columns: columns, position: p, contract: contract)
                }
            }
            let payload = try repetition?.create(.object(fields)) ?? .object(fields)
            let mutation = try Mutation(key: key, schema: p.schema, base: nil, operation: .put, payload: payload)
            let dependency = try (column.flatMap { try predecessor(of: $0) } ??
                destination.flatMap { try predecessor(of: $0.key) }).flatMap(UUID.init(uuidString:))
            try enqueue(mutation, base: nil, position: p, dependency: dependency)
            return key
        }
    }

    private func preference(_ name: String, contract: Contract) throws -> WireValue? {
        let rows = try db.rows("""
            SELECT desired FROM outbox WHERE ordinal=(
                SELECT MAX(ordinal) FROM outbox WHERE kind='preference' AND id=?)
            UNION ALL SELECT image FROM confirmed WHERE kind='preference' AND id=? LIMIT 1
            """, [.text(name), .text(name)])
        guard let image = rows.first?.first else { return nil }
        return try record(image, contract).payload["value"]
    }

    private func place(_ fields: inout [String: WireValue], bottom: Bool, siblings: Bool,
                       columns: PersonalBoard.Columns?, position: Position, contract: Contract) throws {
        let rows = try visibleRecords(contract, kinds: "('task','series')")
        let active = (rows.filter { $0.key.kind == "task" } + rows.compactMap { PersonalTaskRepeat.head(of: $0) }).filter {
            !$0.deleted && $0.projectID == fields["projectId"]?.string && $0.payload["lifecycle"] == .string("active")
        }
        let stored = active.filter { $0.payload["columnId"] == fields["columnId"] }
        var ranks = CaptureRanks()
        if siblings {
            let roots = stored.filter { $0.payload["parentId"] == .null }
            fields["siblingOrder"] = try ranks.reserve(roots, field: "siblingOrder", bottom: bottom)
            fields["sortOrder"] = fields["siblingOrder"]
        }
        let peers = columns.map { sections in
            active.filter { sections.displayed($0) == fields["columnId"]?.string }
        } ?? stored
        fields["cardOrder"] = try ranks.reserve(peers, field: "cardOrder", bottom: bottom)
        guard !ranks.changes.isEmpty else { return }
        // Recurring heads need ReviseOccurrence rather than a plain task put.
        let linked = Set(try visibleRecords(contract, kinds: "('series')").compactMap { $0.payload["linkedTaskId"]?.string })
        for item in active {
            guard let edits = ranks.changes[item.key] else { continue }
            guard item.occurrence == nil, !linked.contains(item.key.id), var payload = item.payload.object else { throw ReplicaError.staleRecord }
            payload.merge(edits) { _, rank in rank }
            let mutation = try Mutation(key: item.key, schema: position.schema, base: item.version,
                                        operation: .put, payload: .object(payload))
            try enqueue(mutation, base: item.version, position: position, predecessor: predecessor(of: item.key))
        }
    }

    /// A visible editor may outlive the image it opened. Keep its proposed
    /// replacement for inspection, without applying it to the newer task.
    func saveTaskTitle(_ original: AccountRecord, generation: String, title: String) throws {
        try retitle(original, generation: generation, title: title, parkChanged: true)
    }

    func retitle(_ original: AccountRecord, generation: String, title: String, parkChanged: Bool = false) throws {
        var edit = PersonalTaskText(original)
        edit.title = title
        try saveTaskText(original, generation: generation, text: edit, parkChanged: parkChanged)
    }

    func saveTaskText(_ original: AccountRecord, generation: String, text: PersonalTaskText, parkChanged: Bool = true) throws {
        let proposed = try text.mutation(for: original)
        try replaceTask(original, generation: generation, expected: original.payload,
                        proposed: proposed.payload, parkChanged: parkChanged)
    }

    func changeLifecycle(_ command: PersonalTaskLifecycle) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == command.generation, p.schema == 3, command.task.key.profile == profile else {
                throw ReplicaError.staleRequest
            }
            try verifyInbox(Contract.load(3))
            let plan = try command.plan(in: readSnapshot())
            let row = plan.current
            let request = plan.restoreRequest
            let operation: Mutation.Operation = request != nil ? .restoreRepeatingTask : plan.payload == .null ? .delete : .put
            let mutation = try Mutation(key: row.key, schema: p.schema, base: row.version,
                                        operation: operation, payload: request ?? plan.payload)
            let dependency = try plan.destination.flatMap { try predecessor(of: $0) }.flatMap(UUID.init(uuidString:))
            try enqueue(mutation, base: row.version, position: p, predecessor: predecessor(of: row.key),
                        desired: plan.payload, dependency: dependency, repeatCommand: request?.encoded())
            try predict(plan.effects, for: mutation, position: p)
        }
    }

    func moveTask(_ move: PersonalTaskMove, generation: String) throws -> Bool {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == generation, p.schema == 3 else { throw ReplicaError.staleRequest }
            guard move.original.key.profile == profile else { throw ReplicaError.staleRecord }
            try verifyInbox(Contract.load(3))
            guard let plan = try move.plan(in: readSnapshot()) else { return false }
            func write(_ change: (AccountRecord, WireValue), after dependency: UUID?) throws -> Mutation {
                let (task, value) = change
                let mutation = try Mutation(key: task.key, schema: 3, base: task.version, operation: .put, payload: value)
                try enqueue(mutation, base: task.version, position: p, predecessor: predecessor(of: task.key),
                            dependency: dependency)
                return mutation
            }
            let root = try write(plan.root, after: predecessor(of: plan.owner).flatMap(UUID.init(uuidString:)))
            try predict(plan.effects, for: root, position: p)
            for child in plan.edits { _ = try write(child, after: root.id) }
            return true
        }
    }

    func saveViewOrder(_ draft: PersonalViewOrderDraft) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.schema == 3, draft.key.profile == profile else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            var state = try readSnapshot()
            var dependency: UUID?
            if case .project(let project) = draft.scope {
                dependency = try predecessor(of: project).flatMap(UUID.init(uuidString:))
            }
            if draft.scope == .smart(.tasks(.assigned)) { state.sharedReviews = try sharedReviews() }
            guard let fields = try draft.change(in: state) else { return }
            let base = draft.original?.version
            let edit = try Mutation(key: draft.key, schema: 3, base: base, operation: .put, payload: fields)
            try enqueue(edit, base: base, position: p, predecessor: predecessor(of: draft.key), dependency: dependency)
        }
    }

    func removeSection(_ draft: PersonalSectionRemoval) throws {
        try db.transaction {
            let p = try writablePosition()
            let key = draft.column.key
            guard p.schema == 3, key.profile == profile else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            let state = try readSnapshot()
            let plan = try draft.plan(in: state)
            guard let current = state.records[key] else { throw ReplicaError.staleRecord }
            let mutation = try Mutation(key: key, schema: 3, base: current.version, operation: .removeSection, payload: plan.request)
            let dependency = try plan.destination.flatMap { try predecessor(of: $0) }.flatMap(UUID.init(uuidString:))
            try enqueue(mutation, base: current.version, position: p, predecessor: predecessor(of: key),
                        desired: .null, dependency: dependency, sectionAction: plan.request.encoded())
            try predict(plan.effects, for: mutation, position: p)
        }
    }

    func moveSection(_ draft: PersonalSectionTransfer, to target: RecordKey) throws {
        try db.transaction {
            let p = try writablePosition()
            let key = draft.column.key
            guard p.schema == 3, key.profile == profile else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            let state = try readSnapshot()
            let plan = try draft.plan(target, in: state)
            guard let current = state.records[key] else { throw ReplicaError.staleRecord }
            let mutation = try Mutation(key: key, schema: 3, base: current.version, operation: .moveSection, payload: plan.request)
            let dependency = try predecessor(of: target).flatMap(UUID.init(uuidString:))
            try enqueue(mutation, base: current.version, position: p, predecessor: predecessor(of: key),
                        desired: plan.image, dependency: dependency, sectionAction: plan.request.encoded())
            try predict(plan.effects, for: mutation, position: p)
        }
    }

    func saveSection(_ draft: PersonalListSection) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.schema == 3, draft.key.profile == profile else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            guard let plan = try draft.plan(in: readSnapshot()) else { return }
            let dependency = try enqueueRankEdits(plan.edits, after: draft.order.project.key, position: p)
            let mutation = try Mutation(key: draft.key, schema: 3, base: plan.base, operation: .put, payload: plan.payload)
            try enqueue(mutation, base: plan.base, position: p, predecessor: predecessor(of: draft.key), dependency: dependency)
        }
    }

    func changeOrder(_ order: PersonalListOrder, to choice: PersonalListOrder.Choice) throws {
        guard var draft = PersonalViewOrderDraft(order, rows: []) else { throw ReplicaError.staleRecord }
        draft.choose(choice)
        try saveViewOrder(draft)
    }

    func linkParent(_ link: PersonalParentLink, to target: RecordKey?, flatten: Bool) throws -> Bool {
        try db.transaction {
            let p = try writablePosition()
            guard p.schema == 3, link.root.key.profile == profile else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            let plan = try link.plan(target, flatten: flatten, in: readSnapshot())
            _ = try enqueueRankEdits(plan.edits, after: plan.parent, position: p) { change in
                if change.key == link.root.key { try self.predict(plan.effects, for: change, position: p) }
            }
            return !plan.edits.isEmpty
        }
    }

    private func enqueueRankEdits(_ edits: [(AccountRecord, WireValue)], after owner: RecordKey?, position p: Position,
                                  onWrite: (Mutation) throws -> Void = { _ in })
        throws -> UUID? {
        var dependency = try owner.flatMap { try predecessor(of: $0) }.flatMap(UUID.init(uuidString:))
        for (peer, fields) in edits {
            let edit = try Mutation(key: peer.key, schema: p.schema, base: peer.version, operation: .put, payload: fields)
            let prior = try predecessor(of: peer.key)
            try enqueue(edit, base: peer.version, position: p, predecessor: prior,
                        dependency: dependency?.uuidString.lowercased() == prior ? nil : dependency)
            try onWrite(edit)
            dependency = edit.id
        }
        return dependency
    }

    func moveBoardCard(_ move: PersonalBoardMove) throws -> Bool {
        try db.transaction {
            let p = try writablePosition()
            guard move.card.key.profile == profile, p.schema == 3, p.generation == move.target.project.generation
            else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            let edits = try move.plan(in: readSnapshot())
            _ = try enqueueRankEdits(edits, after: move.target.column ?? move.target.project.key, position: p)
            return !edits.isEmpty
        }
    }

    func moveBranch(_ branch: PersonalTaskBranch, to point: PersonalTaskBranch.Position) throws -> Bool {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == branch.generation, p.schema == 3, branch.root.key.profile == profile else {
                throw ReplicaError.staleRequest
            }
            try verifyInbox(Contract.load(3))
            let edits = try branch.plan(point, in: readSnapshot())
            let parent = try point.parent.map { try RecordKey(profile: profile, scope: .personal, kind: "task", id: $0) }
            _ = try enqueueRankEdits(edits, after: parent, position: p)
            return !edits.isEmpty
        }
    }

    func transferToChecklist(_ change: PersonalChecklistTransfer) throws {
        try db.transaction {
            let p = try writablePosition()
            let key = change.destination.key
            guard key.profile == profile, p.schema == 3 else { throw ReplicaError.staleRecord }
            try verifyInbox(Contract.load(3))
            let state = try readSnapshot()
            guard let task = state.records[key] else { throw ReplicaError.staleRecord }
            let plan = try change.plan(in: state)
            let command = try Mutation(key: key, schema: 3, base: task.version,
                                       operation: .moveTaskBranchToChecklist, payload: plan.request)
            try enqueue(command, base: task.version, position: p, predecessor: predecessor(of: key),
                        desired: plan.destination, checklistMove: plan.request.encoded())
            try predict(plan.effects, for: command, position: p)
        }
    }

    func convertChecklist(_ change: PersonalChecklistConversion, clearDates: Bool = false) throws {
        guard !change.clearsDates || clearDates else { throw PersonalChecklistConversion.Issue.dateConfirmation }
        try replaceTask(change.task, generation: change.generation, expected: change.task.payload, proposed: change.after)
    }

    func startTaskRepeat(_ task: AccountRecord, generation: String, date: PersonalTaskDate,
                         rule: PersonalTaskRepeat) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.schema == 3, generation == p.generation, task.key.profile == profile else {
                throw ReplicaError.staleRequest
            }
            let contract = try Contract.load(3)
            try verifyInbox(contract)
            let state = try readSnapshot()
            guard task.key.kind == "task", task.key.scope == .personal, task.occurrence == nil,
                  let current = state.records[task.key], try current.payload.encoded() == task.payload.encoded(),
                  let project = current.projectID, state.records[try RecordKey(profile: profile, scope: .personal,
                      kind: "project", id: project)]?.payload["archived"] == .bool(false),
                  !state.records.values.contains(where: {
                      $0.key.kind == "series" && $0.payload["linkedTaskId"]?.string == task.key.id
                  }) else { throw ReplicaError.staleRecord }
            let proposed = try PersonalTaskChange.date(date).applying(to: current)
            guard var fields = try rule.create(proposed).object, let template = fields["template"] else {
                throw PersonalTaskRepeat.Issue.unsupported
            }
            let id = UUID().uuidString.lowercased()
            fields["linkedTaskId"] = .string(task.key.id)
            let series = WireValue.object(fields)
            let request = WireValue.object(["seriesId": .string(id), "series": series])
            let command = try Mutation(key: task.key, schema: 3, base: current.version,
                                       operation: .startTaskRepeat, payload: request)
            let linked = try AccountRecord(image: .object([
                "kind": .string("series"), "entityId": .string(id), "schemaVersion": .integer(3),
                "version": .string("1"), "deleted": .bool(false), "payload": series
            ]), profile: profile, contract: contract)
            try enqueue(command, base: current.version, position: p, predecessor: predecessor(of: current.key),
                        desired: template, repeatCommand: request.encoded())
            try predict([(linked, series)], for: command, position: p)
        }
    }

    func editOccurrence(_ edit: PersonalOccurrenceEdit, scope: PersonalOccurrenceEdit.Scope, now: Date) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.schema == 3, edit.target.generation == p.generation, edit.target.series.profile == profile
            else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            let plan = try edit.plan(in: readSnapshot(), scope: scope, now: now)
            let command = try Mutation(key: plan.series.key, schema: 3, base: plan.series.version,
                                       operation: .editOccurrence, payload: plan.body)
            try enqueue(command, base: plan.series.version, position: p, predecessor: predecessor(of: plan.series.key),
                        desired: plan.next, repeatCommand: plan.body.encoded())
            try predict(plan.effects, for: command, position: p)
        }
    }

    func skipOccurrence(_ skip: PersonalOccurrenceSkip, now: Date) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.generation == skip.generation, p.schema == 3, skip.series.profile == profile else {
                throw ReplicaError.staleRequest
            }
            try verifyInbox(Contract.load(3))
            let plan = try skip.plan(in: readSnapshot(), resolvedAt: now)
            let body = WireValue.object([
                "occurrenceKey": .string(String(skip.index)),
                "skippedAt": .string(try PersonalTaskReminder.stamp(now))
            ])
            let command = try Mutation(key: skip.series, schema: 3, base: plan.series.version,
                                       operation: .skipOccurrence, payload: body)
            try enqueue(command, base: plan.series.version, position: p, predecessor: predecessor(of: skip.series),
                        desired: plan.next, repeatCommand: body.encoded())
            try predict(plan.effects, for: command, position: p)
        }
    }

    func completeOccurrence(_ task: AccountRecord, generation: String, now: Date) throws {
        try db.transaction {
            let p = try writablePosition()
            guard p.schema == 3, generation == p.generation, task.key.profile == profile,
                  let occurrence = task.occurrence else { throw ReplicaError.staleRequest }
            try verifyInbox(Contract.load(3))
            let state = try readSnapshot()
            let linked = state.records[task.key]
            guard task.payload["lifecycle"] == .string("active"), task.payload["status"] == .string("open"),
                  let list = task.projectID, state.records[try RecordKey(profile: profile, scope: .personal,
                      kind: "project", id: list)]?.payload["archived"] == .bool(false),
                  let series = state.records[occurrence.series], try series.payload.encoded() == occurrence.original.encoded(),
                  let current = PersonalTaskRepeat.head(of: series, linked: linked), current.key == task.key,
                  current.occurrence == occurrence,
                  try current.payload.encoded() == task.payload.encoded(), var history = current.payload.object else { throw ReplicaError.staleRecord }
            let stamp = try WireValue.string(PersonalTaskReminder.stamp(now))
            history["completedAt"] = stamp
            history["status"] = .string("completed")
            let next = try PersonalTaskRepeat.advance(series.payload, resolvedAt: now)
            let body = WireValue.object(["occurrenceKey": .string(String(occurrence.index)), "completedAt": stamp])
            let command = try Mutation(key: series.key, schema: 3, base: series.version,
                                       operation: .completeOccurrence, payload: body)
            try enqueue(command, base: series.version, position: p, predecessor: predecessor(of: series.key),
                        desired: next, repeatCommand: body.encoded())
            let completed = WireValue.object(history)
            var effects = [(AccountRecord, WireValue)]()
            if let linked {
                if next["finished"] == .bool(true) {
                    effects.append((linked, completed))
                } else {
                    guard var template = next["template"]?.object, let future = next["nextIndex"]?.integer,
                          let schedule = PersonalTaskRepeat.schedule(next, index: Int(future)) else {
                        throw ReplicaError.staleRecord
                    }
                    template["schedule"] = schedule
                    effects.append((linked, .object(template)))
                }
            }
            if linked == nil || next["finished"] != .bool(true) {
                let item = try PersonalTaskRepeat.occurrenceTask(series.key, occurrence.index, payload: completed)
                guard state.records[item.key] == nil else { throw ReplicaError.staleRecord }
                effects.append((item, completed))
            }
            try predict(effects, for: command, position: p)
        }
    }

    func recordHabit(_ selection: PersonalHabitDay, action: PersonalHabitDay.Action, now: Date) throws {
        try db.transaction {
            let p = try writablePosition()
            let key = selection.key
            guard p.generation == selection.generation, p.schema == 3, key.profile == profile,
                  key.scope == .personal, key.kind == "checkIn" else { throw ReplicaError.staleRequest }
            let records = try readSnapshot().records
            let payload = try selection.payload(action, records: records, now: now)
            if let original = records[key], try original.payload.encoded() == payload.encoded() { return }
            let base = try db.rows("SELECT version FROM confirmed WHERE kind='checkIn' AND id=?", [.text(key.id)])
                .first?.first?.number
            let edit = try Mutation(key: key, schema: p.schema, base: base, operation: .put, payload: payload)
            try enqueue(edit, base: base, position: p, predecessor: predecessor(of: key))
        }
    }

    func saveCalendarEvent(_ change: PersonalCalendarEvent) throws {
        try db.transaction {
            let p = try writablePosition()
            let key = change.key
            guard p.generation == change.generation, p.schema == 3, key.profile == profile,
                  key.kind == "event", key.scope == .personal else { throw ReplicaError.staleRecord }
            let proposed = try change.payload()
            let pending = try db.rows("""
                SELECT desired,uid FROM overlays WHERE kind='event' AND id=? ORDER BY ordinal DESC LIMIT 1
                """, [.text(key.id)]).first
            let confirmed = try db.rows("SELECT image,version FROM confirmed WHERE kind='event' AND id=?", [.text(key.id)]).first
            if let original = change.original {
                guard let image = pending?.first ?? confirmed?.first else { throw ReplicaError.staleRecord }
                let current = try record(image, Contract.load(p.schema))
                let visible = try current.payload.encoded()
                guard current.key == original.key, current.schema == 3, !current.deleted,
                      current.payload["details"]?["course"]?.object == nil,
                      try visible == (original.eventSource ?? original.payload).encoded() else { throw ReplicaError.staleRecord }
                if try visible == proposed.encoded() { return }
            } else if pending != nil || confirmed != nil {
                throw ReplicaError.staleRecord
            }
            let base = confirmed?[1].number
            let edit = try Mutation(key: key, schema: p.schema, base: base, operation: .put, payload: proposed)
            try enqueue(edit, base: base, position: p, predecessor: pending?[1].text)
        }
    }

    func changeTask(_ task: AccountRecord, generation: String, change: PersonalTaskChange) throws {
        var project: AccountRecord?
        if case .timelinePlacement(let source, _) = change {
            guard generation == source.generation else { throw ReplicaError.staleRecord }
            project = source.project
        }
        try replaceTask(task, generation: generation, expected: task.payload, proposed: change.applying(to: task),
                        expectedProject: project)
    }

    func toggleCompletion(_ task: AccountRecord, generation: String, now: Date = Date(),
                          action: PersonalTaskCompletion.Action = .toggle, zone: TimeZone = .current) throws -> PersonalTaskCompletion {
        let change = try PersonalTaskCompletion(task, generation: generation, now: now, action: action, zone: zone)
        try replaceTask(task, generation: generation, expected: task.payload, proposed: change.after)
        return change
    }

    func undoCompletion(_ change: PersonalTaskCompletion) throws {
        try replaceTask(change.before, generation: change.generation, expected: change.after, proposed: change.before.payload)
    }

    private func replaceTask(_ original: AccountRecord, generation: String, expected: WireValue,
                             proposed: WireValue, parkChanged: Bool = false, expectedProject: AccountRecord? = nil) throws {
        try db.transaction {
            let p = try writablePosition()
            let key = original.key
            guard key.profile == profile, key.scope == .personal, generation == p.generation,
                  key.kind == "task", original.occurrence == nil, original.schema == p.schema, let project = original.projectID else {
                throw ReplicaError.staleRecord
            }
            let contract = try Contract.load(p.schema)
            let list = try RecordKey(profile: profile, scope: .personal, kind: "project", id: project)
            let projectRow = try db.rows("""
                SELECT desired FROM overlays WHERE kind='project' AND id=? ORDER BY ordinal DESC LIMIT 1
                """, [.text(project)]).first ?? db.rows("SELECT image FROM confirmed WHERE kind='project' AND id=?", [.text(project)]).first
            guard let projectRow else { throw ReplicaError.staleRecord }
            let currentProject = try record(projectRow[0], contract)
            guard currentProject.payload["archived"] == .bool(false) else { throw ReplicaError.staleRecord }
            if let expectedProject {
                guard expectedProject.key == list, currentProject.key == list,
                      try currentProject.payload.encoded() == expectedProject.payload.encoded() else {
                    throw ReplicaError.staleRecord
                }
            }
            if p.schema >= 3 {
                for row in try db.rows("SELECT image FROM confirmed WHERE kind='series' UNION ALL SELECT desired FROM overlays WHERE kind='series'") {
                    if try record(row[0], contract).payload["linkedTaskId"]?.string == key.id {
                        throw ReplicaError.staleRecord
                    }
                }
            }
            let pending = try db.rows("""
                SELECT desired,uid FROM overlays WHERE kind='task' AND id=? ORDER BY ordinal DESC LIMIT 1
                """, [.text(key.id)]).first
            let confirmed = try db.rows("SELECT image,version FROM confirmed WHERE kind='task' AND id=?", [.text(key.id)]).first
            guard let image = pending?.first ?? confirmed?.first else { throw ReplicaError.staleRecord }
            let latest = try record(image, contract)
            // Compare the exact visible payload. Its version can advance while
            // the editor is open as earlier local submissions are confirmed.
            guard latest.key == key, latest.schema == original.schema else { throw ReplicaError.staleRecord }
            let visible = try latest.payload.encoded()
            if try visible != expected.encoded() {
                guard parkChanged else { throw ReplicaError.staleRecord }
                let draft = try Mutation(key: key, schema: p.schema, base: original.version, operation: .put, payload: proposed)
                try enqueue(draft, base: original.version, position: p, predecessor: pending?[1].text)
                try park(id: draft.id.uuidString.lowercased(), reason: "editor_base_changed", receipt: .object([
                    "expected": original.payload, "current": latest.payload
                ]))
                return
            }
            if try visible == proposed.encoded() { return }
            let edit = try Mutation(key: key, schema: p.schema, base: latest.version, operation: .put, payload: proposed)
            try enqueue(edit, base: confirmed?[1].number, position: p, predecessor: pending?[1].text,
                        dependency: predecessor(of: list).flatMap(UUID.init(uuidString:)))
        }
    }

    private func writablePosition() throws -> Position {
        let p = try position()
        guard !p.paused else { throw ReplicaError.paused }
        return p
    }

    private func desiredImage(key: RecordKey, payload: WireValue, version: Int64, schema: Int64) throws -> Data {
        try WireValue.object([
            "entityId": .string(key.id), "kind": .string(key.kind), "version": .string(String(version)),
            "schemaVersion": .integer(schema), "deleted": .bool(payload == .null), "payload": payload
        ]).encoded()
    }

    private func enqueue(_ mutation: Mutation, base: Int64?, position p: Position, predecessor: String? = nil,
                         desired: WireValue? = nil, dependency: UUID? = nil, source: String? = nil,
                         checklistMove: Data? = nil, repeatCommand: Data? = nil,
                         tagMerge: Data? = nil, sectionAction: Data? = nil) throws {
        let key = mutation.key
        let image = try desiredImage(key: key, payload: desired ?? mutation.payload, version: base ?? 1, schema: p.schema)
        try db.run("""
            INSERT INTO outbox(uid,generation,kind,id,base,desired,predecessor,dependency,series_source,checklist_move,repeat_command,tag_merge,section_action)
            VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)
            """, [.text(mutation.id.uuidString.lowercased()), .text(p.generation), .text(key.kind), .text(key.id),
                  base.map(Value.number) ?? .null, .blob(image), predecessor.map(Value.text) ?? .null,
                  dependency.map { .text($0.uuidString.lowercased()) } ?? .null, source.map(Value.text) ?? .null,
                  checklistMove.map(Value.blob) ?? .null, repeatCommand.map(Value.blob) ?? .null,
                  tagMerge.map(Value.blob) ?? .null, sectionAction.map(Value.blob) ?? .null])
    }

    private static func submission(_ key: RecordKey, base: Int64?, payload: WireValue, schema: Int64,
                                   dependency: UUID?, source: String?, checklistMove: Data? = nil,
                                   repeatCommand: Data? = nil, tagMerge: Data? = nil,
                                   sectionAction: Data? = nil, id: UUID) throws -> Mutation {
        if let sectionAction {
            guard source == nil, repeatCommand == nil, checklistMove == nil, tagMerge == nil,
                  key.kind == "column" else { throw ReplicaError.incompatibleDatabase }
            return try Mutation(key: key, schema: schema, base: base,
                                operation: payload == .null ? .removeSection : .moveSection,
                                payload: WireValue.parse(sectionAction), id: id)
        }
        if let tagMerge {
            guard source == nil, repeatCommand == nil, checklistMove == nil, key.kind == "tag",
                  payload == .null else { throw ReplicaError.incompatibleDatabase }
            return try Mutation(key: key, schema: schema, base: base, operation: .mergeTag,
                                payload: WireValue.parse(tagMerge), id: id)
        }
        if let repeatCommand {
            let request = try WireValue.parse(repeatCommand)
            let restore = key.kind == "series" && request["projectId"] != nil
            guard source == nil, dependency == nil || restore, checklistMove == nil, ["series", "task"].contains(key.kind),
                  !restore || request["projectId"] == payload["projectId"] else { throw ReplicaError.incompatibleDatabase }
            let operation: Mutation.Operation = key.kind == "task" ? .startTaskRepeat :
                restore ? .restoreRepeatingTask : request["changedAt"] != nil ? .editOccurrence :
                request["skippedAt"] != nil ? .skipOccurrence : .completeOccurrence
            return try Mutation(key: key, schema: schema, base: base, operation: operation, payload: request, id: id)
        }
        if let checklistMove {
            guard source == nil, dependency == nil, key.kind == "task" else { throw ReplicaError.incompatibleDatabase }
            return try Mutation(key: key, schema: schema, base: base, operation: .moveTaskBranchToChecklist,
                                payload: WireValue.parse(checklistMove), id: id)
        }
        // Writes with projectId can depend on a list or parent task. A view or file follows
        // its owner locally if the owner is rejected before publication.
        let dependencies = payload["projectId"] == nil ? [] : dependency.map { [$0] } ?? []
        let command = source.map { WireValue.object(["sourceId": .string($0), "series": payload]) }
        return try Mutation(key: key, schema: schema, base: base,
                            operation: command != nil ? .copySeries : (payload == .null ? .delete : .put),
                            payload: command ?? payload, dependencies: dependencies, id: id)
    }

    func parkMissingFile(_ file: CopiedFile, batch: SyncBatch) throws {
        try db.transaction {
            let p = try writablePosition()
            guard batch.owner == profile, batch.device == device, batch.generation == p.generation,
                  batch.cursor == p.cursor, batch.files.contains(file),
                  let row = try db.rows("""
                    SELECT uid,kind,desired,frozen FROM outbox WHERE accepted_sequence IS NULL ORDER BY ordinal LIMIT 1
                    """).first, let uid = row[0].text, row[1].text == "attachment", row[3] == .null,
                  try CopiedFile(record(row[2], Contract.load(p.schema)).payload) == file
            else { throw ReplicaError.staleRequest }
            try park(id: uid, reason: "attachment_unavailable")
        }
    }

    func prepare(verified: Set<CopiedFile> = []) throws -> SyncBatch {
        try db.transaction {
            let p = try writablePosition()
            var pending: [WireValue] = []
            var ids: [String] = []
            var files = Set<CopiedFile>()
            func body() throws -> Data {
                try WireValue.object([
                    "deviceId": .string(device.uuidString.lowercased()), "cursor": .string(p.cursor), "mutations": .array(pending)
                ]).encoded()
            }
            if !p.draining {
                let rows = try db.rows("""
                    SELECT uid,generation,base,desired,frozen,predecessor,dependency,series_source,checklist_move,repeat_command,tag_merge,section_action FROM outbox
                    WHERE accepted_sequence IS NULL ORDER BY ordinal LIMIT 100
                    """)
                var size = try body().count
                for row in rows {
                    if row[5] != .null { break }
                    guard let uid = row[0].text, let id = UUID(uuidString: uid), row[1].text == p.generation else {
                        throw ReplicaError.incompatibleDatabase
                    }
                    let record = try record(row[3], Contract.load(p.schema))
                    let dependency = row[6].text.flatMap(UUID.init(uuidString:))
                    guard row[6] == .null || dependency != nil else { throw ReplicaError.incompatibleDatabase }
                    // The service only checks the new destination at the time
                    // the preference is set. Wait for the list or replacement
                    // first so its rejection can still stop the dependent write.
                    if let owner = row[6].text, ["preference", "project"].contains(record.key.kind) ||
                        row[10].data != nil || row[11].data != nil,
                       try !db.rows("SELECT 1 FROM outbox WHERE uid=?", [.text(owner)]).isEmpty { break }
                    if !verified.isEmpty, record.key.kind != "attachment" { break }
                    if record.key.kind == "attachment", row[4] == .null {
                        // Publish only after the owner has reached confirmed.
                        // Never preflight an uncertain frozen retry a second time.
                        if !pending.isEmpty && verified.isEmpty { break }
                        guard let owner = record.payload["taskId"]?.string else { throw ReplicaError.incompatibleDatabase }
                        let kind = record.payload["ownerKind"]?.string ?? "task"
                        let image = try db.rows("SELECT image FROM confirmed WHERE kind=? AND id=?",
                                                [.text(kind), .text(owner)]).first?.first
                        guard let image, try !self.record(image, Contract.load(p.schema)).deleted else {
                            try park(id: uid, reason: "attachment_owner_missing")
                            continue
                        }
                        let file = try CopiedFile(record.payload)
                        if !verified.contains(file) {
                            if pending.isEmpty { files.insert(file) }
                            break
                        }
                    }
                    let mutation = try Self.submission(record.key, base: row[2].number, payload: record.payload,
                                                       schema: p.schema, dependency: dependency, source: row[7].text,
                                                       checklistMove: row[8].data, repeatCommand: row[9].data,
                                                       tagMerge: row[10].data, sectionAction: row[11].data, id: id)
                    let bytes = row[4].data ?? mutation.bytes
                    guard mutation.bytes == bytes else { throw ReplicaError.incompatibleDatabase }
                    size += bytes.count + (pending.isEmpty ? 0 : 1)
                    if size > 8 * 1024 * 1024 { break }
                    if row[4] == .null {
                        try db.run("UPDATE outbox SET frozen=? WHERE uid=?", [.blob(bytes), .text(uid)])
                    }
                    pending.append(try WireValue.parse(bytes))
                    ids.append(uid)
                }
            }
            return try SyncBatch(owner: profile, device: device, schema: p.schema, generation: p.generation,
                                 cursor: p.cursor, ids: ids, body: body(), files: files)
        }
    }

    func apply(_ bytes: Data, to request: SyncBatch) throws -> Bool {
        guard request.owner == profile, request.device == device, request.files.isEmpty else { throw ReplicaError.staleRequest }
        return try validating {
            try db.transaction {
                let p = try writablePosition()
                guard p.schema == request.schema, p.generation == request.generation, p.cursor == request.cursor else {
                    throw ReplicaError.staleRequest
                }
                let page = try WireValue.parse(bytes)
                let contract = try Contract.load(p.schema)
                try contract.validateResponse(page) { id in
                    guard request.ids.contains(id) else { return false }
                    return try !db.rows("""
                        SELECT 1 FROM outbox WHERE uid=? AND kind='column' AND section_action IS NOT NULL
                        AND frozen IS NOT NULL AND accepted_sequence IS NULL
                        """, [.text(id)]).isEmpty
                }
                guard page["generation"]?.string == p.generation, let results = page["results"]?.array,
                      let groups = page["changes"]?.array, let cursor = page["nextCursor"]?.string,
                      let through = page["throughSequence"]?.string.flatMap(Int64.init),
                      results.count == request.ids.count else { throw ReplicaError.invalidReceipt }
                let more = page["hasMore"] == .bool(true)
                var rejected = [(String, WireValue)]()
                for (uid, result) in zip(request.ids, results) {
                    guard result["mutationId"] == .string(uid),
                          let row = try db.rows("""
                            SELECT base,kind,id FROM outbox WHERE uid=? AND frozen IS NOT NULL AND accepted_sequence IS NULL
                            """, [.text(uid)]).first else { throw ReplicaError.invalidReceipt }
                    if result["status"] == .string("accepted") {
                        let base = row[0].number ?? 0
                        guard let version = result["version"]?.string.flatMap(Int64.init), base < .max, version == base + 1,
                              let sequence = result["sequence"]?.string.flatMap(Int64.init), sequence > 0 else {
                            throw ReplicaError.invalidReceipt
                        }
                        try db.run("UPDATE outbox SET accepted_sequence=?,accepted_version=? WHERE uid=?",
                                   [.number(sequence), .number(version), .text(uid)])
                    } else {
                        if let current = result["current"], current != .null {
                            guard current["kind"]?.string == row[1].text, current["entityId"]?.string == row[2].text else {
                                throw ReplicaError.invalidReceipt
                            }
                        }
                        rejected.append((uid, result))
                    }
                }
                // Record each submitted child's own receipt before parking
                // unsent descendants with the reason of their failed parent.
                for (uid, result) in rejected.reversed() {
                    try park(id: uid, reason: result["status"]?.string ?? "rejected", receipt: result)
                }
                var sequence = p.sequence
                var count = 0
                for group in groups {
                    guard sequence < .max, group["sequence"] == .string(String(sequence + 1)),
                          let images = group["entities"]?.array else { throw WireError.invalidPosition }
                    sequence += 1
                    count += images.count
                    guard count <= 200 else { throw WireError.invalidPosition }
                    var seen = Set<RecordKey>()
                    for image in images {
                        let item = try AccountRecord(image: image, profile: profile, contract: contract)
                        guard seen.insert(item.key).inserted else { throw ReplicaError.invalidPage }
                        let pair: [Value] = [.text(item.key.kind), .text(item.key.id)]
                        let old = try db.rows("SELECT version FROM confirmed WHERE kind=? AND id=?", pair).first?.first?.number ?? 0
                        guard old < .max, item.version == old + 1 else { throw WireError.invalidPosition }
                        try db.run("INSERT OR REPLACE INTO confirmed VALUES(?,?,?,?)", pair + [.number(item.version), .blob(try image.encoded())])
                    }
                }
                guard sequence == through, groups.isEmpty ? !more : cursor != p.cursor else { throw WireError.invalidPosition }
                if !more, try !db.rows("SELECT 1 FROM outbox WHERE accepted_sequence>?", [.number(sequence)]).isEmpty {
                    throw ReplicaError.invalidReceipt
                }
                try verifyInbox(contract)
                try retire(through: sequence)
                try db.run("UPDATE profile SET sequence=?,cursor=?,draining=?", [.number(sequence), .text(cursor), .number(more ? 1 : 0)])
                return more
            }
        }
    }
}
