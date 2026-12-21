import Foundation

extension AccountRecord {
    public var taskSectionID: String? { key.kind == "task" ? payload["columnId"]?.string : nil }
}

public struct PersonalTaskDestination: Identifiable, Sendable {
    public struct Section: Identifiable, Sendable {
        public let id: String
        public let name: String
    }

    public let id: String
    public let name: String
    public let sections: [Section]

    static func choices(_ records: [AccountRecord]) -> [Self] {
        let sections = Dictionary(grouping: records.filter { $0.key.kind == "column" }, by: \.projectID)
        let active = records.filter { $0.key.kind == "project" && $0.payload["archived"] == .bool(false) }
        return PersonalBoard.ordered(active, by: "sortOrder").map { list in
            let columns = PersonalBoard.ordered(sections[list.key.id] ?? [], by: "sortOrder")
            return Self(id: list.key.id, name: list.payload["name"]?.string ?? "",
                        sections: columns.map { Section(id: $0.key.id, name: $0.payload["name"]?.string ?? "") })
        }
    }
}

/// A change of list is one server mutation with related images. Within a
/// list each active, ordinary descendant instead gets its own section edit.
public struct PersonalTaskMove: Sendable {
    public enum Issue: Error, Equatable, Sendable { case missingList, missingSection, tooManyRelated }
    public let original: AccountRecord
    public let project: String
    public let section: String?

    public init(_ task: AccountRecord, project: String, section: String?) {
        original = task
        self.project = project
        self.section = section
    }

    struct Plan {
        let owner: RecordKey
        let root: (AccountRecord, WireValue)
        var edits: [(AccountRecord, WireValue)] = []
        var effects: [(AccountRecord, WireValue)] = []
    }

    func plan(in state: ReplicaSnapshot, restoring: Bool = false) throws -> Plan? {
        let key = original.key
        guard key.scope == .personal, key.kind == "task", original.schema == 3,
              let current = state.records[key], let source = current.projectID,
              current.payload["lifecycle"] == .string(restoring ? "trash" : "active"),
              try current.payload.encoded() == original.payload.encoded(),
              var fields = current.payload.object else { throw ReplicaError.staleRecord }
        func address(_ kind: String, _ id: String) throws -> RecordKey {
            try RecordKey(profile: key.profile, scope: .personal, kind: kind, id: id)
        }
        let owner = try address("project", project)
        guard try restoring || state.records[address("project", source)]?.payload["archived"] == .bool(false),
              state.records[owner]?.payload["archived"] == .bool(false) else { throw Issue.missingList }
        if let section, try state.records[address("column", section)]?.projectID != project { throw Issue.missingSection }
        let records = state.records.values.filter { !$0.deleted && $0.key.profile == key.profile && $0.key.scope == .personal }
        let series = records.filter { $0.key.kind == "series" }
        let linked = Set(series.compactMap { $0.payload["linkedTaskId"]?.string })
        guard !linked.contains(key.id) else { throw ReplicaError.staleRecord }
        let crossing = source != project
        if restoring {
            guard section == nil else { throw Issue.missingSection }
            fields["lifecycle"] = .string("active")
            if !crossing { return Plan(owner: owner, root: (current, .object(fields))) }
        }
        guard crossing || current.payload["columnId"]?.string != section else { return nil }

        let column = section.map(WireValue.string) ?? .null
        fields["projectId"] = .string(project)
        fields["columnId"] = column
        fields["parentId"] = .null
        var result = Plan(owner: owner, root: (current, .object(fields)))
        let children = Dictionary(grouping: records.filter { record in
            record.key.kind == "task" && (crossing || record.payload["lifecycle"] == .string("active") &&
                !linked.contains(record.key.id))
        }, by: { $0.payload["parentId"]?.string })

        var seen: Set<String> = [key.id]
        var pending = [key.id]
        while let parent = pending.popLast() {
            let peers = PersonalBoard.ordered(children[parent] ?? [], by: "siblingOrder")
            for child in peers {
                guard seen.insert(child.key.id).inserted, child.projectID == source,
                      var value = child.payload.object else { throw ReplicaError.staleRecord }
                pending.append(child.key.id)
                value["columnId"] = column
                if crossing {
                    guard result.effects.count < 63 else { throw Issue.tooManyRelated }
                    value["projectId"] = .string(project)
                    result.effects.append((child, .object(value)))
                } else if child.payload["columnId"] != column {
                    result.edits.append((child, .object(value)))
                }
            }
        }
        if crossing {
            for item in series {
                guard let parent = item.payload["template"]?["parentId"]?.string, seen.contains(parent),
                      var whole = item.payload.object, var template = whole["template"]?.object else { continue }
                guard result.effects.count < 63 else { throw Issue.tooManyRelated }
                whole["projectId"] = .string(project)
                template["projectId"] = .string(project)
                template["columnId"] = column
                whole["template"] = .object(template)
                result.effects.append((item, .object(whole)))
            }
        }
        return result
    }
}
