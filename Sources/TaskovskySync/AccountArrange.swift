import Foundation

/// Unscheduled personal tasks in the account calendar. Items keep their
/// original wire keys so a context ancestor can never become a drag source.
public struct AccountArrange: Sendable {
    public struct Options: Equatable, Codable, Sendable {
        public enum Grouping: String, Codable, Sendable { case list, tag, priority }
        public var visible = false
        public var list = ""
        public var tags = Set<String>()
        public var grouping: Grouping = .list
        public var notes = true
        public var hierarchy = true
        public var folded = Set<String>()
        public init() {}
    }

    public struct Choice: Identifiable, Sendable {
        public let id: String
        public let name: String
    }

    public struct Row: Identifiable, Sendable {
        public let task: AccountRecord
        public var id: String { task.key.id }
        public let depth: Int
        public let context: Bool
        public let expanded: Bool?
        public var branch: String { "branch-" + id }
    }

    public struct Group: Identifiable, Sendable {
        public enum Heading: Sendable {
            case name(String), untagged, priority(Int64)
        }
        public let id: String
        public let heading: Heading?
        public let rows: [Row]
    }

    public let lists: [Choice]
    public let tags: [Choice]
    public let groups: [Group]
    public let selectedList: Choice?
    public let selectedTags: [Choice]

    public init(_ workspace: AccountWorkspace, options: Options, hidden: Set<String> = []) {
        let records = workspace.state.planningRecords.filter {
            $0.key.profile == workspace.profile && $0.key.scope == .personal && !$0.deleted
        }
        func choice(_ item: AccountRecord) -> Choice {
            Choice(id: item.key.id, name: item.payload["name"]?.string ?? "")
        }
        func byName(_ a: AccountRecord, _ b: AccountRecord) -> Bool {
            let comparison = choice(a).name.localizedCaseInsensitiveCompare(choice(b).name)
            if comparison != .orderedSame { return comparison == .orderedAscending }
            return a.key.id.utf16.lexicographicallyPrecedes(b.key.id.utf16)
        }
        let lists = records.filter {
            $0.key.kind == "project" && $0.payload["archived"] == .bool(false) && !hidden.contains($0.key.id)
        }
            .sorted(by: byName).map(choice)
        let tags = records.filter { $0.key.kind == "tag" }.sorted {
            if ($0.rank ?? 0) != ($1.rank ?? 0) { return ($0.rank ?? 0) < ($1.rank ?? 0) }
            return byName($0, $1)
        }.map(choice)
        self.lists = lists
        self.tags = tags
        selectedList = lists.first { $0.id == options.list }
        selectedTags = tags.filter { options.tags.contains($0.id) }

        let ids = Set(lists.map(\.id))
        let available = records.filter {
            $0.key.kind == "task" && $0.payload["lifecycle"] == .string("active") &&
            ids.contains($0.projectID ?? "") && (options.notes || !$0.isNote)
        }.sorted {
            if ($0.rank ?? 0) != ($1.rank ?? 0) { return ($0.rank ?? 0) < ($1.rank ?? 0) }
            return $0.key.id.utf16.lexicographicallyPrecedes($1.key.id.utf16)
        }
        let eligible = available.filter { $0.payload["status"] == .string("open") && $0.payload["schedule"] == .null }
        func plain(_ tasks: [AccountRecord]) -> [Row] {
            tasks.map { Row(task: $0, depth: 0, context: false, expanded: nil) }
        }
        switch options.grouping {
        case .priority:
            let buckets = Dictionary(grouping: eligible) { $0.isNote ? -1 : ($0.priority?.rawValue ?? 0) }
            groups = buckets.keys.sorted(by: >).map {
                Group(id: "priority-" + String($0), heading: .priority($0), rows: plain(buckets[$0] ?? []))
            }
        case .tag:
            let scope = selectedTags.isEmpty ? tags : selectedTags
            let order = Dictionary(uniqueKeysWithValues: scope.enumerated().map { ($1.id, $0) })
            let buckets = Dictionary(grouping: eligible) { task in
                task.payload["tagIds"]?.array?.compactMap { $0.string.flatMap { order[$0] } }.min() ?? scope.count
            }
            var result = [Group]()
            for (index, tag) in scope.enumerated() {
                if let items = buckets[index] {
                    result.append(Group(id: "tag-" + tag.id, heading: .name(tag.name), rows: plain(items)))
                }
            }
            if selectedTags.isEmpty, let untagged = buckets[scope.count] {
                result.append(Group(id: "tag-", heading: .untagged, rows: plain(untagged)))
            }
            groups = result
        case .list:
            let scoped = selectedList != nil
            let byList = Dictionary(grouping: eligible, by: { $0.projectID ?? "" })
            let all = Dictionary(grouping: available, by: { $0.projectID ?? "" })
            groups = lists.compactMap { list in
                guard !scoped || list.id == options.list, let tasks = byList[list.id] else { return nil }
                let rows = options.hierarchy
                    ? Self.branches(tasks, available: all[list.id] ?? [], folded: options.folded)
                    : plain(tasks)
                return Group(id: list.id, heading: scoped ? nil : .name(list.name), rows: rows)
            }
        }
    }

    private static func branches(_ tasks: [AccountRecord], available: [AccountRecord], folded: Set<String>) -> [Row] {
        let byID = Dictionary(uniqueKeysWithValues: available.map { ($0.key.id, $0) })
        let eligible = Set(tasks.map(\.key.id))
        var included = eligible
        for task in tasks {
            var next = task.payload["parentId"]?.string
            while let id = next, let ancestor = byID[id], included.insert(id).inserted {
                next = ancestor.payload["parentId"]?.string
            }
        }
        let children = Dictionary(grouping: available.filter { included.contains($0.key.id) }) { task in
            let parent = task.payload["parentId"]?.string ?? ""
            return included.contains(parent) ? parent : ""
        }
        var result = [Row]()
        func append(_ task: AccountRecord, depth: Int) {
            let descendants = children[task.key.id] ?? []
            let foldedHere = folded.contains("branch-" + task.key.id)
            result.append(Row(task: task, depth: depth, context: !eligible.contains(task.key.id),
                              expanded: descendants.isEmpty ? nil : !foldedHere))
            if !foldedHere {
                for child in descendants { append(child, depth: depth + 1) }
            }
        }
        for root in children[""] ?? [] { append(root, depth: 0) }
        return result
    }
}

extension AccountArrange {
    public enum Target: Equatable, Sendable {
        case allDay(AccountDay), calendarDay(AccountDay)
        case timed(AccountDay, minute: Int)
        case tray

        /// TimelineGeometry.GetRoundOffset prefers the later quarter on a tie.
        public static func slot(_ day: AccountDay, y: Double, hour: Double, resize: Bool = false) -> Self? {
            guard hour.isFinite, hour > 0, y.isFinite, y >= 0, y < hour * 24 else { return nil }
            let quarter = hour / 4
            guard quarter > 0 else { return nil }
            let index = min(resize && day.adding(days: 1) != nil ? 96 : 95, ((y + 0.0005) / quarter).rounded())
            return .timed(day, minute: Int(index) * 15)
        }
    }

    /// Keep a snapshot at lift. A refresh, profile change, newly linked
    /// series or concurrent edit can invalidate a previously legal drop.
    public struct Move: Sendable {
        public let task: AccountRecord
        public let session: UUID
        public let generation: String
        public let fromTray: Bool
        public let resize: Bool

        public init(_ task: AccountRecord, in owner: AccountWorkspace, fromTray: Bool, resize: Bool = false) throws {
            let editable = task.isEditableCalendarEvent ? !fromTray && !owner.state.paused :
                task.payload["status"] == .string("open") && owner.canEditTitle(task)
            guard !(fromTray && resize), task.schema == 3, owner.state.schema == 3, editable,
                  (task.payload["schedule"] == .null) == fromTray,
                  owner.state.records[task.key]?.payload == (task.eventSource ?? task.payload) else { throw ReplicaError.staleRecord }
            self.task = task
            self.session = owner.session
            self.generation = owner.state.generation
            self.fromTray = fromTray
            self.resize = resize
        }

        public func dropping(on target: Target, in owner: AccountWorkspace, device: TimeZone) throws -> PersonalTaskChange {
            guard owner.session == session, owner.state.generation == generation, !owner.state.paused,
                  task.isEditableCalendarEvent || owner.canEditTitle(task),
                  owner.state.records[task.key]?.payload == (task.eventSource ?? task.payload) else { throw ReplicaError.staleRecord }
            if !fromTray {
                if target == .tray {
                    guard !resize, task.key.kind == "task" else { throw PersonalTaskDate.Issue.invalidRange }
                    return .clearDate
                }
                guard let day = task.schedule(clock: AccountClock(zone: device))?.start.day else {
                    throw PersonalTaskDate.Issue.invalidRange
                }
                var date = try task.isEditableCalendarEvent
                    ? PersonalTaskDate(event: task.key, source: task.payload, day: day)
                    : PersonalTaskDate(task, in: owner, today: day)
                try date.place(task, at: target, resize: resize, device: device)
                return .date(date)
            }
            switch target {
            case .tray: throw PersonalTaskDate.Issue.invalidRange
            case .allDay(let day), .calendarDay(let day):
                return .date(try PersonalTaskDate(task, in: owner, today: day))
            case .timed(let day, let minute):
                guard (0..<1440).contains(minute), minute.isMultiple(of: 15) else { throw PersonalTaskDate.Issue.invalidRange }
                var date = try PersonalTaskDate(task, in: owner, today: day)
                date.setMode(.instant, device: device)
                try date.setTime(minute: minute)
                return .date(date)
            }
        }
    }
}
