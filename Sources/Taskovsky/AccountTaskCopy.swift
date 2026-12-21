import SwiftUI
import TaskovskySync

@MainActor
final class AccountTaskCopyPrompt: ObservableObject, Identifiable {
    let copy: PersonalTaskCopy
    let session: UUID
    let generation: String
    let russian: Bool
    @Published var error: String?

    init(copy: PersonalTaskCopy, owner: AccountWorkspace, russian: Bool) {
        self.copy = copy
        session = owner.session
        generation = owner.state.generation
        self.russian = russian
    }
}

struct AccountTaskCopySheet: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var prompt: AccountTaskCopyPrompt

    private enum Choice { case cancel, reset, keep }
    @FocusState private var focus: Choice?

    var body: some View {
        let ru = prompt.russian
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Дублировать" : "Duplicate").font(.headline)
            Text(ru ? "Сохранить отметки в чек-листе этой задачи и статусы подзадач?"
                    : "Keep checked items on this task and the status of each subtask?")
            Text(ru ? "Копия откроется как незавершённая задача. Отметки в чек-листах подзадач будут сняты."
                    : "The copy will be open. Checklist items inside subtasks will be unchecked.")
                .foregroundStyle(.secondary)
            if let error = prompt.error {
                Text(error).foregroundStyle(.red).accessibilityIdentifier("DuplicateTaskError")
            }
            HStack {
                Button(ru ? "Отмена" : "Cancel") { model.cancelTaskCopy(prompt) }
                    .focusable(true, interactions: .edit).focused($focus, equals: .cancel)
                    .onKeyPress(keys: [.return, .space]) { _ in model.cancelTaskCopy(prompt); return .handled }
                    .accessibilityIdentifier("CancelDuplicateTask")
                Spacer()
                Button(ru ? "Сбросить" : "Don’t keep") { model.confirmTaskCopy(prompt, keep: false) }
                    .focusable(true, interactions: .edit).focused($focus, equals: .reset)
                    .onKeyPress(keys: [.return, .space]) { _ in model.confirmTaskCopy(prompt, keep: false); return .handled }
                    .accessibilityIdentifier("ResetDuplicateTask")
                    .disabled(model.workspace?.state.paused != false)
                Button(ru ? "Сохранить" : "Keep") { model.confirmTaskCopy(prompt, keep: true) }
                    .focusable(true, interactions: .edit).focused($focus, equals: .keep)
                    .onKeyPress(keys: [.return, .space]) { _ in model.confirmTaskCopy(prompt, keep: true); return .handled }
                    .accessibilityIdentifier("KeepDuplicateTask")
                    .disabled(model.workspace?.state.paused != false)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20).frame(width: 350)
        .disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .onExitCommand { model.cancelTaskCopy(prompt) }
        .task { await Task.yield(); focus = .cancel }
    }
}
