import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountTagMerge: Identifiable {
    let id = UUID()
    var draft: PersonalTagMerge
    var stale = false
    var tooMany = false
    var error: String?
    init(_ draft: PersonalTagMerge) { self.draft = draft }
}

struct AccountMergePresentation: ViewModifier {
    @ObservedObject var model: MacAccount
    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { model.tagMerge }, set: { showing in
            if showing == nil, let prompt = model.tagMerge { model.cancelTagMerge(prompt) }
        })) { prompt in
            AccountTagMergeSheet(model: model, prompt: prompt)
        }.sheet(item: Binding(get: { model.tagRemoval }, set: { showing in
            if showing == nil, let prompt = model.tagRemoval { model.cancelTagRemoval(prompt) }
        })) { prompt in
            AccountTagRemovalSheet(model: model, prompt: prompt)
        }
    }
}

struct AccountTagMergeSheet: View {
    @ObservedObject var model: MacAccount
    @Bindable var prompt: AccountTagMerge
    @FocusState private var choosing: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let name = prompt.draft.source.tagName ?? ""
        let label = ru ? "Целевой тег" : "Target tag"
        let choices = [("", ru ? "Выберите тег…" : "Choose a tag…")] + prompt.draft.candidates.map { ($0.key.id, $0.tagName ?? "") }
        VStack(alignment: .leading, spacing: 14) {
            Text(ru ? "Объединить теги" : "Merge Tags").font(.headline)
            Text(ru ? "Задачи, вложенные теги и сохранённые фильтры перейдут к выбранному тегу. Тег «\(name)» будет удалён."
                 : "Tasks, subtags, and saved filters will use the selected tag. The merge removes “\(name)”.")
                .fixedSize(horizontal: false, vertical: true)
            AccountChoiceField(identifier: "MergeTarget", label: label, values: choices,
                selection: Binding(get: { prompt.draft.target ?? "" }, set: { value in
                    prompt.draft.target = value.isEmpty ? nil : value
                }))
                .frame(maxWidth: 230).focused($choosing)
            if prompt.stale {
                Text(ru ? "Тег изменился. Откройте его снова." : "This tag changed. Reopen it and try again.")
            } else if prompt.tooMany {
                Text(ru ? "Сначала уменьшите число связей этого тега." : "Change some of this tag’s memberships before continuing.")
            } else if let error = prompt.error { Text(error) }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelTagMerge(prompt) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelMergeTag")
                Button(ru ? "Подтвердить" : "Confirm") { model.confirmTagMerge(prompt) }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("ConfirmMergeTag")
                    .disabled(prompt.stale || prompt.tooMany || prompt.draft.destination == nil)
            }
        }
        .padding(18).frame(width: 364).disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .task { choosing = true }
    }
}

@MainActor @Observable final class AccountTagRemoval: Identifiable {
    let id = UUID()
    let source: AccountRecord
    let session: UUID
    let generation: String
    var stale = false
    var tooMany = false
    var error: String?

    init(_ draft: PersonalTag, source: AccountRecord, generation: String) {
        self.source = source
        self.session = draft.session
        self.generation = generation
    }
}

struct AccountTagRemovalSheet: View {
    @ObservedObject var model: MacAccount
    let prompt: AccountTagRemoval
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let name = prompt.source.tagName ?? ""
        VStack(alignment: .leading, spacing: 14) {
            Text(ru ? "Удалить метку" : "Delete tag").font(.headline)
            Text(ru ? "Удалить метку \(name) из её задач?" : "Remove \(name) from its tasks?")
                .fixedSize(horizontal: false, vertical: true)
            if prompt.stale {
                Text(ru ? "Метка изменилась. Откройте её меню снова." : "This tag changed. Open its menu again.")
            } else if prompt.tooMany {
                Text(ru ? "Сначала уменьшите число связей этой метки." : "Change some of this tag’s memberships before continuing.")
            } else if let error = prompt.error { Text(error) }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelTagRemoval(prompt) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("Cancel")
                Button(ru ? "Удалить" : "Delete", role: .destructive) { model.confirmTagRemoval(prompt) }
                    .disabled(prompt.stale || prompt.tooMany).accessibilityIdentifier("Delete")
            }
        }
        .padding(18).frame(width: 350).disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
    }
}
