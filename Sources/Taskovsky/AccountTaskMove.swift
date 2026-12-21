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
                DestinationField(identifier: "MoveTaskList", label: name, values: editor.choices.map { ($0.id, $0.name) },
                                 selection: $editor.project)
                    .focused($listFocused)
            }
            VStack(alignment: .leading, spacing: 4) {
                let name = ru ? "Раздел" : "Section"
                Text(name)
                DestinationField(identifier: "MoveTaskSection", label: name,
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

struct DestinationField: NSViewRepresentable {
    let identifier: String
    let label: String
    let values: [(String, String)]
    @Binding var selection: String
    @Environment(\.isEnabled) private var enabled

    final class Control: NSPopUpButton {
        var changed: ((String) -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override var canBecomeKeyView: Bool { isEnabled }
        @objc func selectValue() {
            if let id = selectedItem?.representedObject as? String { changed?(id) }
        }
        override func keyDown(with event: NSEvent) {
            if [125, 126].contains(event.keyCode),
               event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
                let next = indexOfSelectedItem + (event.keyCode == 125 ? 1 : -1)
                if itemArray.indices.contains(next) {
                    selectItem(at: next)
                    selectValue()
                }
            } else { super.keyDown(with: event) }
        }
    }

    func makeNSView(context: Context) -> Control {
        let field = Control(frame: .zero, pullsDown: false)
        field.target = field
        field.action = #selector(Control.selectValue)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setAccessibilityIdentifier(identifier)
        return field
    }

    func updateNSView(_ field: Control, context: Context) {
        field.setAccessibilityLabel(label)
        field.isEnabled = enabled
        field.changed = { selection = $0 }
        // Adding by title to NSPopUpButton would merge same-named entries.
        if field.itemArray.count != values.count || zip(field.itemArray, values).contains(where: {
            $0.representedObject as? String != $1.0 || $0.title != $1.1
        }) {
            field.removeAllItems()
            for (id, name) in values {
                let item = NSMenuItem(title: name, action: nil, keyEquivalent: "")
                item.representedObject = id
                field.menu?.addItem(item)
            }
        }
        if let index = values.firstIndex(where: { $0.0 == selection }) { field.selectItem(at: index) }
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
                Button(ru ? "Дублировать" : "Duplicate") { model.duplicateTask(item, russian: ru) }
                    .accessibilityIdentifier("RowDuplicateTask")
                Menu(ru ? "Переместить в" : "Move to") {
                    ForEach(Array((model.lists?.taskDestinations ?? []).prefix(6))) { list in
                        Button(list.name) { model.chooseTaskDestination(item, preferred: list.id) }
                    }
                    Button(ru ? "Выбрать список…" : "Choose a list…") { model.chooseTaskDestination(item) }
                }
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
    @Environment(\.timeZone) private var zone
    @State private var anchor = MenuAnchor()
    @State private var showFallback = false

    @ViewBuilder private var commands: some View {
        AccountTaskRowActions(model: model, item: item)
        if let address {
            Button(locale.language.languageCode?.identifier == "ru" ? "Скопировать ссылку" : "Copy link") {
                AccountTaskList.copyLink(address, to: .general)
            }
        }
    }

    func body(content: Content) -> some View {
        content
            .contextMenu { commands }
            .background(AnchorView(anchor: anchor))
            .onKeyPress(phases: .down) { press in
                let mods = press.modifiers.intersection([.command, .shift, .control, .option])
                guard !item.isTrashed, (mods == .shift && press.key.character == "\u{f70d}") || (mods == .control && press.key == .return),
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
