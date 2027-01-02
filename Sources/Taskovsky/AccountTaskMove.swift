import SwiftUI
import TaskovskySync

@MainActor
final class AccountTaskMoveEditor: ObservableObject, Identifiable {
    let task: AccountRecord
    let session: UUID
    let generation: String
    let choices: [PersonalTaskDestination]
    @Published var project: String {
        didSet { if oldValue != project { error = nil } }
    }
    @Published private var selections: [String: String]
    @Published var error: String?

    init?(task: AccountRecord, owner: AccountWorkspace, choices: [PersonalTaskDestination], preferred: String?) {
        guard let source = task.projectID, choices.contains(where: { $0.id == source }) else { return nil }
        self.task = task
        session = owner.session
        generation = owner.state.generation
        self.choices = choices
        project = choices.first(where: { $0.id == preferred })?.id ?? source
        selections = [source: task.taskSectionID ?? ""]
    }

    var sections: [PersonalTaskDestination.Section] { choices.first { $0.id == project }?.sections ?? [] }
    var section: String {
        get { selections[project] ?? "" }
        set {
            if newValue != section { selections[project] = newValue; error = nil }
        }
    }

    var move: PersonalTaskMove { PersonalTaskMove(task, project: project, section: section.isEmpty ? nil : section) }
}

struct AccountTaskMoveSheet: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var editor: AccountTaskMoveEditor
    @Environment(\.locale) private var locale
    @FocusState private var listFocused: Bool

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        VStack(alignment: .leading, spacing: 14) {
            Text(ru ? "Переместить задачу" : "Move task").font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                let name = ru ? "Список" : "List"
                Text(name)
                AccountChoiceField(identifier: "MoveTaskList", label: name, values: editor.choices.map { ($0.id, $0.name) },
                                 selection: $editor.project)
                    .focused($listFocused)
            }
            VStack(alignment: .leading, spacing: 4) {
                let name = ru ? "Раздел" : "Section"
                Text(name)
                AccountChoiceField(identifier: "MoveTaskSection", label: name,
                                 values: [("", ru ? "Без раздела" : "No section")] + editor.sections.map { ($0.id, $0.name) },
                                 selection: $editor.section)
                    .disabled(editor.sections.isEmpty)
            }
            if let error = editor.error {
                Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("MoveTaskError")
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelTaskMove(editor) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelMoveTask")
                Button(ru ? "Переместить" : "Move") { model.confirmTaskMove(editor) }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("ConfirmMoveTask")
                    .disabled(model.workspace?.state.paused != false)
            }
        }
        .padding(20).frame(width: 330)
        .disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .task { await Task.yield(); listFocused = true }
    }
}

struct AccountTaskRowActions: View {
    @ObservedObject var model: MacAccount
    let item: AccountRecord
    @Environment(\.timeZone) private var zone
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        if item.schema == 3, model.workspace?.canEditTitle(item) == true {
            Group {
                if let priority = item.priority, item.taskProgress != nil {
                    Menu(ru ? "Приоритет" : "Priority") {
                        ForEach(CapturePriority.allCases, id: \.self) { value in
                            Button { model.changeTask(item, .priority(value)) } label: {
                                Label(value.detailLabel(ru), systemImage: priority == value ? "checkmark" : "flag")
                            }
                        }
                    }
                }
                Button(item.taskPinned ? (ru ? "Открепить" : "Unpin") : (ru ? "Закрепить" : "Pin")) {
                    model.changeTask(item, .pin(!item.taskPinned))
                }
                if model.workspace?.canToggleCompletion(item) == true {
                    if !item.isClosed {
                        Button(ru ? "Не буду делать" : "Won’t Do") { model.toggleCompletion(item, action: .abandon) }
                            .accessibilityIdentifier("RowAbandonTask")
                    } else if item.completionTime(in: AccountClock(zone: zone)) != nil {
                        Button(ru ? "Изменить дату выполнения" : "Change completion date") {
                            model.chooseCompletionDate(item, zone: zone)
                        }
                        .accessibilityIdentifier("RowChangeCompletionDate")
                    }
                }
                if model.canInsert(item, child: true) {
                    Button(ru ? "Добавить подзадачу" : "Add Subtask") { model.beginRelative(item, child: true) }
                        .accessibilityIdentifier("RowAddSubtask")
                }
                if model.canInsert(item, child: false) {
                    Button(ru ? "Добавить задачу ниже" : "Add task below") { model.beginRelative(item, child: false) }
                        .accessibilityIdentifier("RowAddBelow")
                }
                if model.workspace?.canToggleCompletion(item) == true {
                    Button(ru ? "Связать родительскую задачу…" : "Link Parent Task…") { model.chooseParent(item, fromRow: true) }
                        .accessibilityIdentifier("RowLinkParent")
                }
                Button(ru ? "Открыть в новом окне" : "Open in New Window") { model.openTaskWindow(item) }
                    .accessibilityIdentifier("RowOpenTaskWindow")
                Button(ru ? "Дублировать" : "Duplicate") { model.duplicateTask(item, russian: ru) }
                    .accessibilityIdentifier("RowDuplicateTask")
                Menu(ru ? "Переместить в" : "Move to") {
                    ForEach(Array((model.lists?.taskDestinations ?? []).prefix(6))) { list in
                        Button(list.name) { model.chooseTaskDestination(item, preferred: list.id) }
                    }
                    Button(ru ? "Выбрать список…" : "Choose a list…") { model.chooseTaskDestination(item) }
                }
                Button { model.convertTask(item) } label: {
                    Label(TaskTypeAction.title(toNote: !item.isNote, ru: ru), systemImage: TaskTypeAction.icon(toNote: !item.isNote))
                }
                .accessibilityIdentifier("RowConvertTask")
                Divider()
                Button(ru ? "Удалить…" : "Delete…", role: .destructive) { model.requestTaskTrash(item) }
                    .accessibilityIdentifier("RowDelete")
            }
            .disabled(!model.canChangeLists || model.savingDetail)
        }
    }
}

/// Both gestures present the same commands, including the scoped link.
struct AccountTaskContextMenu: ViewModifier {
    @ObservedObject var model: MacAccount
    let item: AccountRecord
    let address: String?
    @Environment(\.locale) private var locale
    @ViewBuilder private var commands: some View {
        if model.selectionGroup?.keys.contains(item.key) == true {
            AccountBatchMenu(model: model)
        } else {
            AccountTaskRowActions(model: model, item: item)
            if let address {
                Button(locale.language.languageCode?.identifier == "ru" ? "Скопировать ссылку" : "Copy link") {
                    AccountTaskList.copyLink(address, to: .general)
                }
            }
        }
    }

    func body(content: Content) -> some View {
        if item.key.scope == .personal {
            content.modifier(AccountRowMenu(keyboard: !item.isTrashed, commands: commands))
        } else { content }
    }
}

struct AccountRowMenu<Commands: View>: ViewModifier {
    let keyboard: Bool
    let commands: Commands
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var zone
    @State private var anchor = MenuAnchor()
    @State private var showFallback = false

    func body(content: Content) -> some View {
        content
            .contextMenu { commands }
            .background(AnchorView(anchor: anchor))
            .onKeyPress(phases: .down) { press in
                let mods = press.modifiers.intersection([.command, .shift, .control, .option])
                guard keyboard, (mods == .shift && press.key.character == "\u{f70d}") || (mods == .control && press.key == .return),
                      let view = anchor.view, view.window != nil else { return .ignored }
                if #available(macOS 14.4, *) {
                    let menu = NSHostingMenu(rootView: commands.environment(\.locale, locale).environment(\.timeZone, zone))
                    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.maxY), in: view)
                } else {
                    showFallback = true
                }
                return .handled
            }
            .popover(isPresented: $showFallback) {
                VStack(alignment: .leading) { commands }.padding()
            }
    }

    private final class MenuAnchor {
        weak var view: NSView?
    }

    private struct AnchorView: NSViewRepresentable {
        let anchor: MenuAnchor
        final class Anchor: NSView {
            override var isFlipped: Bool { true }
            override func hitTest(_ point: NSPoint) -> NSView? { nil }
        }

        func makeNSView(context: Context) -> Anchor { Anchor() }
        func updateNSView(_ view: Anchor, context: Context) { anchor.view = view }
    }
}
