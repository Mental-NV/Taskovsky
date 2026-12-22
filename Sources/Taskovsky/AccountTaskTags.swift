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

struct AccountBatchTags: View {
    @ObservedObject var model: MacAccount
    let count: Int
    var compact = false
    @Environment(\.locale) private var locale
    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let layout = compact ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 14))
        layout {
            if compact {
                Text(ru ? "Выбрано \(count)" : "\(count) selected").lineLimit(1)
                Spacer(minLength: 0)
            } else {
                Text(ru ? "Выбрано элементов: \(count)" : "You have chosen \(count) items").font(.headline)
            }
            Button { model.chooseGroupTags() } label: {
                Label(ru ? "Теги" : "Tags", systemImage: "tag")
            }
            .accessibilityIdentifier("BatchTags").disabled(!model.canChangeLists || model.groupTags == nil)
            Button(ru ? "Отмена" : "Cancel") { model.selection = nil }.accessibilityIdentifier("BatchCancel")
        }
        .frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity)
    }
}
