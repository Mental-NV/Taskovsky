import Foundation
import TaskovskySync

/// This file is private to a database directory and never participates in sync.
/// Only personal lists are supported here. A shared copy needs its own scope.
struct AccountNavigation: Equatable, Codable {
    private let origin: String
    private let account: UUID
    private let generation: String
    private(set) var project: String
    private(set) var closedView: ClosedTaskView?
    private(set) var tag: String?
    private var tagsFolded: Bool?
    var tagsExpanded: Bool {
        get { tagsFolded != true }
        set { tagsFolded = !newValue }
    }
    private(set) var smartView: PersonalSmartView?
    private var smartVisibility: Set<PersonalSmartView>?
    var boardDisplay: AccountBoardDisplay?
    private var display: AccountListDisplay?
    var listDisplay: AccountListDisplay {
        get { display ?? .init() }
        set { display = newValue }
    }
    private var smartEntries: AccountSmartPreferences?
    var smartPreferences: AccountSmartPreferences {
        get { smartEntries ?? AccountSmartPreferences(legacy: smartVisibility) }
        set { smartEntries = newValue; smartVisibility = nil }
    }
    var route: PersonalSmartRoute? {
        smartView.map(PersonalSmartRoute.tasks) ?? closedView.map(PersonalSmartRoute.closed)
    }
    private var matrixVisible: Bool?
    var inMatrix: Bool { matrixVisible == true }
    var isProject: Bool { tag == nil && smartView == nil && closedView == nil && !inCalendar && !inMatrix && searchQuery == nil }

    private var foldedDates: Set<String>?
    private var foldedSections: [String: Set<String>]?
    private var foldedSmartSections: [String: Set<String>]?
    var foldedCompletionDays: Set<String> { foldedDates ?? [] }
    private(set) var selected: String?
    private var previous: String?
    private var next: String?
    private var index: Int?
    private(set) var folded = Set<String>()
    private(set) var anchor: String?
    private(set) var offset: Double = 0
    var sidebarFolded = false
    var sidebarWidth: Double = 242
    var detailRatio: Double = 0.8
    var normalFrame: CGRect?
    var taskFrames: [String: CGRect]?
    // Optional keys preserve views saved before the account Calendar existed.
    private var timelineViews: [String: PersonalProjectTimeline.Viewport]?
    private var timelineDisplays: [String: AccountTimelineDisplay]?
    var timelineDisplay: AccountTimelineDisplay {
        get { timelineDisplays?[project] ?? .init() }
        set {
            if timelineDisplays == nil { timelineDisplays = [:] }
            timelineDisplays?[project] = newValue
        }
    }
    func timelinePage(_ timeline: PersonalProjectTimeline) -> PersonalProjectTimeline.Page {
        let display = timelineDisplay
        return timeline.page(projectViewport(timeline), includingCompleted: showsCompleted,
                             group: display.group, checklist: display.checklist)
    }
    private var timelineNumberedDays: Set<String>?
    var timelineShowsWeekdays: Bool {
        get { timelineNumberedDays?.contains(project) != true }
        set {
            if newValue { timelineNumberedDays?.remove(project) }
            else {
                if timelineNumberedDays == nil { timelineNumberedDays = [] }
                timelineNumberedDays?.insert(project)
            }
        }
    }
    func projectViewport(_ timeline: PersonalProjectTimeline) -> PersonalProjectTimeline.Viewport {
        timelineViews?[project] ?? .init(timeline.today)
    }
    mutating func setProjectViewport(_ next: PersonalProjectTimeline.Viewport) {
        if timelineViews == nil { timelineViews = [:] }
        timelineViews?[project] = next
    }

    private var calendarVisible: Bool?
    private var calendarDate: String?
    private var timelineMode: String?
    private var timelineDays: Int?
    private var timelineWeeks: Int?
    private var calendarZones: AccountCalendarZones?
    var timelineZones: AccountCalendarZones {
        get { calendarZones?.normalized(for: .current) ?? .init() }
        set { calendarZones = newValue.normalized(for: .current) }
    }
    private var calendarDisplay: AccountCalendarDisplay?
    var calendarOptions: AccountCalendarDisplay {
        get { calendarDisplay ?? .init() }
        set { calendarDisplay = newValue }
    }
    private var calendarActivity: AccountCalendarActivity?
    var activityLayers: AccountCalendarActivity {
        get { calendarActivity ?? .init() }
        set { calendarActivity = newValue }
    }
    private var calendarCountdowns: Bool?
    var showCountdowns: Bool {
        get { calendarCountdowns ?? true }
        set { calendarCountdowns = newValue }
    }
    private var calendarNavigation: Bool?
    private var excludedCalendarLists: Set<String>?
    var calendarSidebar: Bool {
        get { calendarNavigation ?? true }
        set { calendarNavigation = newValue }
    }
    var hiddenCalendars: Set<String> {
        get { excludedCalendarLists ?? [] }
        set { excludedCalendarLists = newValue }
    }
    var hourOffset: Double?
    private var weekNumbers: Bool?
    var showWeekNumbers: Bool {
        get { weekNumbers == true }
        set { weekNumbers = newValue }
    }
    private var arrangement: AccountArrange.Options?
    var arrange: AccountArrange.Options {
        get { arrangement ?? .init() }
        set { arrangement = newValue }
    }

    var timeline: AccountTimeline {
        AccountTimeline(timelineMode.flatMap(AccountTimeline.Mode.init(rawValue:)) ?? .week,
                        days: timelineDays ?? 3, weeks: timelineWeeks ?? 2)
    }

    private var futureDates: Bool?
    var showFuture: Bool { futureDates == true }
    mutating func setFuture(_ visible: Bool) { futureDates = visible }
    private(set) var filterID: String?
    var filtersFolded: Bool?
    private(set) var searchQuery: String?
    private(set) var searchSelection: String?
    private var savedFilters: AccountSearch.Filters?
    var filters: AccountSearch.Filters { savedFilters ?? .init() }
    private var spellingDisabled: Bool?
    var checksSpelling: Bool { spellingDisabled != true }
    mutating func toggleSpelling() { spellingDisabled = checksSpelling ? true : nil }

    private var recentEmoji: [String]?
    var explainedNoteList: Bool?
    private var hideCompleted: Bool?
    // Older profiles stored just the current fold. Resolve that value on
    // the next projection, when both the list and its grouping are known.
    private var foldCompleted: Bool?
    private var completionHeading: String?
    private var completionLimit: Int?
    var showsCompleted: Bool { hideCompleted != true }
    var completedFolded: Bool {
        guard let completionHeading else { return foldCompleted == true }
        return foldedSections?[project]?.contains(completionHeading) == true
    }
    mutating func toggleCompleted() { hideCompleted = showsCompleted }
    mutating func foldHistory() {
        guard let completionHeading else { return }
        if completedFolded { revealCompleted() }
        else {
            if foldedSections == nil { foldedSections = [:] }
            foldedSections?[project, default: []].insert(completionHeading)
        }
    }
    mutating func revealCompleted() {
        if let completionHeading { foldedSections?[project]?.remove(completionHeading) }
        else { foldCompleted = false }
    }
    mutating func loadOlder() { completionLimit = (completionLimit ?? 5) + 50 }
    private var listDetails: Bool?
    var showsDetails: Bool { listDetails == true }
    mutating func toggleDetails() { listDetails = !showsDetails }
    var listIcons: [String] { recentEmoji ?? [] }

    mutating func rememberIcon(_ glyph: String) {
        guard let catalog = ListIconCatalog.shared, catalog.icon(glyph) != nil else { return }
        recentEmoji = catalog.recent([glyph] + listIcons).map(\.glyph)
    }

    private var recentTimeZones: [String]?
    var taskZones: [String] { recentTimeZones ?? [] }

    mutating func rememberZone(_ id: String) {
        guard !id.isEmpty, TimeZone(identifier: id) != nil else { return }
        recentTimeZones = [id] + taskZones.filter { $0 != id }.prefix(4)
    }

    private var recentWords: [String]?
    var history: [String] { recentWords ?? [] }

    mutating func remember(_ query: String) {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        recentWords = [words] + history.filter {
            $0.compare(words, options: [.literal, .caseInsensitive]) != .orderedSame
        }.prefix(7)
    }

    mutating func clearHistory() { recentWords = nil }

    mutating func openFilter(_ filter: PersonalSavedFilter, task: String? = nil) {
        guard let rule = filter.rule else { return }
        search(rule.words, task: task)
        filterID = filter.id
        filtersFolded = false
    }

    mutating func reconcileFilter(in owner: AccountWorkspace, lists: PersonalLists) {
        guard let filterID else { return }
        guard let item = PersonalSavedFilter.all(in: owner).first(where: { $0.id == filterID }), item.rule != nil else {
            let hidden = smartPreferences.hidesInbox(owner.inbox, in: lists)
            open(hidden ? lists.defaultProjectID ?? owner.inbox : owner.inbox)
            return
        }
        let folded = filtersFolded
        openFilter(item, task: searchSelection)
        filtersFolded = folded
    }

    func results(_ index: AccountSearch, clock: AccountClock = AccountClock(zone: .current), now: Date = Date()) -> [AccountSearch.Hit] {
        guard let query = searchQuery else { return [] }
        if let filterID {
            return index.results(saved: filterID, completed: showsCompleted, clock: clock, now: now)
        }
        return index.results(query, filters: filters, clock: clock, now: now)
    }

    mutating func reconcileSearch(_ index: AccountSearch, clock: AccountClock = AccountClock(zone: .current), now: Date = Date()) {
        guard searchQuery != nil, let selected = searchSelection else { return }
        if !results(index, clock: clock, now: now).contains(where: { $0.id.searchID == selected }) {
            searchSelection = nil
        }
    }

    mutating func search(_ query: String?, task: String? = nil, filters: AccountSearch.Filters = .init()) {
        matrixVisible = nil
        filterID = nil
        savedFilters = query == nil || filters.isEmpty ? nil : filters.applied
        searchQuery = query
        searchSelection = task
        if query != nil {
            tag = nil
            smartView = nil
            closedView = nil
            calendarVisible = false
            select(nil, in: [])
        }
    }

    mutating func showMatrix() {
        search(nil)
        calendarVisible = false
        closedView = nil
        smartView = nil
        tag = nil
        matrixVisible = true
        select(nil, in: [])
        scroll(nil, by: 0)
    }

    mutating func foldMatrixTask(_ id: String, folded value: Bool) {
        if value { folded.insert(id) } else { folded.remove(id) }
    }

    var inCalendar: Bool { calendarVisible == true && calendarDay != nil }
    var calendarDay: AccountDay? { calendarDate.flatMap(AccountDay.init) }

    mutating func showCalendar(_ day: AccountDay, timeline: AccountTimeline? = nil) {
        if let timeline {
            timelineMode = timeline.mode.rawValue
            timelineDays = timeline.days
            timelineWeeks = timeline.weeks
        }
        search(nil)
        closedView = nil
        smartView = nil
        tag = nil
        calendarVisible = true
        calendarDate = day.value
        select(nil, in: [])
    }

    init(_ workspace: AccountWorkspace) {
        origin = workspace.profile.origin.value
        account = workspace.profile.account
        generation = workspace.state.generation
        project = workspace.inbox
    }

    func belongs(to workspace: AccountWorkspace) -> Bool {
        origin == workspace.profile.origin.value && account == workspace.profile.account
            && generation == workspace.state.generation
    }

    static func restore(_ workspace: AccountWorkspace) -> Self {
        let file = workspace.profileDirectory.appending(path: "mac-navigation.json")
        if let data = try? Data(contentsOf: file), var value = try? JSONDecoder().decode(Self.self, from: data),
           value.belongs(to: workspace) {
            // A fresh window starts at five unless a restored selection needs more.
            value.completionLimit = nil
            return value
        }
        return Self(workspace)
    }

    func persist(_ workspace: AccountWorkspace) throws {
        guard belongs(to: workspace) else { throw ReplicaError.wrongProfile }
        try JSONEncoder().encode(self).write(to: workspace.profileDirectory.appending(path: "mac-navigation.json"),
                                            options: .atomic)
    }

    mutating func open(_ id: String) {
        guard project != id || !isProject else { return }
        search(nil)
        calendarVisible = false
        smartView = nil
        closedView = nil
        tag = nil
        project = id
        foldCompleted = nil
        completionHeading = nil
        completionLimit = nil
        select(nil, in: [])
        scroll(nil, by: 0)
    }

    mutating func openTag(_ id: String) {
        search(nil)
        calendarVisible = false
        closedView = nil
        smartView = nil
        tagsExpanded = true
        tag = id
        select(nil, in: [])
        scroll(nil, by: 0)
    }

    mutating func openSmart(_ view: PersonalSmartView) {
        search(nil)
        calendarVisible = false
        closedView = nil
        tag = nil
        smartView = view
        select(nil, in: [])
        scroll(nil, by: 0)
    }

    mutating func openHistory(_ view: ClosedTaskView) {
        smartView = nil
        search(nil)
        calendarVisible = false
        tag = nil
        closedView = view
        select(nil, in: [])
        scroll(nil, by: 0)
    }

    mutating func toggleDate(_ section: PersonalTaskHistory.Section) {
        guard closedView == .completed else { return }
        var dates = foldedCompletionDays
        if !dates.insert(section.id).inserted {
            dates.remove(section.id)
        } else if section.rows.contains(where: { $0.id == selected }) {
            select(nil, in: [])
        }
        foldedDates = dates.isEmpty ? nil : dates
    }

    mutating func revealDate(of key: RecordKey, in history: PersonalTaskHistory) {
        guard closedView == .completed, let section = history.sections.first(where: { group in
            group.rows.contains { $0.record.key == key }
        }) else { return }
        foldedDates?.remove(section.id)
    }

    mutating func select(_ id: String?, in rows: [PersonalLists.Row]) {
        index = id.flatMap { id in rows.firstIndex { $0.id == id } }
        selected = index.map { rows[$0].id }
        previous = index.flatMap { $0 > 0 ? rows[$0 - 1].id : nil }
        next = index.flatMap { $0 + 1 < rows.count ? rows[$0 + 1].id : nil }
    }

    mutating func scroll(_ id: String?, by y: Double) {
        anchor = id
        offset = y
    }

    mutating func reveal(_ item: AccountRecord, in owner: AccountWorkspace) {
        guard let list = item.projectID else { return }
        open(list)
        if item.isCompleted { hideCompleted = nil; revealCompleted() }
        var cursor = item
        var seen = Set<String>()
        while let parent = owner.parent(of: cursor), seen.insert(parent.key.id).inserted {
            folded.remove(parent.key.id)
            cursor = parent
        }
        selected = item.key.id
    }

    mutating func toggle(_ id: String, in rows: [PersonalLists.Row]) {
        guard let start = rows.firstIndex(where: { $0.id == id }), let expanded = rows[start].expanded else { return }
        if !expanded { folded.remove(id); return }
        let children = rows.dropFirst(start + 1).prefix { $0.depth > rows[start].depth }
        if children.contains(where: { $0.id == selected }) { select(id, in: rows) }
        if children.contains(where: { $0.id == anchor }) { scroll(id, by: 0) }
        folded.insert(id)
    }

    func projectOrderRows(in projection: PersonalLists) -> [PersonalLists.Row] {
        showsCompleted
            ? projection.page(in: project, folded: folded, limit: completionLimit ?? 5, selected: selected).rows
            : projection.rows(in: project, folded: folded)
    }

    func taskSections(in projection: PersonalLists) -> [AccountTaskSection] {
        if let route, let order = projection.smartOrders[route], order.showsSections {
            return projection.headings(route, includingCompleted: showsCompleted).map { heading in
                AccountTaskSection(heading: heading, folded: foldedSmartSections?[route.name]?.contains(heading.id.localID) == true)
            }
        }
        guard isProject, let order = projection.orders[project], order.showsSections else { return [] }
        let rows = projectOrderRows(in: projection)
        return order.headings(rows).map { heading in
            AccountTaskSection(heading: heading, folded: foldedSections?[project]?.contains(heading.id.localID) == true)
        }
    }

    mutating func toggleSection(_ section: AccountTaskSection) {
        let key = section.heading.id.localID
        if let route {
            if foldedSmartSections == nil { foldedSmartSections = [:] }
            if section.folded { foldedSmartSections?[route.name]?.remove(key) }
            else {
                if section.heading.rows.contains(where: { $0.id == selected }) { select(nil, in: []) }
                foldedSmartSections?[route.name, default: []].insert(key)
            }
            return
        }
        if section.folded { foldedSections?[project]?.remove(key) }
        else {
            if section.heading.rows.contains(where: { $0.id == selected }) { select(nil, in: []) }
            if foldedSections == nil { foldedSections = [:] }
            foldedSections?[project, default: []].insert(key)
        }
    }

    func completedPage(in projection: PersonalLists) -> PersonalLists.Page? {
        guard isProject, showsCompleted, projection.boards[project] == nil, projection.timelines[project] == nil,
              projection.completedCount(in: project) > 0 else { return nil }
        return projection.page(in: project, folded: folded, limit: completionLimit ?? 5, selected: selected)
    }

    mutating func reconcile(_ projection: PersonalLists, inbox: String) -> [PersonalLists.Row] {
        if inMatrix { return [] }
        if !projection.entries.contains(where: { $0.id == project }) {
            let retainedDay = inCalendar ? calendarDay : nil
            let query = searchQuery, task = searchSelection, criteria = filters
            if filterID != nil || tag != nil || closedView != nil || smartView != nil { project = inbox } else { open(inbox) }
            if let retainedDay { showCalendar(retainedDay) }
            if let query, filterID == nil { search(query, task: task, filters: criteria) }
        }
        let rows: [PersonalLists.Row]
        if smartView != nil && projection.smart == nil ||
            smartView == .assigned && projection.smart?.supportsAssignments != true { open(inbox) }
        if let tag, !projection.tags.contains(where: { $0.key.id == tag }) {
            open(smartPreferences.hidesInbox(inbox, in: projection) ? projection.defaultProjectID ?? inbox : inbox)
        }
        if isProject {
            completionHeading = "completed-" + (projection.orders[project]?.group?.rawValue ?? "none")
            if let folded = foldCompleted {
                foldCompleted = nil
                if folded != completedFolded { foldHistory() }
            }
        }
        if let tag {
            rows = projection.rows(tag: tag, includingCompleted: showsCompleted)
        } else if let route, projection.smart != nil, projection.smartOrders[route]?.showsSections != true {
            rows = projection.rows(route, includingCompleted: showsCompleted, foldedDates: foldedCompletionDays)
        } else if isProject, let timeline = projection.timelines[project] {
            rows = timelinePage(timeline).rows
        } else if route == nil, let board = projection.boards[project] {
            rows = board.showingCompleted(showsCompleted).lanes.flatMap(\.cards)
        } else if route != nil || projection.orders[project]?.showsSections == true {
            var sections = taskSections(in: projection)
            if let selected, let index = sections.firstIndex(where: { group in
                group.folded && group.heading.rows.contains { $0.id == selected }
            }) {
                toggleSection(sections[index])
                sections[index] = AccountTaskSection(heading: sections[index].heading, folded: false)
            }
            rows = sections.flatMap(\.rows)
        } else if !completedFolded, let page = completedPage(in: projection) {
            completionLimit = page.limit
            rows = page.rows
        } else {
            rows = projection.rows(in: project, folded: folded)
        }
        let visible = Set(rows.map(\.id))
        if smartView == .assigned, let selected, !visible.contains(selected) {
            select(nil, in: [])
        }
        if selected != nil {
            let neighbor = [selected, next, previous].compactMap { $0 }.first(where: visible.contains)
            let fallback = rows.isEmpty ? nil : rows[min(max(0, index ?? 0), rows.count - 1)].id
            select(neighbor ?? fallback, in: rows)
        }
        if let anchor, !visible.contains(anchor) { scroll(selected, by: 0) }
        return rows
    }
}

struct AccountLayout {
    static func sidebarContentHeight(_ lists: PersonalLists?, smartCount: Int? = nil) -> Double {
        // Count the rendered headings, including empty and same-named folders.
        let rows = (lists?.entries.count ?? 0) + (smartCount ?? lists?.history?.sidebar.count ?? 0)
        return Double(56 + 36 * rows + 30 * (lists?.sections.count ?? 0))
    }

    static let rail: Double = 50
    let compact: Bool
    let docked: Bool
    let sidebar: Double
    let area: Double
    let detail: Double

    init(width: Double, folded: Bool, requested: Double, ratio: Double) {
        compact = width < 582
        docked = width >= 946
        let available = width - Self.rail
        let maximum = docked ? min(305, available - 3 - 320 - 312) : 305
        sidebar = compact || folded ? 0 : min(maximum, max(100, requested))
        area = available - (sidebar > 0 ? sidebar + 3 : 0)
        detail = docked ? max(312, min(area - 320, area * ratio / (1 + max(0, ratio)))) : min(area, 310)
    }
}
