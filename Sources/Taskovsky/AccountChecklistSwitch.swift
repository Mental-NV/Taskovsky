import SwiftUI
import TaskovskySync

struct AccountChecklistSwitch: View {
    @ObservedObject var model: MacAccount
    let task: AccountRecord
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let isList = PersonalChecklist(task)?.isVisible == true
        let label = isList ? (ru ? "Переключиться на текст" : "Switch to text")
                           : (ru ? "Переключиться на чек-лист" : "Switch to checklist")
        Button { model.switchChecklist(task) } label: {
            Image(systemName: isList ? "text.alignleft" : "checklist")
                .frame(width: 24, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(true, interactions: .edit)
        .onKeyPress(keys: [.return, .space]) { _ in model.switchChecklist(task); return .handled }
        .accessibilityLabel(label).accessibilityIdentifier("DetailChecklist").help(label)
        .disabled(!model.canChangeLists)
    }
}

struct AccountChecklistWarning: View {
    @ObservedObject var model: MacAccount
    let change: PersonalChecklistConversion
    @Environment(\.locale) private var locale
    private enum Choice { case cancel, confirm }
    @FocusState private var choice: Choice?

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Переключиться на текст?" : "Switch to text?").font(.headline)
            Text(ru ? "При переключении на текст даты пунктов будут удалены."
                    : "Switching to text clears checklist entry dates.")
            if let error = model.checklistFailure {
                Text(error).foregroundStyle(.red).accessibilityIdentifier("ChecklistSwitchError")
            }
            HStack {
                Button(ru ? "Отмена" : "Cancel") { model.cancelChecklistSwitch(change) }
                    .focusable(true, interactions: .edit).focused($choice, equals: .cancel)
                    .onKeyPress(keys: [.return, .space]) { _ in model.cancelChecklistSwitch(change); return .handled }
                    .accessibilityIdentifier("CancelChecklistSwitch")
                Spacer()
                Button(ru ? "Переключить" : "Switch", role: .destructive) { model.confirmChecklistSwitch(change) }
                    .focusable(true, interactions: .edit).focused($choice, equals: .confirm)
                    .onKeyPress(keys: [.return, .space]) { _ in model.confirmChecklistSwitch(change); return .handled }
                    .accessibilityIdentifier("ConfirmChecklistSwitch")
                    .disabled(model.checklistFailure != nil || model.workspace?.state.paused != false)
            }
        }
        .fixedSize(horizontal: false, vertical: true).padding(20).frame(width: 320)
        .disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .onExitCommand { model.cancelChecklistSwitch(change) }
        .onChange(of: model.checklistFailure) { _, error in
            if error != nil { choice = .cancel }
        }
        .task { await Task.yield(); choice = .cancel }
    }
}
