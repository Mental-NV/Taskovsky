import SwiftUI
import TaskovskySync

struct AccountCompletionButton: View {
    @ObservedObject var model: MacAccount
    let key: RecordKey
    let identifier: String
    @Environment(\.locale) private var locale

    init(model: MacAccount, item: AccountRecord, identifier: String) {
        self.model = model
        key = item.key
        self.identifier = identifier
    }

    var body: some View {
        if let item = model.workspace?.state.records[key] {
            control(for: item)
        }
    }

    private func control(for item: AccountRecord) -> some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let label = item.isClosed ? (ru ? "Открыть снова" : "Reopen") : (ru ? "Выполнить" : "Complete")
        return Button { model.toggleCompletion(item) } label: {
            Image(systemName: item.isCompleted ? "checkmark.circle.fill" : item.isClosed ? "xmark.circle" : "circle")
                .font(.system(size: 16))
                .foregroundStyle(item.isClosed ? Color.secondary : (item.priority ?? .none).flagColor)
                .frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(true, interactions: .edit)
        .onKeyPress(keys: [.space, .return]) { _ in model.toggleCompletion(item); return .handled }
        .accessibilityRemoveTraits(.isSelected)
        .accessibilityLabel(label).accessibilityIdentifier(identifier)
        .help(label + " · " + (item.title ?? ""))
        .disabled(!model.canChangeLists || model.savingDetail || model.workspace?.canToggleCompletion(item) != true)
    }
}

struct AccountTaskNotice: View {
    @ObservedObject var model: MacAccount
    @Environment(\.locale) private var locale

    var body: some View {
        if let notice = model.moveNotice {
            let ru = locale.language.languageCode?.identifier == "ru"
            HStack(spacing: 10) {
                Text(ru ? "Перемещено в список «\(notice.name)»" : "Moved to “\(notice.name)”")
                    .lineLimit(2).accessibilityIdentifier("TaskMoved")
                Spacer(minLength: 0)
                Button(ru ? "Открыть список" : "Open list") { model.openMoveDestination(notice) }
                    .buttonStyle(.link).accessibilityIdentifier("OpenMoveDestination")
                    .focusable(true, interactions: .edit).layoutPriority(1)
                    .onKeyPress(keys: [.space, .return]) { _ in model.openMoveDestination(notice); return .handled }
                    .disabled(!model.canChangeLists || model.savingDetail)
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        } else if let notice = model.completionNotice {
            let ru = locale.language.languageCode?.identifier == "ru"
            HStack(spacing: 10) {
                Image(systemName: notice.change.completed ? "checkmark.circle" : "arrow.uturn.backward.circle")
                Text(notice.change.completed ? (ru ? "Задача выполнена" : "Task completed")
                                             : (ru ? "Задача возобновлена" : "Task reopened"))
                    .lineLimit(2)
                Spacer(minLength: 0)
                Button(ru ? "Отменить" : "Undo") { model.undoCompletion(notice) }
                    .buttonStyle(.link).accessibilityIdentifier("UndoTaskChange")
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in model.undoCompletion(notice); return .handled }
                    .disabled(!model.canChangeLists || model.savingDetail)
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
