import Foundation

/// The selection follows the source quadrant's tree. Unmatched descendants
/// can still receive a list change as a related effect of their ancestor.
struct PersonalMatrixTransfer: Sendable {
    struct Edit: Sendable {
        let before: AccountRecord
        let after: WireValue
        let effects: [(AccountRecord, WireValue)]
    }

    let source: Int
    let keys: Set<RecordKey>
    let before: RecordKey?
    let folded: Set<String>
    let clock: AccountClock
    let now: Date
    let ranks: Bool
    let edits: [Edit]

    // Rebuild under the writer transaction. A change to a list, tag, child
    // or preference must not silently change what the user saw on hover.
    func checked(_ placement: PersonalMatrixRules.Placement, in owner: AccountWorkspace) throws -> [Edit] {
        guard let live = PersonalMatrix(owner, clock: clock, now: now, folded: folded),
              let next = try? live.transfer(from: source, to: placement.level, moving: keys, before: before),
              let plan = next.transfer, next.selection.map(\.key) == placement.selection.map(\.key),
              plan.ranks == ranks, next.ids == placement.ids, plan.edits.count == edits.count
        else { throw ReplicaError.staleRecord }
        for (a, b) in zip(edits, plan.edits) {
            guard a.before.key == b.before.key, try a.after.encoded() == b.after.encoded(),
                  a.effects.count == b.effects.count else { throw ReplicaError.staleRecord }
            let replacements = Dictionary(uniqueKeysWithValues: b.effects.map { ($0.0.key, $0.1) })
            for (related, payload) in a.effects {
                guard let current = owner.state.records[related.key],
                      try current.payload.encoded() == related.payload.encoded(),
                      try replacements[related.key]?.encoded() == payload.encoded() else { throw ReplicaError.staleRecord }
            }
        }
        return plan.edits
    }
}

extension PersonalMatrix {
    public enum TransferIssue: Error, Sendable {
        case unavailable, destination, notePriority, noteConversion, conditions, occurrence, limit
    }

    /// A selected folded row still moves its immediate children. Stop
    /// descent at another folded row unless that row was itself selected.
    private func branch(_ keys: Set<RecordKey>, in source: Quadrant) throws -> [AccountRecord] {
        let roots = source.rows.filter { keys.contains($0.id) }.map(\.record)
        guard !keys.isEmpty, roots.count == keys.count,
              let all = PersonalMatrix(owner, clock: clock, now: now)?.quadrants.first(where: { $0.id == source.id })
        else { throw TransferIssue.unavailable }
        let children = Dictionary(grouping: all.rows.filter { $0.depth > 0 }) { $0.record.payload["parentId"]?.string }
        var stack = roots.reversed().map { ($0, true) }
        var result = [AccountRecord](), seen = Set<RecordKey>(), expanded = Set<RecordKey>()
        while let (row, descend) = stack.popLast() {
            if seen.insert(row.key).inserted { result.append(row) }
            if descend, expanded.insert(row.key).inserted {
                for child in (children[row.key.id] ?? []).reversed() {
                    stack.append((child.record, !folded.contains(child.id.id)))
                }
            }
        }
        return result
    }

    public func transfer(from source: Int, to level: Int, moving keys: Set<RecordKey>,
                         before target: RecordKey?) throws -> PersonalMatrixRules.Placement {
        let today = clock.local(now).day
        guard source != level, rules.canEdit(in: owner),
              let card = quadrants.first(where: { $0.id == level }),
              let from = quadrants.first(where: { $0.id == source }),
              target == nil || card.rows.contains(where: { $0.id == target }),
              let old = rules.quadrants.first(where: { $0["level"] == .integer(Int64(source)) }),
              let rule = rules.quadrants.first(where: { $0["level"] == .integer(Int64(level)) }),
              let destination = Scope(rule, today: today, firstWeekday: owner.firstWeekday),
              let prior = Scope(old, today: today, firstWeekday: owner.firstWeekday)
        else { throw TransferIssue.unavailable }
        let selection = try branch(keys, in: from)
        let context = TransferContext(matrix: self, destination: destination, rule: rule, prior: prior, today: today)
        let edits = try context.plan(selection)
        let ranks = card.arrangement.order == .manual || card.arrangement.hasOrder
        var ids = [String]()
        if ranks {
            let selected = Set(selection.map(\.key))
            ids = card.rows.filter { !selected.contains($0.id) }.map(\.id.id)
            let at = target.flatMap { ids.firstIndex(of: $0.id) } ?? ids.endIndex
            ids.insert(contentsOf: selection.map(\.key.id), at: at)
            var seen = Set(ids)
            for id in card.arrangement.ids where seen.insert(id).inserted { ids.append(id) }
        }
        let proposal = PersonalMatrixTransfer(source: source, keys: keys, before: target, folded: folded,
                                              clock: clock, now: now, ranks: ranks, edits: edits)
        let placement = PersonalMatrixRules.Placement(profile: rules.key.profile, session: rules.session,
            generation: rules.generation, original: rules.original, level: level, selection: selection, ids: ids,
            transfer: proposal)
        if ranks, try !Contract.load(3).acceptsPayload("matrixSettings", rules.applying(.move(placement))) {
            throw TransferIssue.limit
        }
        return placement
    }

    private struct TransferContext {
        let matrix: PersonalMatrix
        let destination, prior: Scope
        let today: AccountDay
        let projects, tasks: [String: AccountRecord]
        let parents: Set<String>
        let eligible: AccountRecord?
        let tag: String?

        init(matrix: PersonalMatrix, destination: Scope, rule: WireValue, prior: Scope, today: AccountDay) {
            self.matrix = matrix
            self.destination = destination
            self.prior = prior
            self.today = today
            let records = matrix.owner.state.planningRecords.filter { !$0.deleted && $0.key.scope == .personal }
            let lists = records.filter { $0.key.kind == "project" && $0.payload["archived"] != .bool(true) }
            projects = Dictionary(uniqueKeysWithValues: lists.map { ($0.key.id, $0) })
            eligible = destination.destination(in: matrix.owner, projects: lists)
            let active = records.filter { $0.key.kind == "task" && $0.payload["lifecycle"] == .string("active") }
            tasks = Dictionary(uniqueKeysWithValues: active.map { ($0.key.id, $0) })
            parents = Set(active.compactMap { $0.payload["parentId"]?.string })
            let available = records.filter { $0.key.kind == "tag" }
            let ids = Set(available.map(\.key.id))
            tag = destination.tagged ? available.min(by: PersonalTag.precedes)?.key.id :
                rule["scope"]?["tagIds"]?.array?.compactMap(\.string).first(where: ids.contains)
        }

        func plan(_ selection: [AccountRecord]) throws -> [PersonalMatrixTransfer.Edit] {
            let moving = Set(selection.filter { row in
                guard let project = row.projectID.flatMap({ projects[$0] }) else { return true }
                return !destination.includes(project)
            }.map(\.key.id))
            let ordered = try selection.map { row in
                var path = Set<String>(), cursor = row
                while let id = cursor.payload["parentId"]?.string, let parent = tasks[id] {
                    guard path.insert(id).inserted else { throw TransferIssue.unavailable }
                    cursor = parent
                }
                return (row, path.count, !path.isDisjoint(with: moving))
            }.sorted { $0.1 < $1.1 }
            var projected = [RecordKey: WireValue]()
            var changes = [PersonalMatrixTransfer.Edit]()
            for (record, _, followsParent) in ordered {
                let task = try task(record)
                if destination.matches(task, today: today) { continue }
                let after = try apply(task, followsParent: followsParent)
                var effects = [(AccountRecord, WireValue)]()
                if moving.contains(record.key.id), !followsParent {
                    guard let list = eligible else { throw TransferIssue.destination }
                    let move = PersonalTaskMove(record, project: list.key.id, section: nil)
                    do {
                        guard let plan = try move.plan(in: matrix.owner.state) else { throw TransferIssue.unavailable }
                        effects = plan.effects
                    } catch PersonalTaskMove.Issue.tooManyRelated { throw TransferIssue.limit }
                    for (child, value) in effects { projected[child.key] = value }
                }
                let current = projected[record.key] ?? record.payload
                if try current.encoded() != after.encoded() {
                    changes.append(.init(before: record, after: after, effects: effects))
                }
            }
            return changes
        }

        func task(_ row: AccountRecord) throws -> Task {
            guard let project = row.projectID.flatMap({ projects[$0] }) else { throw TransferIssue.destination }
            return Task(record: row, project: project, schedule: row.schedule(clock: matrix.clock),
                        tags: row.payload["tagIds"]?.array?.compactMap(\.string) ?? [], tagRanks: [])
        }

        func apply(_ item: Task, followsParent: Bool) throws -> WireValue {
            let row = item.record
            // Core.EditOccurrence accepts only a completion from this route.
            guard row.occurrence == nil else { throw TransferIssue.occurrence }
            guard var fields = row.payload.object else { throw TransferIssue.unavailable }
            if !destination.matchesDate(item, today: today) {
                let day = try destination.creationOffset.map { offset in
                    guard let value = today.adding(days: offset) else { throw TransferIssue.conditions }
                    return value
                }
                try PersonalTaskDate.rescheduleForMatrix(row, on: day, device: matrix.clock.zone, fields: &fields)
            }
            let note = destination.types.count == 1 ? destination.types.contains("note") : row.isNote
            if note && !destination.priorities.isEmpty { throw TransferIssue.notePriority }
            if note != row.isNote {
                if note {
                    guard !row.isCompleted, fields["parentId"]?.string == nil, !parents.contains(item.id) else {
                        throw TransferIssue.noteConversion
                    }
                    Self.convertToNote(&fields)
                } else { fields["itemType"] = .string("task") }
            }
            if !destination.includes(item.project) {
                guard let list = eligible else { throw TransferIssue.destination }
                fields["projectId"] = .string(list.key.id)
                fields["columnId"] = .null
                if !followsParent { fields["parentId"] = .null }
            }
            if destination.tagged || destination.untagged || !destination.tags.isEmpty {
                var tags = item.tags
                if prior.tagged || !destination.tagged && destination.untagged { tags.removeAll() }
                else { tags.removeAll(where: prior.tags.contains) }
                if let tag, !tags.contains(tag) { tags.append(tag) }
                fields["tagIds"] = .array(tags.map(WireValue.string))
            }
            if let highest = destination.priorities.max(), !destination.priorities.contains(item.priority) {
                fields["priority"] = .integer(highest)
            }
            let value = WireValue.object(fields)
            guard let result = try? AccountRecord(image: .object([
                "kind": .string("task"), "entityId": .string(item.id), "schemaVersion": .integer(row.schema),
                "version": .string(String(row.version)), "deleted": .bool(false), "payload": value
            ]), profile: row.key.profile, contract: Contract.load(row.schema)),
                  destination.matches(try task(result), today: today) else { throw TransferIssue.conditions }
            return value
        }

        /// TaskTemplates.SetItemType appends plain checklist titles in rank
        /// order. Preserve the original content verbatim, including its EOLs.
        private static func convertToNote(_ fields: inout [String: WireValue]) {
            fields["itemType"] = .string("note")
            fields["checklistMode"] = nil
            fields["priority"] = .integer(0)
            fields["progress"] = .integer(0)
            fields["status"] = .string("open")
            fields["completedAt"] = .null
            if let rows = fields["checklist"]?.array, !rows.isEmpty {
                func rank(_ row: WireValue) -> Int64 { row["sortOrder"]?.string.flatMap(Int64.init) ?? 0 }
                var text = fields["content"]?.string ?? ""
                let breakLine = "\r\n  \r\n"
                if !text.isEmpty && !text.hasSuffix(breakLine) { text += breakLine }
                text += rows.sorted { rank($0) < rank($1) }.compactMap { $0["title"]?.string }.joined(separator: "\r\n")
                fields["content"] = .string(text)
                fields["checklist"] = .array([])
            }
            if var schedule = fields["schedule"]?.object {
                schedule["due"] = .null
                fields["schedule"] = schedule["start"]?.string == nil ? .null : .object(schedule)
            }
            let hasStart = fields["schedule"]?["start"]?.string != nil
            fields["reminders"] = .array((fields["reminders"]?.array ?? []).filter {
                hasStart && $0["anchor"] == .string("start")
            })
        }
    }
}
