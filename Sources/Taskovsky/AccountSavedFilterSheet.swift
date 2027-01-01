import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountFilterEditor: Identifiable {
    var draft: PersonalFilterDraft
    var rejection: PersonalFilterDraft.Issue?
    var failed = false
    var previewing = false
    var foldedProjects = Set<String>()
    var foldedTasks = Set<RecordKey>()
    var canPreview: Bool {
        let rule = draft.rule
        return rule.advanced?.issue == nil && !rule.invalidDates && !rule.exceedsLimit
    }
    var touched = false
    private var storedCards: AdvancedFilter?

    func switchMode(advanced: Bool) {
        guard advanced != (draft.rule.advanced != nil) else { return }
        if advanced {
            draft.rule.advanced = storedCards ?? draft.rule.makeCards()
        } else {
            storedCards = draft.rule.advanced
            draft.rule.advanced = nil
        }
        rejection = nil
        failed = false
    }

    let keywordLimit: Int
    init(_ draft: PersonalFilterDraft) {
        self.draft = draft
        keywordLimit = max(64, draft.rule.words.utf16.count)
    }

    func rename(_ value: String) {
        guard !draft.name.utf8.elementsEqual(value.utf8) else { return }
        guard value.utf16.count <= 64 - draft.icon.utf16.count || value.utf16.count < draft.name.utf16.count else { return }
        draft.name = value
        failed = false
        touched = true
        rejection = nil
    }

    func pick(_ value: String) {
        draft.icon = value
        touched = true
        rejection = nil
    }

    func message(_ ru: Bool) -> String? {
        if failed { return ru ? "Не удалось сохранить фильтр." : "Couldn’t save the filter." }
        switch rejection ?? draft.issue {
        case .empty: return touched ? (ru ? "Имя фильтра не может быть пустым." : "Filter name cannot be empty.") : nil
        case .prefix: return ru ? "Название не может начинаться с #." : "The name cannot start with #."
        case .duplicate: return ru ? "Это имя фильтра уже существует." : "This filter name already exists."
        case .reference: return ru ? "Условие больше недоступно." : "A selected item is no longer available."
        case .invalid:
            switch draft.rule.advanced?.issue {
            case .incomplete: return ru ? "Выберите условия и свяжите их операторами." : "Choose conditions and connect them with AND or OR."
            case .limit: return ru ? "До 32 условий и шести уровней вложенности." : "Use up to 32 conditions and six levels."
            case .keyword: return ru ? "Введите от 1 до 256 символов." : "Enter a keyword of up to 256 characters."
            case nil: break
            }
            if draft.rule.exceedsLimit { return ru ? "Не более 32 условий." : "A filter supports up to 32 conditions." }
            if draft.rule.invalidDates { return ru ? "Проверьте диапазон дат." : "Check the date range." }
            return ru ? "Введите допустимое имя до 64 символов." : "Enter a valid filter name of up to 64 characters."
        case nil: return nil
        }
    }
}

struct AccountFilterPresentation: ViewModifier {
    @ObservedObject var model: MacAccount
    let size: CGSize

    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { model.filterEditor }, set: { value in
            if value == nil, let editor = model.filterEditor { model.cancelFilter(editor) }
        })) { editor in
            if let owner = model.workspace {
                AccountSavedFilterSheet(model: model, editor: editor, owner: owner,
                    width: min(510, max(332, size.width - 32)), height: min(408, max(300, size.height - 70)))
            }
        }.sheet(item: Binding(get: { model.filterRemoval }, set: { value in
            if value == nil, let prompt = model.filterRemoval { model.cancelFilterRemoval(prompt) }
        })) { prompt in
            AccountFilterRemovalSheet(model: model, prompt: prompt, width: min(404, max(300, size.width - 32)))
        }
    }
}

struct AccountSavedFilterSheet: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountFilterEditor
    let owner: AccountWorkspace
    let width: CGFloat
    let height: CGFloat
    @Environment(\.locale) private var locale
    @FocusState private var focused: Bool
    @State private var icons = false
    @State private var card: Int?
    @State private var examples = false
    private var picking: Bool { icons || field != nil || card != nil || examples }
    @State private var field: PersonalFilterRule.Field?
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    private func cancel() {
        if icons { icons = false }
        else if field != nil { field = nil }
        else if card != nil { card = nil }
        else if examples { examples = false }
        else if editor.previewing { editor.previewing = false }
        else { model.cancelFilter(editor) }
    }

    var body: some View {
        Group {
            if editor.previewing {
                AccountFilterPreview(model: model, editor: editor, ru: ru, cancel: cancel)
            } else { form }
        }
        .padding(20).frame(width: width, height: height)
        .disabled(model.operation != nil).interactiveDismissDisabled(editor.previewing || model.operation != nil)
        .onExitCommand(perform: cancel)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(editor.draft.original == nil ? (ru ? "Добавить фильтр" : "Add Filter") :
                    (ru ? "Изменить фильтр" : "Edit Filter")).font(.title3.weight(.semibold))
            HStack(spacing: 10) {
                icon
                TextField(ru ? "Имя" : "Name", text: Binding(get: { editor.draft.name }, set: editor.rename))
                    .textFieldStyle(.plain).focused($focused).accessibilityIdentifier("FilterName")
                    .accessibilityLabel(ru ? "Имя фильтра" : "Filter name")
                    .onSubmit { if !picking { model.saveFilter(editor) } }.onExitCommand(perform: cancel)
            }.padding(.horizontal, 10).frame(height: 36)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
            if let message = editor.message(ru) {
                Text(message).font(.callout).foregroundStyle(.red).accessibilityIdentifier("FilterError")
            }
            modes
            ScrollView {
                if let cards = editor.draft.rule.advanced {
                    // SwiftUI can still read a retiring card after Normal has
                    // cleared the optional. Never write it back across modes.
                    let active = Binding(get: { editor.draft.rule.advanced ?? cards }, set: { value in
                        if editor.draft.rule.advanced != nil { editor.draft.rule.advanced = value }
                    })
                    AdvancedFilterFields(filter: active, card: $card, options: FilterChoices(owner),
                                         team: owner.supportsTeamFilters, firstWeekday: owner.firstWeekday, ru: ru)
                } else { normal }
            }
            HStack {
                Button(ru ? "Предпросмотр" : "Preview") { model.previewFilter(editor) }
                    .accessibilityIdentifier("Preview")
                    .disabled(picking || !editor.canPreview || !owner.supportsFilterEditor || owner.state.paused)
                Spacer(minLength: 0)
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelFilter")
                Button(ru ? "Сохранить" : "Save") { model.saveFilter(editor) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).accessibilityIdentifier("SaveFilter")
                    .disabled(picking || editor.draft.issue != nil || editor.rejection != nil || !owner.supportsFilterEditor || owner.state.paused)
            }
        }
            .task { await Task.yield(); focused = true }
            .onChange(of: editor.draft.rule) { _, _ in editor.rejection = nil }
            .onChange(of: FilterChoices(owner)) { _, _ in field = nil; card = nil }
            .onChange(of: owner.supportsTeamFilters) { _, _ in field = nil; card = nil }
    }

    private var modes: some View {
        HStack {
            Picker("", selection: Binding(get: { editor.draft.rule.advanced != nil }, set: { value in
                field = nil
                card = nil
                examples = false
                editor.switchMode(advanced: value)
                focused = true
            })) {
                Text(ru ? "Обычный" : "Normal").tag(false).accessibilityIdentifier("Normal")
                Text(ru ? "Расширенный" : "Advanced").tag(true).accessibilityIdentifier("Advanced")
            }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 260)
            Spacer(minLength: 0)
            if editor.draft.rule.advanced != nil {
                Button { examples = true } label: { Label(ru ? "Примеры" : "Examples", systemImage: "questionmark.circle") }
                    .buttonStyle(.link).accessibilityIdentifier("Examples")
                    .popover(isPresented: $examples) {
                        Text(ru ? "Высокий приоритет И Сегодня\nС тегами ИЛИ Повторяющиеся\nНЕ Назначено мне"
                             : "High priority AND Today\nTagged OR Recurring\nNOT Assigned to me")
                            .lineSpacing(5).padding().onExitCommand { examples = false }
                    }
            }
        }
    }

    private var normal: some View {
        VStack(alignment: .leading, spacing: 6) {
            NormalFilterFields(rule: $editor.draft.rule, field: $field, options: FilterChoices(owner),
                               team: owner.supportsTeamFilters, firstWeekday: owner.firstWeekday)
            TextField(ru ? "Ключевое слово" : "Keyword", text: Binding(get: { editor.draft.rule.words }, set: { value in
                if value.utf16.count <= editor.keywordLimit { editor.draft.rule.words = value }
            }))
                .accessibilityIdentifier("FilterKeyword").textFieldStyle(.roundedBorder)
        }.padding(.horizontal, 2)
    }

    private var icon: some View {
        Button { icons = true } label: {
            Group {
                if editor.draft.icon.isEmpty { Image(systemName: "line.3.horizontal.decrease").foregroundStyle(.secondary) }
                else { Text(verbatim: editor.draft.icon) }
            }.frame(width: 24, height: 26).contentShape(Rectangle())
        }.buttonStyle(.plain).focusable(true, interactions: .edit)
            .onKeyPress(keys: [.return, .space]) { _ in icons = true; return .handled }
            .accessibilityLabel(ru ? "Значок фильтра" : "Filter icon").accessibilityIdentifier("ChooseIcon")
            .popover(isPresented: $icons) {
                if let catalog = ListIconCatalog.shared {
                    AccountListIconPicker(catalog: catalog, recent: model.navigation?.listIcons ?? [], selected: editor.draft.icon,
                        apply: { value, close in
                            if let value { editor.pick(value) }
                            if close { icons = false }
                        }, maxHeight: min(363, height))
                } else { Text(ru ? "Значки недоступны." : "Icons are unavailable.").padding() }
            }
            .onChange(of: icons) { _, open in if !open { focused = true } }
    }
}
