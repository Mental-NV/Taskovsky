import Foundation
import TaskovskySync

/// Profile-local sidebar choices. Row order inside a route belongs to viewSort.
struct AccountSmartPreferences: Equatable, Codable {
    enum Display: String, Codable { case show, auto, hide }

    private(set) var order = PersonalSmartRoute.routes
    private var choices: [PersonalSmartRoute: Display] = [:]
    var pins = Set<PersonalSmartRoute>()
    private var inboxChoice: Display?
    private var inboxIndex: Int?

    var inboxDisplay: Display {
        get { inboxChoice ?? .show }
        set { inboxChoice = newValue }
    }

    var entries: [AccountSmartShortcut] {
        var items = routes.map(AccountSmartShortcut.route)
        let defaultSlot = items.firstIndex(of: .route(.closed(.completed))) ?? items.count
        items.insert(.inbox, at: min(items.count, max(0, inboxIndex ?? defaultSlot)))
        return items
    }

    func hidesInbox(_ id: String, in lists: PersonalLists) -> Bool {
        inboxDisplay == .hide && lists.smart != nil && lists.defaultProjectID != nil && lists.defaultProjectID != id
    }

    func showsInbox(_ id: String, in lists: PersonalLists, includingNotes: Bool = true) -> Bool {
        if inboxDisplay == .auto, lists.smart != nil {
            return lists.entries.contains { $0.id == id && $0.showInSmartLists && (includingNotes ? $0.count : $0.taskCount) > 0 }
        }
        return !hidesInbox(id, in: lists)
    }

    init(legacy: Set<PersonalSmartView>? = nil) {
        let visible = legacy ?? [.today, .week]
        for route in PersonalSmartView.allCases where !visible.contains(route) {
            choices[.tasks(route)] = .hide
        }
        choices[.closed(.abandoned)] = .auto
        choices[.tasks(.assigned)] = .auto
    }

    var routes: [PersonalSmartRoute] {
        var seen = Set<PersonalSmartRoute>()
        var list = order
        if !list.contains(.tasks(.assigned)), let week = list.firstIndex(of: .tasks(.week)) {
            list.insert(.tasks(.assigned), at: week + 1)
        }
        return (list + PersonalSmartRoute.routes).filter { seen.insert($0).inserted }
    }

    subscript(_ route: PersonalSmartRoute) -> Display {
        get { choices[route] ?? (route == .tasks(.assigned) ? .auto : .show) }
        set {
            guard newValue != .auto || route.allowsAuto else { return }
            choices[route] = newValue
        }
    }

    mutating func move(_ route: PersonalSmartRoute, up: Bool) {
        moveShortcut(.route(route), up: up)
    }

    mutating func moveShortcut(_ shortcut: AccountSmartShortcut, up: Bool) {
        var list = entries
        guard let from = list.firstIndex(of: shortcut) else { return }
        let to = up ? from - 1 : from + 1
        guard list.indices.contains(to) else { return }
        list.swapAt(from, to)
        inboxIndex = list.firstIndex(of: .inbox)
        order = list.compactMap(\.routeValue)
    }

    func sections(_ lists: PersonalLists?, includingNotes: Bool = true) -> (top: [PersonalSmartRoute], bottom: [PersonalSmartRoute]) {
        guard let lists, lists.smart != nil else { return ([], []) }
        let visible = routes.filter {
            if $0 == .tasks(.assigned), lists.smart?.supportsAssignments != true { return false }
            return self[$0] == .show || self[$0] == .auto && $0.count(in: lists, includingNotes: includingNotes) > 0
        }
        let pinned = visible.filter(pins.contains)
        let others = visible.filter { !pins.contains($0) }
        return (pinned + others.filter { !$0.afterProjects }, others.filter(\.afterProjects))
    }
}

enum AccountSmartShortcut: Hashable {
    case route(PersonalSmartRoute), inbox

    var routeValue: PersonalSmartRoute? {
        if case .route(let value) = self { return value }
        return nil
    }
    var name: String { routeValue?.name ?? "inbox" }
    var allowsAuto: Bool { routeValue?.allowsAuto ?? true }
    var symbol: String { routeValue?.symbol ?? "tray" }
    func title(ru: Bool) -> String { routeValue?.title(ru: ru) ?? (ru ? "Входящие" : "Inbox") }

    func display(in preferences: AccountSmartPreferences) -> AccountSmartPreferences.Display {
        routeValue.map { preferences[$0] } ?? preferences.inboxDisplay
    }
}

extension PersonalSmartRoute {
    var allowsAuto: Bool {
        switch self {
        case .tasks(.all), .closed(.completed), .closed(.trash): false
        default: true
        }
    }

    var afterProjects: Bool {
        if case .closed = self { return true }
        return false
    }

    func count(in lists: PersonalLists?, includingNotes: Bool = true) -> Int {
        switch self {
        case .tasks(let route): lists?.smart?.count(route, includingNotes: includingNotes) ?? 0
        case .closed(let route): lists?.history?.count(route, includingNotes: includingNotes) ?? 0
        }
    }

    func title(ru: Bool) -> String {
        switch self {
        case .tasks(let route): route.title(russian: ru)
        case .closed(let route): route.title(russian: ru)
        }
    }

    var symbol: String {
        switch self {
        case .tasks(let route): route.symbol
        case .closed(let route): route.symbol
        }
    }

    var identifier: String {
        switch self {
        case .tasks(let route): route.identifier
        case .closed(let route): route.identifier
        }
    }
}

@MainActor @Observable final class AccountInboxReplacement: Identifiable {
    let id = UUID()
    let session: UUID
    let generation: String
    let inbox: String
    var choice: String
    var error: String?

    init(_ owner: AccountWorkspace) {
        session = owner.session
        generation = owner.state.generation
        inbox = owner.inbox
        choice = inbox
    }

    func isValid(in lists: PersonalLists?) -> Bool {
        choice != inbox && lists?.defaultProjectID == inbox &&
            lists?.defaultCandidates.contains { $0.id == choice } == true
    }
}

@MainActor @Observable final class AccountSmartManager: Identifiable {
    enum Source { case settings, sidebar }
    let id = UUID()
    let source: Source
    let session: UUID
    let original: AccountSmartPreferences
    var draft: AccountSmartPreferences
    var selection: AccountSmartShortcut?
    var replacement: AccountInboxReplacement?
    var error: String?

    init(_ initial: AccountSmartPreferences, session: UUID, source: Source) {
        self.source = source
        self.session = session
        original = initial
        draft = initial
        selection = initial.entries.first
    }
}

@MainActor @Observable final class AccountViewOrderEditor: Identifiable {
    let id = UUID()
    let session: UUID
    var draft: PersonalViewOrderDraft
    var selection: String?
    var error: String?

    init(_ initial: PersonalViewOrderDraft, session: UUID) {
        self.session = session
        draft = initial
    }
}
