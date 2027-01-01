import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountSearchEditor: Identifiable {
    var query: String { didSet { rebuild() } }
    var filters: AccountSearch.Filters { didSet { rebuild() } }
    private(set) var index: AccountSearch
    private(set) var teamFilters: Bool
    private(set) var matches = [AccountSearch.Hit]()
    private(set) var selected: RecordKey?
    let firstWeekday: Int

    init(query: String, filters: AccountSearch.Filters, owner: AccountWorkspace) {
        self.query = query
        self.filters = filters
        index = AccountSearch(owner)
        teamFilters = owner.supportsTeamFilters
        firstWeekday = owner.firstWeekday
        rebuild()
    }

    func refresh(_ index: AccountSearch, teamFilters: Bool) {
        self.index = index
        self.teamFilters = teamFilters
        rebuild()
    }

    var searching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !filters.isEmpty }

    private func rebuild() {
        matches = index.results(query, filters: filters, preview: true)
        if !matches.contains(where: { $0.id == selected }) { selected = matches.first?.id }
    }

    func move(_ step: Int) {
        guard !matches.isEmpty else { return }
        let current = matches.firstIndex { $0.id == selected } ?? 0
        selected = matches[max(0, min(matches.count - 1, current + step))].id
    }
}

struct AccountSearchSheet: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountSearchEditor
    let width: CGFloat
    let height: CGFloat
    var linkChoice: ((AccountSearch.Hit?) -> Void)? = nil
    @Environment(\.locale) private var locale
    @State private var dateField: AccountSearchFacets.Bound?
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var narrow: Bool { width < 500 }
    private func cancel() {
        if let linkChoice { linkChoice(nil) }
        else { model.closeSearchFilters(editor) }
    }
    private func apply() {
        if let linkChoice {
            if let hit = editor.matches.first(where: { $0.id == editor.selected }) { linkChoice(hit) }
        } else { model.closeSearchFilters(editor, apply: true) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                AccountQueryField(text: editor.query, hint: ru ? "Название или описание" : "Search title or content",
                                  tabMoves: false, change: { value in
                    if value.utf16.count <= 256 || value.utf16.count < editor.query.utf16.count { editor.query = value }
                }, move: editor.move, cancel: cancel, enter: apply, tabTraverses: true)
                .accessibilityIdentifier("SearchText")
                Button { editor.query = "" } label: { Image(systemName: "delete.left") }
                    .accessibilityLabel(ru ? "Очистить" : "Clear search")
                Button(action: cancel) { Image(systemName: "xmark") }
                    .accessibilityLabel(ru ? "Закрыть" : "Close")
            }
            .buttonStyle(.plain).frame(height: height < 400 ? 40 : 56)
            Divider()
            AccountSearchFacets(filters: $editor.filters, dateField: $dateField, index: editor.index,
                                teamFilters: editor.teamFilters, firstWeekday: editor.firstWeekday, narrow: narrow)
            Divider()
            preview
            Divider()
            HStack {
                if editor.searching && editor.filters.issue == nil {
                    Text(ru ? "Найдено \(editor.matches.count)" :
                            "\(editor.matches.count) result" + (editor.matches.count == 1 ? "" : "s"))
                        .foregroundStyle(.secondary).monospacedDigit().accessibilityIdentifier("ResultCount")
                }
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelSearch")
                Button(linkChoice != nil ? (ru ? "Вставить" : "Insert") : (ru ? "Найти" : "Search"), action: apply)
                    .keyboardShortcut(.defaultAction)
                    .disabled(editor.filters.issue != nil || (linkChoice != nil && editor.selected == nil))
                    .accessibilityIdentifier("ApplySearch")
            }.padding(.vertical, 10)
        }
        .padding(.horizontal, narrow ? 12 : 20)
        .frame(width: width, height: height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(linkChoice == nil ? (ru ? "Поиск по фильтру" : "Search by filter")
                                               : (ru ? "Вставить ссылку на задачу" : "Insert Task Link"))
        .onExitCommand { if dateField != nil { dateField = nil } else { cancel() } }
    }

    private var emptyLabel: String {
        switch editor.filters.issue {
        case .incomplete: return ru ? "Укажите обе даты." : "Choose a start and end date."
        case .reversed: return ru ? "Конец не может быть раньше начала." : "Choose an end on or after the start."
        case nil: return editor.searching ? (ru ? "Нет результатов" : "No results") :
            (ru ? "Поиск задач и заметок" : "Search tasks and notes")
        }
    }

    @ViewBuilder private var preview: some View {
        if linkChoice != nil, !editor.searching, let history = model.navigation?.history, !history.isEmpty {
            ScrollView {
                ForEach(history, id: \.self) { word in
                    Button { editor.query = word } label: {
                        Label(word, systemImage: "clock").lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain).padding(6)
                }
            }
        } else if editor.matches.isEmpty {
            Text(emptyLabel).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityIdentifier("SearchEmpty")
        } else {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(editor.matches) { hit in
                            Button {
                                // OnResultClick closes the dialog without ApplySearch.
                                if let linkChoice { linkChoice(hit) }
                                else { model.openFilterResult(hit, from: editor) }
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: hit.record.title ?? "").lineLimit(1)
                                    Text(verbatim: hit.projectName + (hit.isNote ? (ru ? " · Заметка" : " · Note") : ""))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }.padding(6).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            .background(editor.selected == hit.id ? Color.accentColor.opacity(0.15) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 5))
                            .accessibilityAddTraits(editor.selected == hit.id ? .isSelected : [])
                            .accessibilityIdentifier("search-preview-" + hit.id.searchID).id(hit.id)
                        }
                    }
                }
                .onChange(of: editor.selected) { _, selected in if let selected { reader.scrollTo(selected) } }
            }
        }
    }
}


struct AccountSearchFacets: View {
    enum Bound { case from, through }
    @Binding var filters: AccountSearch.Filters
    @Binding var dateField: Bound?
    let index: AccountSearch
    let teamFilters: Bool
    let firstWeekday: Int
    let narrow: Bool
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private typealias Filters = AccountSearch.Filters
    private typealias Options = [(String, String)]

    var body: some View {
        VStack(spacing: 5) {
            options
            if filters.period == .custom {
                HStack {
                    boundary(.from, text: $filters.from)
                    boundary(.through, text: $filters.through)
                }
            }
        }.padding(.vertical, 8)
    }

    @ViewBuilder private var options: some View {
        let grid = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 6), count: narrow ? 2 : 3)
        LazyVGrid(columns: grid, spacing: 5) {
            field("ListFacet", ru ? "Список" : "List", ru ? "Все списки" : "All lists",
                  index.projects.map { ($0.id, $0.name) }, value: $filters.project,
                  missing: ru ? "Недоступный список" : "Unavailable list")
            field("TagFacet", ru ? "Метка" : "Tag", ru ? "Все метки" : "All tags",
                  index.tags.map { ($0.id, $0.name) }, value: $filters.tag,
                  missing: ru ? "Удалённая метка" : "Removed tag")
            field("PriorityFacet", ru ? "Приоритет" : "Priority", ru ? "Все приоритеты" : "All priorities",
                  CapturePriority.allCases.map { (String($0.rawValue), $0 == .none ?
                      (ru ? "Без приоритета" : "No priority") : $0.detailLabel(ru)) },
                  value: Binding(get: { filters.priority.map { String($0.rawValue) } },
                                 set: { filters.priority = $0.flatMap(Int64.init).flatMap(CapturePriority.init(rawValue:)) }))
            field("StatusFacet", ru ? "Статус" : "Status", ru ? "Все статусы" : "All statuses",
                  [("open", ru ? "Открытые" : "Open"), ("completed", ru ? "Выполненные" : "Completed"),
                   ("abandoned", ru ? "Отменённые" : "Abandoned")], value: raw($filters.status))
            field("TypeFacet", ru ? "Тип" : "Task type", ru ? "Задачи и заметки" : "Tasks and notes",
                  [("task", ru ? "Задачи" : "Tasks"), ("note", ru ? "Заметки" : "Notes")], value: raw($filters.type))
            field("DateFacet", ru ? "Дата" : "Date filter", ru ? "Все даты" : "All dates",
                  Filters.Period.allCases.map { ($0.rawValue, Self.periodLabel($0, ru: ru)) }, value: raw($filters.period))
        }
        if teamFilters || filters.assignee != nil {
            field("AssigneeFacet", ru ? "Исполнитель" : "Assignee", ru ? "Все" : "Everyone",
                  [("me", ru ? "Назначено мне" : "Assigned to me"), ("others", ru ? "Назначено другим" : "Assigned to others"),
                   ("assigned", ru ? "Назначено" : "Assigned"), ("unassigned", ru ? "Без исполнителя" : "Unassigned")] +
                    index.members.map { ($0.id, $0.name) },
                  value: $filters.assignee, missing: ru ? "Бывший участник" : "Former member")
        }
    }

    private func field(_ id: String, _ label: String, _ all: String, _ choices: Options,
                       value: Binding<String?>, missing: String? = nil) -> some View {
        var items = [("", all)] + choices
        if let missing, let key = value.wrappedValue, !items.contains(where: { $0.0 == key }) {
            items.append((key, missing))
        }
        return AccountChoiceField(identifier: id, label: label, values: items,
                                  selection: Binding(get: { value.wrappedValue ?? "" },
                                                     set: { value.wrappedValue = $0.isEmpty ? nil : $0 }))
            .frame(maxWidth: .infinity).frame(height: 24)
    }

    private func raw<T: RawRepresentable>(_ value: Binding<T?>) -> Binding<String?> where T.RawValue == String {
        Binding(get: { value.wrappedValue?.rawValue }, set: { value.wrappedValue = $0.flatMap(T.init(rawValue:)) })
    }

    static func periodLabel(_ value: AccountSearch.Filters.Period, ru: Bool) -> String {
        switch value {
        case .today: ru ? "Сегодня" : "Today"
        case .tomorrow: ru ? "Завтра" : "Tomorrow"
        case .yesterday: ru ? "Вчера" : "Yesterday"
        case .thisWeek: ru ? "На этой неделе" : "This week"
        case .nextWeek: ru ? "На следующей неделе" : "Next week"
        case .lastWeek: ru ? "На прошлой неделе" : "Last week"
        case .thisMonth: ru ? "В этом месяце" : "This month"
        case .lastMonth: ru ? "В прошлом месяце" : "Last month"
        case .undated: ru ? "Без даты" : "No date"
        case .custom: ru ? "Свой диапазон" : "Custom range"
        }
    }

    private func boundary(_ bound: Bound, text: Binding<String>) -> some View {
        AccountRangeBoundary(bound: bound, text: text, dateField: $dateField, firstWeekday: firstWeekday, ru: ru)
    }
}

struct AccountRangeBoundary: View {
    let bound: AccountSearchFacets.Bound
    let text: Binding<String>
    @Binding var dateField: AccountSearchFacets.Bound?
    let firstWeekday: Int
    let ru: Bool

    var body: some View {
        let label = bound == .from ? (ru ? "С" : "From") : (ru ? "По" : "Through")
        let id = bound == .from ? "SearchFrom" : "SearchThrough"
        return HStack(spacing: 4) {
            Text(label).font(.caption)
            TextField("YYYY-MM-DD", text: text)
                .accessibilityLabel(label).accessibilityIdentifier(id).font(.callout.monospacedDigit())
            Button { dateField = bound } label: { Image(systemName: "calendar") }
                .buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier(id + "Picker")
                .popover(isPresented: Binding(get: { dateField == bound }, set: { if !$0 { dateField = nil } })) {
                    AccountDatePicker(initial: AccountDay(text.wrappedValue) ?? AccountClock(zone: .current).local(Date()).day,
                                      firstWeekday: firstWeekday, label: label) { day in
                        text.wrappedValue = day.value
                        dateField = nil
                    }
                }
        }
    }
}
