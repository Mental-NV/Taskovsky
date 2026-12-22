import Foundation
import TaskovskySync

/// Profile-local sidebar choices. Row order inside a route belongs to viewSort.
struct AccountSmartPreferences: Equatable, Codable {
    enum Display: String, Codable { case show, auto, hide }

    private(set) var order = PersonalSmartRoute.routes
    private var choices: [PersonalSmartRoute: Display] = [:]
    var pins = Set<PersonalSmartRoute>()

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
        var list = routes
        guard let from = list.firstIndex(of: route) else { return }
        let to = up ? from - 1 : from + 1
        guard list.indices.contains(to) else { return }
        list.swapAt(from, to)
        order = list
    }

    func sections(_ lists: PersonalLists?) -> (top: [PersonalSmartRoute], bottom: [PersonalSmartRoute]) {
        guard let lists, lists.smart != nil else { return ([], []) }
        let visible = routes.filter {
            if $0 == .tasks(.assigned), lists.smart?.supportsAssignments != true { return false }
            return self[$0] == .show || self[$0] == .auto && $0.count(in: lists) > 0
        }
        let pinned = visible.filter(pins.contains)
        let others = visible.filter { !pins.contains($0) }
        return (pinned + others.filter { !$0.afterProjects }, others.filter(\.afterProjects))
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

    func count(in lists: PersonalLists?) -> Int {
        switch self {
        case .tasks(let route): lists?.smart?.count(route) ?? 0
        case .closed(let route): lists?.history?.count(route) ?? 0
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

@MainActor @Observable final class AccountSmartManager: Identifiable {
    enum Source { case settings, sidebar }
    let id = UUID()
    let source: Source
    let session: UUID
    let original: AccountSmartPreferences
    var draft: AccountSmartPreferences
    var selection: PersonalSmartRoute?

    init(_ initial: AccountSmartPreferences, session: UUID, source: Source) {
        self.source = source
        self.session = session
        original = initial
        draft = initial
        selection = initial.routes.first
    }
}

@MainActor @Observable final class AccountSmartOrderEditor: Identifiable {
    let id = UUID()
    let session: UUID
    var draft: PersonalSmartOrder.Draft
    var selection: String?
    var error: String?

    init(_ initial: PersonalSmartOrder.Draft, session: UUID) {
        self.session = session
        draft = initial
    }
}
