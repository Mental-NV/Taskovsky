import AppKit
import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountMatrixEditor: Identifiable {
    var draft: PersonalMatrixEdit
    let options: PersonalMatrixChoices
    let ru: Bool
    var nameFocus = UUID()

    init(_ draft: PersonalMatrixEdit, workspace: AccountWorkspace, ru: Bool) {
        self.draft = draft
        self.ru = ru
        options = PersonalMatrixChoices(workspace, draft: draft)
    }

    static func heading(_ level: Int, ru: Bool) -> String {
        let titles = ru ? ["Срочно и важно", "Не срочно, но важно", "Срочно, но не важно", "Не срочно и не важно"]
            : ["Urgent & Important", "Not Urgent & Important", "Urgent & Unimportant", "Not Urgent & Unimportant"]
        return titles[level - 1]
    }

    func restore() {
        draft.restore()
        nameFocus = UUID()
    }

    var issue: String? {
        switch draft.nameIssue {
        case .empty: return ru ? "Имя матрицы не может быть пустым." : "Matrix name is empty."
        case .some: return ru ? "Введите допустимое название длиной до 64 символов." : "Enter a valid name of up to 64 characters."
        case nil: return nil
        }
    }

    func label(_ choice: PersonalMatrixChoices.Choice) -> String {
        switch choice.kind {
        case .date:
            switch PersonalMatrixEdit.Day(rawValue: choice.key) {
            case .undated: return ru ? "Нет даты" : "No Date"
            case .overdue: return ru ? "Просрочено" : "Overdue"
            case .recurring: return ru ? "Повторяющиеся" : "Recurring"
            case .today: return ru ? "Сегодня" : "Today"
            case .tomorrow: return ru ? "Завтра" : "Tomorrow"
            case .thisWeek: return ru ? "На этой неделе" : "This Week"
            case .nextWeek: return ru ? "На следующей неделе" : "Next Week"
            case .thisMonth: return ru ? "В этом месяце" : "This Month"
            case .nextMonth: return ru ? "В следующем месяце" : "Next Month"
            case .later: return ru ? "Послезавтра или позже" : "In two days or later"
            case nil: return choice.key
            }
        case .tags: return choice.key == "tagged" ? (ru ? "С тегами" : "With tags") : (ru ? "Без тегов" : "Without tags")
        default:
            if choice.record?.isInbox == true { return ru ? "Входящие" : "Inbox" }
            return choice.name ?? ((ru ? "Недоступно" : "Unavailable") + " · " + choice.key)
        }
    }

    func offset(_ value: Int?) -> String {
        switch value {
        case nil: "–"
        case 0: ru ? "Сегодня" : "Today"
        case 1: ru ? "Завтра" : "Tomorrow"
        case -1: ru ? "Вчера" : "Yesterday"
        case let value?: (ru ? "Сегодня " : "Today ") + (value > 0 ? "+" : "") + String(value)
        }
    }

    func caption(_ field: PersonalMatrixChoices.Field) -> String {
        let selection = PersonalMatrixChoices.Selection(field, draft: draft, options: options)
        let labels = Dictionary(uniqueKeysWithValues: selection.choices.map { ($0.id, label($0)) })
        var ids: [String]
        switch field {
        case .lists: ids = draft.folders.map { "folder-" + $0 } + draft.projects.map { "project-" + $0 }
        case .tags:
            ids = draft.tags.map { "tag-" + $0 }
            if draft.tagged { ids.insert("tags-tagged", at: 0) }
            if draft.untagged { ids.append("tags-untagged") }
        case .dates: ids = draft.dates.map { "date-" + $0.rawValue }
        }
        var names = ids.compactMap { labels[$0] }
        if field == .dates, let range = draft.span { names.append(offset(range.from) + " ~ " + offset(range.to)) }
        return names.isEmpty ? (ru ? "Все" : "All") : names.joined(separator: ", ")
    }
}

struct AccountMatrixEditSheet: View {
    typealias Field = PersonalMatrixChoices.Field
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountMatrixEditor
    let width, height: CGFloat
    @State private var icons = false
    @State private var field: Field?
    @FocusState private var focus: Field?
    private var ru: Bool { editor.ru }
    private var picking: Bool { icons || field != nil }
    private var extended: Bool { editor.draft.rules.filtersEnabled }
    private var unavailable: String { ru ? "Обновите сервер, чтобы изменить эти фильтры." : "Update the server to change these filters." }

    private func cancel() {
        if icons { icons = false }
        else if field != nil { field = nil }
        else { model.cancelQuadrant(editor) }
    }

    private func save() {
        if !picking { model.saveQuadrant(editor) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Редактировать матрицу" : "Edit Matrix").font(.title3.weight(.semibold))
            HStack(spacing: 8) {
                icon
                MatrixNameInput(editor: editor, focus: editor.nameFocus, name: editor.draft.name,
                                submit: save, cancel: cancel)
                    .frame(height: 24)
            }
            .padding(.horizontal, 10).frame(height: 36)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
            if let message = editor.issue {
                Text(message).font(.callout).foregroundStyle(.red).accessibilityIdentifier("NameError")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    choices(.lists, ru ? "Список" : "Lists", id: "Lists")
                    if !editor.options.tags.isEmpty || editor.draft.tagged || editor.draft.untagged {
                        choices(.tags, ru ? "Теги" : "Tags", id: "Tags")
                    }
                    choices(.dates, ru ? "Дата" : "Date", id: "Dates")
                    row(ru ? "Приоритет" : "Priority") { priority }
                    row(ru ? "Тип задания" : "Type") { types }
                        .disabled(!extended).help(extended ? "" : unavailable)
                }.padding(3)
            }
            HStack {
                Button(ru ? "Восстановить" : "Restore") { editor.restore() }
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in editor.restore(); return .handled }
                    .accessibilityIdentifier("Restore").disabled(!editor.draft.canRestore || picking)
                Spacer(minLength: 2)
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in cancel(); return .handled }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("Cancel")
                Button(ru ? "Сохранить" : "Save", action: save)
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .focusable(true, interactions: .edit)
                    .onKeyPress(.space) { save(); return .handled }
                    .accessibilityIdentifier("Save")
                    .disabled(picking || editor.issue != nil || model.workspace?.state.paused != false)
            }
        }
        .padding(18).frame(width: width, height: height)
        .onExitCommand(perform: cancel)
        .disabled(model.operation != nil)
        .onChange(of: field) { previous, current in
            if current == nil { focus = previous }
        }
    }

    private var icon: some View {
        Button { icons = true } label: {
            Group {
                if editor.draft.emoji.isEmpty {
                    Image(systemName: "square.grid.2x2").foregroundStyle(.secondary)
                } else { Text(verbatim: editor.draft.emoji) }
            }.frame(width: 24, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(true, interactions: .edit)
        .onKeyPress(keys: [.return, .space]) { _ in icons = true; return .handled }
        .accessibilityLabel(ru ? "Значок квадранта" : "Quadrant icon").accessibilityIdentifier("QuadrantEmoji")
        .popover(isPresented: $icons) {
            if let catalog = ListIconCatalog.shared {
                AccountListIconPicker(catalog: catalog, recent: model.navigation?.listIcons ?? [], selected: editor.draft.emoji,
                    apply: { value, close in
                        if let value { model.pickQuadrantIcon(value, in: editor, remember: close) }
                        if close { icons = false }
                    }, maxHeight: min(363, height))
            } else { Text(ru ? "Значки недоступны." : "Icons are unavailable.").padding() }
        }
        .onChange(of: icons) { _, open in if !open { editor.nameFocus = UUID() } }
    }

    private func row<Content: View>(_ name: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Text(name).foregroundStyle(.secondary)
                .frame(width: width < 448 ? 82 : 100, alignment: .leading)
            content()
                .controlSize(width < 448 ? .small : .regular)
        }
    }

    private func choices(_ key: Field, _ title: String, id: String) -> some View {
        let enabled = key == .dates || extended
        let summary = editor.caption(key)
        return row(title) {
            Button { field = key } label: {
                HStack {
                    Text(verbatim: summary).lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down").font(.caption).foregroundStyle(.secondary)
                }.padding(.horizontal, 4).frame(height: 24).contentShape(Rectangle())
            }
            .focusable(true, interactions: .edit).focused($focus, equals: key)
            .onKeyPress(keys: [.return, .space]) { _ in field = key; return .handled }
            .accessibilityLabel(title).accessibilityValue(summary).accessibilityIdentifier(id)
            .disabled(!enabled).help(enabled ? summary : unavailable)
            .popover(isPresented: Binding(get: { field == key }, set: { if !$0 && field == key { field = nil } })) {
                MatrixEditChoices(editor: editor, field: key) { field = nil }
            }
        }
    }

    private var priority: some View {
        let values: [Int64] = [5, 3, 1, 0]
        let names = ru ? ["Высокая", "Средняя", "Низкая", "Нет"] : ["High", "Medium", "Low", "None"]
        let colors: [Color] = [.red, .orange, .blue, .secondary]
        return HStack(spacing: width < 448 ? 4 : 8) {
            Toggle(ru ? "Все" : "All", isOn: Binding(get: { editor.draft.priorities.isEmpty }, set: { _ in
                editor.draft.togglePriority(nil)
            })).accessibilityIdentifier("matrix-priority-all")
                .focusable(true, interactions: .edit)
                .onKeyPress(.space) { editor.draft.togglePriority(nil); return .handled }
            ForEach(values.indices, id: \.self) { index in
                let value = values[index]
                Toggle(isOn: Binding(get: { editor.draft.priorities.contains(value) }, set: { _ in
                    editor.draft.togglePriority(value)
                })) {
                    Image(systemName: value == 0 ? "flag.slash" : "flag.fill").foregroundStyle(colors[index])
                }.accessibilityLabel(names[index]).help(names[index]).accessibilityIdentifier("matrix-priority-\(value)")
                    .focusable(true, interactions: .edit)
                    .onKeyPress(.space) { editor.draft.togglePriority(value); return .handled }
            }
        }.toggleStyle(.button)
    }

    private var types: some View {
        HStack(spacing: width < 448 ? 4 : 8) {
            ForEach(["all", "task", "note"], id: \.self) { type in
                let label = type == "all" ? (ru ? "Все" : "All") : type == "task" ? (ru ? "Задача" : "Task") : (ru ? "Заметка" : "Note")
                Toggle(label, isOn: Binding(get: {
                    type == "all" ? editor.draft.types.isEmpty : editor.draft.types.contains(type)
                }, set: { _ in editor.draft.toggleType(type == "all" ? nil : type) }))
                .accessibilityIdentifier("matrix-type-\(type)")
                .focusable(true, interactions: .edit)
                .onKeyPress(.space) { editor.draft.toggleType(type == "all" ? nil : type); return .handled }
            }
        }.toggleStyle(.button)
    }
}

struct MatrixEditChoices: View {
    let editor: AccountMatrixEditor
    let close: () -> Void
    @State private var selection: PersonalMatrixChoices.Selection
    @FocusState private var first: Bool
    private var ru: Bool { editor.ru }

    init(editor: AccountMatrixEditor, field: PersonalMatrixChoices.Field, close: @escaping () -> Void) {
        self.editor = editor
        self.close = close
        _selection = State(initialValue: .init(field, draft: editor.draft, options: editor.options))
    }

    private func apply() {
        selection.apply(to: &editor.draft)
        close()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(ru ? "Все" : "All", isOn: Binding(get: { selection.all }, set: { _ in selection.clear() }))
                .accessibilityIdentifier("matrix-choice-all")
                .focusable(true, interactions: .edit).focused($first)
                .onKeyPress(.space) { selection.clear(); return .handled }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(selection.choices) { item in
                        let included = item.folder.map { selection.selected.contains("folder-" + $0) } == true
                        let label = editor.label(item)
                        let hint = ru ? "Включено папкой" : "Included by folder"
                        Toggle(isOn: Binding(get: { selection.selected.contains(item.id) },
                                                 set: { selection.set(item, $0) })) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: label).lineLimit(2)
                                if included { Text(hint).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                        .focusable(true, interactions: .edit)
                        .onKeyPress(.space) {
                            selection.set(item, !selection.selected.contains(item.id))
                            return .handled
                        }
                        .padding(.leading, item.folder == nil ? 0 : 18)
                        .accessibilityIdentifier("matrix-" + item.id)
                        .accessibilityLabel(label).accessibilityHint(included ? hint : "")
                        .help(included ? label + " · " + hint : label)
                    }
                    if selection.field == .dates && editor.draft.rules.filtersEnabled {
                        Toggle(ru ? "Длительность" : "Duration", isOn: $selection.duration)
                            .focusable(true, interactions: .edit)
                            .onKeyPress(.space) { selection.duration.toggle(); return .handled }
                            .accessibilityIdentifier("DurationChoice")
                        HStack { offsetPicker(true); Text("–"); offsetPicker(false) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(3)
            }.frame(maxHeight: 276)
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: close)
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in close(); return .handled }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelChoices")
                Button("OK", action: apply)
                    .focusable(true, interactions: .edit)
                    .onKeyPress(.space) { apply(); return .handled }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("ApplyChoices")
            }
        }.padding(14).frame(width: 310).onExitCommand(perform: close)
            .onKeyPress(.return) { apply(); return .handled }
            .task { await Task.yield(); first = true }
    }

    private func offsetPicker(_ start: Bool) -> some View {
        let offsets = (-30...30).map(Optional.some)
        let values = start ? [nil] + offsets : offsets + [nil]
        let title = start ? (ru ? "От" : "From") : (ru ? "До" : "To")
        return Picker(title, selection: Binding(get: {
            start ? selection.offsets.from : selection.offsets.to
        }, set: { value in
            if start { selection.offsets.start(value) } else { selection.offsets.to = value }
            selection.duration = true
        })) {
            ForEach(values, id: \.self) { value in
                Text(editor.offset(value)).tag(value)
                    .disabled(!start && (value ?? 31) < (selection.offsets.from ?? -31))
            }
        }.labelsHidden().accessibilityLabel(title).accessibilityIdentifier(start ? "SpanFrom" : "SpanTo")
    }
}

private struct MatrixNameInput: NSViewRepresentable {
    let editor: AccountMatrixEditor
    let focus: UUID
    let name: String
    let submit, cancel: () -> Void

    final class Input: NSTextField, NSTextFieldDelegate {
        var owner: MatrixNameInput?
        var applied: UUID?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            requestFocus()
        }

        func requestFocus() {
            guard window != nil, let id = owner?.focus, applied != id else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, let owner = self.owner, owner.focus == id, self.applied != id, self.isEnabled,
                      let window = self.window, window.makeFirstResponder(self),
                      let text = self.currentEditor() as? NSTextView else { return }
                self.applied = id
                text.string = owner.name
                text.setSelectedRange(NSRange(location: owner.name.utf16.count, length: 0))
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let owner, let text = currentEditor() as? NSTextView, !text.hasMarkedText() else { return }
            if stringValue.utf16.count <= 64 || stringValue.utf16.count < owner.editor.draft.name.utf16.count {
                owner.editor.draft.name = stringValue
            } else {
                text.string = owner.editor.draft.name
                text.setSelectedRange(NSRange(location: text.string.utf16.count, length: 0))
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText(), let owner else { return false }
            if selector == #selector(NSResponder.cancelOperation(_:)) { owner.cancel(); return true }
            if selector == #selector(NSResponder.insertNewline(_:)) { owner.submit(); return true }
            return false
        }
    }

    func makeNSView(context: Context) -> Input {
        let field = Input()
        field.delegate = field
        field.isBordered = false
        field.drawsBackground = false
        field.usesSingleLineMode = true
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setAccessibilityIdentifier("QuadrantName")
        return field
    }

    func updateNSView(_ field: Input, context: Context) {
        field.owner = self
        field.isEnabled = context.environment.isEnabled
        field.setAccessibilityLabel(editor.ru ? "Имя матрицы" : "Matrix name")
        if field.currentEditor() == nil && !field.stringValue.utf8.elementsEqual(name.utf8) { field.stringValue = name }
        field.requestFocus()
    }
}
