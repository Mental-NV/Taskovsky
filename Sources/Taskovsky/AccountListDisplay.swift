import SwiftUI
import TaskovskySync

/// These choices belong to one local profile. Hiding labels must not
/// suppress the counts used to decide whether an Auto shortcut appears.
struct AccountListDisplay: Codable, Equatable {
    enum SidebarCount: String, Codable { case all, tasks, hidden }

    var showsColor = true
    var counts = SidebarCount.all
    var strikeClosed = false

    func count(_ entry: PersonalLists.ListEntry) -> Int {
        switch counts {
        case .all: entry.count
        case .tasks: entry.taskCount
        case .hidden: 0
        }
    }

    func count(_ route: PersonalSmartRoute, in lists: PersonalLists?) -> Int {
        counts == .hidden ? 0 : route.count(in: lists, includingNotes: counts != .tasks)
    }

    func color(_ item: AccountRecord, in lists: PersonalLists?, isProject: Bool) -> String? {
        guard showsColor, !isProject, item.key.scope == .personal, let id = item.projectID,
              let project = lists?.projectsByID[id], project.key.profile == item.key.profile else { return nil }
        return lists?.entries.first { $0.id == id }?.color
    }
}

/// The Settings window applies each choice immediately, as on Windows.
/// Capture the session that owns the control, even when switching accounts.
struct AccountDisplaySettings: View {
    @ObservedObject var model: MacAccount
    let session: UUID
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    private func value<Value>(_ path: WritableKeyPath<AccountListDisplay, Value>) -> Binding<Value> {
        Binding(get: { model.listDisplay[keyPath: path] }, set: { new in
            var display = model.listDisplay
            display[keyPath: path] = new
            model.setListDisplay(display, session: session)
        })
    }

    var body: some View {
        Section(ru ? "Экран" : "Display") {
            Picker(ru ? "Цвет списка" : "List Color", selection: value(\.showsColor)) {
                Text(ru ? "Показать" : "Show").tag(true).accessibilityIdentifier("Display-taskListColor-show")
                Text(ru ? "Скрыть" : "Hide").tag(false).accessibilityIdentifier("Display-taskListColor-hide")
            }
            Picker(ru ? "Счётчики в боковой панели" : "Sidebar Count", selection: value(\.counts)) {
                Text(ru ? "Задачи и заметки" : "Tasks and Notes").tag(AccountListDisplay.SidebarCount.all)
                    .accessibilityIdentifier("Display-sidebarCount-all")
                Text(ru ? "Только задачи" : "Tasks Only").tag(AccountListDisplay.SidebarCount.tasks)
                    .accessibilityIdentifier("Display-sidebarCount-tasks")
                Text(ru ? "Скрыть счётчики" : "Hide Counts").tag(AccountListDisplay.SidebarCount.hidden)
                    .accessibilityIdentifier("Display-sidebarCount-hidden")
            }
            Picker(ru ? "Стиль завершенной задачи" : "Completed Task Style", selection: value(\.strikeClosed)) {
                Text(ru ? "По умолчанию" : "Default").tag(false).accessibilityIdentifier("Display-completedStyle-default")
                Text(ru ? "Зачеркивание" : "Strikethrough").tag(true).accessibilityIdentifier("Display-completedStyle-strike")
            }
            let display = model.listDisplay
            HStack(spacing: 8) {
                Rectangle().fill(display.showsColor ? Color(hex: "#52A6E3") : .clear).frame(width: 3, height: 24)
                Image(systemName: "checkmark.circle.fill")
                Text(ru ? "Название задачи" : "Task title").strikethrough(display.strikeClosed)
                Spacer()
                Image(systemName: "tray")
                Text(ru ? "Входящие" : "Inbox")
                if display.counts != .hidden { Text(display.counts == .all ? "12" : "10") }
            }.foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .pickerStyle(.radioGroup)
    }
}
