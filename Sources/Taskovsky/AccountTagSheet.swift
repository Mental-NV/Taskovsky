import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountTagEditor: Identifiable {
    let id = UUID()
    var draft: PersonalTag
    var stale = false
    var issue: PersonalTag.Issue?
    var error: String?
    init(_ draft: PersonalTag) { self.draft = draft }

    func message(ru: Bool) -> String? {
        if stale { return ru ? "Тег изменился. Откройте его снова." : "This tag changed. Reopen it." }
        switch draft.issue ?? issue {
        case .empty: return nil
        case .invalidName:
            return ru ? "Используйте имя тега без пробелов и специальных символов."
                : "Use a tag name without spaces or reserved punctuation."
        case .duplicate: return ru ? "Такой тег уже существует." : "This tag already exists."
        case .color: return ru ? "Выберите цвет." : "Choose a color."
        case .depth: return ru ? "Выберите тег верхнего уровня." : "Choose a top-level parent tag."
        case nil: return error
        }
    }
}

struct AccountTagPresentation: ViewModifier {
    @ObservedObject var model: MacAccount
    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { model.tagEditor }, set: { showing in
            if showing == nil, let editor = model.tagEditor { model.cancelTag(editor) }
        })) { editor in
            AccountTagSheet(model: model, editor: editor)
        }
    }
}

struct AccountTagSheet: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountTagEditor
    @FocusState private var nameFocused: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let heading = editor.draft.original == nil ? (ru ? "Добавить тег" : "Add Tag") : (ru ? "Изменить тег" : "Edit Tag")
        let name = ru ? "Название" : "Name"
        let parent = ru ? "Родительский тег" : "Parent tag"
        let choices = [("", ru ? "Нет" : "None")] + editor.draft.parents.map { ($0.key.id, $0.tagName ?? "") }
        VStack(alignment: .leading, spacing: 12) {
            Text(heading).font(.headline)
            TextField(name, text: Binding(get: { editor.draft.name }, set: { value in
                let limit = max(64, editor.draft.original?.tagName?.utf16.count ?? 0)
                guard value.utf16.count <= limit else { return }
                editor.draft.name = value
                editor.issue = nil
            })).textFieldStyle(.roundedBorder).controlSize(.large).focused($nameFocused)
                .accessibilityIdentifier("TagName").accessibilityLabel(name)
                .onSubmit { model.saveTag(editor) }
                .onExitCommand { model.cancelTag(editor) }
            if let message = editor.message(ru: ru) {
                Text(message).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("TagError")
            }
            AccountColorPalette(color: $editor.draft.color, ru: ru)
                .accessibilityIdentifier("TagPalette")
            if editor.draft.allowsParent {
                HStack {
                    Text(parent)
                    Spacer(minLength: 10)
                    AccountChoiceField(identifier: "TagParent", label: parent, values: choices,
                        selection: Binding(get: { editor.draft.parent ?? "" }, set: { id in
                            editor.draft.parent = id.isEmpty ? nil : id
                            editor.issue = nil
                        }))
                }
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelTag(editor) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelTag")
                Button(ru ? "Сохранить" : "Save") { model.saveTag(editor) }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("SaveTag")
                    .disabled(editor.stale || editor.draft.issue != nil)
            }
        }
        .padding(18).frame(width: 364).disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .task { nameFocused = true }
    }
}
