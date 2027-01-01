import Foundation

extension AccountWorkspace {
    public var matrixVisible: Bool {
        guard state.schema == 3 else { return state.schema == 1 || state.schema == 2 }
        return preferencePayload("desktopFeatures")?["value"]?["rail"]?.array?.contains(.string("matrix")) ?? true
    }
}

/// The account owns one versioned rule set. Retain the entire source so
/// presets cannot overwrite unrelated presentation or arrangement fields.
public struct PersonalMatrixRules: Equatable, Sendable {
    public enum Action: Sendable {
        case simple, complex, toggleCompleted
        case arrange(Int, ArrangementChange)
        case swap(Int, Int)
        case move(Placement)
        case edit(PersonalMatrixEdit)
    }

    public enum Grouping: String, CaseIterable, Sendable { case project, date, tag, priority, none }
    public enum Order: String, Sendable { case date, title, tag, priority, manual }
    public enum ArrangementChange: Sendable { case group(Grouping), sort(Order), reset }
    public let presentationEnabled, filtersEnabled: Bool
    public let session: UUID
    let key: RecordKey
    let generation: String
    let schema: Int64
    let original: WireValue?
    var value: WireValue { original ?? Self.defaults }
    public var showCompleted: Bool { value["showCompleted"] == .bool(true) }
    var quadrants: [WireValue] { value["quadrants"]?.array ?? [] }

    public init?(_ workspace: AccountWorkspace) {
        guard workspace.matrixVisible, let key = try? RecordKey(profile: workspace.profile, scope: .personal,
                                                                kind: "matrixSettings", id: "matrix") else { return nil }
        self.key = key
        filtersEnabled = workspace.state.schema == 3 && workspace.supportsMatrixFilters
        presentationEnabled = workspace.state.schema == 3 && workspace.supportsMatrixPresentation
        generation = workspace.state.generation
        session = workspace.session
        schema = workspace.state.schema
        original = schema == 2 ? workspace.state.localMatrix : workspace.state.records[key]?.payload
        guard original != .null else { return nil }
    }

    func supported(filters: Bool, presentation: Bool) -> Bool {
        quadrants.allSatisfy { (filters || $0["scope"] == nil) && (presentation || $0["presentation"] == nil) }
    }

    func supports(_ action: Action, presentation: Bool) -> Bool {
        switch action {
        case .arrange, .move: return presentationEnabled == (schema == 3 && presentation)
        case .edit, .swap, .toggleCompleted, .simple, .complex: return true
        }
    }

    public func canEdit(in owner: AccountWorkspace) -> Bool {
        schema >= 2 && owner.state.schema == schema && owner.session == session && owner.state.generation == generation
            && owner.profile == key.profile
            && owner.matrixVisible && !owner.state.paused
            && supported(filters: owner.supportsMatrixFilters, presentation: owner.supportsMatrixPresentation)
    }

    static let priorities: [Int64] = [5, 3, 1, 0]
    private static let defaults: WireValue = .object([
        "showCompleted": .bool(true), "quadrants": .array(priorities.enumerated().map { index, priority in
            .object(["level": .integer(Int64(index + 1)), "name": .string(""), "emoji": .string(""),
                     "priority": .array([.integer(priority)]), "dates": .array([]), "sort": .string("date"),
                     "manualOrder": .array([])])
        })
    ])
    private static let resetScope: WireValue = .object([
        "projectIds": .array([]), "folderIds": .array([]), "tagIds": .array([]), "types": .array([]),
        "tagged": .bool(false), "untagged": .bool(false)
    ])

    func applying(_ action: Action) throws -> WireValue {
        guard var fields = value.object else { throw ReplicaError.staleRecord }
        switch action {
        case .toggleCompleted: fields["showCompleted"] = .bool(!showCompleted)
        case let .swap(source, destination):
            // Level identifies the rule. Position is its index in the array.
            var cards = quadrants
            guard schema >= 2, source != destination,
                  let a = cards.firstIndex(where: { $0["level"]?.integer == Int64(source) }),
                  let b = cards.firstIndex(where: { $0["level"]?.integer == Int64(destination) })
            else { throw ReplicaError.staleRequest }
            cards.swapAt(a, b)
            fields["quadrants"] = .array(cards)
        case let .edit(draft): fields["quadrants"] = try draft.replacing(in: self)
        case let .arrange(level, change):
            fields["quadrants"] = try changing(level, change: change)
        case let .move(placement):
            guard placement.session == session, placement.generation == generation, placement.profile == key.profile,
                  try placement.original?.encoded() == original?.encoded() else { throw ReplicaError.staleRequest }
            if placement.transfer?.ranks != false {
                fields["quadrants"] = try changing(placement.level, change: .reset, placing: placement)
            }
        case .simple, .complex:
            let simple: Bool
            if case .simple = action { simple = true } else { simple = false }
            fields["quadrants"] = .array(try quadrants.map { quadrant in
                guard var rule = quadrant.object, let level = quadrant["level"]?.integer, (1...4).contains(level) else {
                    throw ReplicaError.staleRecord
                }
                let priorities = simple ? [Self.priorities[Int(level) - 1]] : level <= 2 ? [5, 3] : [1, 0]
                let dates = simple ? [] : level % 2 == 1 ? ["overdue", "today", "tomorrow"] : ["undated", "later"]
                rule["priority"] = .array(priorities.map(WireValue.integer))
                rule["dates"] = .array(dates.map(WireValue.string))
                if rule["scope"] != nil { rule["scope"] = Self.resetScope }
                return .object(rule)
            })
        }
        let payload = WireValue.object(fields)
        if case .edit = action, try !Contract.load(3).acceptsPayload("matrixSettings", payload) {
            throw PersonalMatrixEdit.Issue.options
        }
        return payload
    }
}

public struct PersonalMatrix: Sendable {
    public enum Section: Hashable, Sendable {
        case pinned, open, closed, undated, overdue, today, tomorrow, week, later, notes, untagged
        case priority(Int64), project(String, String), tag(String, String)
    }
    public struct Row: Identifiable, Sendable {
        public var id: RecordKey { record.key }
        public let record: AccountRecord
        public let projectName: String
        public let inbox: Bool
        public let start: AccountDay?
        public let depth: Int
        public let hasChildren: Bool
        public let section: Section
    }
    public struct Quadrant: Identifiable, Sendable {
        public let id: Int
        public let name: String
        public let emoji: String
        public let rows: [Row]
        public let showSections: Bool
        public let arrangement: PersonalMatrixRules.Arrangement
    }
    public let rules: PersonalMatrixRules
    public let quadrants: [Quadrant]
    let owner: AccountWorkspace
    let clock: AccountClock
    let now: Date
    let folded: Set<String>

    public init?(_ workspace: AccountWorkspace, clock: AccountClock = AccountClock(zone: .current), now: Date = Date(),
                 folded: Set<String> = []) {
        guard let rules = PersonalMatrixRules(workspace) else { return nil }
        self.rules = rules
        self.owner = workspace
        self.clock = clock
        self.now = now
        self.folded = folded
        let records = workspace.state.planningRecords.filter { !$0.deleted && $0.key.scope == .personal }
        let projects = Dictionary(uniqueKeysWithValues: records.filter {
            $0.key.kind == "project" && $0.payload["archived"] != .bool(true)
        }.map { ($0.key.id, $0) })
        let tags = records.filter { $0.key.kind == "tag" }.sorted(by: PersonalTag.precedes)
        let ranks = Dictionary(uniqueKeysWithValues: tags.enumerated().map { ($0.element.key.id, $0.offset) })
        let tasks = records.compactMap { row -> Task? in
            guard row.key.kind == "task", row.payload["lifecycle"] == .string("active"),
                  row.payload["status"] == .string("open") || rules.showCompleted && row.isCompleted,
                  let project = row.projectID.flatMap({ projects[$0] }) else { return nil }
            let ids = row.payload["tagIds"]?.array?.compactMap(\.string) ?? []
            return Task(record: row, project: project, schedule: row.schedule(clock: clock), tags: ids,
                        tagRanks: ids.compactMap { ranks[$0] }.sorted())
        }
        let day = clock.local(now).day
        quadrants = rules.quadrants.compactMap { rule in
            guard let scope = Scope(rule, today: day, firstWeekday: workspace.firstWeekday) else { return nil }
            return scope.project(tasks, tags: tags, today: day, folded: folded)
        }
    }

    struct Task {
        let record: AccountRecord
        let project: AccountRecord
        let schedule: AccountSchedule?
        let tags: [String]
        let tagRanks: [Int]
        var id: String { record.key.id }
        var priority: Int64 { record.payload["priority"]?.integer ?? 0 }
    }
}

extension PersonalMatrix {
    struct Scope {
        let level: Int
        let name: String
        let emoji: String
        let projects, folders, types, tags: Set<String>
        let tagged, untagged: Bool
        let priorities: Set<Int64>
        let arrangement: PersonalMatrixRules.Arrangement
        var group: String { arrangement.group.rawValue }
        var order: String { arrangement.order.rawValue }
        let ranks: [String: Int]
        let recurring, undated, overdue: Bool
        let dateRanges: [ClosedRange<Int>]
        let anyDate: Bool

        init?(_ rule: WireValue, today: AccountDay, firstWeekday: Int) {
            guard let level = rule["level"]?.integer, let layout = PersonalMatrixRules.Arrangement(rule) else { return nil }
            self.arrangement = layout
            self.level = Int(level)
            name = rule["name"]?.string ?? ""
            emoji = rule["emoji"]?.string ?? ""
            priorities = Set(rule["priority"]?.array?.compactMap(\.integer) ?? [])
            let scope = rule["scope"]
            func strings(_ key: String) -> Set<String> { Set(scope?[key]?.array?.compactMap(\.string) ?? []) }
            projects = strings("projectIds")
            folders = strings("folderIds")
            types = strings("types")
            tags = strings("tagIds")
            tagged = scope?["tagged"] == .bool(true)
            untagged = scope?["untagged"] == .bool(true)
            var positions = [String: Int]()
            for (index, id) in layout.ids.enumerated() { positions[id] = index }
            ranks = positions

            let dates = strings("datePresets").union(rule["dates"]?.array?.compactMap(\.string) ?? [])
            let span = scope?["dateSpan"]
            recurring = dates.contains("recurring")
            undated = dates.contains("undated")
            overdue = dates.contains("overdue")
            anyDate = dates.isEmpty && span == nil
            var ranges = [ClosedRange<Int>]()
            let week = -((today.weekday - (firstWeekday - 1) + 7) % 7)
            for date in dates {
                switch date {
                case "today": ranges.append(0...0)
                case "tomorrow": ranges.append(1...1)
                case "later": ranges.append(2...Int.max)
                case "thisWeek": ranges.append(week...(week + 6))
                case "nextWeek": ranges.append((week + 7)...(week + 13))
                case "thisMonth": ranges.append(today.days(until: today.monthStart)...today.days(until: today.monthEnd))
                case "nextMonth":
                    if let first = today.monthStart.shifted(months: 1) {
                        ranges.append(today.days(until: first)...today.days(until: first.monthEnd))
                    }
                default: break
                }
            }
            if let span {
                let low = span["from"]?.integer.map(Int.init) ?? Int.min
                let high = span["to"]?.integer.map(Int.init) ?? Int.max
                if low <= high { ranges.append(low...high) }
            }
            dateRanges = ranges
        }

        var unrestricted: Bool { projects.isEmpty && folders.isEmpty }

        func includes(_ project: AccountRecord) -> Bool {
            if unrestricted { return project.payload["showInSmartLists"] != .bool(false) }
            return projects.contains(project.key.id) || project.payload["groupId"]?.string.map(folders.contains) == true
        }

        func destination(in owner: AccountWorkspace, projects: [AccountRecord]) -> AccountRecord? {
            let preferred = owner.preferencePayload("captureDefaults")?["value"]?["projectId"]?.string
            let target = projects.first { $0.key.id == preferred } ?? projects.first(where: \.isInbox)
            if let target, includes(target), unrestricted || self.projects.contains(target.key.id) { return target }
            return projects.filter(includes).min(by: PersonalTag.precedes)
        }

        var creationOffset: Int? {
            var choices = dateRanges.map { min(max(0, $0.lowerBound), $0.upperBound) }
            if overdue { choices.append(-1) }
            return choices.filter { $0 >= 0 }.min() ?? choices.max()
        }

        func matches(_ task: Task, today: AccountDay) -> Bool {
            if !priorities.isEmpty && (task.record.isNote || !priorities.contains(task.priority)) { return false }
            guard includes(task.project) else { return false }
            if types.count == 1 && !types.contains(task.record.isNote ? "note" : "task") { return false }
            if tagged || untagged || !tags.isEmpty {
                guard task.tags.isEmpty ? untagged : tagged || !tags.isDisjoint(with: task.tags) else { return false }
            }
            return matchesDate(task, today: today)
        }

        func matchesDate(_ task: Task, today: AccountDay) -> Bool {
            if anyDate || recurring && task.record.occurrence != nil { return true }
            guard let schedule = task.schedule else { return undated }
            let first = today.days(until: schedule.start.day), last = today.days(until: schedule.lastDay)
            return overdue && last < 0 || dateRanges.contains { last >= $0.lowerBound && first <= $0.upperBound }
        }

        func precedes(_ a: Task, _ b: Task) -> Bool {
            let left = ranks[a.id] ?? Int.max, right = ranks[b.id] ?? Int.max
            if left != right { return left < right }
            switch order {
            case "date" where a.schedule?.start != b.schedule?.start:
                guard let first = a.schedule?.start else { return false }
                return b.schedule.map { first < $0.start } ?? true
            case "priority" where a.priority != b.priority: return a.priority > b.priority
            case "title":
                let comparison = (a.record.title ?? "").localizedCaseInsensitiveCompare(b.record.title ?? "")
                if comparison != .orderedSame { return comparison == .orderedAscending }
            case "tag" where a.tagRanks != b.tagRanks:
                for (x, y) in zip(a.tagRanks, b.tagRanks) where x != y { return x < y }
                return a.tagRanks.count > b.tagRanks.count
            default: break
            }
            return PersonalTag.precedes(a.record, b.record)
        }

        private struct Heading {
            let section: Section
            let band: Int
            let rank: Int64
            let id: String
            init(_ section: Section, _ band: Int, _ rank: Int64 = 0, _ id: String = "") {
                self.section = section
                self.band = band
                self.rank = rank
                self.id = id
            }
            func precedes(_ other: Heading) -> Bool {
                if band != other.band { return band < other.band }
                if rank != other.rank { return rank < other.rank }
                return id.utf16.lexicographicallyPrecedes(other.id.utf16)
            }
        }

        private func heading(_ task: Task, tags: [AccountRecord], today: AccountDay) -> Heading {
            if task.record.isCompleted { return Heading(.closed, 4) }
            if task.record.payload["pinned"] == .bool(true) { return Heading(.pinned, 0) }
            if group == "project" {
                let list = task.project
                return Heading(.project(list.key.id, list.payload["name"]?.string ?? ""), 1, list.rank ?? 0, list.key.id)
            }
            if group == "tag" {
                guard let index = task.tagRanks.first else { return Heading(.untagged, 2) }
                let tag = tags[index]
                return Heading(.tag(tag.key.id, tag.payload["name"]?.string ?? ""), 1, Int64(index))
            }
            if group == "none" { return Heading(.open, 1) }
            if task.record.isNote { return Heading(.notes, 3) }
            if group == "priority" { return Heading(.priority(task.priority), 1, -task.priority) }
            guard let timing = task.schedule else { return Heading(.undated, 1, 5) }
            if timing.lastDay < today { return Heading(.overdue, 1) }
            switch today.days(until: timing.start.day) {
            case ...0: return Heading(.today, 1, 1)
            case 1: return Heading(.tomorrow, 1, 2)
            case 2...7: return Heading(.week, 1, 3)
            default: return Heading(.later, 1, 4)
            }
        }

        func project(_ tasks: [Task], tags: [AccountRecord], today: AccountDay, folded: Set<String>) -> Quadrant {
            let matches = tasks.filter { self.matches($0, today: today) }.sorted(by: precedes)
            let ids = Set(matches.map(\.id))
            let tree = Dictionary(grouping: matches) { task -> String? in
                guard let id = task.record.payload["parentId"]?.string, ids.contains(id) else { return nil }
                return id
            }
            // Only roots determine the section. Keep sibling order from the
            // selected arrangement and attach matching children in tree order.
            let roots = (tree[nil] ?? []).map { ($0, heading($0, tags: tags, today: today)) }
                .sorted { $0.1.precedes($1.1) }
            var stack = roots.reversed().map { ($0.0, 0, $0.1.section) }
            var rows = [Row]()
            while let (task, depth, section) = stack.popLast() {
                let nested = tree[task.id] ?? []
                rows.append(Row(record: task.record, projectName: task.project.payload["name"]?.string ?? "",
                                inbox: task.project.isInbox, start: task.schedule?.start.day, depth: depth,
                                hasChildren: !nested.isEmpty, section: section))
                if !folded.contains(task.id) {
                    for child in nested.reversed() { stack.append((child, depth + 1, section)) }
                }
            }
            return Quadrant(id: level, name: name, emoji: emoji, rows: rows,
                            showSections: group != "none" || rows.contains { $0.section != .open }, arrangement: arrangement)
        }
    }
}

extension PersonalMatrix {
    public enum CreationIssue: Error, Sendable { case title, destination, notePriority, conditions }

    // Creation uses the quadrant and the two capture preferences, without
    // inheriting Quick Add's tags, date, reminders or insertion position.
    static func create(in owner: AccountWorkspace, rules: PersonalMatrixRules, level: Int, title: String,
                       clock: AccountClock, now: Date) throws -> AccountRecord {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.unicodeScalars.count <= 1024 else { throw CreationIssue.title }
        let today = clock.local(now).day
        guard let current = PersonalMatrixRules(owner), current.session == rules.session, current.key == rules.key,
              current.schema == rules.schema, current.generation == rules.generation, !owner.state.paused,
              try current.original?.encoded() == rules.original?.encoded(),
              let rule = current.quadrants.first(where: { $0["level"] == .integer(Int64(level)) }),
              let scope = Scope(rule, today: today, firstWeekday: owner.firstWeekday) else { throw ReplicaError.staleRecord }

        let records = owner.state.records.values.filter { !$0.deleted && $0.key.scope == .personal }
        let projects = records.filter { $0.key.kind == "project" && $0.payload["archived"] == .bool(false) }
        guard let project = scope.destination(in: owner, projects: projects) else { throw CreationIssue.destination }

        let noteList = project.payload["listType"] == .string("note")
        let note = scope.types.count == 1 ? scope.types.contains("note") : noteList
        if note && !scope.priorities.isEmpty { throw CreationIssue.notePriority }
        let priority = scope.priorities.max() ?? (note || noteList ? 0 : owner.defaultPriority.rawValue)
        var fields: [String: WireValue] = [
            "projectId": .string(project.key.id), "title": .string(text), "content": .string(""),
            "priority": .integer(priority), "status": .string("open"), "lifecycle": .string("active"),
            "sortOrder": .string("0"), "completedAt": .null, "schedule": .null,
            "checklist": .array([]), "reminders": .array([])
        ]
        if let days = scope.creationOffset {
            guard let day = today.adding(days: days) else { throw CreationIssue.conditions }
            fields["schedule"] = .object(["mode": .string("allDay"), "start": .string(day.value),
                                          "due": .null, "timeZone": .null])
        }
        var tags: [String] = []
        if rules.schema >= 2 {
            let available = records.filter { $0.key.kind == "tag" }
            if scope.tagged {
                if let first = available.min(by: PersonalTag.precedes) { tags = [first.key.id] }
            } else if !scope.tags.isEmpty {
                let ids = Set(available.map(\.key.id))
                if let first = rule["scope"]?["tagIds"]?.array?.compactMap(\.string).first(where: ids.contains) {
                    tags = [first]
                }
            }
            fields["tagIds"] = .array(tags.map(WireValue.string))
            fields["parentId"] = .null
            fields["columnId"] = .null
            fields["cardOrder"] = .string("0")
            fields["siblingOrder"] = .string("0")
        }
        if rules.schema == 3 {
            fields["itemType"] = .string(note ? "note" : "task")
            fields["pinned"] = .bool(false)
            fields["progress"] = .integer(0)
        }
        let row = try AccountRecord(image: .object([
            "kind": .string("task"), "entityId": .string(UUID().uuidString.lowercased()),
            "schemaVersion": .integer(rules.schema), "version": .string("1"),
            "deleted": .bool(false), "payload": .object(fields)
        ]), profile: owner.profile, contract: Contract.load(rules.schema))
        let task = Task(record: row, project: project, schedule: row.schedule(clock: clock), tags: tags, tagRanks: [])
        guard scope.matches(task, today: today) else { throw CreationIssue.conditions }
        return row
    }
}

extension PersonalMatrixRules {
    public struct Arrangement: Sendable {
        public let group: Grouping
        public let order: Order
        let ids: [String]
        public var hasOrder: Bool { !ids.isEmpty }

        init?(_ quadrant: WireValue) {
            let layout = quadrant["presentation"]
            guard let sort = quadrant["sort"]?.string,
                  let group = Grouping(rawValue: layout?["groupBy"]?.string ?? (sort == "date" ? "date" : "none")),
                  let order = Order(rawValue: layout?["orderBy"]?.string ?? sort) else { return nil }
            self.group = group
            self.order = order
            let saved = layout?["orders"]?.array?.first {
                $0["groupBy"] == .string(group.rawValue) && $0["orderBy"] == .string(order.rawValue)
            }
            let source = layout == nil && order == .manual ? quadrant["manualOrder"] : saved?["taskIds"]
            ids = source?.array?.compactMap(\.string) ?? []
        }

        public func orders(presentation: Bool) -> [Order] {
            if !presentation { return [.date, .priority, .title, .manual] }
            return [.date, .title, .tag, .priority] + (order == .manual ? [.manual] : [])
        }
    }

    public struct Placement: Sendable {
        let profile: ProfileID
        let session: UUID
        let generation: String
        let original: WireValue?
        let level: Int
        let selection: [AccountRecord]
        let ids: [String]
        var transfer: PersonalMatrixTransfer?
        public var showsInsertion: Bool { transfer?.ranks ?? true }

        public func acceptsDrop(now: Date, clock: AccountClock, folded: Set<String>) -> Bool {
            guard let transfer else { return true }
            return transfer.folded == folded && transfer.clock.zone == clock.zone &&
                clock.local(now).day == transfer.clock.local(transfer.now).day
        }

        func validate(in state: ReplicaSnapshot) throws {
            let selected = Set(selection.map(\.key))
            let visible = state.planningRecords.filter { selected.contains($0.key) }
            guard visible.count == selected.count else { throw ReplicaError.staleRecord }
            for before in selection {
                guard let current = visible.first(where: { $0.key == before.key }),
                      current.occurrence == before.occurrence,
                      try current.payload.encoded() == before.payload.encoded() else { throw ReplicaError.staleRecord }
            }
        }
    }

    // Preserve all inactive combinations and legacy order fields. On the
    // first change of arrangement, carry a legacy Manual order into its pair.
    private func changing(_ level: Int, change: ArrangementChange, placing: Placement? = nil) throws -> WireValue {
        var all = quadrants
        guard schema >= 2, let i = all.firstIndex(where: { $0["level"] == .integer(Int64(level)) }),
              var rule = all[i].object, let layout = Arrangement(all[i]) else { throw ReplicaError.staleRecord }
        var group = layout.group, order = layout.order
        var replacement: [String]?
        switch change {
        case let .group(value):
            guard presentationEnabled else { throw ReplicaError.staleRecord }
            if value == group { return .array(all) }
            group = value
        case let .sort(value):
            guard layout.orders(presentation: presentationEnabled).contains(value) else { throw ReplicaError.staleRecord }
            if value == order { return .array(all) }
            order = value
        case .reset:
            if let placing {
                guard (order != .title || placing.transfer != nil && layout.hasOrder),
                      presentationEnabled || order == .manual else { throw ReplicaError.staleRecord }
                replacement = placing.ids
            } else {
                if presentationEnabled && !layout.hasOrder { return .array(all) }
                replacement = []
            }
        }

        if !presentationEnabled {
            guard rule["presentation"] == nil else { throw ReplicaError.staleRecord }
            rule["sort"] = .string(order.rawValue)
            if let replacement { rule["manualOrder"] = .array(replacement.map(WireValue.string)) }
        } else if let replacement, order == .manual, rule["presentation"] == nil {
            rule["manualOrder"] = .array(replacement.map(WireValue.string))
        } else {
            var presentation = rule["presentation"]?.object ?? [:]
            var orders = presentation["orders"]?.array ?? []
            func entry(_ group: Grouping, _ order: Order, ids: [String]) -> WireValue {
                .object(["groupBy": .string(group.rawValue), "orderBy": .string(order.rawValue),
                         "taskIds": .array(ids.map(WireValue.string))])
            }
            if rule["presentation"] == nil, layout.order == .manual, layout.hasOrder {
                orders.append(entry(layout.group, layout.order, ids: layout.ids))
            }
            if let replacement {
                orders.removeAll { $0["groupBy"] == .string(group.rawValue) && $0["orderBy"] == .string(order.rawValue) }
                if !replacement.isEmpty { orders.append(entry(group, order, ids: replacement)) }
                if order == .manual { rule["manualOrder"] = .array(replacement.map(WireValue.string)) }
            }
            presentation["groupBy"] = .string(group.rawValue)
            presentation["orderBy"] = .string(order.rawValue)
            presentation["orders"] = .array(orders)
            rule["presentation"] = .object(presentation)
            rule["sort"] = .string(order == .tag ? "date" : order.rawValue)
        }
        all[i] = .object(rule)
        return .array(all)
    }
}

extension PersonalMatrix {
    /// In-quadrant rearrangement only stages the settings. The displayed
    /// tree supplies the order, with absent ranks retained at the end.
    public func placement(level: Int, moving keys: Set<RecordKey>, before target: RecordKey?) -> PersonalMatrixRules.Placement? {
        guard rules.schema >= 2, !keys.isEmpty, let card = quadrants.first(where: { $0.id == level }) else { return nil }
        let layout = card.arrangement
        guard layout.order != .title, rules.presentationEnabled || layout.order == .manual else { return nil }
        let selected = card.rows.filter { keys.contains($0.id) }
        guard selected.count == keys.count else { return nil }
        if let target {
            guard let row = card.rows.first(where: { $0.id == target }), selected.allSatisfy({
                $0.section == row.section && $0.record.payload["parentId"] == row.record.payload["parentId"]
            }) else { return nil }
        } else if layout.group != .none && layout.order != .manual { return nil }
        var ids = card.rows.filter { !keys.contains($0.id) }.map(\.id.id)
        let index = target.flatMap { ids.firstIndex(of: $0.id) } ?? ids.endIndex
        ids.insert(contentsOf: selected.map(\.id.id), at: index)
        var seen = Set(ids)
        for id in layout.ids where seen.insert(id).inserted { ids.append(id) }
        return PersonalMatrixRules.Placement(profile: rules.key.profile, session: rules.session, generation: rules.generation,
                                             original: rules.original, level: level, selection: selected.map(\.record), ids: ids)
    }
}
