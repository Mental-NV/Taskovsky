import SwiftUI
import TaskovskySync

struct AccountCompletionButton: View {
    @ObservedObject var model: MacAccount
    let key: RecordKey
    private let generated: AccountRecord?
    let identifier: String
    @Environment(\.locale) private var locale

    private let square: Bool

    init(model: MacAccount, item: AccountRecord, identifier: String, square: Bool = false) {
        self.square = square
        self.model = model
        key = item.key
        generated = item.occurrence == nil ? nil : item
        self.identifier = identifier
    }

    var body: some View {
        if let item = generated ?? model.workspace?.state.records[key] {
            CompletionControl(item: item, identifier: identifier, ru: locale.language.languageCode?.identifier == "ru",
                              square: square) {
                model.toggleCompletion(item, action: $0)
            }
            .frame(width: 26, height: 26)
            .disabled(!model.canChangeLists || model.savingDetail || !model.canComplete(item))
        }
    }
}

struct CompletionControl: NSViewRepresentable {
    let item: AccountRecord
    let identifier: String
    let ru: Bool
    var allowsChoices = true
    var square = false
    let perform: (PersonalTaskCompletion.Action) -> Void
    @Environment(\.isEnabled) private var enabled

    final class Control: NSButton {
        var owner: CompletionControl?
        override var acceptsFirstResponder: Bool { isEnabled }
        override var canBecomeKeyView: Bool { isEnabled }
        @objc func toggle() { owner?.perform(.toggle) }

        override func keyDown(with event: NSEvent) {
            let mods = event.modifierFlags.intersection([.command, .option, .shift, .control])
            if event.keyCode == 109 && mods == .shift { showChoices() }
            else if mods.isEmpty && [36, 49, 76].contains(event.keyCode) { performClick(nil) }
            else { super.keyDown(with: event) }
        }

        override func rightMouseDown(with event: NSEvent) { showChoices() }

        override func mouseDown(with event: NSEvent) {
            if event.modifierFlags.contains(.control) { showChoices() }
            else { super.mouseDown(with: event) }
        }

        override func accessibilityPerformShowMenu() -> Bool {
            guard isEnabled, owner?.allowsChoices == true else { return false }
            showChoices()
            return true
        }

        private func showChoices() {
            guard let owner, owner.allowsChoices, isEnabled else { return }
            window?.makeFirstResponder(self)
            let menu = NSMenu()
            menu.minimumWidth = 145
            func choice(_ name: String, _ id: String, _ selected: Bool, _ action: PersonalTaskCompletion.Action) {
                let item = NSMenuItem(title: name, action: #selector(choose(_:)), keyEquivalent: "")
                item.setAccessibilityIdentifier("ClosedStatus-" + id)
                item.state = selected ? .on : .off
                item.representedObject = { if !selected { owner.perform(action) } }
                item.target = self
                menu.addItem(item)
            }
            choice(owner.ru ? "Выполнено" : "Completed", "completed", owner.item.isCompleted, .complete)
            if owner.item.occurrence == nil {
                choice(owner.ru ? "Не буду делать" : "Won’t Do", "abandoned", owner.item.isAbandoned, .abandon)
            }
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY), in: self)
        }

        @objc private func choose(_ sender: NSMenuItem) { (sender.representedObject as? () -> Void)?() }
    }

    func makeNSView(context: Context) -> Control {
        let control = Control()
        control.target = control
        control.action = #selector(Control.toggle)
        control.isBordered = false
        control.imagePosition = .imageOnly
        control.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        return control
    }

    func updateNSView(_ control: Control, context: Context) {
        let label = item.isClosed ? (ru ? "Открыть снова" : "Reopen") : (ru ? "Выполнить" : "Complete")
        let icon = item.isCompleted ? "checkmark.circle.fill" : item.isAbandoned ? "xmark.circle" : (square ? "square" : "circle")
        control.owner = self
        control.isEnabled = enabled
        control.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
        control.contentTintColor = item.isClosed ? .secondaryLabelColor : NSColor((item.priority ?? .none).flagColor)
        control.setAccessibilityIdentifier(identifier)
        control.setAccessibilityLabel(label)
        control.toolTip = label + " · " + (item.title ?? "")
    }
}

@MainActor
final class AccountCompletionDateEditor: ObservableObject, Identifiable {
    let task: AccountRecord
    let zone: TimeZone
    let session: UUID
    let generation: String
    let firstWeekday: Int
    let original: AccountDay
    let today: AccountDay
    @Published var error: String?
    @Published var day: AccountDay { didSet { if day != oldValue { error = nil } } }

    init?(task: AccountRecord, owner: AccountWorkspace, zone: TimeZone, now: Date = Date()) {
        let clock = AccountClock(zone: zone)
        guard owner.canToggleCompletion(task), let time = task.completionTime(in: clock) else { return nil }
        self.task = task
        self.zone = zone
        session = owner.session
        generation = owner.state.generation
        firstWeekday = owner.firstWeekday
        original = time.day
        today = clock.local(now).day
        day = min(today, original)
    }

    var canApply: Bool { day != original && day <= today }
}

struct AccountCompletionDateSheet: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var editor: AccountCompletionDateEditor
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let name = ru ? "Дата выполнения" : "Completion date"
        VStack(spacing: 6) {
            Text(name).font(.headline)
            Text(editor.day.value).monospacedDigit().foregroundStyle(.secondary)
                .accessibilityIdentifier("SelectedCompletionDate")
            AccountDatePicker(initial: editor.day, firstWeekday: editor.firstWeekday, label: name, latest: editor.today) {
                editor.day = $0
            }
            .accessibilityIdentifier("CompletionDatePicker")
            if let error = editor.error {
                Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("CompletionDateError")
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelCompletionDate(editor) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelCompletionDate")
                Button(ru ? "Применить" : "Apply") { model.applyCompletionDate(editor) }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("ApplyCompletionDate")
                    .disabled(!editor.canApply || model.workspace?.state.paused != false)
            }
        }
        .padding(16).frame(width: 314)
        .disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
    }
}

struct AccountTaskNotice: View {
    @ObservedObject var model: MacAccount
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        if let notice = model.moveNotice {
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
        } else if let notice = model.batchNotice {
            switch notice.change {
            case .conversion(let change):
                let note = change.toNote
                let title = note ? (ru ? "Преобразовано в заметку" : "Converted to note")
                                 : (ru ? "Преобразовано в задачу" : "Converted to task")
                undo(russian: ru, status: (TaskTypeAction.icon(toNote: note), title)) { model.undoBatch(notice) }
            case .shift:
                undo(russian: ru, status: ("calendar", ru ? "Даты перенесены" : "Dates shifted")) {
                    model.undoBatch(notice)
                }
            }
        } else if let notice = model.trashNotice {
            undo(russian: ru, status: ("trash", ru ? "Перемещено в корзину" : "Moved to Trash")) {
                model.undoTrash(notice)
            }
        } else if let notice = model.completionNotice {
            undo(russian: ru, status: message(notice.change.outcome, russian: ru)) {
                model.undoCompletion(notice)
            }
        }
    }

    private func undo(russian ru: Bool, status: (icon: String, title: String), perform: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: status.icon)
            Text(status.title).lineLimit(2)
            Spacer(minLength: 0)
            Button(ru ? "Отменить" : "Undo") { perform() }
                .buttonStyle(.link).accessibilityIdentifier("UndoTaskChange")
                .focusable(true, interactions: .edit)
                .onKeyPress(keys: [.space, .return]) { _ in perform(); return .handled }
                .disabled(!model.canChangeLists || model.savingDetail)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
    }

    private func message(_ outcome: PersonalTaskCompletion.Outcome, russian ru: Bool) -> (icon: String, title: String) {
        switch outcome {
        case .completed: ("checkmark.circle", ru ? "Задача выполнена" : "Task completed")
        case .abandoned: ("xmark.circle", ru ? "Задача отменена" : "Task abandoned")
        case .corrected: ("calendar", ru ? "Дата выполнения изменена" : "Completion date changed")
        case .reopened: ("arrow.uturn.backward.circle", ru ? "Задача возобновлена" : "Task reopened")
        case .unchanged: ("", "")
        }
    }
}
