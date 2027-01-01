import Foundation

/// Keyword matching over one immutable personal snapshot. Related text is
/// indexed with the owner and never appended to the underlying task.
public struct AccountSearch: Sendable {
    public struct Hit: Identifiable, Sendable {
        public let record: AccountRecord
        public let project: String
        public let projectName: String
        public internal(set) var assignee: String?
        public var id: RecordKey { record.key }
        public var isNote: Bool { record.payload["itemType"] == .string("note") }
    }

    private struct Indexed: Sendable {
        let hit: Hit
        let text: String
        let projectOrder: Int64
    }

    private let tasks: [Indexed]
    private let firstWeekday: Int
    private let folders: [String: String]
    private let linkedSeries: Set<String>
    private let savedFilters: [String: PersonalFilterRule]
    public let projects: [Option]
    public let tags: [Option]
    public let members: [Option]
    var hits: [Hit] { tasks.map(\.hit) }

    public init(_ workspace: AccountWorkspace, personalOnly: Bool = false) {
        let rows = workspace.state.planningRecords.filter {
            $0.key.profile == workspace.profile && $0.key.scope == .personal && !$0.deleted
        }
        firstWeekday = workspace.firstWeekday
        var lists = [String: AccountRecord]()
        var labels = [Option]()
        var taskText = [String: [String]]()
        var seriesText = [String: [String]]()
        var linked = [String: String]()
        for row in rows {
            let fields = row.payload
            switch row.key.kind {
            case "project" where fields["archived"] == .bool(false): lists[row.key.id] = row
            case "tag":
                if let name = fields["name"]?.string { labels.append(Option(id: row.key.id, name: name)) }
            case "series":
                if let task = fields["linkedTaskId"]?.string { linked[task] = row.key.id }
            case "comment", "attachment":
                guard let owner = fields["taskId"]?.string,
                      let text = fields[row.key.kind == "comment" ? "body" : "fileName"]?.string else { continue }
                if fields["ownerKind"] == .string("series") { seriesText[owner, default: []].append(text) }
                else { taskText[owner, default: []].append(text) }
            default: break
            }
        }
        var groups = lists.compactMapValues { $0.payload["groupId"]?.string }
        linkedSeries = Set(linked.keys)
        savedFilters = Dictionary(uniqueKeysWithValues: PersonalSavedFilter.all(in: workspace).compactMap { saved in
            saved.rule.map { (saved.id, $0) }
        })
        var projects = lists.values.map { Option(id: $0.key.id, name: $0.payload["name"]?.string ?? "") }
        tags = labels.sorted(by: Option.precedes)
        var entries = rows.compactMap { row -> Indexed? in
            guard row.key.kind == "task", row.payload["lifecycle"] == .string("active"),
                  let project = row.projectID, let list = lists[project] else { return nil }
            let hit = Hit(record: row, project: project, projectName: list.payload["name"]?.string ?? "")
            var lines = [row.title ?? "", row.content ?? ""]
            lines += row.payload["checklist"]?.array?.compactMap { $0["title"]?.string } ?? []
            lines += taskText[row.key.id] ?? []
            if let series = row.occurrence?.series.id ?? linked[row.key.id] { lines += seriesText[series] ?? [] }
            return Indexed(hit: hit, text: lines.filter { !$0.isEmpty }.joined(separator: "\n"), projectOrder: list.rank ?? 0)
        }
        var people = [String: String]()
        if !personalOnly, workspace.supportsTeamFilters, workspace.state.schema == 3, !workspace.state.paused {
            for list in workspace.state.sharedReviews {
                groups[list.project] = list.folder
                projects.append(Option(id: list.project, name: list.name))
                people.merge(list.members) { first, _ in first }
                for entry in list.tasks {
                    let row = entry.task
                    guard row.key.profile == workspace.profile, row.payload["lifecycle"] == .string("active") else { continue }
                    let hit = Hit(record: row, project: list.project, projectName: list.name, assignee: entry.assignee)
                    var lines = [row.title ?? "", row.content ?? ""] + entry.text
                    lines += row.payload["checklist"]?.array?.compactMap { $0["title"]?.string } ?? []
                    entries.append(Indexed(hit: hit, text: lines.filter { !$0.isEmpty }.joined(separator: "\n"), projectOrder: list.rank))
                }
            }
        }
        folders = groups
        self.projects = projects.sorted(by: Option.precedes)
        members = people.map { Option(id: $0.key, name: $0.value) }.sorted(by: Option.precedes)
        tasks = entries
    }

    // TaskSearch.MatchRank consumes individual matches, so "red red" cannot
    // reuse the same occurrence twice.
    static func matchRank(_ text: String, words: String) -> Int? {
        let options: String.CompareOptions = [.caseInsensitive, .literal]
        if text.range(of: words, options: options) != nil { return 0 }
        var rest = text
        for word in words.split(separator: " ") {
            guard let range = rest.range(of: String(word), options: options) else { return nil }
            rest.removeSubrange(range)
        }
        return 1
    }

    public func results(_ query: String, filters: Filters = Filters(), preview: Bool = false,
                        clock: AccountClock = AccountClock(zone: .current),
                        now: Date = Date()) -> [Hit] {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty || !filters.isEmpty else { return [] }
        return matches(words, filters: filters, preview: preview, clock: clock, now: now)
    }

    public func results(for rule: PersonalFilterRule, completed: Bool,
                        clock: AccountClock = AccountClock(zone: .current), now: Date = Date()) -> [Hit] {
        filtered(rule, completed: completed, clock: clock, today: clock.local(now).day)
            .map(\.hit).sorted { PersonalTag.precedes($0.record, $1.record) }
    }

    private func filtered(_ rule: PersonalFilterRule, completed: Bool, clock: AccountClock, today: AccountDay) -> [Indexed] {
        tasks.filter { item in
            let hit = item.hit
            return (completed || !hit.record.isCompleted)
                && rule.matches(hit, text: item.text, folder: folders[hit.project],
                                recurring: hit.record.occurrence != nil || (hit.id.scope == .personal && linkedSeries.contains(hit.id.id)),
                                clock: clock, today: today, firstWeekday: firstWeekday)
        }
    }

    public func results(saved id: String, completed: Bool, clock: AccountClock, now: Date) -> [Hit] {
        guard let rule = savedFilters[id] else { return [] }
        return results(for: rule, completed: completed, clock: clock, now: now)
    }

    private func matches(_ words: String, filters: Filters, preview: Bool, clock: AccountClock, now: Date) -> [Hit] {
        guard filters.issue == nil else { return [] }
        let today = clock.local(now).day
        let range = filters.range(today: today, firstWeekday: firstWeekday)
        let matches = tasks.compactMap { item -> Ranked? in
            guard filters.matches(item.hit, range: range, clock: clock),
                  let rank = words.isEmpty ? 0 : Self.matchRank(item.text, words: words) else { return nil }
            return Ranked(item, rank: rank, clock: clock, today: today)
        }
        if preview {
            return matches.map { $0.item.hit }.sorted { a, b in
                let order = (a.record.title ?? "").localizedCaseInsensitiveCompare(b.record.title ?? "")
                if order != .orderedSame { return order == .orderedAscending }
                return a.id.searchID.utf16.lexicographicallyPrecedes(b.id.searchID.utf16)
            }
        }
        return matches.sorted(by: Ranked.precedes).map { $0.item.hit }
    }

    private struct Ranked {
        let item: Indexed
        let open: Bool
        let rank: Int
        let dateGroup: Int
        let date: AccountDay?
        let allDay: Bool
        let end: AccountDay?
        let start: AccountClock.Position?
        let duration: Int?
        let closed: String?
        let priority: Int64

        init(_ value: Indexed, rank: Int, clock: AccountClock, today: AccountDay) {
            item = value
            self.rank = rank
            let fields = value.hit.record.payload
            open = fields["status"] == .string("open")
            let timing = fields["schedule"].flatMap { AccountSchedule($0, clock: clock) }
            start = open && timing?.dueOnly == false ? timing?.start : nil
            let due = open ? timing?.due : nil
            let last = (due ?? start)?.day
            let past = last.map { $0 < today } ?? false
            dateGroup = last == nil ? 2 : past ? 1 : 0
            date = past ? last : (start ?? due)?.day
            end = last
            allDay = open && timing?.allDay == true
            if let due, let start { duration = due.total - start.total } else { duration = nil }
            closed = fields["completedAt"]?.string
            priority = fields["itemType"] == .string("note") ? -1 : fields["priority"]?.integer ?? 0
        }

        static func precedes(_ a: Self, _ b: Self) -> Bool {
            func before<T: Comparable>(_ left: T?, _ right: T?) -> Bool {
                guard let left else { return right != nil }
                guard let right else { return false }
                return left < right
            }
            if a.open != b.open { return a.open }
            if a.rank != b.rank { return a.rank < b.rank }
            if a.dateGroup != b.dateGroup { return a.dateGroup < b.dateGroup }
            if a.date != b.date { return before(a.date, b.date) }
            if a.allDay != b.allDay { return !a.allDay }
            if a.end != b.end { return before(a.end, b.end) }
            if a.start != b.start { return before(a.start, b.start) }
            if a.duration != b.duration { return before(a.duration, b.duration) }
            if a.closed != b.closed { return before(b.closed, a.closed) }
            if a.priority != b.priority { return a.priority > b.priority }
            if a.item.projectOrder != b.item.projectOrder { return a.item.projectOrder < b.item.projectOrder }
            let l = a.item.hit.record, r = b.item.hit.record
            if l.rank != r.rank { return before(l.rank, r.rank) }
            return l.key.searchID.utf16.lexicographicallyPrecedes(r.key.searchID.utf16)
        }
    }
}

extension AccountSearch {
    public struct PreviewGroup: Identifiable, Sendable {
        public struct Row: Identifiable, Sendable {
            public var id: RecordKey { hit.id }
            public let hit: Hit
            public let depth: Int
            public let hasChildren: Bool
        }

        public let id: String
        public let name: String
        public let rows: [Row]

        /// Build a local tree only from the matches in this project. A
        /// matching child whose parent didn't match becomes a root.
        fileprivate init(project: String, ranked: [Hit]) {
            id = project
            name = ranked.first?.projectName ?? ""
            let ids = Set(ranked.map(\.id.id))
            let children = Dictionary(grouping: ranked) { hit -> String? in
                guard let parent = hit.record.payload["parentId"]?.string, ids.contains(parent) else { return nil }
                return parent
            }
            var entries = [Row]()
            var stack = (children[nil] ?? []).reversed().map { ($0, 0) }
            while let (hit, depth) = stack.popLast() {
                let nested = children[hit.id.id] ?? []
                entries.append(Row(hit: hit, depth: depth, hasChildren: !nested.isEmpty))
                for child in nested.reversed() { stack.append((child, depth + 1)) }
            }
            rows = entries
        }

        public func visibleRows(folded: Set<RecordKey>) -> [Row] {
            guard !folded.isEmpty else { return rows }
            var hiddenBelow: Int?
            return rows.filter { row in
                if let hiddenBelow, row.depth > hiddenBelow { return false }
                hiddenBelow = folded.contains(row.id) ? row.depth : nil
                return true
            }
        }
    }

    /// Preview uses the saved filter predicate, then the Search ranking
    /// with a neutral text score, even for a rule containing keywords.
    public func preview(_ rule: PersonalFilterRule, completed: Bool,
                        clock: AccountClock = AccountClock(zone: .current), now: Date = Date()) -> [PreviewGroup] {
        let today = clock.local(now).day
        let matches = filtered(rule, completed: completed, clock: clock, today: today)
        let groups = Dictionary(grouping: matches, by: \.hit.project)
        return groups.sorted { a, b in
            let left = a.value.first?.projectOrder ?? 0, right = b.value.first?.projectOrder ?? 0
            if left != right { return left < right }
            return a.key.utf16.lexicographicallyPrecedes(b.key.utf16)
        }.map { project, values in
            let ranked = values.map { Ranked($0, rank: 0, clock: clock, today: today) }
                .sorted(by: Ranked.precedes).map(\.item.hit)
            return PreviewGroup(project: project, ranked: ranked)
        }
    }
}
