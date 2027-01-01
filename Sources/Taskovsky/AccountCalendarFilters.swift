import SwiftUI
import TaskovskySync

struct AccountCalendarFilters: NSViewRepresentable {
    let view: AccountWeekView
    let showMini: () -> Void
    let options: () -> Void
    let timeZones: () -> Void
    @Environment(\.isEnabled) private var enabled
    @Environment(\.locale) private var locale

    func makeNSView(context: Context) -> AccountMenuButton {
        let button = AccountMenuButton()
        button.target = button
        button.action = #selector(AccountMenuButton.openMenu)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        button.resignBeforeAction = false
        button.setAccessibilityIdentifier("CalendarFilters")
        return button
    }

    func updateNSView(_ button: AccountMenuButton, context: Context) {
        let ru = locale.language.languageCode?.identifier == "ru"
        let active = view.showFuture || !view.showCountdowns || view.activity != .init() ||
            view.display != .init() || !view.hiddenLists.isEmpty
        let symbol = "line.3.horizontal.decrease.circle" + (active ? ".fill" : "")
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.contentTintColor = active ? .controlAccentColor : .labelColor
        button.isEnabled = enabled
        button.toolTip = ru ? "Фильтры" : "Calendar filters"
        button.setAccessibilityLabel(button.toolTip)
        let menu = NSMenu()
        button.commands.removeAll()
        func add(_ id: String, _ label: String, checked: Bool = false, perform: @escaping () -> Void) {
            let item = NSMenuItem(title: label, action: #selector(AccountMenuButton.choose(_:)), keyEquivalent: "")
            item.identifier = .init(id)
            item.setAccessibilityIdentifier(id)
            item.target = button
            item.state = checked ? .on : .off
            button.commands[id] = perform
            menu.addItem(item)
        }
        if let setSidebar = view.setSidebar {
            if view.compactCalendar {
                add("CalendarShowNavigation", ru ? "Показать боковую панель календаря" : "Show Calendar sidebar",
                    perform: showMini)
            } else {
                add("CalendarShowNavigation", ru ? "Показывать боковую панель календаря" : "Show Calendar sidebar",
                    checked: view.sidebarVisible) { setSidebar(!view.sidebarVisible) }
            }
        }
        func layer(_ id: String, _ label: String, _ key: WritableKeyPath<AccountCalendarActivity, Bool>) {
            guard let setActivity = view.setActivity else { return }
            add(id, label, checked: view.activity[keyPath: key]) {
                var next = view.activity
                next[keyPath: key].toggle()
                setActivity(next)
            }
        }
        layer("CalendarShowCompleted", ru ? "Показывать выполненные" : "Show completed", \.completed)
        add("CalendarShowFuture", ru ? "Показывать будущие повторения" : "Show future occurrences",
            checked: view.showFuture) { view.setFuture(!view.showFuture) }
        if let setCountdowns = view.setCountdowns {
            add("CalendarShowCountdowns", ru ? "Показывать обратный отсчёт" : "Show countdowns",
                checked: view.showCountdowns) { setCountdowns(!view.showCountdowns) }
            layer("CalendarShowHabits", ru ? "Показывать привычки" : "Show habits", \.habits)
            layer("CalendarShowFocus", ru ? "Показывать фокус-сессии" : "Show focus records", \.focus)
            add("CalendarDisplayOptions", ru ? "Отображение календаря…" : "Calendar display options…", perform: options)
        }
        add("CalendarTimeZones", ru ? "Часовые пояса календаря…" : "Calendar time zones…", perform: timeZones)
        if let archive = view.showArchive {
            add("CalendarArchive", ru ? "Архив календаря" : "Archived Calendar items", perform: archive)
        }
        if let toggle = view.toggleList {
            menu.addItem(.separator())
            for list in AccountCalendarLists(view.workspace, hidden: view.hiddenLists).rows {
                let label = list.inbox ? (ru ? "Входящие" : "Inbox") : list.name
                add("CalendarFilterList-" + list.id, label, checked: !view.hiddenLists.contains(list.id)) {
                    toggle(list.id)
                }
            }
        }
        button.menu = menu
    }
}
