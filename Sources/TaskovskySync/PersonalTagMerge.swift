import Foundation

/// A single v3 mergeTag retires the source and updates all its references.
/// Its local projections are never sent as independent mutations.
public struct PersonalTagMerge: Sendable {
    public enum Issue: Error, Equatable { case target, tooManyMembers }
    public let session: UUID
    let generation: String
    public let source: AccountRecord
    public let candidates: [AccountRecord]
    public var target: String?

    public init?(_ source: AccountRecord, in owner: AccountWorkspace) {
        guard owner.state.schema == 3, !owner.state.paused, source.key.scope == .personal, source.tagName != nil,
              owner.state.records[source.key]?.payload == source.payload else { return nil }
        session = owner.session
        generation = owner.state.generation
        self.source = source
        let tags = PersonalTag.ordered(in: owner.state)
        let parent = tags.contains { $0.tagParent == source.key.id }
        candidates = tags.filter { $0.key != source.key && (!parent || $0.tagParent == nil) }.sorted(by: PersonalTag.precedes)
    }

    public var destination: AccountRecord? { candidates.first { $0.key.id == target } }

    func effects(in state: ReplicaSnapshot) throws -> [(AccountRecord, WireValue)] {
        guard state.schema == 3, !state.paused, state.generation == generation, let current = state.records[source.key],
              try current.payload.encoded() == source.payload.encoded() else { throw ReplicaError.staleRecord }
        guard let destination, let target = state.records[destination.key], target.tagName != nil else { throw Issue.target }
        let tags = state.records.values.filter { $0.tagName != nil }
        guard target.tagParent == nil || !tags.contains(where: { $0.tagParent == source.key.id }) else { throw Issue.target }
        return try Self.effects(source: source.key.id, target: target.key.id, in: state)
    }

    static func effects(source: String, target: String?, in state: ReplicaSnapshot) throws -> [(AccountRecord, WireValue)] {
        let keepChildren = target.map { id in state.records.values.contains { $0.tagParent == id } } ?? false
        var edits: [(AccountRecord, WireValue)] = []
        for record in state.records.values where !record.deleted && record.key.scope == .personal {
            if let next = relink(record, source: source, target: target, keepChildren: keepChildren) {
                guard edits.count < 63 else { throw Issue.tooManyMembers }
                edits.append((record, next))
            }
        }
        return edits
    }

    private static func relink(_ row: AccountRecord, source: String, target: String?, keepChildren: Bool) -> WireValue? {
        guard var fields = row.payload.object else { return nil }
        let old = WireValue.string(source)
        func replace(_ value: WireValue, path: ArraySlice<String>, remove: Bool = false) -> WireValue {
            if let field = path.first {
                if var dict = value.object, let child = dict[field] {
                    dict[field] = replace(child, path: path.dropFirst(), remove: remove)
                    return .object(dict)
                }
                if let children = value.array {
                    return .array(children.map { replace($0, path: path, remove: remove) })
                }
                return value
            }
            guard var ids = value.array, let index = ids.firstIndex(of: old) else { return value }
            if let target, !remove, !ids.contains(.string(target)) { ids[index] = .string(target) }
            else { ids.remove(at: index) }
            return .array(ids)
        }
        func filter(_ value: WireValue, to target: String) -> WireValue {
            switch value {
            case .array(let array): return .array(array.map { filter($0, to: target) })
            case .object(var object):
                if object["tagId"] == old { object["tagId"] = .string(target) }
                return .object(object.mapValues { filter($0, to: target) })
            default: return value
            }
        }
        let revised: WireValue
        switch row.key.kind {
        case "tag" where row.tagParent == source:
            fields["parentTagId"] = keepChildren ? target.map(WireValue.string) ?? .null : .null
            revised = .object(fields)
        case "viewSort" where fields["view"] == .string("tag") && fields["targetId"] == old:
            return .null
        case "task":
            revised = replace(row.payload, path: ["tagIds"])
        case "series":
            revised = replace(row.payload, path: ["template", "tagIds"])
        case "preference" where row.key.id == "captureDefaults":
            // Capture defaults drop the retired ID even during a merge.
            revised = replace(row.payload, path: ["value", "tagIds"], remove: true)
        case "preference" where row.key.id == "summaryTemplates" && target != nil:
            revised = replace(row.payload, path: ["value", "templates", "options", "tags"])
        case "matrixSettings" where target != nil:
            revised = replace(row.payload, path: ["quadrants", "scope", "tagIds"])
        case "savedFilter":
            guard let target, let conditions = fields["conditions"] else { return nil }
            fields["conditions"] = filter(conditions, to: target)
            revised = .object(fields)
        default: return nil
        }
        return revised == row.payload ? nil : revised
    }
}
