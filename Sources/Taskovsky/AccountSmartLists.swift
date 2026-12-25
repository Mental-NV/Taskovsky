import SwiftUI
import TaskovskySync

extension PersonalSmartView {
    func title(russian: Bool) -> String {
        switch self {
        case .all: russian ? "Все" : "All"
        case .today: russian ? "Сегодня" : "Today"
        case .tomorrow: russian ? "Завтра" : "Tomorrow"
        case .week: russian ? "Следующие 7 дней" : "Next 7 Days"
        case .assigned: russian ? "Назначено мне" : "Assigned to Me"
        }
    }

    var symbol: String {
        switch self {
        case .all: "tray.full"
        case .today: "sun.max"
        case .tomorrow: "sunrise"
        case .week: "calendar"
        case .assigned: "person.crop.circle.badge.checkmark"
        }
    }

    var identifier: String {
        switch self {
        case .all: "AllAction"
        case .today: "TodayAction"
        case .tomorrow: "TomorrowAction"
        case .week: "UpcomingAction"
        case .assigned: "AssignedToMeAction"
        }
    }
}

private struct SmartDisplayPicker: View {
    let route: AccountSmartShortcut
    let ru: Bool
    @Binding var display: AccountSmartPreferences.Display

    var body: some View {
        Picker(route.title(ru: ru), selection: $display) {
            Text(ru ? "Показать" : "Show").tag(AccountSmartPreferences.Display.show)
            if route.allowsAuto {
                Text(ru ? "Если есть задачи" : "Show if not empty").tag(AccountSmartPreferences.Display.auto)
            }
            Text(ru ? "Скрыть" : "Hide").tag(AccountSmartPreferences.Display.hide)
        }.accessibilityIdentifier("SmartDisplay-" + route.name)
    }
}

struct AccountSmartSettings: View {
    @ObservedObject var model: MacAccount
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        Section(ru ? "Умные списки" : "Smart Lists") {
            ForEach(AccountSmartPreferences().entries, id: \.self) { shortcut in
                SmartDisplayPicker(route: shortcut, ru: ru, display: Binding(
                    get: { shortcut.display(in: model.smartPreferences) },
                    set: { display in
                        if let route = shortcut.routeValue { model.displaySmart(route, as: display) }
                        else { model.displayInbox(display) }
                    }
                ))
            }
            Button(ru ? "Управление списками…" : "Manage Smart Lists…") { model.manageSmart(.settings) }
                .accessibilityIdentifier("ManageSmartLists")
        }
        .disabled(!model.canChangeLists)
        .modifier(SmartManagerPresentation(model: model, source: .settings))
        .modifier(InboxReplacementPresentation(model: model, manager: nil))
    }
}

private struct SmartManagerPresentation: ViewModifier {
    @ObservedObject var model: MacAccount
    let source: AccountSmartManager.Source
    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { model.smartManager?.source == source ? model.smartManager : nil },
            set: { value in
                if value == nil, let editor = model.smartManager, editor.source == source {
                    model.closeSmartManager(editor, save: false)
                }
            })) { editor in
                AccountSmartManagerPanel(model: model, editor: editor)
            }
    }
}

struct AccountSmartSheets: ViewModifier {
    @ObservedObject var model: MacAccount

    func body(content: Content) -> some View {
        content.modifier(SmartManagerPresentation(model: model, source: .sidebar))
            .sheet(item: Binding(get: { model.boardOptions }, set: { value in
                if value == nil, let owner = model.boardOptions { model.closeBoardOptions(owner) }
            })) { owner in
                AccountBoardOptions(model: model, owner: owner)
            }
            .sheet(item: Binding(get: { model.viewOrderEditor }, set: { value in
                if value == nil, let editor = model.viewOrderEditor { model.cancelViewOrder(editor) }
            })) { editor in
                AccountViewOrderPanel(model: model, editor: editor)
            }
    }
}

struct AccountSmartManagerPanel: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountSmartManager
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let routes = editor.draft.entries
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Умные списки" : "Smart lists").font(.headline)
            List(routes, id: \.self, selection: $editor.selection) { route in
                HStack {
                    Label(route.title(ru: ru), systemImage: route.symbol)
                    Spacer()
                    if route.display(in: editor.draft) == .hide { Image(systemName: "eye.slash").foregroundStyle(.secondary) }
                    if let key = route.routeValue, editor.draft.pins.contains(key) { Image(systemName: "pin.fill").foregroundStyle(.secondary) }
                }
                .tag(route)
            }
            .listStyle(.bordered).frame(height: 200).accessibilityIdentifier("SmartEntries")
            if let route = editor.selection {
                SmartDisplayPicker(route: route, ru: ru, display: Binding(
                    get: { route.display(in: editor.draft) },
                    set: { choice in
                        if let key = route.routeValue { editor.draft[key] = choice }
                        else { model.displayInbox(choice, in: editor) }
                    }
                ))
                Toggle(ru ? "Закрепить вверху" : "Pin to top", isOn: Binding(
                    get: { route.routeValue.map { editor.draft.pins.contains($0) } ?? false },
                    set: { on in
                        guard let key = route.routeValue else { return }
                        if on { editor.draft.pins.insert(key) } else { editor.draft.pins.remove(key) }
                    })).disabled(route == .inbox)
                HStack {
                    Button(ru ? "Выше" : "Move up") { editor.draft.moveShortcut(route, up: true) }
                        .disabled(route == routes.first)
                    Button(ru ? "Ниже" : "Move down") { editor.draft.moveShortcut(route, up: false) }
                        .disabled(route == routes.last)
                }
            }
            if let error = editor.error { Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.closeSmartManager(editor, save: false) }
                    .keyboardShortcut(.cancelAction)
                Button(ru ? "Сохранить" : "Save") { model.closeSmartManager(editor, save: true) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.workspace?.state.paused != false || editor.original != model.smartPreferences)
            }
        }
        .padding(18).frame(width: 364)
        .disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .modifier(InboxReplacementPresentation(model: model, manager: editor))
    }
}

extension PersonalSmartOrder.Sort {
    func title(ru: Bool) -> String {
        switch self {
        case .standard: ru ? "По умолчанию" : "Default"
        case .manual: ru ? "Вручную" : "Manual"
        case .title: ru ? "Название" : "Title"
        case .priority: ru ? "Приоритет" : "Priority"
        case .tag: ru ? "Метка" : "Tag"
        case .project: ru ? "Список" : "List"
        case .due: ru ? "Дата" : "Date"
        }
    }
}

struct AccountViewOrderPanel: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountViewOrderEditor
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let rows = editor.draft.rows
        let kinds = editor.draft.sorts
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Настройки вида" : "View options").font(.headline)
            Picker(ru ? "Сортировать по" : "Sort by", selection: $editor.draft.sort) {
                ForEach(kinds, id: \.self) { sort in Text(sort.title(ru: ru)).tag(sort) }
            }.accessibilityIdentifier("orderBy")
            Picker(ru ? "Порядок" : "Direction", selection: $editor.draft.descending) {
                Text(ru ? "По возрастанию" : "Ascending").tag(false)
                Text(ru ? "По убыванию" : "Descending").tag(true)
            }.disabled(editor.draft.sort == .standard).accessibilityIdentifier("direction")
            if editor.draft.groups.count > 1 {
                Picker(ru ? "Группировать по" : "Group by", selection: $editor.draft.group) {
                    ForEach(editor.draft.groups, id: \.self) { group in Text(group.title(ru: ru)).tag(group) }
                }.accessibilityIdentifier("groupBy")
            }
            Text(ru ? "Ручной порядок" : "Manual order")
            if !rows.isEmpty {
                ScrollViewReader { reader in
                    List(rows, selection: $editor.selection) { row in
                        Text(row.record.title ?? "").lineLimit(1).tag(row.id).id(row.id)
                    }
                    .listStyle(.bordered).frame(height: 160).accessibilityIdentifier("ManualOrder")
                    .onChange(of: rows.map(\.id)) { _, _ in
                        if let id = editor.selection { reader.scrollTo(id) }
                    }
                }
                HStack {
                    Button(ru ? "Выше" : "Move up") {
                        if let id = editor.selection { editor.draft.move(id, up: true) }
                    }.disabled(editor.selection == nil || editor.selection == rows.first?.id)
                    Button(ru ? "Ниже" : "Move down") {
                        if let id = editor.selection { editor.draft.move(id, up: false) }
                    }.disabled(editor.selection == nil || editor.selection == rows.last?.id)
                }
            } else {
                Text(ru ? "Нет задач" : "No tasks").foregroundStyle(.secondary)
            }
            if let error = editor.error { Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Button(ru ? "Сбросить" : "Reset") { editor.draft.reset(); editor.error = nil }
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelViewOrder(editor) }.keyboardShortcut(.cancelAction)
                Button(ru ? "Сохранить" : "Save") { model.saveViewOrder(editor) }
                    .keyboardShortcut(.defaultAction).disabled(model.workspace?.state.paused != false)
            }
        }
        .padding(18).frame(width: 364).disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
    }
}

private struct InboxReplacementPresentation: ViewModifier {
    @ObservedObject var model: MacAccount
    let manager: AccountSmartManager?

    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { model.smartManager === manager ? model.inboxReplacement : nil },
            set: { value in
                if value == nil, model.smartManager === manager, let prompt = model.inboxReplacement {
                    model.cancelInboxReplacement(prompt)
                }
            })) { prompt in
                AccountInboxReplacementPanel(model: model, prompt: prompt)
            }
    }
}

struct AccountInboxReplacementPanel: View {
    @ObservedObject var model: MacAccount
    @Bindable var prompt: AccountInboxReplacement
    @FocusState private var choosing: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let lists = model.lists?.defaultCandidates ?? []
        let title = ru ? "Выберите новый список по умолчанию" : "Choose a new default list"
        let inbox = ru ? "Входящие" : "Inbox"
        let choices = [(prompt.inbox, inbox)] + lists.filter { $0.id != prompt.inbox }.map { ($0.id, $0.name) }
        VStack(alignment: .leading, spacing: 14) {
            Text(ru ? "Список по умолчанию нельзя скрыть" : "Default List cannot be hidden")
                .font(.headline)
            Text(ru ? "Новые задачи сейчас попадают в список «\(inbox)»." : "New tasks currently go to \(inbox).")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                AccountChoiceField(identifier: "ReplacementDefault", label: title, values: choices,
                                   selection: $prompt.choice)
                    .focused($choosing)
            }
            if let error = prompt.error { Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelInboxReplacement(prompt) }
                    .keyboardShortcut(.cancelAction)
                Button(ru ? "ОК" : "OK") { model.acceptInboxReplacement(prompt) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!prompt.isValid(in: model.lists))
            }
        }
        .padding(18).frame(width: 364).disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .task { choosing = true }
    }
}
