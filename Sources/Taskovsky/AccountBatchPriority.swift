import SwiftUI
import TaskovskySync

private struct AccountBatchKey: FocusedValueKey { typealias Value = MacAccount }

extension FocusedValues {
    var accountBatch: MacAccount? {
        get { self[AccountBatchKey.self] }
        set { self[AccountBatchKey.self] = newValue }
    }
}

/// Keep the Task menu scoped to the list window, even while a separate
/// detail window is open on the same account.
struct AccountBatchCommands: Commands {
    @FocusedValue(\.accountBatch) private var model

    var body: some Commands {
        if let model {
            CommandMenu(AccountComposer.russian ? "Задача" : "Task") {
                AccountBatchMenu(model: model, mainMenu: true)
            }
        }
    }
}

struct AccountBatchMenu: View {
    @ObservedObject var model: MacAccount
    var mainMenu = false
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        if let batch = model.batchSelection {
            if mainMenu {
                AccountBatchDateCommands(model: model, selection: batch, ru: ru)
                    .disabled(!model.canSetGroupDate || model.batchDateEditor != nil)
                Divider()
                ForEach(Array(CapturePriority.allCases.reversed()), id: \.self) { value in
                    Button(value.setTitle(ru)) { model.setGroupPriority(value, for: batch) }
                        .disabled(!model.canSetGroupPriority)
                }
            } else {
                Menu(ru ? "Срок" : "Due Date") {
                    AccountBatchDateCommands(model: model, selection: batch, ru: ru)
                }
                .disabled(!model.canSetGroupDate || model.batchDateEditor != nil)
                Menu(ru ? "Приоритет" : "Priority") {
                    ForEach(CapturePriority.allCases, id: \.self) { value in
                        Button { model.setGroupPriority(value, for: batch) } label: {
                            Label(value.detailLabel(ru), systemImage: value == batch.commonPriority ? "checkmark" : "flag")
                        }
                    }
                }
                .disabled(!model.canSetGroupPriority)
                Button(ru ? "Теги" : "Tags") { model.chooseGroupTags() }
                    .disabled(!model.canChangeLists || model.groupTags == nil)
                if let conversion = model.groupConversion {
                    Button(TaskTypeAction.title(toNote: conversion.toNote, ru: ru)) {
                        model.convertSelection(conversion)
                    }
                    .disabled(!model.canChangeLists || model.savingDetail)
                }
            }
        }
    }
}

private extension CapturePriority {
    func setTitle(_ ru: Bool) -> String {
        switch self {
        case .none: ru ? "Убрать приоритет" : "Set No Priority"
        case .low: ru ? "Назначить низкий приоритет" : "Set Low Priority"
        case .medium: ru ? "Назначить средний приоритет" : "Set Medium Priority"
        case .high: ru ? "Назначить высокий приоритет" : "Set High Priority"
        }
    }
}

struct AccountBatchFlag: View {
    @ObservedObject var model: MacAccount
    let compact: Bool
    @Environment(\.locale) private var locale
    @State private var presented: PersonalBatchSelection?
    @State private var restoreFocus = false
    @FocusState private var focused: Bool

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let title = ru ? "Приоритет" : "Priority"
        let batch = model.batchSelection
        let selected = batch?.commonPriority
        let mixed = batch?.priorityKeys.isEmpty == false ? (ru ? "Разные" : "Mixed") : ""
        let value = selected?.detailLabel(ru) ?? mixed
        Button { presented = batch } label: {
            HStack(spacing: 9) {
                Image(systemName: (selected ?? CapturePriority.none) == CapturePriority.none ? "flag" : "flag.fill")
                    .foregroundStyle(selected?.flagColor ?? .secondary).frame(width: compact ? 24 : 16)
                if !compact {
                    Text(title)
                    Spacer()
                    Text(value).foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: compact ? 26 : 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(title).accessibilityLabel(title)
        .accessibilityValue(value).accessibilityIdentifier("BatchPriority")
        .focusable(true, interactions: .edit).focused($focused)
        .onKeyPress(keys: [.return, .space]) { _ in
            presented = batch
            return .handled
        }
        .disabled(!model.canSetGroupPriority)
        .popover(isPresented: Binding(get: { presented != nil }, set: { if !$0 { presented = nil } }),
                 arrowEdge: .bottom) {
            if let batch = presented {
                AccountPriorityChoices(selected: batch.commonPriority, identifier: "BatchChoice") { choice in
                    presented = nil
                    if let choice {
                        restoreFocus = true
                        model.setGroupPriority(choice, for: batch)
                    } else { focused = true }
                }
            }
        }
        .onChange(of: model.selectionGroup?.keys) { _, _ in
            presented = nil
            restoreFocus = false
        }
        .onChange(of: model.canSetGroupPriority && restoreFocus) { _, ready in
            guard ready else { return }
            restoreFocus = false
            focused = true
        }
    }
}
