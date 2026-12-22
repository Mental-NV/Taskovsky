import SwiftUI
import TaskovskySync

@MainActor
final class AccountTaskRemovalPrompt: ObservableObject, Identifiable {
    let task: AccountRecord
    let session: UUID
    let generation: String
    let purge: PersonalTaskLifecycle?
    @Published var error: String?

    init(_ task: AccountRecord, owner: AccountWorkspace, purge: PersonalTaskLifecycle? = nil) {
        self.task = task
        session = owner.session
        generation = owner.state.generation
        self.purge = purge
    }
}

struct AccountTaskTrashSheet: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var prompt: AccountTaskRemovalPrompt
    @Environment(\.locale) private var locale
    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let permanent = prompt.purge != nil
        let title = prompt.task.title ?? ""
        let message = permanent
            ? (ru ? "Задача будет окончательно удалена из корзины. Восстановить «\(title)» больше нельзя."
                  : "The task will be permanently deleted. You can’t recover “\(title)” afterward.")
            : (ru ? "Переместить этот элемент в корзину?" : "Move this item to Trash?")
        AccountTaskConfirmation(model: model,
                                title: permanent ? (ru ? "Удалить навсегда" : "Delete permanently")
                                                 : (ru ? "Удалить задачу" : "Delete task"),
                                message: message, action: ru ? "Удалить" : "Delete",
                                error: prompt.error, errorID: "TaskRemovalError",
                                cancel: { model.cancelTaskRemoval(prompt) }, confirm: { model.confirmTaskRemoval(prompt) })
    }
}

struct AccountTaskConfirmation: View {
    @ObservedObject var model: MacAccount
    let title: String
    let message: String
    let action: String
    let error: String?
    let errorID: String
    let cancel: () -> Void
    let confirm: () -> Void
    var role: ButtonRole? = .destructive
    @Environment(\.locale) private var locale
    private enum Choice { case cancel, accept }
    @FocusState private var choice: Choice?
    @State private var scroll = AccountPromptScroll()

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let height = AccountPromptLabel.height(for: message, width: 280)
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)
            AccountPromptLabel(text: message, width: 280, height: height, scroll: scroll, identifier: "Message")
                .frame(height: min(height, 144))
            if let error = error {
                Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(errorID)
            }
            HStack(spacing: 12) {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { cancel() }
                    .focusable(true, interactions: .edit).focused($choice, equals: .cancel)
                    .onKeyPress(keys: [.space, .return]) { _ in cancel(); return .handled }
                    .accessibilityIdentifier("Cancel")
                Button(action, role: role) { confirm() }
                    .focusable(true, interactions: .edit).focused($choice, equals: .accept)
                    .onKeyPress(keys: [.space, .return]) { _ in confirm(); return .handled }
                    .accessibilityIdentifier("Accept")
                    .disabled(model.workspace?.state.paused != false || error != nil)
            }
        }
        .padding(20).frame(minWidth: 336, idealWidth: 336, maxWidth: 340)
        .onKeyPress(keys: [.home, .end, .pageUp, .pageDown], phases: [.down, .repeat]) { press in
            switch press.key {
            case .home: scroll.goToEdge(end: false)
            case .end: scroll.goToEdge(end: true)
            case .pageUp: scroll.pageUp(nil)
            case .pageDown: scroll.pageDown(nil)
            default: return .ignored
            }
            return .handled
        }
        .disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .onExitCommand { cancel() }
        .onChange(of: error) { _, error in if error != nil { choice = .cancel } }
        .task { await Task.yield(); choice = .cancel }
    }
}

struct AccountTrashActions: View {
    @ObservedObject var model: MacAccount
    let task: AccountRecord
    let sourceName: String
    @State private var destination: String
    @Environment(\.locale) private var locale

    init(model: MacAccount, task: AccountRecord, sourceName: String) {
        self.model = model
        self.task = task
        self.sourceName = sourceName
        _destination = State(initialValue: task.projectID ?? "")
    }

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let choices = model.lists?.taskDestinations ?? []
        let valid = choices.contains { $0.id == destination }
        let unavailable = destination == task.projectID ? sourceName : (ru ? "Список недоступен" : "Unavailable list")
        VStack(alignment: .leading, spacing: 10) {
            let name = ru ? "Восстановить в список" : "Restore to list"
            Text(name).font(.callout).foregroundStyle(.secondary)
            AccountChoiceField(identifier: "Destination", label: name,
                             values: (valid ? [] : [(destination, unavailable)]) + choices.map { ($0.id, $0.name) },
                             selection: $destination)
                .frame(maxWidth: .infinity)
            if !valid {
                Text(ru ? "Выберите активный список." : "Choose an active destination list.")
                    .foregroundStyle(.secondary).font(.callout)
            }
            HStack {
                Button(ru ? "Восстановить" : "Restore") { model.restoreTask(task, to: destination) }
                    .accessibilityIdentifier("TrashAction").disabled(!valid)
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in
                        if valid { model.restoreTask(task, to: destination) }
                        return .handled
                    }
                Spacer(minLength: 4)
                if model.workspace?.canManageTrash(task) == true {
                    Button(ru ? "Удалить навсегда…" : "Delete permanently…", role: .destructive) {
                        model.requestTaskPurge(task)
                    }
                    .accessibilityIdentifier("Purge")
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in model.requestTaskPurge(task); return .handled }
                }
            }
        }
        .disabled(!model.canChangeLists)
    }
}
