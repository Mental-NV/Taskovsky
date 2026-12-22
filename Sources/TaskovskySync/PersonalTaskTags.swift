import Foundation

extension AccountRecord {
    public var personalTagIDs: [String] {
        guard key.kind == "task", key.scope == .personal else { return [] }
        return payload["tagIds"]?.array?.compactMap(\.string) ?? []
    }
}

/// A task picker stages an exact membership. A multi-selection toggles
/// one tag for the whole group, preserving the other memberships per row.
public struct PersonalTaskTags: Sendable {
    public enum Issue: Error, Equatable { case tooMany }
    public let session: UUID
    let generation: String
    let items: [AccountRecord]
    public private(set) var tags: [AccountRecord]
    public let batch: Bool
    public private(set) var checked: Set<String>
    private var toggled: String?

    public init?(_ owner: AccountWorkspace, selection: [AccountRecord]) {
        guard owner.state.schema == 3, !owner.state.paused, !selection.isEmpty,
              Set(selection.map(\.key)).count == selection.count,
              selection.allSatisfy({ $0.key.scope == .personal && $0.key.profile == owner.profile }) else { return nil }
        let editable = selection.filter { owner.canEditTitle($0) }
        guard !editable.isEmpty, editable.allSatisfy({ $0.payload["tagIds"]?.array != nil }) else { return nil }
        session = owner.session
        generation = owner.state.generation
        batch = selection.count > 1
        items = editable
        tags = PersonalTag.ordered(in: owner.state)
        let sets = editable.map { Set($0.personalTagIDs) }
        checked = sets.dropFirst().reduce(sets[0]) { $0.intersection($1) }
    }

    public func matches(_ search: String) -> [AccountRecord] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.map(PersonalTag.ordinalUpper)
        if query.isEmpty { return tags }
        return tags.filter { tag in
            var title = tag.payload["name"]?.string ?? ""
            if batch && checked.contains(tag.key.id) { title = "✓ " + title }
            return title.unicodeScalars.map(PersonalTag.ordinalUpper).ranges(of: query).first != nil
        }
    }

    public func offersCreation(_ search: String) -> Bool {
        guard !batch else { return true }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.map(PersonalTag.ordinalUpper)
        return !query.isEmpty && !tags.contains { $0.payload["name"]?.string?.unicodeScalars.map(PersonalTag.ordinalUpper) == query }
    }

    public func canCreate(_ search: String) -> Bool {
        let value = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return batch }
        let query = value.unicodeScalars.map(PersonalTag.ordinalUpper)
        return CaptureReference.validNewTag(value) && !tags.contains {
            $0.payload["name"]?.string?.unicodeScalars.map(PersonalTag.ordinalUpper) == query
        }
    }

    public mutating func toggle(_ id: String) {
        guard tags.contains(where: { $0.key.id == id }) else { return }
        if batch { toggled = id }
        else if !checked.insert(id).inserted { checked.remove(id) }
    }

    public mutating func includeCreated(_ key: RecordKey, in owner: AccountWorkspace) throws {
        guard owner.session == session, owner.state.generation == generation, !owner.state.paused,
              owner.state.records[key]?.key.kind == "tag", !tags.contains(where: { $0.key == key }) else {
            throw ReplicaError.staleRecord
        }
        let current = PersonalTag.ordered(in: owner.state)
        guard current.contains(where: { $0.key == key }) else { throw ReplicaError.staleRecord }
        // Keep the original choices as guards against concurrent changes.
        let original = Dictionary(uniqueKeysWithValues: tags.map { ($0.key, $0) })
        guard original.keys.allSatisfy({ owner.state.records[$0]?.deleted == false }) else { throw ReplicaError.staleRecord }
        tags = current.map { original[$0.key] ?? $0 }
        toggle(key.id)
    }

    func changes(in state: ReplicaSnapshot) throws -> [(AccountRecord, WireValue)] {
        guard state.schema == 3, generation == state.generation, !state.paused, !batch || toggled != nil else {
            throw ReplicaError.staleRecord
        }
        let choices = batch ? tags.filter { $0.key.id == toggled } : tags
        for tag in choices {
            guard let current = state.records[tag.key], !current.deleted,
                  try current.payload.encoded() == tag.payload.encoded() else { throw ReplicaError.staleRecord }
        }
        var changes: [(AccountRecord, WireValue)] = []
        let writable = Set(state.records.values.compactMap { row -> String? in
            row.key.kind == "project" && row.payload["archived"] == .bool(false) ? row.key.id : nil
        })
        let linked = Set(state.records.values.compactMap { $0.key.kind == "series" ? $0.payload["linkedTaskId"]?.string : nil })
        for item in items {
            guard let current = state.records[item.key], !linked.contains(item.key.id),
                  let project = current.projectID, writable.contains(project), current.payload["lifecycle"] == .string("active"),
                  try current.payload.encoded() == item.payload.encoded(),
                  var fields = current.payload.object, let prior = fields["tagIds"]?.array else {
                throw ReplicaError.staleRecord
            }
            var next = prior
            for tag in choices {
                let id = tag.key.id
                let selected = checked.contains(id) != batch
                if let index = next.firstIndex(of: .string(id)) {
                    if !selected { next.remove(at: index) }
                } else if selected { next.append(.string(id)) }
            }
            guard next.count <= 64 else { throw Issue.tooMany }
            if next != prior {
                fields["tagIds"] = .array(next)
                changes.append((current, .object(fields)))
            }
        }
        return changes
    }
}
