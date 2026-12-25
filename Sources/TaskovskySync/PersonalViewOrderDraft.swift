import Foundation

/// The options sheet edits a single viewSort. Display ranks never rewrite
/// task or sibling ranks, even when the project and Today show the same IDs.
public struct PersonalViewOrderDraft: Sendable {
    public enum Issue: Error, Equatable { case tooManyRows, generatedOccurrence }
    public enum Scope: Equatable, Sendable {
        case project(RecordKey)
        case smart(PersonalSmartRoute)
    }
    public let scope: Scope
    public let supportsLists: Bool
    public var group: PersonalListOrder.Group
    public var sort: PersonalSmartOrder.Sort { didSet { if sort == .standard { descending = false } } }
    public var descending: Bool
    public private(set) var rows: [PersonalLists.Row]
    let key: RecordKey
    let original: AccountRecord?
    private let generation: String
    private var moved = false
    private var cleared = false

    public init(_ order: PersonalSmartOrder, rows: [PersonalLists.Row]) {
        scope = .smart(order.route)
        supportsLists = order.supportsLists
        key = order.key
        generation = order.generation
        original = order.original
        self.rows = rows
        sort = order.sort
        group = order.group
        descending = order.descending
    }

    public init?(_ order: PersonalListOrder, rows: [PersonalLists.Row]) {
        guard let key = try? PersonalListOrder.key(for: order.project.key),
              let sort = order.sort, let group = order.group else { return nil }
        scope = .project(order.project.key)
        supportsLists = order.supportsSections
        self.key = key
        generation = order.generation
        original = order.original
        self.rows = rows
        self.sort = sort
        self.group = group
        descending = order.descending
        guard sorts.contains(sort), groups.contains(group) else { return nil }
    }

    public var sorts: [PersonalSmartOrder.Sort] {
        PersonalSmartOrder.Sort.allCases.filter { $0 != .project || supportsLists }
    }

    public var groups: [PersonalListOrder.Group] {
        switch scope {
        case .smart(let route): PersonalSmartOrder.groups(for: route)
        case .project: supportsLists ? [.none, .section, .priority, .due] : [.none, .priority, .due]
        }
    }

    public mutating func choose(_ choice: PersonalListOrder.Choice) {
        switch choice {
        case .sort(let order):
            if order != sort {
                sort = order
                descending = order == .priority
            }
        case .group(let grouping): group = grouping
        }
    }

    public mutating func move(_ id: String, up: Bool) {
        guard let from = rows.firstIndex(where: { $0.id == id }) else { return }
        let to = up ? from - 1 : from + 1
        guard rows.indices.contains(to) else { return }
        rows.swapAt(from, to)
        moved = true
        sort = .manual
        descending = false
    }

    public mutating func reset() {
        sort = .standard
        group = .none
        moved = false
        cleared = true
    }

    func change(in state: ReplicaSnapshot) throws -> WireValue? {
        let current = state.records[key]
        guard state.schema == 3, !state.paused, state.generation == generation,
              current?.version == original?.version,
              try current?.payload.encoded() == original?.payload.encoded(),
              sorts.contains(sort), groups.contains(group) else { throw ReplicaError.staleRecord }
        let view: String
        let target: WireValue
        switch scope {
        case .smart(let route):
            view = route.name
            target = .null
        case .project(let project):
            guard let list = state.records[project], list.payload["archived"] == .bool(false),
                  list.payload["layout"] == .string("list") else { throw ReplicaError.staleRecord }
            view = "project"
            target = .string(project.id)
        }
        var fields = current?.payload.object ?? [
            "view": .string(view), "targetId": target, "manualOrder": .array([])
        ]
        guard fields["view"] == .string(view), fields["targetId"] == target else { throw ReplicaError.staleRecord }
        if cleared { fields["manualOrder"] = .array([]) }
        if moved {
            let ids = rows.map(\.id)
            let visible = Set(ids)
            guard visible.count == ids.count else { throw ReplicaError.staleRecord }
            let assigned = scope == .smart(.tasks(.assigned))
            let source = assigned ? state.assignedRows(key.profile).map(\.record) : state.planningRecords
            let active = Dictionary(uniqueKeysWithValues: source.map { ($0.key, $0) })
            for row in rows {
                let record = row.record
                guard record.key.profile == key.profile, record.key.kind == "task",
                      let latest = active[record.key], latest.version == record.version,
                      try latest.payload.encoded() == record.payload.encoded() else { throw ReplicaError.staleRecord }
                if case .project(let project) = scope {
                    guard record.projectID == project.id, record.payload["lifecycle"] == .string("active"),
                          !record.isAbandoned else { throw ReplicaError.staleRecord }
                }
                // Payloads validates newly ranked personal IDs against live tasks.
                if record.occurrence?.linked == false { throw Issue.generatedOccurrence }
            }
            let old = fields["manualOrder"]?.array?.compactMap(\.string) ?? []
            guard Set(old).count == old.count else { throw ReplicaError.staleRecord }
            // Replace only visible slots. Leave hidden IDs and append new rows.
            var remaining = ids[...]
            var combined = old.map { visible.contains($0) ? remaining.removeFirst() : $0 }
            combined.append(contentsOf: remaining)
            guard combined.count <= 1024 else { throw Issue.tooManyRows }
            fields["manualOrder"] = .array(combined.map(WireValue.string))
        }
        fields["groupBy"] = .string(group.rawValue)
        fields["orderBy"] = .string(sort.rawValue)
        fields["direction"] = .string(sort != .standard && descending ? "descending" : "ascending")
        if current?.payload.object == nil && sort == .standard && !cleared {
            let initial: PersonalListOrder.Group = view == "project" && supportsLists ? .section : .none
            if group == initial { return nil }
        }
        let result = WireValue.object(fields)
        return result == current?.payload ? nil : result
    }
}
