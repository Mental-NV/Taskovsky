import SwiftUI
import TaskovskySync

extension PersonalListOrder.Section {
    var localID: String {
        switch self {
        case .unassigned: "unassigned"
        case .pinned: "pinned"
        case .column(let id): "column-" + id
        case .priority(let level): "priority-" + String(level.rawValue)
        case .due(let day): "due-" + (day?.value ?? "none")
        }
    }

    func fieldTitle(_ ru: Bool) -> String? {
        switch self {
        case .priority(.none): ru ? "Без приоритета" : "No priority"
        case .priority(let level): level.detailLabel(ru)
        case .due(let day): day?.value ?? (ru ? "Без даты" : "No due date")
        default: nil
        }
    }
}

struct AccountTaskSection {
    let heading: PersonalListOrder.Heading
    let folded: Bool
    var rows: [PersonalLists.Row] { folded ? [] : heading.rows }
}

struct AccountSectionHeading: View {
    let section: AccountTaskSection
    let toggle: () -> Void
    @Environment(\.locale) private var locale

    private var title: String {
        let ru = locale.language.languageCode?.identifier == "ru"
        switch section.heading.id {
        case .pinned: return ru ? "Закреплённые" : "Pinned"
        case .unassigned: return ru ? "Без раздела" : "Unassigned"
        case .column: return section.heading.name
        case .priority, .due: return section.heading.id.fieldTitle(ru) ?? ""
        }
    }

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                Image(systemName: section.folded ? "chevron.right" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold)).frame(width: 14)
                Text(title).lineLimit(1).fontWeight(.semibold)
                Text(String(section.heading.rows.count)).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
            }
            .padding(.horizontal, 10).frame(height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(locale.language.languageCode?.identifier == "ru"
              ? "Показано задач " + String(section.heading.rows.count)
              : "Visible task count " + String(section.heading.rows.count))
        .focusable(true, interactions: .edit)
        .onKeyPress(keys: [.space, .return]) { _ in toggle(); return .handled }
        .accessibilityValue(section.folded ? "Collapsed" : "Expanded")
        .accessibilityIdentifier("fold-section-" + section.heading.id.localID)
    }
}

extension PersonalListOrder.Group {
    func title(ru: Bool) -> String {
        switch self {
        case .section: ru ? "Разделы" : "Section"
        case .due: ru ? "Дата" : "Date"
        case .priority: ru ? "Приоритет" : "Priority"
        case .none: ru ? "Нет" : "None"
        }
    }
}

struct AccountListOrderMenu: View {
    let order: PersonalViewOrderDraft
    let choose: (PersonalListOrder.Choice) -> Void
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    private var sorts: [PersonalSmartOrder.Sort] {
        var options: [PersonalSmartOrder.Sort] = [.manual, .due, .title, .tag, .priority]
        if case .smart = order.scope, order.supportsLists { options.insert(.project, at: 1) }
        return options
    }

    var body: some View {
        Menu {
            if order.groups.count > 1 {
                Menu(ru ? "Группировать по" : "Group by") {
                    ForEach([PersonalListOrder.Group.section, .due, .priority, .none].filter(order.groups.contains), id: \.self) { group in
                        choice(group.title(ru: ru), id: "ListGroupBy-" + group.rawValue, marked: order.group == group) {
                            choose(.group(group))
                        }
                    }
                }
                .accessibilityIdentifier("ListGroupBy")
            }
            Menu(ru ? "Сортировать по" : "Sort by") {
                ForEach(sorts, id: \.self) { sort in
                    let title = sort == .manual ? (ru ? "Вручную" : "Custom") : sort.title(ru: ru)
                    choice(title, id: "ListOrderBy-" + sort.rawValue,
                           marked: order.sort == sort || sort == .manual && order.sort == .standard) {
                        choose(.sort(sort))
                    }
                }
            }
            .accessibilityIdentifier("ListOrderBy")
        } label: {
            Image(systemName: "arrow.up.arrow.down").frame(width: 26, height: 24).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(ru ? "Сортировка и группировка" : "Sort and group")
        .accessibilityIdentifier("ViewOptions")
    }

    private func choice(_ name: String, id: String, marked: Bool, apply: @escaping () -> Void) -> some View {
        Button(action: apply) {
            if marked { Label(name, systemImage: "checkmark") }
            else { Text(name) }
        }.accessibilityIdentifier(id)
    }
}

@MainActor @Observable final class AccountSectionEditor: Identifiable {
    let id = UUID()
    let session: UUID
    var draft: PersonalListSection
    var issue: PersonalListSection.Issue?
    var message: String?

    init(_ draft: PersonalListSection, session: UUID) {
        self.draft = draft
        self.session = session
    }
}

struct AccountSectionNameField: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountSectionEditor
    let restore: () -> Void
    @Environment(\.locale) private var locale
    @FocusState private var active: Bool
    @State private var returnToMenu = false

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var problem: String? {
        switch editor.issue {
        case .empty: ru ? "Название группы не может быть пустым." : "The section name can't be empty."
        case .duplicate: ru ? "Название группы уже существует" : "The section already exists."
        case .invalidName:
            ru ? "Введите название без специальных символов, например # или /."
               : "Choose a section name without punctuation such as # or /."
        case nil: editor.message
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(ru ? "Название раздела" : "Section name", text: Binding(get: { editor.draft.name }, set: { text in
                guard text.utf16.count <= 64 else { return }
                editor.draft.name = text
                editor.issue = nil
                editor.message = nil
            }))
            .fontWeight(.semibold).focused($active)
            .accessibilityIdentifier(editor.draft.isBoardRename ? "column-section-name" :
                editor.draft.isTimeline ? "timeline-section-name" : "SectionName")
            .onSubmit {
                returnToMenu = true
                model.finishSection(editor)
            }
            .onExitCommand {
                returnToMenu = true
                model.cancelSection(editor)
            }
            .onChange(of: active) { was, now in
                if was && !now && model.operation == nil {
                    returnToMenu = false
                    model.finishSection(editor, blur: true)
                }
            }
            if let problem {
                Text(problem).font(.callout).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("SectionError")
            }
        }
        .disabled(model.operation != nil)
        .task { active = true }
        .onDisappear {
            if model.sectionEditor === editor, model.navigation?.isProject != true ||
                model.navigation?.project != editor.draft.order.project.key.id {
                model.finishSection(editor, blur: true)
            } else if returnToMenu { restore() }
        }
    }
}

struct AccountSectionMenu: View {
    @ObservedObject var model: MacAccount
    let order: PersonalListOrder
    let id: String
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        Menu {
            Button(ru ? "Переименовать" : "Rename") { model.editSection(order, editing: id) }
                .accessibilityIdentifier("SectionRename")
            Button(ru ? "Добавить секцию вверху" : "Add Section Above") { model.editSection(order, beside: id, after: false) }
                .accessibilityIdentifier("SectionAbove")
            Button(ru ? "Добавить секцию внизу" : "Add Section Below") { model.editSection(order, beside: id) }
                .accessibilityIdentifier("SectionBelow")
            if let index = order.columns.firstIndex(where: { $0.key.id == id }) {
                if index > 0 {
                    Button(ru ? "Переместить вверх" : "Move up") {
                        model.moveSection(order, id: id, beside: order.columns[index - 1].key.id, after: false)
                    }.accessibilityIdentifier("SectionMoveUp")
                }
                if index + 1 < order.columns.count {
                    Button(ru ? "Переместить вниз" : "Move down") {
                        model.moveSection(order, id: id, beside: order.columns[index + 1].key.id, after: true)
                    }.accessibilityIdentifier("SectionMoveDown")
                }
            }
            if let key = order.columns.first(where: { $0.key.id == id })?.key {
                SectionTransferCommand(model: model, key: key, fromList: true)
                SectionRemovalCommand(model: model, key: key, fromList: true)
            }
        } label: { Image(systemName: "ellipsis").frame(width: 28, height: 28).contentShape(Rectangle()) }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .disabled(!model.canChangeLists)
        .accessibilityLabel(ru ? "Ещё" : "More").accessibilityIdentifier("section-more-" + id)
        .modifier(SectionTransferPresentation(model: model, id: id, fromList: true))
    }
}
