import SwiftUI
import TaskovskySync

@MainActor
final class AccountPropertiesEditor: ObservableObject, Identifiable {
    enum Issue: Equatable { case invalidProgress, other(String) }
    let task: AccountRecord
    let generation: String
    let session: UUID
    @Published var pinned: Bool
    @Published var progress: String? {
        didSet { if progress != oldValue && issue == .invalidProgress { issue = nil } }
    }
    @Published var issue: Issue?

    init(task: AccountRecord, owner: AccountWorkspace) {
        self.task = task
        generation = owner.state.generation
        session = owner.session
        pinned = task.taskPinned
        progress = task.taskProgress.map(String.init)
    }
}

struct AccountTaskPropertiesSheet: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var editor: AccountPropertiesEditor
    @Environment(\.locale) private var locale
    @FocusState private var focus: Field?
    private enum Field { case progress, pin }

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        VStack(alignment: .leading, spacing: 14) {
            Text(ru ? "Свойства задачи" : "Task properties").font(.headline)
            if editor.progress != nil {
                HStack {
                    Text(ru ? "Прогресс (%)" : "Progress (%)")
                    Spacer()
                    TextField("", text: Binding(get: { editor.progress ?? "" }, set: { editor.progress = $0 }))
                        .textFieldStyle(.roundedBorder).frame(width: 76)
                        .accessibilityLabel(ru ? "Прогресс задачи" : "Task progress")
                        .accessibilityIdentifier("TaskProgress").focused($focus, equals: .progress)
                }
            }
            Toggle(ru ? "Закрепить" : "Pin", isOn: $editor.pinned)
                .toggleStyle(.checkbox).accessibilityIdentifier("TaskPinned")
                .focusable(true, interactions: .edit)
                .onKeyPress(.space) { editor.pinned.toggle(); return .handled }
                .focused($focus, equals: .pin)
            if let issue = editor.issue {
                let message = switch issue {
                case .invalidProgress: ru ? "Введите процент от 0 до 100." : "Enter a percentage from 0 to 100."
                case .other(let text): text
                }
                Text(message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("SheetError")
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelTaskProperties(editor) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("SheetBack")
                Button(ru ? "Применить" : "Apply") { model.saveTaskProperties(editor) }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("ApplyDetailSheet")
                    .disabled(model.workspace?.state.paused != false)
            }
        }
        .padding(20).frame(width: 330)
        .disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .task {
            await Task.yield()
            focus = editor.progress == nil ? .pin : .progress
        }
        .onChange(of: editor.issue) { _, value in if value == .invalidProgress { focus = .progress } }
    }
}

struct AccountTaskPriority: View {
    @ObservedObject var model: MacAccount
    let item: AccountRecord
    @Environment(\.locale) private var locale
    @State private var showing = false
    @State private var restoreFocus = false
    @FocusState private var focused: Bool

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let priority = item.priority ?? .none
        Button { showing = true } label: {
            Image(systemName: priority == .none ? "flag" : "flag.fill")
                .foregroundStyle(priority.flagColor).frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(ru ? "Приоритет" : "Priority")
        .accessibilityLabel(ru ? "Приоритет" : "Priority")
        .accessibilityValue(priority.detailLabel(ru))
        .accessibilityIdentifier("DetailPriority")
        .focusable(true, interactions: .edit).focused($focused)
        .onKeyPress(keys: [.space, .return]) { _ in showing = true; return .handled }
        .disabled(!model.canChangeLists || model.savingDetail)
        .popover(isPresented: $showing, arrowEdge: .bottom) {
            AccountPriorityChoices(selected: priority) { choice in
                showing = false
                if let choice {
                    restoreFocus = true
                    model.changeTask(item, .priority(choice))
                } else { focused = true }
            }
        }
        .onChange(of: model.canChangeLists && !model.savingDetail && restoreFocus) { _, available in
            guard available else { return }
            restoreFocus = false
            if model.detailDraft?.error == nil { focused = true }
        }
    }
}

extension CapturePriority {
    func detailLabel(_ ru: Bool) -> String {
        switch self {
        case .high: ru ? "Высокий" : "High"
        case .medium: ru ? "Средний" : "Medium"
        case .low: ru ? "Низкий" : "Low"
        case .none: ru ? "Нет" : "None"
        }
    }
}

struct AccountPriorityChoices: View {
    let selected: CapturePriority?
    var identifier = "DetailPriority"
    let choose: (CapturePriority?) -> Void
    @Environment(\.locale) private var locale
    @FocusState private var focused: CapturePriority?

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        VStack(spacing: 0) {
            ForEach(CapturePriority.allCases, id: \.self) { priority in
                Button { choose(priority) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: priority == .none ? "flag" : "flag.fill")
                            .foregroundStyle(priority.flagColor).frame(width: 18)
                        Text(priority.detailLabel(ru))
                        Spacer()
                        if priority == selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                    }
                    .padding(.horizontal, 10).frame(height: 34).contentShape(Rectangle())
                    .background(focused == priority ? Color.accentColor.opacity(0.13) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain).focusable(true, interactions: .edit)
                .focused($focused, equals: priority)
                .accessibilityLabel(priority.detailLabel(ru))
                .accessibilityAddTraits(priority == selected ? .isSelected : [])
                .accessibilityIdentifier(identifier + "-" + String(priority.rawValue))
                .onKeyPress(keys: [.return, .space]) { _ in choose(priority); return .handled }
            }
        }
        .padding(6).frame(width: 177)
        .onKeyPress(keys: [.tab, .upArrow, .downArrow], phases: [.down, .repeat]) { key in
            let values = CapturePriority.allCases
            let previous = key.key == .upArrow || key.key == .tab && key.modifiers.contains(.shift)
            let current = values.firstIndex(of: focused ?? selected ?? .high) ?? 0
            focused = values[(current + (previous ? values.count - 1 : 1)) % values.count]
            return .handled
        }
        .onExitCommand { choose(nil) }
        .task { await Task.yield(); focused = selected ?? .high }
    }
}

struct AccountProgressRing: View {
    let task: AccountRecord
    var body: some View {
        if let value = task.visibleProgress {
            Circle().stroke(Color.secondary.opacity(0.25), lineWidth: 1.5)
                .overlay(Circle().trim(from: 0, to: Double(value) / 100)
                    .stroke(Color.accentColor, lineWidth: 1.5).rotationEffect(.degrees(-90)))
                .frame(width: 12, height: 12).padding(.horizontal, 8)
                .help(String(value) + "%")
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel(String(value) + "%")
                .accessibilityIdentifier("task-progress-" + task.key.id)
        }
    }
}

/// The footer has to be a native key view. A focusable SwiftUI Menu
/// receives a focus ring but can ignore both Space and Return on macOS.
struct AccountTaskMenu: NSViewRepresentable {
    @ObservedObject var model: MacAccount
    let task: AccountRecord
    var destination: String? = nil
    @Environment(\.locale) private var locale

    final class Control: NSButton {
        var pin: (() -> Void)?
        var parentLink: (() -> Void)?
        var separate: (() -> Void)?
        @objc func openSeparate() { separate?() }
        var copyAddress: (() -> Void)?
        var child: (() -> Void)?
        var duplicate: (() -> Void)?
        var convert: (() -> Void)?
        var trash: (() -> Void)?
        var abandon: (() -> Void)?
        var properties: (() -> Void)?
        var tags: ((String?) -> Void)?
        var move: ((String?) -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override var canBecomeKeyView: Bool { isEnabled }

        @objc func openMenu() {
            guard isEnabled, let menu else { return }
            window?.makeFirstResponder(self)
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY), in: self)
        }

        @objc func trashTask() { trash?() }
        @objc func abandonTask() { abandon?() }
        @objc func linkParent() { parentLink?() }
        @objc func copyLink() { copyAddress?() }
        @objc func addChild() { child?() }
        @objc func copyTask() { duplicate?() }
        @objc func convertType() { convert?() }
        @objc func togglePin() { pin?() }
        @objc func showTags(_ sender: NSMenuItem) { tags?(sender.representedObject as? String) }
        @objc func showProperties() { properties?() }
        @objc func chooseDestination(_ sender: NSMenuItem) { move?(sender.representedObject as? String) }

        override func keyDown(with event: NSEvent) {
            if event.keyCode == 109, event.modifierFlags.intersection([.command, .control, .option, .shift]) == .shift {
                performClick(nil)
            } else if [36, 49, 76, 125, 126].contains(event.keyCode),
               event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
                performClick(nil)
            } else { super.keyDown(with: event) }
        }
    }

    func makeNSView(context: Context) -> Control {
        let control = Control()
        control.target = control
        control.action = #selector(Control.openMenu)
        control.isBordered = false
        control.imagePosition = destination == nil ? .imageOnly : .imageLeading
        control.image = NSImage(systemSymbolName: destination == nil ? "ellipsis" : "list.bullet", accessibilityDescription: nil)
        control.alignment = .left
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        control.cell?.lineBreakMode = .byTruncatingTail
        control.setAccessibilityRole(.menuButton)
        control.setAccessibilityIdentifier(destination == nil ? "TaskMore" : "DetailMove")
        return control
    }

    func updateNSView(_ control: Control, context: Context) {
        let ru = locale.language.languageCode?.identifier == "ru"
        control.isEnabled = model.canChangeLists && !model.savingDetail
        if let destination {
            control.title = destination
            control.setAccessibilityLabel(ru ? "Переместить в" : "Move to")
            control.setAccessibilityValue(destination)
            control.toolTip = destination
            control.move = { project in
                if let project { model.moveTask(task, directlyTo: project) }
                else { model.chooseTaskDestination(task) }
            }
            let menu = NSMenu()
            for list in model.lists?.taskDestinations ?? [] {
                let entry = menu.addItem(withTitle: list.name, action: #selector(Control.chooseDestination(_:)), keyEquivalent: "")
                entry.target = control
                entry.representedObject = list.id
                entry.setAccessibilityIdentifier("DetailMove-" + list.id)
                entry.state = task.projectID == list.id ? .on : .off
            }
            menu.addItem(.separator())
            menu.addItem(withTitle: ru ? "Выбрать раздел…" : "Choose a section…",
                         action: #selector(Control.chooseDestination(_:)), keyEquivalent: "").target = control
            control.menu = menu
            return
        }
        control.setAccessibilityLabel(ru ? "Ещё" : "More")
        control.pin = { model.changeTask(task, .pin(!task.taskPinned)) }
        control.copyAddress = {
            guard let address = model.workspace?.taskAddress(task) else { return }
            AccountTaskList.copyLink(address, to: .general)
        }
        control.duplicate = { model.duplicateTask(task, russian: ru) }
        control.convert = { model.convertTask(task) }
        control.trash = { model.trashTask(task) }
        control.properties = { model.showTaskProperties(task) }
        let menu = NSMenu()
        let pin = task.taskPinned ? (ru ? "Открепить" : "Unpin") : (ru ? "Закрепить" : "Pin")
        menu.addItem(withTitle: pin, action: #selector(Control.togglePin), keyEquivalent: "").target = control
        if model.workspace?.taskAddress(task) != nil {
            let copy = menu.addItem(withTitle: ru ? "Скопировать ссылку" : "Copy link",
                                    action: #selector(Control.copyLink), keyEquivalent: "")
            copy.setAccessibilityIdentifier("CopyTaskLink")
            copy.target = control
        }
        if !task.isClosed, model.workspace?.canToggleCompletion(task) == true {
            control.abandon = { model.toggleCompletion(task, action: .abandon) }
            let abandon = menu.addItem(withTitle: ru ? "Не буду делать" : "Won’t Do",
                                       action: #selector(Control.abandonTask), keyEquivalent: "")
            abandon.setAccessibilityIdentifier("DetailAbandon")
            abandon.target = control
        }
        if model.canInsert(task, child: true) {
            control.child = { model.beginRelative(task, child: true) }
            let child = menu.addItem(withTitle: ru ? "Добавить подзадачу" : "Add Subtask",
                                     action: #selector(Control.addChild), keyEquivalent: "")
            child.setAccessibilityIdentifier("ReadingAddSubtask")
            child.target = control
        }
        if model.workspace?.canToggleCompletion(task) == true {
            control.parentLink = { model.chooseParent(task) }
            let parent = menu.addItem(withTitle: ru ? "Связать родительскую задачу…" : "Link Parent Task…",
                                      action: #selector(Control.linkParent), keyEquivalent: "")
            parent.setAccessibilityIdentifier("ReadingLinkParent")
            parent.target = control
        }
        if model.workspace?.state.schema == 3 && model.workspace?.canEditTitle(task) == true {
            control.tags = { model.chooseTaskTags(task, toggle: $0) }
            let tags = menu.addItem(withTitle: ru ? "Метки" : "Tags", action: nil, keyEquivalent: "")
            tags.setAccessibilityIdentifier("ReadingTags")
            let choices = NSMenu()
            let checked = Set(task.personalTagIDs)
            for tag in model.lists?.tags ?? [] {
                let item = choices.addItem(withTitle: tag.tagName ?? "", action: #selector(Control.showTags(_:)), keyEquivalent: "")
                item.setAccessibilityIdentifier("ReadingTag-" + tag.key.id)
                item.state = checked.contains(tag.key.id) ? .on : .off
                item.representedObject = tag.key.id
                item.target = control
            }
            let edit = choices.addItem(withTitle: ru ? "Изменить метки…" : "Edit tags…",
                                       action: #selector(Control.showTags(_:)), keyEquivalent: "")
            edit.setAccessibilityIdentifier("EditReadingTags")
            edit.target = control
            tags.submenu = choices
        }
        control.separate = { model.openTaskWindow(task) }
        let separate = menu.addItem(withTitle: ru ? "Открыть в новом окне" : "Open in New Window",
                                    action: #selector(Control.openSeparate), keyEquivalent: "")
        separate.target = control
        separate.setAccessibilityIdentifier("OpenTaskWindow")
        let duplicate = menu.addItem(withTitle: ru ? "Дублировать" : "Duplicate",
                                     action: #selector(Control.copyTask), keyEquivalent: "")
        duplicate.setAccessibilityIdentifier("ReadingDuplicate")
        duplicate.target = control
        let convert = menu.addItem(withTitle: TaskTypeAction.title(toNote: !task.isNote, ru: ru),
                                   action: #selector(Control.convertType), keyEquivalent: "")
        convert.image = NSImage(systemSymbolName: TaskTypeAction.icon(toNote: !task.isNote), accessibilityDescription: nil)
        convert.setAccessibilityIdentifier("ReadingConvert")
        convert.target = control
        menu.addItem(withTitle: ru ? "Свойства задачи" : "Task properties",
                     action: #selector(Control.showProperties), keyEquivalent: "").target = control
        menu.addItem(.separator())
        let trash = menu.addItem(withTitle: ru ? "Удалить" : "Delete", action: #selector(Control.trashTask), keyEquivalent: "")
        trash.setAccessibilityIdentifier("DetailTrash")
        trash.target = control
        control.menu = menu
    }
}
