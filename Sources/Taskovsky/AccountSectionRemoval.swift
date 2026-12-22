import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountSectionRemoval: Identifiable {
    let id = UUID()
    var draft: PersonalSectionRemoval
    var stale = false
    var error: String?
    init(_ draft: PersonalSectionRemoval) { self.draft = draft }
}

struct SectionRemovalCommand: View {
    @ObservedObject var model: MacAccount
    let key: RecordKey
    let fromList: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        if model.workspace?.supportsSectionActions == true {
            Button(locale.language.languageCode?.identifier == "ru" ? "Удалить" : "Delete", role: .destructive) {
                model.requestSectionRemoval(key, fromList: fromList)
            }
            .accessibilityIdentifier("SectionDelete")
        }
    }
}

struct SectionRemovalPresentation: ViewModifier {
    @ObservedObject var model: MacAccount
    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { model.sectionRemoval }, set: { showing in
            if showing == nil, let prompt = model.sectionRemoval { model.cancelSectionRemoval(prompt) }
        })) { prompt in
            AccountSectionRemovalSheet(model: model, prompt: prompt)
        }
    }
}

struct AccountSectionRemovalSheet: View {
    @ObservedObject var model: MacAccount
    @Bindable var prompt: AccountSectionRemoval
    @Environment(\.locale) private var locale
    @FocusState private var choosing: Bool
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var all: String {
        if !prompt.draft.fromList {
            switch prompt.draft.content {
            case .tasks: return ru ? "задачи" : "tasks"
            case .notes: return ru ? "заметки" : "notes"
            case .mixed: return ru ? "задачи и заметки" : "tasks and notes"
            }
        }
        return switch prompt.draft.content {
        case .tasks: ru ? "все задачи" : "all tasks"
        case .notes: ru ? "все заметки" : "all notes"
        case .mixed: ru ? "все задачи и заметки" : "all tasks and notes"
        }
    }

    private func title(_ choice: PersonalSectionRemoval.Choice) -> String {
        switch choice {
        case .trashOpen:
            let label: String
            switch prompt.draft.openContent {
            case .mixed: label = ru ? "невыполненные задачи и заметки" : "uncompleted tasks and notes"
            case .notes: label = ru ? "заметки" : "notes"
            default: label = ru ? "невыполненные задачи" : "uncompleted tasks"
            }
            return (ru ? "Удалить раздел и " : "Delete the section and ") + label
        case .trashAll, .trashBoard:
            return (ru ? "Удалить раздел и " : "Delete the section and ") + all
        case .move:
            return ru ? "Удалить раздел и переместить \(all) в…" : "Delete the section and move \(all) to…"
        }
    }

    var body: some View {
        let draft = prompt.draft
        let label = ru ? "Целевой раздел" : "Destination section"
        let choices = [("", ru ? "Без раздела" : "Unassigned")] + draft.targets.map { ($0.key.id, draft.name($0)) }
        VStack(alignment: .leading, spacing: 14) {
            Text(ru ? "Удалить колонку" : "Delete Column").font(.headline)
            Picker("", selection: Binding(get: { prompt.draft.choice }, set: { value in
                prompt.draft.choice = value
                if value != .move { prompt.draft.target = nil }
            })) {
                ForEach(draft.choices, id: \.self) { choice in
                    Text(title(choice)).tag(choice).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(choice == .move ? "SectionMove" :
                            choice == .trashOpen ? "SectionTrashOpen" : "SectionTrashAll")
                }
            }
            .labelsHidden().pickerStyle(.radioGroup)
            .focusable(true, interactions: .edit).focused($choosing)
            .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                let options = prompt.draft.choices
                guard let index = options.firstIndex(of: prompt.draft.choice) else { return .ignored }
                let delta = press.key == .downArrow ? 1 : -1
                prompt.draft.choice = options[(index + delta + options.count) % options.count]
                if prompt.draft.choice != .move { prompt.draft.target = nil }
                return .handled
            }
            if draft.choice == .move {
                AccountChoiceField(identifier: "SectionTarget", label: label, values: choices,
                    selection: Binding(get: { prompt.draft.target ?? "" }, set: { value in
                        prompt.draft.target = value.isEmpty ? nil : value
                    }))
                    .padding(.leading, 22)
            }
            if prompt.stale {
                Text(ru ? "Содержимое раздела изменилось. Откройте его снова перед удалением."
                     : "The section contents changed. Reopen it before deleting.")
            } else if let error = prompt.error { Text(error) }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelSectionRemoval(prompt) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelSectionDelete")
                Button(ru ? "Удалить" : "Delete", role: .destructive) { model.confirmSectionRemoval(prompt) }
                    .disabled(prompt.stale).accessibilityIdentifier("ConfirmSectionDelete")
            }
        }
        .padding(18).frame(width: 400).disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .task { choosing = true }
    }
}
