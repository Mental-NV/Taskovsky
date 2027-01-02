import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountTaskTagPicker: Identifiable {
    let id = UUID()
    var draft: PersonalTaskTags
    var query = ""
    var creation: AccountTagEditor?
    var stale = false
    var tooMany = false
    var error: String?
    init(_ draft: PersonalTaskTags) { self.draft = draft }
}

struct AccountTaskTagsPresentation: ViewModifier {
    @ObservedObject var model: MacAccount
    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { model.taskTags }, set: { showing in
            if showing == nil, let picker = model.taskTags { model.cancelTaskTags(picker) }
        })) { picker in
            AccountTaskTags(model: model, picker: picker)
        }
    }
}

struct AccountTaskTags: View {
    @ObservedObject var model: MacAccount
    @Bindable var picker: AccountTaskTagPicker
    @FocusState private var searchFocused: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let batch = picker.draft.batch
        let search = ru ? "Поиск тегов" : "Search tags"
        VStack(alignment: .leading, spacing: 10) {
            Text(ru ? "Метки" : "Tags").font(.headline)
            TextField(search, text: $picker.query)
                .textFieldStyle(.roundedBorder).controlSize(.large).focused($searchFocused)
                .accessibilityLabel(search).accessibilityIdentifier(batch ? "BatchTagSearch" : "TagSearchInput")
                .onExitCommand { model.cancelTaskTags(picker) }
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(picker.draft.matches(picker.query), id: \.key) { tag in
                        row(tag)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(5)
            }
            .frame(height: 154).disabled(picker.stale)
            if picker.draft.offersCreation(picker.query) {
                Button(ru ? "Создать тег…" : "Create tag…") { model.createTaskTag(picker) }
                    .disabled(picker.stale || !picker.draft.canCreate(picker.query))
                    .accessibilityIdentifier(batch ? "BatchCreateTag" : "CreateTaskTag")
            }
            if picker.stale {
                Text(ru ? "Данные изменились. Откройте список снова." : "These items changed. Reopen Tags.")
            } else if picker.tooMany {
                Text(ru ? "Не более 64 тегов на задачу." : "Each task can have up to 64 tags.")
            } else if let error = picker.error { Text(error) }
            HStack {
                Spacer()
                Button(ru ? "Назад" : "Back") { model.cancelTaskTags(picker) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("SheetBack")
                if !batch {
                    Button(ru ? "Применить" : "Apply") { model.applyTaskTags(picker) }
                        .keyboardShortcut(.defaultAction).accessibilityIdentifier("ApplyDetailSheet")
                        .disabled(picker.stale || picker.tooMany)
                }
            }
        }
        .padding(16).frame(width: 336).disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .task { searchFocused = true }
        .sheet(item: Binding(get: { picker.creation }, set: { showing in
            if showing == nil, let editor = picker.creation { model.cancelTag(editor) }
        }), onDismiss: { searchFocused = true }) { editor in
            AccountTagSheet(model: model, editor: editor)
        }
    }

    @ViewBuilder private func row(_ tag: AccountRecord) -> some View {
        let id = tag.key.id
        let name = tag.tagName ?? ""
        let checked = picker.draft.checked.contains(id)
        let indent: CGFloat = tag.tagParent == nil ? 0 : 18
        if picker.draft.batch {
            Button {
                picker.tooMany = false
                picker.draft.toggle(id)
                model.applyTaskTags(picker)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark").opacity(checked ? 1 : 0)
                    Text(name).lineLimit(1)
                }
                .padding(.leading, indent).frame(maxWidth: .infinity, minHeight: 23, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityIdentifier("BatchChoice-" + id)
            .accessibilityLabel(name).accessibilityAddTraits(checked ? .isSelected : [])
        } else {
            Toggle(isOn: Binding(get: { checked }, set: { value in
                if value != picker.draft.checked.contains(id) {
                    picker.tooMany = false
                    picker.draft.toggle(id)
                }
            })) {
                HStack(spacing: 5) {
                    if let hex = tag.tagColor {
                        Circle().fill(Color(hex: hex)).frame(width: 9, height: 9)
                    }
                    Text(name).lineLimit(1)
                }
            }
            .toggleStyle(.checkbox).focusable(true, interactions: .edit)
            .onKeyPress(keys: [.space], phases: .down) { _ in
                picker.tooMany = false
                picker.draft.toggle(id)
                return .handled
            }
            .padding(.leading, indent).accessibilityIdentifier("tag-" + id)
            .help(name).accessibilityLabel(name)
        }
    }
}

enum TaskTypeAction {
    static func title(toNote: Bool, ru: Bool) -> String {
        if toNote { return ru ? "Преобразовать в заметку" : "Convert to Note" }
        return ru ? "Преобразовать в задачу" : "Convert to Task"
    }

    static func icon(toNote: Bool) -> String { toNote ? "note.text" : "checkmark.square" }
}

struct AccountBatchPanel: View {
    @ObservedObject var model: MacAccount
    let count: Int
    var compact = false
    @Environment(\.locale) private var locale

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    var body: some View {
        panel.focusedSceneValue(\.accountBatch, model)
    }

    @ViewBuilder private var panel: some View {
        let conversion = model.groupConversion
        if compact {
            let label = Text(ru ? "Выбрано \(count)" : "\(count) selected").lineLimit(1)
                .accessibilityIdentifier("BatchCount")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    label
                    Spacer(minLength: 0)
                    controls(conversion)
                    cancel
                }
                VStack(spacing: 5) {
                    HStack {
                        label
                        Spacer(minLength: 0)
                        cancel
                    }
                    HStack(spacing: 14) {
                        controls(conversion)
                        Spacer(minLength: 0)
                    }
                }
                .padding(.vertical, 6)
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    let number = Text("\(count)").foregroundColor(.accentColor)
                    Text(ru ? "Выбрано элементов: \(number)" : "You have chosen \(number) items")
                        .font(.headline).accessibilityIdentifier("BatchCount")
                    Spacer(minLength: 0)
                    cancel.buttonStyle(.link)
                }
                VStack(alignment: .leading, spacing: 0) {
                    AccountBatchDateButton(model: model, compact: false)
                    if model.batchSelection?.showsShiftButton == true {
                        AccountBatchDateButton(model: model, compact: false, direct: true)
                    }
                    AccountBatchFlag(model: model, compact: false)
                    tags.buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .padding(.horizontal, 12)
                .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 6))
                convert(conversion)
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder private func controls(_ conversion: PersonalTaskConversion?) -> some View {
        AccountBatchDateButton(model: model, compact: true)
        if model.batchSelection?.showsShiftButton == true {
            AccountBatchDateButton(model: model, compact: true, direct: true)
        }
        AccountBatchFlag(model: model, compact: true)
        tags.labelStyle(.iconOnly).help(ru ? "Теги" : "Tags")
        if let conversion { convert(conversion) }
    }

    private var tags: some View {
        Button { model.chooseGroupTags() } label: {
            Label(ru ? "Теги" : "Tags", systemImage: "tag")
        }
        .accessibilityIdentifier("BatchTags").disabled(!model.canChangeLists || model.groupTags == nil)
    }

    private var cancel: some View {
        Button(ru ? "Отмена" : "Cancel") { model.selection = nil }.accessibilityIdentifier("BatchCancel")
    }

    private func convert(_ change: PersonalTaskConversion?) -> some View {
        let toNote = change?.toNote ?? model.visibleRows.contains {
            model.selectionGroup?.keys.contains($0.record.key) == true && !$0.isNote
        }
        let title = TaskTypeAction.title(toNote: toNote, ru: ru)
        func apply() { if let change { model.convertSelection(change) } }
        return Button(action: apply) {
            VStack(spacing: 6) {
                Image(systemName: TaskTypeAction.icon(toNote: toNote))
                    .foregroundStyle(change == nil ? Color.secondary : Color.accentColor)
                if !compact { Text(title).multilineTextAlignment(.center) }
            }
            .frame(maxWidth: compact ? 28 : .infinity, minHeight: compact ? 26 : 64)
            .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(change == nil || !model.canChangeLists || model.savingDetail)
        .accessibilityIdentifier("BatchConvert").accessibilityLabel(title).help(title)
        .focusable(true, interactions: .edit)
        .onKeyPress(keys: [.space, .return]) { _ in apply(); return .handled }
    }
}
