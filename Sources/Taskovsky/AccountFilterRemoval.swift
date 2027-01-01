import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountFilterRemoval: Identifiable {
    let draft: PersonalFilterRemoval
    var stale = false
    var error: String?

    init(_ draft: PersonalFilterRemoval) {
        self.draft = draft
    }
}

struct AccountFilterRemovalSheet: View {
    @ObservedObject var model: MacAccount
    @Bindable var prompt: AccountFilterRemoval
    let width: CGFloat
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let name = prompt.draft.item.name
        let stale = prompt.stale || model.workspace.map { !prompt.draft.isCurrent(in: $0) } ?? true
        VStack(alignment: .leading, spacing: 14) {
            Text(ru ? "Удалить фильтр" : "Delete Filter").font(.headline)
            Text(verbatim: ru ? "Удалить фильтр «\(name)»? Задачи в нём сохранятся."
                 : "Delete the filter “\(name)”? Its tasks will be kept.")
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("FilterRemovalMessage")
            if stale {
                Text(ru ? "Фильтр изменился или недоступен. Проверьте его ещё раз."
                     : "This filter changed or is unavailable. Check it again before deleting.")
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("FilterRemovalStale")
            } else if let error = prompt.error {
                Text(verbatim: error).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelFilterRemoval(prompt) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelFilterRemoval")
                Button(ru ? "Удалить" : "Delete", role: .destructive) { model.confirmFilterRemoval(prompt) }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("ConfirmFilterRemoval")
                    .disabled(stale)
            }
        }
        .padding(20).frame(width: width)
        .disabled(model.operation != nil).interactiveDismissDisabled(model.operation != nil)
        .onExitCommand { model.cancelFilterRemoval(prompt) }
    }
}
