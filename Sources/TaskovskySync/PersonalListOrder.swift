import Foundation

/// The saved presentation controls visual order independently of sibling
/// ranks. Task placement must recheck the presentation used at pickup.
public struct PersonalListOrder: Sendable {
    public enum Sort: String, Sendable { case manual, title }
    public enum Group: String, Sendable { case none, section, due, priority }
    public enum Choice: Sendable { case sort(Sort), group(Group) }

    public enum Section: Hashable, Sendable {
        case pinned, unassigned, column(String), priority(CapturePriority), due(AccountDay?)
    }

    public struct Heading: Sendable, Identifiable {
        public let id: Section
        public let name: String
        public let rows: [PersonalLists.Row]
    }

    public let project: AccountRecord
    public let sort: Sort?
    public let group: Group?
    public let supportsSections: Bool
    public var showsSections: Bool { group == .due || group == .priority || group == .section && !columns.isEmpty }
    let generation: String
    let original: AccountRecord?
    private let columns: [AccountRecord]
    private let descending: Bool
    private let ranks: [String: Int]

    init(_ project: AccountRecord, columns: [AccountRecord], owner: AccountWorkspace) {
        self.project = project
        self.columns = PersonalBoard.ordered(columns, by: "sortOrder")
        generation = owner.state.generation
        supportsSections = owner.supportsListPresentation
        let view = (try? Self.key(for: project.key)).flatMap { owner.state.records[$0] }
        original = view
        let fields = view?.payload
        let order = fields?["orderBy"]?.string ?? "default"
        sort = order == "default" ? .manual : Sort(rawValue: order)
        group = Group(rawValue: fields?["groupBy"]?.string ?? (supportsSections ? "section" : "none"))
        descending = fields?["direction"] == .string("descending")
        let manual = fields?["manualOrder"]?.array?.compactMap(\.string) ?? []
        ranks = order == "manual" ? Dictionary(manual.enumerated().map { ($1, $0) }, uniquingKeysWith: min) : [:]
    }

    static func key(for list: RecordKey) throws -> RecordKey {
        try RecordKey(profile: list.profile, scope: .personal, kind: "viewSort", id: digest("project/" + list.id))
    }

    func change(_ choice: Choice, in state: ReplicaSnapshot) throws -> WireValue? {
        let key = try Self.key(for: project.key)
        guard generation == state.generation, state.schema == 3, !state.paused,
              state.records[project.key]?.payload["archived"] == .bool(false),
              state.records[project.key]?.payload["layout"] == .string("list"),
              state.records[key]?.version == original?.version,
              try state.records[key]?.payload.encoded() == original?.payload.encoded() else { throw ReplicaError.staleRecord }
        var fields = original?.payload.object ?? [
            "view": .string("project"), "targetId": .string(project.key.id),
            "groupBy": .string(supportsSections ? "section" : "none"),
            "orderBy": .string("default"), "direction": .string("ascending"), "manualOrder": .array([])
        ]
        switch choice {
        case .sort(let order):
            guard fields["orderBy"] != .string(order.rawValue) else { return nil }
            fields["orderBy"] = .string(order.rawValue)
            fields["direction"] = .string("ascending")
        case .group(let grouping):
            guard fields["groupBy"] != .string(grouping.rawValue) else { return nil }
            fields["groupBy"] = .string(grouping.rawValue)
        }
        guard fields["groupBy"] != .string("section") || supportsSections else { throw ReplicaError.staleRecord }
        return .object(fields)
    }

    // Shell.ViewOrder uses ordinal titles, then the original signed rank
    // and ID. ShowHierarchy subsequently puts pinned siblings first.
    func precedes(_ a: AccountRecord, _ b: AccountRecord) -> Bool? {
        if sort == .title {
            let left = a.title ?? "", right = b.title ?? ""
            if !left.utf8.elementsEqual(right.utf8) { return left.utf16.lexicographicallyPrecedes(right.utf16) != descending }
        } else if sort == .manual {
            let left = ranks[a.key.id], right = ranks[b.key.id]
            if (left == nil) != (right == nil) { return left != nil }
            if let left, let right, left != right { return (left < right) != descending }
            if descending {
                let lhs = a.payload["siblingOrder"]?.string.flatMap(Int64.init) ?? a.rank ?? 0
                let rhs = b.payload["siblingOrder"]?.string.flatMap(Int64.init) ?? b.rank ?? 0
                if lhs != rhs { return lhs > rhs }
            }
        }
        return nil
    }

    func groupSortKeys(_ tasks: [AccountRecord]) -> [String: String] {
        guard let group, group == .priority || group == .due,
              let original, original.payload["orderBy"] != .string("default") else { return [:] }
        var keys = [String: String]()
        for task in tasks { keys[task.key.id] = group.fieldSection(of: task)?.fieldSortKey }
        return keys
    }

    public func headings(_ rows: [PersonalLists.Row]) -> [Heading] {
        guard showsSections else { return [] }
        let known = Set(columns.map(\.key.id))
        var byTask = [String: Section]()
        var grouped = [Section: [PersonalLists.Row]]()
        var sequence = [Section]()
        for row in rows {
            let parent = row.parent.flatMap { byTask[$0] }
            let section: Section
            if group == .priority || group == .due {
                guard let key = parent ?? group?.fieldSection(of: row.record) else { continue }
                section = key
                if grouped[key] == nil { sequence.append(key) }
            } else if row.record.taskPinned || parent == .pinned { section = .pinned }
            else if let id = row.record.taskSectionID, known.contains(id) { section = .column(id) }
            else { section = parent ?? .unassigned }
            byTask[row.id] = section
            grouped[section, default: []].append(row)
        }
        if !sequence.isEmpty {
            return sequence.map { Heading(id: $0, name: "", rows: grouped[$0] ?? []) }
        }
        guard group == .section else { return [] }
        var result = [Heading]()
        for key in [Section.pinned, .unassigned] {
            if let rows = grouped[key] { result.append(Heading(id: key, name: "", rows: rows)) }
        }
        for item in columns {
            let key = Section.column(item.key.id)
            result.append(Heading(id: key, name: item.payload["name"]?.string ?? "", rows: grouped[key] ?? []))
        }
        return result
    }
}
