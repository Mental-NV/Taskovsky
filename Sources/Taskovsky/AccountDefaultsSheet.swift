import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountDefaultsEditor: Identifiable {
    enum Source { case inline, settings }
    let id = UUID()
    let source: Source
    let lists: [CaptureReference]
    let tags: [CaptureReference]
    var draft: CaptureDefaults
    var invalidDuration = false
    var stale = false
    var saving = false
    var error: String?

    init(_ draft: CaptureDefaults, source: Source, workspace: AccountWorkspace) {
        self.source = source
        self.draft = draft
        lists = workspace.captureLists(russian: AccountComposer.russian).filter { !$0.isNoteList }
        tags = workspace.captureTags
    }

    func reset() {
        draft.reset()
        invalidDuration = false
        error = nil
    }
}

struct AccountDefaultsSheet: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountDefaultsEditor
    let width: CGFloat
    let height: CGFloat
    private let ru = AccountComposer.russian
    private enum Field: Hashable { case date, mode, toggle, minutes, timed, allDay, priority, tags, list, placement, overdue, reset, cancel, save }
    @FocusState private var focus: Field?

    private var durationError: String {
        ru ? "Укажите длительность от 1 до 525600 минут." : "Enter a duration between 1 and 525600 minutes."
    }

    private var error: String? {
        if editor.stale { return ru ? "Настройки изменились. Откройте их снова." : "Task defaults changed. Reopen settings." }
        return editor.invalidDuration ? durationError : editor.error
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ru ? "Параметры новых задач" : "Task defaults")
                .font(.title2.weight(.semibold)).padding(.horizontal, 18)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        schedule
                        Divider()
                        destination
                        if editor.draft.supportsPlacement {
                            Divider()
                            placement(ru ? "Добавлять задачи" : "Add new tasks to", \.placement)
                                .focused($focus, equals: .placement).id(Field.placement)
                                .accessibilityIdentifier("DefaultTaskPlacement")
                            placement(ru ? "Просроченные задачи" : "Overdue tasks", \.overduePlacement)
                                .focused($focus, equals: .overdue).id(Field.overdue)
                                .accessibilityIdentifier("DefaultOverduePlacement")
                        }
                    }
                    .pickerStyle(.menu)
                    .padding(.horizontal, 18).padding(.vertical, 6)
                }
                .onChange(of: focus) { _, field in
                    if let field { reader.scrollTo(field) }
                }
                .onChange(of: editor.invalidDuration) { _, invalid in
                    if invalid {
                        focus = .minutes
                        reader.scrollTo(Field.minutes, anchor: .center)
                    }
                }
            }
            if let error {
                Text(error).font(.callout).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 18)
                    .accessibilityIdentifier("DefaultError")
            }
            HStack(spacing: 8) {
                Button(ru ? "Сбросить настройки" : "Reset defaults") { editor.reset() }
                    .focusable(true, interactions: .edit).focused($focus, equals: .reset)
                    .onKeyPress(keys: [.space, .return]) { _ in editor.reset(); return .handled }
                    .accessibilityIdentifier("ResetTaskDefaults")
                Spacer(minLength: 0)
                Button(ru ? "Отмена" : "Cancel") { model.closeDefaults(editor) }
                    .focusable(true, interactions: .edit).focused($focus, equals: .cancel)
                    .onKeyPress(keys: [.space, .return]) { _ in model.closeDefaults(editor); return .handled }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelDefaults")
                Button(ru ? "Сохранить" : "Save") { model.saveDefaults(editor) }
                    .focusable(true, interactions: .edit).focused($focus, equals: .save)
                    .onKeyPress(.space) { model.saveDefaults(editor); return .handled }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("SaveDefaults").disabled(editor.stale)
            }
            .padding(.horizontal, 14)
        }
        .padding(.vertical, 16)
        .frame(width: width, height: height)
        .disabled(editor.saving)
        .interactiveDismissDisabled(editor.saving)
        .task { await Task.yield(); focus = .date }
    }

    @ViewBuilder private var schedule: some View {
        Picker(ru ? "Дата по умолчанию" : "Default date", selection: $editor.draft.date) {
            Text(ru ? "Нет" : "None").tag(CaptureDefaults.DateChoice.none)
            Text(ru ? "Сегодня" : "Today").tag(CaptureDefaults.DateChoice.today)
            Text(ru ? "Завтра" : "Tomorrow").tag(CaptureDefaults.DateChoice.tomorrow)
            Text(ru ? "Послезавтра" : "Day after tomorrow").tag(CaptureDefaults.DateChoice.dayAfterTomorrow)
            Text(ru ? "Следующая неделя" : "Next week").tag(CaptureDefaults.DateChoice.nextWeek)
        }
        .cycle(editor, \.date, through: CaptureDefaults.DateChoice.allCases)
        .focused($focus, equals: .date).id(Field.date).accessibilityIdentifier("DefaultDate")
        if editor.draft.supportsDateMode {
            Picker(ru ? "Режим даты по умолчанию" : "Default date mode", selection: $editor.draft.dateMode) {
                Text(ru ? "Дата" : "Date").tag(CaptureDefaults.DateMode.date)
                Text(ru ? "Длительность" : "Duration").tag(CaptureDefaults.DateMode.duration)
            }
            .cycle(editor, \.dateMode, through: CaptureDefaults.DateMode.allCases)
            .focused($focus, equals: .mode).id(Field.mode).accessibilityIdentifier("DefaultDateMode")
        }
        Toggle(ru ? "Использовать длительность по умолчанию" : "Use a default duration",
               isOn: $editor.draft.usesDuration)
            .focusable(true, interactions: .edit)
            .onKeyPress(.space) { editor.draft.usesDuration.toggle(); return .handled }
            .focused($focus, equals: .toggle).id(Field.toggle)
            .accessibilityIdentifier("DefaultUseDuration")
            .onChange(of: editor.draft.usesDuration) { _, _ in editor.invalidDuration = false }
        if editor.draft.usesDuration {
            let name = ru ? "Длительность в минутах" : "Duration in minutes"
            LabeledContent(name) {
                TextField(name, text: $editor.draft.minutes).labelsHidden().frame(width: 82)
                    .focused($focus, equals: .minutes)
                    .accessibilityIdentifier("DefaultDuration")
                    .accessibilityHint(editor.invalidDuration ? durationError : "")
                    .onChange(of: editor.draft.minutes) { _, _ in editor.invalidDuration = false }
            }.id(Field.minutes)
        }
        alarm(day: false, selection: $editor.draft.timedReminder)
            .focused($focus, equals: .timed).id(Field.timed).accessibilityIdentifier("DefaultTimedAlarm")
        alarm(day: true, selection: $editor.draft.allDayReminder)
            .focused($focus, equals: .allDay).id(Field.allDay).accessibilityIdentifier("DefaultDayAlarm")
    }

    private func alarm(day: Bool, selection: Binding<Int64?>) -> some View {
        let name = day ? (ru ? "Напоминание на весь день" : "All-day reminder")
            : (ru ? "Напоминание со временем" : "Timed reminder")
        let values: [Int64] = day ? [540, -900, -2340, -9540] : [0, -5, -15, -30, -60]
        let labels = day
            ? (ru ? ["В день задачи в 09:00", "За день в 09:00", "За 2 дня в 09:00", "За 7 дней в 09:00"]
                  : ["On the day at 09:00", "1 day before at 09:00", "2 days before at 09:00", "7 days before at 09:00"])
            : (ru ? ["В указанное время", "За 5 минут", "За 15 минут", "За 30 минут", "За 1 час"]
                  : ["At the scheduled time", "5 minutes before", "15 minutes before", "30 minutes before", "1 hour before"])
        let picker = Picker(name, selection: selection) {
            Text(ru ? "Нет" : "None").tag(nil as Int64?)
            ForEach(values.indices, id: \.self) { i in Text(labels[i]).tag(Optional(values[i])) }
            if let custom = selection.wrappedValue, !values.contains(custom) {
                Text("\(custom) " + (ru ? "мин" : "min")).tag(Optional(custom))
            }
        }
        .cycle(editor, day ? \.allDayReminder : \.timedReminder, through: [nil] + values.map(Optional.some))
        return VStack(alignment: .leading, spacing: 4) {
            if ru && width < 460 {
                Text(name).accessibilityHidden(true)
                picker.labelsHidden()
            } else { picker }
        }
    }

    @ViewBuilder private var destination: some View {
        Picker(ru ? "Приоритет по умолчанию" : "Default priority", selection: $editor.draft.priority) {
            ForEach(CapturePriority.allCases.reversed(), id: \.self) { priority in
                Text(CaptureDraft.Choice.priority(priority).caption(russian: ru)).tag(priority)
            }
        }
        .cycle(editor, \.priority, through: Array(CapturePriority.allCases.reversed()))
        .focused($focus, equals: .priority).id(Field.priority).accessibilityIdentifier("CaptureDefaultPriority")
        let name = ru ? "Метки по умолчанию" : "Default tags"
        LabeledContent(name) {
            if editor.tags.isEmpty { Text(ru ? "Нет" : "None").foregroundStyle(.secondary) }
            else {
                DefaultTagMenu(tags: editor.tags, selected: $editor.draft.tags, label: name, none: ru ? "Нет" : "None")
                    .focused($focus, equals: .tags).frame(maxWidth: 190)
            }
        }.id(Field.tags)
        Picker(ru ? "Список по умолчанию" : "Default list", selection: $editor.draft.destination) {
            ForEach(editor.lists, id: \.key) { list in Text(list.name).lineLimit(1).tag(list.key.id) }
        }
        .cycle(editor, \.destination, through: editor.lists.map { $0.key.id })
        .focused($focus, equals: .list).id(Field.list).accessibilityIdentifier("DefaultDestination")
    }

    private func placement(_ label: String, _ field: WritableKeyPath<CaptureDefaults, CaptureDefaults.Placement>) -> some View {
        Picker(label, selection: $editor.draft[dynamicMember: field]) {
            Text(ru ? "В начале списка" : "Top of list").tag(CaptureDefaults.Placement.top)
            Text(ru ? "В конце списка" : "Bottom of list").tag(CaptureDefaults.Placement.bottom)
        }
        .cycle(editor, field, through: CaptureDefaults.Placement.allCases)
    }
}

private struct DefaultTagMenu: NSViewRepresentable {
    let tags: [CaptureReference]
    @Binding var selected: [String]
    let label: String
    let none: String
    @Environment(\.isEnabled) private var enabled

    final class Control: NSButton {
        var choose: ((String) -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override var canBecomeKeyView: Bool { isEnabled }
        @objc func openMenu() {
            guard isEnabled, let menu else { return }
            window?.makeFirstResponder(self)
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY), in: self)
        }
        @objc func toggleTag(_ sender: NSMenuItem) {
            if let id = sender.representedObject as? String { choose?(id) }
        }
        override func keyDown(with event: NSEvent) {
            if [49, 125, 126].contains(event.keyCode),
               event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
                performClick(nil)
            } else { super.keyDown(with: event) }
        }
    }

    func makeNSView(context: Context) -> Control {
        let control = Control()
        control.bezelStyle = .rounded
        control.target = control
        control.action = #selector(Control.openMenu)
        control.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        control.imagePosition = .imageTrailing
        control.setAccessibilityRole(.menuButton)
        control.setAccessibilityIdentifier("DefaultTags")
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        control.cell?.lineBreakMode = .byTruncatingTail
        return control
    }

    func updateNSView(_ control: Control, context: Context) {
        control.isEnabled = enabled
        control.setAccessibilityLabel(label)
        control.choose = { id in
            if selected.contains(id) { selected.removeAll { $0 == id } }
            else { selected.append(id) }
        }
        let menu = NSMenu()
        let names = tags.filter { selected.contains($0.key.id) }.map(\.name)
        let summary = names.isEmpty ? none : names.joined(separator: ", ")
        for tag in tags {
            let item = menu.addItem(withTitle: tag.name, action: #selector(Control.toggleTag), keyEquivalent: "")
            item.representedObject = tag.key.id
            item.target = control
            item.state = selected.contains(tag.key.id) ? .on : .off
        }
        control.menu = menu
        control.title = summary
        control.setAccessibilityValue(summary)
        control.toolTip = summary
    }
}

private extension View {
    func cycle<Value: Equatable>(_ editor: AccountDefaultsEditor, _ field: WritableKeyPath<CaptureDefaults, Value>,
                                through values: [Value]) -> some View {
        focusable(true, interactions: .edit)
            .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                guard !values.isEmpty else { return .ignored }
                // Key repeats may arrive before SwiftUI refreshes a picker binding.
                let index = values.firstIndex(of: editor.draft[keyPath: field]) ?? 0
                let step = press.key == .downArrow ? 1 : -1
                editor.draft[keyPath: field] = values[(index + step + values.count) % values.count]
                return .handled
            }
    }
}

struct AccountQuickOptions: View {
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace
    let editor: AccountCaptureEditor
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let draft = model.capture
        let destination = draft.destinations.first { !$0.isTag } ?? model.inlineDefaultList
        let tags = draft.selectedTags(in: workspace, context: model.inlineTag)
        let priority = draft.effectivePriority ?? workspace.defaultPriority
        return Menu {
            Menu(ru ? "Список" : "List") {
                ForEach(workspace.captureLists(russian: ru), id: \.key) { list in
                    Button { editor.applyToolbar(draft.selectingList(list)) } label: {
                        Label(list.name, systemImage: list.key.id == (destination?.key.id ?? workspace.inbox) ? "checkmark" : "list.bullet")
                    }
                }
            }
            Button(ru ? "Дата" : "Date") { _ = editor.openDate() }
            if editor.allowsRepeat {
                Button(draft.repetition?.label(ru: ru) ?? (ru ? "Повтор…" : "Repeat…"), action: editor.openRepeat)
                    .accessibilityIdentifier("QuickRepeat")
            }
            if destination?.isNoteList != true {
                Menu(ru ? "Приоритет" : "Priority") {
                    ForEach(CapturePriority.allCases, id: \.self) { value in
                        Button { editor.applyToolbar(draft.selectingPriority(value)) } label: {
                            Label(CaptureDraft.Choice.priority(value).caption(russian: ru),
                                  systemImage: priority == value ? "checkmark" : "flag")
                        }
                    }
                }
                Toggle(ru ? "Напомнить в указанное время" : "Remind at scheduled time", isOn: Binding(get: {
                    draft.alarm ?? workspace.hasDefaultDayReminder
                }, set: { value in
                    var next = draft
                    next.alarm = value
                    editor.applyToolbar(next)
                }))
            }
            Menu(ru ? "Метки" : "Tags") {
                ForEach(workspace.captureTags, id: \.key) { tag in
                    Button { editor.applyToolbar(draft.togglingTag(tag, in: workspace, context: model.inlineTag)) } label: {
                        Label(tag.name, systemImage: tags.contains { $0.key == tag.key } ? "checkmark" : "tag")
                    }
                }
            }.disabled(workspace.captureTags.isEmpty)
            Divider()
            Button(ru ? "Параметры новых задач…" : "Task defaults…") { model.openDefaults(from: .inline) }
                .disabled(!model.canChangeLists)
        } label: {
            Image(systemName: "ellipsis").frame(width: 23, height: 24).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(ru ? "Параметры быстрого добавления" : "Quick Add options")
        .accessibilityIdentifier("QuickOptions")
    }
}
