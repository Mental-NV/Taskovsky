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
    let route: PersonalSmartRoute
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
            ForEach(PersonalSmartRoute.routes, id: \.self) { route in
                SmartDisplayPicker(route: route, ru: ru, display: Binding(
                    get: { model.smartPreferences[route] },
                    set: { model.displaySmart(route, as: $0) }
                ))
            }
            Button(ru ? "Управление списками…" : "Manage Smart Lists…") { model.manageSmart(.settings) }
                .accessibilityIdentifier("ManageSmartLists")
        }
        .disabled(!model.canChangeLists)
        .modifier(SmartManagerPresentation(model: model, source: .settings))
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
            .sheet(item: Binding(get: { model.smartOrderEditor }, set: { value in
                if value == nil, let editor = model.smartOrderEditor { model.cancelSmartOrder(editor) }
            })) { editor in
                AccountSmartOrderPanel(model: model, editor: editor)
            }
    }
}

struct AccountSmartManagerPanel: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountSmartManager
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let routes = editor.draft.routes
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Умные списки" : "Smart lists").font(.headline)
            List(routes, id: \.self, selection: $editor.selection) { route in
                HStack {
                    Label(route.title(ru: ru), systemImage: route.symbol)
                    Spacer()
                    if editor.draft[route] == .hide { Image(systemName: "eye.slash").foregroundStyle(.secondary) }
                    if editor.draft.pins.contains(route) { Image(systemName: "pin.fill").foregroundStyle(.secondary) }
                }
                .tag(route)
            }
            .listStyle(.bordered).frame(height: 200).accessibilityIdentifier("SmartEntries")
            if let route = editor.selection {
                SmartDisplayPicker(route: route, ru: ru, display: $editor.draft[route])
                Toggle(ru ? "Закрепить вверху" : "Pin to top", isOn: Binding(
                    get: { editor.draft.pins.contains(route) },
                    set: { on in
                        if on { editor.draft.pins.insert(route) } else { editor.draft.pins.remove(route) }
                    }))
                HStack {
                    Button(ru ? "Выше" : "Move up") { editor.draft.move(route, up: true) }
                        .disabled(route == routes.first)
                    Button(ru ? "Ниже" : "Move down") { editor.draft.move(route, up: false) }
                        .disabled(route == routes.last)
                }
            }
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
    }
}

private extension PersonalSmartOrder.Sort {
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

struct AccountSmartOrderPanel: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountSmartOrderEditor
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let rows = editor.draft.rows
        let kinds = PersonalSmartOrder.Sort.allCases.filter { $0 != .project || editor.draft.order.supportsLists }
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Настройки вида" : "View options").font(.headline)
            Picker(ru ? "Сортировать по" : "Sort by", selection: $editor.draft.sort) {
                ForEach(kinds, id: \.self) { sort in Text(sort.title(ru: ru)).tag(sort) }
            }.accessibilityIdentifier("orderBy")
            Picker(ru ? "Порядок" : "Direction", selection: $editor.draft.descending) {
                Text(ru ? "По возрастанию" : "Ascending").tag(false)
                Text(ru ? "По убыванию" : "Descending").tag(true)
            }.disabled(editor.draft.sort == .standard).accessibilityIdentifier("direction")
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
                Button(ru ? "Отмена" : "Cancel") { model.cancelSmartOrder(editor) }.keyboardShortcut(.cancelAction)
                Button(ru ? "Сохранить" : "Save") { model.saveSmartOrder(editor) }
                    .keyboardShortcut(.defaultAction).disabled(model.workspace?.state.paused != false)
            }
        }
        .padding(18).frame(width: 364).disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
    }
}
