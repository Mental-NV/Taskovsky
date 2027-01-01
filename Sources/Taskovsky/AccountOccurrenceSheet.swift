import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountOccurrenceEditor: Identifiable {
    typealias Scope = PersonalOccurrenceEdit.Scope
    let target: PersonalOccurrenceSkip
    let date: AccountTaskDateEditor?
    var text: PersonalTaskText
    var proposal: PersonalOccurrenceEdit?
    var selected = Scope.this
    var returnToSave = false
    var problem: String? {
        didSet { date?.error = problem }
    }

    init(_ target: PersonalOccurrenceSkip, date: AccountTaskDateEditor?) {
        self.target = target
        self.date = date
        text = PersonalTaskText(target.task)
    }

    func prepare(clear: Bool) throws -> PersonalOccurrenceEdit {
        guard let date else { return try PersonalOccurrenceEdit(target, text: text) }
        let rule: PersonalOccurrenceEdit.Rule
        if clear || date.repetition == target.rule { rule = .keep }
        else if let repeatRule = date.repetition { rule = .replace(repeatRule) }
        else { rule = .stop }
        return try PersonalOccurrenceEdit(target, change: clear ? .clearDate : .date(date.draft), rule: rule)
    }

    func cancelScope() {
        proposal = nil
        returnToSave = true
        date?.returnToClock = .apply
    }

    func fail(_ error: Error) {
        proposal = nil
        let ru = AccountComposer.russian
        switch error {
        case PersonalOccurrenceEdit.Issue.title:
            problem = ru ? "Введите название длиной до 1024 символов." : "Enter a title of up to 1,024 characters."
        case ReplicaError.staleRecord:
            problem = ru ? "Повтор изменился. Откройте его заново." : "This occurrence changed. Reopen it before editing."
        case PersonalOccurrenceEdit.Issue.invalidRule:
            problem = ru ? "Проверьте правило повтора и дату начала." : "Check the repeat rule and start date."
        default: problem = MacAccount.describe(error)
        }
    }
}

struct AccountOccurrenceSheet: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountOccurrenceEditor
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private enum Field { case title, save }
    @FocusState private var focus: Field?

    var body: some View {
        Group {
            if let proposal = editor.proposal {
                AccountScopePanel(title: editor.target.task.title ?? "", before: proposal.before, after: proposal.after,
                                  scopes: proposal.scopes, selected: $editor.selected, ru: ru, event: false,
                                  cancel: editor.cancelScope, apply: { model.applyOccurrence(editor) })
            } else if let date = editor.date {
                AccountTaskDatePanel(model: model, editor: date)
            } else {
                taskFields
            }
        }
        .disabled(model.operation != nil)
        .interactiveDismissDisabled()
    }

    private var taskFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(ru ? "Изменить задачу" : "Edit task", systemImage: "repeat")
                .font(.headline)
            TextField(ru ? "Название задачи" : "Task title", text: $editor.text.title)
                .focused($focus, equals: .title)
                .accessibilityIdentifier("OccurrenceTitle")
            if editor.target.task.supportsDescriptionEdit {
                Text(ru ? "Описание" : "Description").font(.callout).foregroundStyle(.secondary)
                TextEditor(text: $editor.text.content)
                    .accessibilityLabel(ru ? "Описание" : "Description")
                    .accessibilityIdentifier("OccurrenceContent")
                    .frame(height: 105).padding(4)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            } else {
                Label(ru ? "Markdown только для чтения" : "Read-only Markdown", systemImage: "lock")
                    .foregroundStyle(.secondary)
                ScrollView {
                    Text(verbatim: editor.text.content).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.frame(maxHeight: 110)
            }
            if let error = editor.problem {
                Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("OccurrenceError")
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelOccurrenceEdit(editor) }
                    .keyboardShortcut(.cancelAction)
                Button(ru ? "Сохранить" : "Save") { model.proposeOccurrence(editor) }
                    .keyboardShortcut(.defaultAction).focusable(true, interactions: .edit)
                    .focused($focus, equals: .save)
                    .onKeyPress(.space) { model.proposeOccurrence(editor); return .handled }
                    .accessibilityIdentifier("OccurrenceSave")
            }
        }
        .padding(18).frame(width: 354)
        .task {
            await Task.yield()
            focus = editor.returnToSave ? .save : .title
            editor.returnToSave = false
        }
        .onChange(of: editor.problem) { _, value in if value != nil { focus = .title } }
    }
}

struct AccountScopePanel: View {
    let title: String
    let before: AccountDay?
    let after: AccountDay?
    let scopes: [PersonalOccurrenceEdit.Scope]
    @Binding var selected: PersonalOccurrenceEdit.Scope
    let ru: Bool
    let event: Bool
    let cancel: () -> Void
    let apply: () -> Void
    private enum Field { case choice, apply, cancel }
    @FocusState private var focus: Field?

    private func label(_ scope: PersonalOccurrenceEdit.Scope) -> String {
        switch scope {
        case .this: event ? (ru ? "Только этот повтор" : "Only this occurrence") : ru ? "Текущий повтор" : "This occurrence"
        case .future: ru ? "Все повторы с этого момента" : "This and future occurrences"
        case .all: event ? (ru ? "Все повторы в этой части серии" : "All occurrences in this part of the series") : ru ? "Все незавершённые повторения" : "All unfinished occurrences"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(event ? (ru ? "Изменить повторяющееся событие" : "Edit Recurring Event") :
                 (ru ? "Изменить повторяющуюся задачу" : "Edit Recurring Task")).font(.headline)
            Text(verbatim: title).lineLimit(3).truncationMode(.middle)
            if let before = before, let after = after, before != after {
                let old = TaskDateText.day(before, ru: ru, year: true)
                let new = TaskDateText.day(after, ru: ru, year: true)
                Text(ru ? "Дата начала изменится с \(old) на \(new)" : "Start date changes from \(old) to \(new)")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ScopeDateChange")
            }
            Picker(ru ? "Применить к" : "Apply to", selection: $selected) {
                ForEach(scopes, id: \.self) { choice in
                    Text(label(choice)).tag(choice)
                }
            }
            .labelsHidden().pickerStyle(.radioGroup).focusable(true, interactions: .edit)
            .focused($focus, equals: .choice)
            .accessibilityIdentifier("OccurrenceScope")
            Divider()
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { cancel() }
                    .keyboardShortcut(.cancelAction).focusable(true, interactions: .edit)
                    .focused($focus, equals: .cancel)
                    .onKeyPress(keys: [.space, .return]) { _ in cancel(); return .handled }
                    .accessibilityIdentifier("CancelScope")
                Button(ru ? "Применить" : "Apply") { apply() }
                    .focusable(true, interactions: .edit).focused($focus, equals: .apply)
                    .onKeyPress(.space) { apply(); return .handled }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("ApplyScope")
            }
        }
        .padding(18).frame(width: 354)
        .task { await Task.yield(); focus = .choice }
        .onKeyPress(keys: [.tab, .upArrow, .downArrow, .leftArrow, .rightArrow]) { key in
            if key.key != .tab {
                guard focus == .choice, let index = scopes.firstIndex(of: selected) else { return .ignored }
                let count = scopes.count
                let backwards = key.key == .upArrow || key.key == .leftArrow
                selected = scopes[(index + (backwards ? count - 1 : 1)) % count]
                return .handled
            }
            let order: [Field] = [.choice, .apply, .cancel]
            let index = order.firstIndex(of: focus ?? .choice) ?? 0
            focus = order[(index + (key.modifiers.contains(.shift) ? 2 : 1)) % 3]
            return .handled
        }
    }
}
