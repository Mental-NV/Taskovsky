import Foundation

/// A read-only projection over committed images and their pending overlays.
/// Never infer membership from a matching entity ID in another scope.
public struct PersonalLists: Sendable {
    public struct ListEntry: Identifiable, Equatable, Sendable {
        public let id: String
        public let name: String
        public let emoji: String
        public let color: String?
        public let kind: PersonalListDraft.Kind
        public let layout: PersonalListDraft.Layout
        public let showInSmartLists: Bool
        public let archived: Bool
        public let pinned: Bool
        public let folder: String?
        public let folderName: String?
        public let count: Int
        public let taskCount: Int
    }

    public struct Row: Identifiable, Sendable {
        public var id: String { record.key.searchID }
        public let record: AccountRecord
        public let depth: Int
        public let parent: String?
        public let expanded: Bool?
        public let tagSummary: String
        public internal(set) var joinedList: String?
        public var preview: String {
            let body = record.content?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !body.isEmpty {
                return String(body.prefix { !$0.unicodeScalars.contains { $0.value == 10 || $0.value == 13 } })
            }
            return record.payload["checklist"]?.array?.compactMap { $0["title"]?.string }.joined(separator: " · ") ?? ""
        }
        static func flat(_ record: AccountRecord, tags: [String: String]) -> Self {
            let names = record.payload["tagIds"]?.array?.compactMap { $0.string.flatMap { tags[$0] } }
            return Self(record: record, depth: 0, parent: nil, expanded: nil, tagSummary: names?.joined(separator: " · ") ?? "")
        }

        public var isNote: Bool { record.payload["itemType"] == .string("note") }
    }

    public struct FolderSection: Identifiable, Sendable {
        public var id: String { folder.id }
        public let folder: PersonalListCatalog.Folder
        public let children: [ListEntry]
    }

    public let ungrouped: [ListEntry]
    public let sections: [FolderSection]
    public let archived: [ListEntry]
    public let entries: [ListEntry]
    public let catalog: PersonalListCatalog
    public let defaultProjectID: String?
    public let defaultCandidates: [ListEntry]
    public let projectsByID: [String: AccountRecord]
    public let foldersByID: [String: AccountRecord]
    public let taskDestinations: [PersonalTaskDestination]
    public let tags: [AccountRecord]
    private let taggedRows: [String: [Row]]
    public let smartOrders: [PersonalSmartRoute: PersonalSmartOrder]
    public let smart: PersonalSmartLists?
    public let history: PersonalTaskHistory?
    public let orders: [String: PersonalListOrder]
    public let timelines: [String: PersonalProjectTimeline]
    public let boards: [String: PersonalBoard]
    private let tagNames: [String: String]
    private let tasks: [String: [AccountRecord]]
    private let completed: [String: [AccountRecord]]

    public init(_ workspace: AccountWorkspace, clock: AccountClock = AccountClock(zone: .current), now: Date = Date()) {
        let records = workspace.state.planningRecords.filter {
            !$0.deleted && $0.key.profile == workspace.profile && $0.key.scope == .personal
        }
        taskDestinations = workspace.state.schema == 3 ? PersonalTaskDestination.choices(records) : []
        let tagNames = Dictionary(uniqueKeysWithValues: records.filter { $0.key.kind == "tag" }.compactMap { record in
            record.payload["name"]?.string.map { (record.key.id, $0) }
        })
        self.tagNames = tagNames
        let active = records.filter { $0.key.kind == "task" && $0.payload["lifecycle"] == .string("active") && $0.projectID != nil }
        let tasks = Dictionary(grouping: active.filter { !$0.isClosed }, by: { $0.projectID! })
        self.tasks = tasks
        let closed = Dictionary(grouping: active.filter(\.isClosed), by: { $0.projectID! })
        completed = workspace.state.schema == 3 ? closed.mapValues { items in
            items.filter(\.isCompleted).sorted(by: PersonalTaskHistory.newestFirst)
        } : [:]

        // Shell.Folders places pinned lists above loose lists and folders.
        func precedes(_ a: AccountRecord, _ b: AccountRecord) -> Bool {
            if a.rank != b.rank { return (a.rank ?? 0) < (b.rank ?? 0) }
            return a.key.id.utf16.lexicographicallyPrecedes(b.key.id.utf16)
        }
        catalog = PersonalListCatalog(records)
        let groups = catalog.folders
        let projects = records.filter { $0.key.kind == "project" }.sorted(by: precedes)
        projectsByID = Dictionary(uniqueKeysWithValues: projects.map { ($0.key.id, $0) })
        let preference = records.first { $0.key.kind == "preference" && $0.key.id == "captureDefaults" }
        defaultProjectID = PersonalListChange.destination(preference?.payload["value"]?["projectId"]?.string,
                                                          among: projectsByID, inbox: workspace.inbox)
        foldersByID = Dictionary(uniqueKeysWithValues: records.filter { $0.key.kind == "listGroup" }.map { ($0.key.id, $0) })
        var top = [ListEntry](), loose = [ListEntry](), archived = [ListEntry]()
        var children = [String: [ListEntry]]()
        let names = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, $0.name) })
        for project in projects {
            let id = project.key.id
            let inactive = project.payload["archived"] == .bool(true)
            let pinned = project.payload["pinned"] == .bool(true)
            let folder = inactive || pinned || id == workspace.inbox ? nil : project.payload["groupId"]?.string
            let entry = ListEntry(id: id, name: project.payload["name"]?.string ?? "",
                                  emoji: project.payload["emoji"]?.string ?? "", color: project.payload["color"]?.string,
                                  kind: project.payload["listType"]?.string.flatMap(PersonalListDraft.Kind.init) ?? .task,
                                  layout: project.payload["layout"]?.string.flatMap(PersonalListDraft.Layout.init) ?? .list,
                                  showInSmartLists: project.payload["showInSmartLists"] != .bool(false), archived: inactive,
                                  pinned: pinned, folder: folder, folderName: folder.flatMap { names[$0] },
                                  count: tasks[id]?.count ?? 0, taskCount: tasks[id]?.count { !$0.isNote } ?? 0)
            if id == workspace.inbox { top.insert(entry, at: 0) }
            else if inactive { archived.append(entry) }
            else if pinned { top.append(entry) }
            else if let folder, names[folder] != nil { children[folder, default: []].append(entry) }
            else { loose.append(entry) }
        }
        let columns = records.filter { $0.key.kind == "column" }
        let byList = Dictionary(grouping: columns, by: \.projectID)
        var orders = [String: PersonalListOrder]()
        for project in projects where workspace.state.schema == 3 && project.payload["layout"] == .string("list") &&
            project.payload["archived"] == .bool(false) {
            orders[project.key.id] = PersonalListOrder(project, columns: byList[project.key.id] ?? [], owner: workspace)
        }
        self.orders = orders
        var boards = [String: PersonalBoard]()
        for project in projects where workspace.state.schema == 3 && project.payload["layout"] == .string("board") {
            guard let target = CaptureReference(project, generation: workspace.state.generation, russian: false) else { continue }
            boards[project.key.id] = PersonalBoard(project: target, columns: columns,
                                                    rows: (tasks[project.key.id] ?? []) + (closed[project.key.id] ?? []), tags: tagNames)
        }
        self.boards = boards
        let timelineTags = Dictionary(uniqueKeysWithValues: records.filter { $0.key.kind == "tag" }.map { ($0.key.id, $0) })
        var timelines = [String: PersonalProjectTimeline]()
        for project in projects where workspace.state.schema == 3 && project.payload["layout"] == .string("timeline") {
            let id = project.key.id
            timelines[id] = PersonalProjectTimeline(project, tasks: (tasks[id] ?? []) + (closed[id] ?? []),
                                                    tags: tagNames, tagRecords: timelineTags,
                                                    sectionOrder: PersonalListOrder(project, columns: byList[id] ?? [], owner: workspace),
                                                    clock: clock, today: clock.local(now).day)
        }
        self.timelines = timelines
        ungrouped = top + loose
        sections = groups.map { FolderSection(folder: $0, children: children[$0.id] ?? []) }
        self.archived = archived
        entries = ungrouped + sections.flatMap(\.children) + archived
        let labels = PersonalTag.ordered(in: workspace.state)
        tags = labels
        let parentByID = Dictionary(uniqueKeysWithValues: labels.compactMap { label in
            label.payload["parentTagId"]?.string.map { (label.key.id, $0) }
        })
        let live = Set(entries.filter { !$0.archived }.map(\.id))
        var membership = [String: [Row]]()
        if !labels.isEmpty {
            let tagged = active.filter { !$0.isAbandoned && $0.projectID.map(live.contains) == true &&
                $0.payload["tagIds"]?.array?.isEmpty == false }
            for item in tagged.sorted(by: PersonalTag.precedes) {
                let direct = item.payload["tagIds"]?.array?.compactMap(\.string) ?? []
                let ids = Set(direct).union(direct.compactMap { parentByID[$0] })
                let row = Row.flat(item, tags: tagNames)
                for id in ids { membership[id, default: []].append(row) }
            }
        }
        for order in records where order.key.kind == "viewSort" && order.payload["view"] == .string("tag") {
            guard let id = order.payload["targetId"]?.string, order.key.id == digest("tag/" + id),
                  order.payload["groupBy"] == .string("none"), let rows = membership[id],
                  let name = order.payload["orderBy"]?.string, let sort = PersonalSmartOrder.Sort(rawValue: name),
                  sort != .project || workspace.supportsListPresentation else { continue }
            membership[id] = PersonalSmartOrder.ordered(rows, projects: projectsByID, tags: tagNames, sort: sort, original: order)
        }
        taggedRows = membership
        var routeOrders = [PersonalSmartRoute: PersonalSmartOrder]()
        for route in PersonalSmartRoute.routes { routeOrders[route] = PersonalSmartOrder(route, in: workspace) }
        smartOrders = routeOrders
        smart = workspace.state.schema == 3
            ? PersonalSmartLists(active: active, lists: entries, tags: tagNames, clock: clock, today: clock.local(now).day,
                                 owner: workspace,
                                 overdueLast: preference?.payload["value"]?["overduePlacement"] == .string("bottom"))
            : nil
        history = workspace.state.schema == 3
            ? PersonalTaskHistory(activeClosed: closed.values.flatMap { $0 }, trashed: records.filter(\.isTrashed),
                                  lists: entries, tags: tagNames, clock: clock)
            : nil
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        defaultCandidates = projects.filter(PersonalListChange.canCapture).compactMap { byID[$0.key.id] }
    }

    public func rows(_ route: PersonalSmartRoute, includingCompleted: Bool, foldedDates: Set<String> = []) -> [Row] {
        let order = smartOrders[route]
        let rows: [Row]
        switch route {
        case .tasks(let view):
            rows = smart?.rows(view, includingCompleted: includingCompleted) ?? []
        case .closed(let view):
            let groups = order == nil || order?.sort == .standard
            rows = history?.rows(view, folded: groups ? foldedDates : []) ?? []
        }
        return order?.ordered(rows, projects: projectsByID, tags: tagNames) ?? rows
    }

    public func headings(_ route: PersonalSmartRoute, includingCompleted: Bool) -> [PersonalListOrder.Heading] {
        guard let order = smartOrders[route], order.showsSections, case .tasks(let view) = route,
              let rows = smart?.rows(view, includingCompleted: includingCompleted) else { return [] }
        let sorted = PersonalSmartOrder.ordered(rows, projects: projectsByID, tags: tagNames, sort: order.sort,
                                                original: order.original, today: view == .today)
        return order.headings(sorted)
    }

    public func rows(tag: String, includingCompleted: Bool) -> [Row] {
        let rows = taggedRows[tag] ?? []
        return includingCompleted ? rows : rows.filter { !$0.record.isCompleted }
    }

    public func rows(in project: String, folded: Set<String>) -> [Row] {
        guard let tasks = tasks[project], entries.contains(where: { $0.id == project }) else { return [] }
        return hierarchy(tasks, folded: folded)
    }

    public struct Page: Sendable {
        public let rows: [Row]
        public let limit: Int
        public let nextID: String?
        public var hasMore: Bool { nextID != nil }
        public var completedCount: Int { rows.count { $0.record.isCompleted } }
    }

    public func completedCount(in project: String) -> Int { completed[project]?.count ?? 0 }

    /// The newest completions determine page membership. Actual display order
    /// stays hierarchical. Keep a selected older completion and any ancestors
    /// needed to reach open children when a newer completion arrives.
    public func page(in project: String, folded: Set<String>, limit: Int = 5, selected: String? = nil) -> Page {
        let open = tasks[project] ?? []
        let finished = completed[project] ?? []
        let index = selected.flatMap { id in finished.firstIndex { $0.key.id == id } }
        let count = max(0, limit, (index ?? -1) + 1)
        var included = open + Array(finished.prefix(count))
        var hidden = Dictionary(uniqueKeysWithValues: finished.dropFirst(count).map { ($0.key.id, $0) })
        var cursor = 0
        while cursor < included.count && !hidden.isEmpty {
            if let parent = included[cursor].payload["parentId"]?.string,
               let ancestor = hidden.removeValue(forKey: parent) { included.append(ancestor) }
            cursor += 1
        }
        // Display order can differ from completion time. Skip older ancestors
        // already included above when choosing the first new row to reveal.
        let next = finished.dropFirst(count).first { hidden[$0.key.id] != nil }?.key.id
        let visible = hierarchy(included, folded: folded)
        if orders[project]?.showsSections == true {
            return Page(rows: visible, limit: count, nextID: next)
        }
        return Page(rows: visible.filter { !$0.record.isCompleted } + visible.filter { $0.record.isCompleted },
                    limit: count, nextID: next)
    }

    private func hierarchy(_ tasks: [AccountRecord], folded: Set<String>) -> [Row] {
        let visible = Set(tasks.map(\.key.id))
        let order = tasks.first?.projectID.flatMap { orders[$0] }
        let groups = order?.groupSortKeys(tasks) ?? [:]
        // Shell.ViewOrder applies the scoped sort before ShowHierarchy
        // stably partitions pinned siblings and walks the resulting tree.
        let custom = order?.sort.map { $0 != .standard } ?? false
        var source = tasks
        if let order, let sort = order.sort, custom {
            let rows = tasks.map { Row.flat($0, tags: [:]) }
            source = PersonalSmartOrder.ordered(rows, projects: projectsByID, tags: tagNames,
                                                sort: sort, original: order.original).map(\.record)
        }
        let ordered = source.sorted { a, b in
            let pinned = a.payload["pinned"] == .bool(true)
            if pinned != (b.payload["pinned"] == .bool(true)) { return pinned }
            if let left = groups[a.key.id], let right = groups[b.key.id], left != right { return left < right }
            if custom { return false }
            let left = a.siblingRank, right = b.siblingRank
            return left == right ? a.key.id.utf16.lexicographicallyPrecedes(b.key.id.utf16) : left < right
        }
        let children = Dictionary(grouping: ordered) { item -> String? in
            guard let parent = item.payload["parentId"]?.string, visible.contains(parent) else { return nil }
            return parent
        }
        var stack = (children[nil] ?? []).reversed().map { ($0, 0, String?.none) }
        var rows = [Row]()
        while let (record, depth, parent) = stack.popLast() {
            let id = record.key.id
            let branch = children[id]
            let expanded = !folded.contains(id)
            let tags = record.payload["tagIds"]?.array?.compactMap { $0.string.flatMap { tagNames[$0] } }
            rows.append(Row(record: record, depth: depth, parent: parent, expanded: branch == nil ? nil : expanded,
                            tagSummary: tags?.joined(separator: " · ") ?? ""))
            if let branch, expanded {
                stack.append(contentsOf: branch.reversed().map { ($0, depth + 1, id) })
            }
        }
        return rows
    }
}
