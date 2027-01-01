import SwiftUI
import TaskovskySync

extension AccountRecord {
    func itemTypeLabel(ru: Bool) -> String {
        isNote ? (ru ? "Заметка" : "Note") : (ru ? "Задача" : "Task")
    }

    func titleFieldLabel(ru: Bool) -> String {
        isNote ? (ru ? "Название заметки" : "Note title") : (ru ? "Название задачи" : "Task title")
    }
}

struct AccountResultsView: View {
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace
    let navigation: AccountNavigation
    var sidebar: (() -> Void)?
    @Environment(\.locale) private var locale
    private enum Focus: Hashable { case query, filter, result(RecordKey), title }
    @FocusState private var focus: Focus?
    @State private var compactDetail = false
    @State private var writing = AccountWriting()
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var query: String { navigation.searchQuery ?? "" }

    var body: some View {
        let hits = navigation.results(AccountSearch(workspace), now: model.localNow())
        let active = hits.first { $0.id.searchID == navigation.searchSelection }
        GeometryReader { proxy in
            let docked = proxy.size.width >= 896
            VStack(spacing: 0) {
                header
                Divider()
                HStack(spacing: 0) {
                    if docked || !compactDetail || active == nil {
                        if hits.isEmpty {
                            Text(navigation.filterID == nil && query.isEmpty && navigation.filters.isEmpty ? (ru ? "Поиск" : "Search") :
                                    (ru ? "Задачи не найдены." : "No tasks found."))
                                .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            resultList(hits)
                        }
                    }
                    if docked || compactDetail && active != nil {
                        Divider()
                        detail(active, docked: docked)
                            .frame(width: docked ? max(312, proxy.size.width * 0.4) : max(0, proxy.size.width - 1))
                    }
                }
            }
            .onAppear { focus = navigation.filterID == nil ? .query : hits.first.map { .result($0.id) }; compactDetail = !docked && active != nil }
            .onChange(of: docked) { _, isDocked in
                if !isDocked && model.detailDraft == nil { compactDetail = false }
            }
            .onChange(of: navigation.searchSelection) { _, id in if id == nil { compactDetail = false } }
            .onChange(of: model.detailDraft?.error) { _, error in
                if error != nil { compactDetail = true; focus = .title }
            }
            .sheet(item: Binding(get: { model.searchEditor }, set: { showing in
                if showing == nil, let editor = model.searchEditor { model.closeSearchFilters(editor) }
            }), onDismiss: { focus = .filter }) { editor in
                AccountSearchSheet(model: model, editor: editor,
                                   width: min(558, max(360, proxy.size.width + 14)),
                                   height: min(458, max(310, proxy.size.height - 65)))
            }
            .onExitCommand {
                if let editor = model.searchEditor { model.closeSearchFilters(editor) }
                else if model.detailDraft != nil { model.cancelDetail(); focus = .title }
                else if let active { dismiss(active, docked: docked) }
                else { model.navigate(to: workspace.inbox) }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("AccountFullSearch")
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button { model.navigate(to: workspace.inbox) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel(ru ? "Назад во Входящие" : "Back to Inbox").accessibilityIdentifier("ExitSearch")
            if let id = navigation.filterID, let filter = model.savedFilters.first(where: { $0.id == id }) {
                if let sidebar {
                    Button(action: sidebar) { Image(systemName: "sidebar.left") }
                        .accessibilityLabel(ru ? "Списки" : "Toggle lists").accessibilityIdentifier("FilterSidebar")
                }
                Text(verbatim: filter.name).font(.title2.bold()).lineLimit(1).accessibilityIdentifier("FilterHeading")
                Spacer(minLength: 0)
                Button { model.editFilter(filter) } label: { Image(systemName: "pencil") }
                    .accessibilityLabel(ru ? "Изменить фильтр" : "Edit filter").accessibilityIdentifier("EditFilter")
                    .help(ru ? "Изменить фильтр" : "Edit filter")
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in model.editFilter(filter); return .handled }
                    .disabled(!model.canAddFilter || filter.rule == nil)
                Button { model.changeCompletedView(.toggleVisibility) } label: {
                    Image(systemName: navigation.showsCompleted ? "checkmark.circle.fill" : "checkmark.circle")
                }.accessibilityIdentifier("FilterCompleted")
                    .accessibilityLabel(navigation.showsCompleted ? (ru ? "Скрыть выполненные" : "Hide completed") :
                                            (ru ? "Показать выполненные" : "Show completed"))
            } else {
                TextField(ru ? "Поиск" : "Search", text: Binding(get: { query }, set: { value in
                    if !query.utf8.elementsEqual(value.utf8) { changeQuery(value) }
                }))
                .focused($focus, equals: .query).accessibilityLabel(ru ? "Поиск" : "Search").accessibilityIdentifier("Query")
                if !query.isEmpty {
                    Button { changeQuery(""); focus = .query } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel(ru ? "Очистить" : "Clear")
                }
                Button { model.openSearchFilters() } label: {
                    Label(ru ? "Фильтр" : "Filter", systemImage: navigation.filters.isEmpty ?
                          "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                .fixedSize().focusable(true, interactions: .edit).focused($focus, equals: .filter)
                .onKeyPress(keys: [.space, .return]) { _ in model.openSearchFilters(); return .handled }
                .accessibilityIdentifier("SearchFilters")
                Button { model.newFilter(fromSearch: true) } label: { Image(systemName: "plus") }
                    .accessibilityLabel(ru ? "Сохранить как фильтр" : "Save as filter")
                    .help(ru ? "Сохранить как фильтр" : "Save as filter").accessibilityIdentifier("SaveResultFilter")
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in model.newFilter(fromSearch: true); return .handled }
                    .disabled(!model.canAddFilter || PersonalFilterRule(words: query, filters: navigation.filters).empty)
            }
        }
        .padding(.horizontal, 16).padding(.top, 27).padding(.bottom, 14)
    }

    private func select(_ id: String?) {
        if let key = navigation.filterID { model.showFilter(key, selected: id) }
        else { model.showResults(query, selected: id, filters: navigation.filters) }
    }

    private func changeQuery(_ value: String) {
        model.showResults(value, selected: navigation.searchSelection, filters: navigation.filters)
    }

    private func dismiss(_ hit: AccountSearch.Hit, docked: Bool) {
        if docked { select(nil) }
        else {
            model.saveDetail { saved in
                if saved { compactDetail = false; focus = .result(hit.id) }
            }
        }
    }

    private func resultList(_ hits: [AccountSearch.Hit]) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(hits) { hit in
                        let selected = navigation.searchSelection == hit.id.searchID
                        Button {
                            select(hit.id.searchID)
                            compactDetail = true
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Label(hit.record.title ?? "", systemImage: hit.isNote ? "note.text" : "checkmark.square")
                                    .lineLimit(2)
                                Text(verbatim: hit.projectName).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .background(selected ? Color.accentColor.opacity(0.14) : Color.clear)
                        .focusable(true, interactions: .edit).focused($focus, equals: .result(hit.id))
                        .onKeyPress(keys: [.space, .return]) { _ in
                            select(hit.id.searchID)
                            compactDetail = true
                            return .handled
                        }
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityValue(hit.record.itemTypeLabel(ru: ru))
                        .accessibilityIdentifier("search-result-" + hit.id.searchID).id(hit.id.searchID)
                    }
                }
            }
            .onAppear { if let selected = navigation.searchSelection { reader.scrollTo(selected) } }
            .onChange(of: navigation.filters) { _, _ in
                if let selected = navigation.searchSelection { reader.scrollTo(selected) }
            }
        }
    }

    private func detail(_ hit: AccountSearch.Hit?, docked: Bool) -> some View {
        VStack {
            if let hit {
                let item = hit.record
                HStack {
                    if hit.id.scope == .personal {
                        Button(hit.projectName) { model.navigate(to: hit.project) }.buttonStyle(.link)
                            .accessibilityIdentifier("search-origin-" + hit.id.searchID)
                    } else {
                        Label(hit.projectName, systemImage: "person.2").lineLimit(1)
                        Text(ru ? "Только чтение" : "Read only").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.detailDraft != nil {
                        Button(ru ? "Отмена" : "Cancel") { model.cancelDetail() }
                        Button(ru ? "Сохранить" : "Save") { model.saveDetail() }.keyboardShortcut(.return, modifiers: .command)
                    }
                    Button { dismiss(hit, docked: docked) } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain).accessibilityLabel(ru ? "Закрыть" : "Close detail")
                }.padding(16)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if workspace.canEditTitle(item) {
                            let titleLabel = item.titleFieldLabel(ru: ru)
                            TextField(titleLabel, text: Binding(get: {
                                model.detailDraft?.text.title ?? item.title ?? ""
                            }, set: { model.changeTitle($0, of: item) }), axis: .vertical)
                                .textFieldStyle(.plain).font(.system(size: 19, weight: .semibold))
                                .frame(minHeight: 32, alignment: .topLeading).focused($focus, equals: .title)
                                .accessibilityLabel(titleLabel).accessibilityIdentifier("TitleBox").disabled(model.operation != nil || model.adding)
                                .onSubmit { model.saveDetail() }.id(item.key)
                            if let error = model.detailDraft?.error { Text(error).font(.callout).foregroundStyle(.red) }
                        } else {
                            Text(verbatim: item.title ?? "").font(.title2.bold()).textSelection(.enabled)
                        }
                        if item.supportsWriting {
                            AccountDescriptionField(model: model, item: item, text: model.detailDraft?.text.content ?? item.content ?? "",
                                                    writing: writing, readOnly: !workspace.canEditTitle(item))
                                .frame(minHeight: 160, idealHeight: 260).id(item.key)
                                .disabled(model.operation != nil || model.adding)
                        } else {
                            Text(verbatim: item.content ?? "").textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                }
            } else {
                Spacer()
            }
        }
    }
}
