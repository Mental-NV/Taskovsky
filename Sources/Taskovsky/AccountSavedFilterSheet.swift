import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountFilterEditor: Identifiable {
    var draft: PersonalFilterDraft
    var rejection: PersonalFilterDraft.Issue?
    var failed = false
    var touched = false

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
    @State private var field: PersonalFilterRule.Field?
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    private func cancel() {
        if icons { icons = false }
        else if field != nil { field = nil }
        else { model.cancelFilter(editor) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Добавить фильтр" : "Add Filter").font(.title3.weight(.semibold))
            HStack(spacing: 10) {
                icon
                TextField(ru ? "Имя" : "Name", text: Binding(get: { editor.draft.name }, set: editor.rename))
                    .textFieldStyle(.plain).focused($focused).accessibilityIdentifier("FilterName")
                    .accessibilityLabel(ru ? "Имя фильтра" : "Filter name")
                    .onSubmit { if field == nil && !icons { model.saveFilter(editor) } }.onExitCommand(perform: cancel)
            }.padding(.horizontal, 10).frame(height: 36)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
            if let message = editor.message(ru) {
                Text(message).font(.callout).foregroundStyle(.red).accessibilityIdentifier("FilterError")
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Text(ru ? "Обычный" : "Normal").font(.headline).accessibilityIdentifier("Normal")
                    NormalFilterFields(rule: $editor.draft.rule, field: $field, options: FilterChoices(owner),
                                       team: owner.supportsTeamFilters, firstWeekday: owner.firstWeekday)
                    TextField(ru ? "Ключевое слово" : "Keyword", text: Binding(get: { editor.draft.rule.words }, set: { value in
                        if value.utf16.count <= editor.keywordLimit { editor.draft.rule.words = value }
                    }))
                        .accessibilityIdentifier("FilterKeyword").textFieldStyle(.roundedBorder)
                }.padding(.horizontal, 2)
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelFilter")
                Button(ru ? "Сохранить" : "Save") { model.saveFilter(editor) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).accessibilityIdentifier("SaveFilter")
                    .disabled(field != nil || icons || editor.draft.issue != nil || editor.rejection != nil || !owner.supportsFilterEditor || owner.state.paused)
            }
        }.padding(20).frame(width: width, height: height)
            .disabled(model.operation != nil).interactiveDismissDisabled(model.operation != nil)
            .onAppear { focused = true }
            .onChange(of: editor.draft.rule) { _, _ in editor.rejection = nil }
            .onExitCommand(perform: cancel)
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
