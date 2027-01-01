import SwiftUI
import TaskovskySync

struct AccountMatrixView: View {
    @ObservedObject var model: MacAccount
    let matrix: PersonalMatrix
    let navigation: AccountNavigation
    let workspace: AccountWorkspace
    var compactHeaders = false
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var scheme
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    private typealias Pick = MatrixRowSelection.Pick
    private struct Draft {
        let rules: PersonalMatrixRules
        var text = ""
        var error: String?
        var saving = false
        var focus = UUID()
    }
    @State private var drafts: [Int: Draft] = [:]
    @State private var collapsed: [Int: Set<PersonalMatrix.Section>] = [:]
    @State private var drop = AccountMatrixDrop()
    @FocusState private var focused: Int?

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(ru ? "Матрица Эйзенхауэра" : "Eisenhower Matrix")
                    .font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if workspace.state.schema >= 3, drop.selection.keys.count > 1 {
                    let count = drop.selection.keys.count
                    let caption = ru ? "Выбрано \(count)" : "\(count) selected"
                    Text(verbatim: caption)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                        .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: caption))
                        .accessibilityAddTraits(.isStaticText).accessibilityIdentifier("BatchCount")
                }
                Menu {
                    Button(matrix.rules.showCompleted ? (ru ? "Скрыть выполненные" : "Hide Completed")
                            : (ru ? "Показать выполненные" : "Show Completed")) {
                        model.changeMatrix(.toggleCompleted, rules: matrix.rules)
                    }
                    .accessibilityIdentifier("MatrixShowCompleted")
                    if workspace.state.schema < 3 {
                        Divider()
                        Button(ru ? "Простые правила" : "Simple rules") { model.changeMatrix(.simple, rules: matrix.rules) }
                            .accessibilityIdentifier("MatrixSimple")
                        Button(ru ? "Сложные правила" : "Complex rules") { model.changeMatrix(.complex, rules: matrix.rules) }
                            .accessibilityIdentifier("MatrixComplex")
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(ru ? "Меню матрицы" : "Matrix menu")
                .accessibilityIdentifier("MatrixMenu")
                .disabled(!model.canChangeMatrix || !matrix.rules.canEdit(in: workspace))
            }
            .accessibilityElement(children: .contain)
            if let error = model.matrixError {
                Text(verbatim: error).foregroundStyle(.red).accessibilityIdentifier("MatrixError")
            }
            ForEach(0..<2) { line in
                HStack(spacing: 10) {
                    ForEach(matrix.quadrants.dropFirst(line * 2).prefix(2)) { quadrant in
                        panel(quadrant)
                    }
                }
            }
        }
        .padding(14)
        .background(Color(nsColor: .windowBackgroundColor))
        .disabled(model.matrixTask != nil)
        .overlay(alignment: .bottom) {
            if let issue = drop.issue {
                feedback(message(issue), symbol: "nosign", identifier: "MatrixDropRejected")
            } else if drop.available {
                feedback(ru ? "Перемещение доступно" : "Drop available", symbol: "checkmark.circle",
                         identifier: "MatrixDropAvailable")
            }
        }
        .onChange(of: matrix.rules) { _, _ in
            // Rebuilding the cards creates fresh, expanded groups.
            collapsed.removeAll()
            drop.selection = MatrixRowSelection()
            drop.cancel()
        }
        .onChange(of: matrix.quadrants.map { $0.rows.map(\.id) }) { old, new in
            for (index, card) in matrix.quadrants.enumerated() where !old.indices.contains(index) || old[index] != new[index] {
                collapsed[card.id] = nil
            }
            for card in matrix.quadrants {
                drop.selection.retain(visibleRows(card), level: card.id)
            }
            drop.cancel()
        }
        .onChange(of: workspace.state.sequence) { _, _ in drop.cancel() }
        .onDisappear { drop.cancel() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { event in
            if let window = event.object as? NSWindow, window === drop.window { drop.cancel() }
        }
        .onKeyPress(.escape) {
            if drop.active != nil {
                drop.cancel()
                return .handled
            }
            guard drop.issue != nil || drop.selection.keys.count > 1 else { return .ignored }
            if drop.selection.keys.count > 1 { drop.selection = MatrixRowSelection() }
            drop.cancel()
            return .handled
        }
        .background {
            if drop.active != nil {
                CompactSidebarEscapeInput { drop.cancel() }.frame(width: 0, height: 0)
            }
        }
        .task(id: drop.edge) {
            let step = drop.edge
            guard step != .zero else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(70)) } catch { return }
                guard drop.edge == step else { return }
                drop.tick()
            }
        }
    }

    private func feedback(_ text: String, symbol: String, identifier: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.callout).padding(8).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .padding().allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: text))
            .accessibilityAddTraits(.isStaticText).accessibilityIdentifier(identifier)
    }

    private func heading(_ quadrant: PersonalMatrix.Quadrant, tint: Color) -> some View {
        let level = quadrant.id
        let label = title(quadrant)
        let allowed = model.canChangeMatrix && matrix.rules.canEdit(in: workspace)
        return HStack(spacing: 4) {
            Text(verbatim: label).font(.headline).foregroundStyle(tint).lineLimit(2).minimumScaleFactor(0.82)
            Text(String(quadrant.rows.count)).font(.caption).foregroundStyle(.secondary).fixedSize()
        }
        .frame(maxWidth: .infinity, minHeight: compactHeaders ? 32 : nil, alignment: .leading)
        .help(label)
        .overlay {
            MatrixDragInput(drop: drop, model: model, select: { _, _ in
                guard allowed else { return nil }
                return .init(matrix: matrix, keys: [], level: level, header: true)
            }, single: {}, header: level).disabled(!allowed).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("matrix-header-\(level)")
        .accessibilityActions {
            if allowed {
                ForEach(matrix.quadrants.filter { $0.id != level }) { other in
                    Button((ru ? "Поменять местами с " : "Swap with ") + title(other)) {
                        model.changeMatrix(.swap(level, other.id), rules: matrix.rules)
                    }
                }
            }
        }
    }

    private func visibleRows(_ card: PersonalMatrix.Quadrant) -> [PersonalMatrix.Row] {
        guard card.showSections, let hidden = collapsed[card.id], !hidden.isEmpty else { return card.rows }
        return card.rows.filter { !hidden.contains($0.section) }
    }

    private func disclosure(_ card: PersonalMatrix.Quadrant, section: PersonalMatrix.Section, count: Int) -> some View {
        let level = card.id
        let expanded = collapsed[level]?.contains(section) != true
        let label = caption(section)
        return HStack(spacing: 5) {
            Image(systemName: expanded ? "chevron.down" : "chevron.right").frame(width: 12)
            Text(verbatim: label).lineLimit(2)
            Text(String(count)).foregroundStyle(.secondary).fixedSize()
        }
        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
        .padding(.vertical, 2)
        .accessibilityHidden(true)
        .overlay {
            MatrixSectionDisclosure(level: level, section: section, title: label,
                                    count: count, expanded: expanded, ru: ru) {
                toggleSection(section, in: card, expanded: expanded)
            }
        }
        .padding(.horizontal, 6).padding(.top, 3)
    }

    private func toggleSection(_ section: PersonalMatrix.Section, in card: PersonalMatrix.Quadrant, expanded: Bool) {
        let level = card.id
        drop.cancel()
        if expanded {
            collapsed[level, default: []].insert(section)
            drop.selection.retain(card.rows.filter { $0.section != section }, level: level)
        } else {
            collapsed[level]?.remove(section)
        }
    }

    private func panel(_ quadrant: PersonalMatrix.Quadrant) -> some View {
        let level = quadrant.id
        let tint: Color = scheme == .dark ? [.red, .orange, .blue, .green][level - 1] : [
            Color(red: 0.77, green: 0.18, blue: 0.19), Color(red: 0.63, green: 0.34, blue: 0.02),
            Color(red: 0.10, green: 0.36, blue: 0.73), Color(red: 0.09, green: 0.46, blue: 0.24)
        ][level - 1]
        let all = quadrant.rows
        let rows = visibleRows(quadrant)
        let counts = all.reduce(into: [PersonalMatrix.Section: Int]()) { $0[$1.section, default: 0] += 1 }
        let title = title(quadrant)
        let header = compactHeaders
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 4))
        return VStack(spacing: 2) {
            header {
                heading(quadrant, tint: tint)
                HStack(spacing: 4) {
                    if compactHeaders { Spacer(minLength: 0) }
                    addButton(level)
                    AccountMatrixOptions(model: model, rules: matrix.rules, quadrant: quadrant, workspace: workspace)
                }
            }.padding(.horizontal, compactHeaders ? 8 : 12).padding(.top, 8).padding(.bottom, 4)
            if let draft = drafts[level] { input(level, draft: draft) }
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(all.enumerated()), id: \.element.id) { index, row in
                            if quadrant.showSections && (index == 0 || all[index - 1].section != row.section) {
                                disclosure(quadrant, section: row.section, count: counts[row.section] ?? 0)
                            }
                            if !quadrant.showSections || collapsed[level]?.contains(row.section) != true {
                                task(row, level: level).id(row.id)
                            }
                        }
                    }.padding(.horizontal, 5).padding(.bottom, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    if all.isEmpty { Text(ru ? "Нет задач" : "No tasks").foregroundStyle(.secondary) }
                }
                .focusable().focused($focused, equals: level).focusEffectDisabled()
                .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .return]) { key in
                    let vertical = key.key == .upArrow || key.key == .downArrow
                    let extend = key.modifiers.contains(.shift)
                    guard drop.active == nil, key.modifiers.isDisjoint(with: [.command, .control, .option]),
                          !extend || vertical, !rows.isEmpty else { return .ignored }
                    let index = rows.firstIndex { Pick(level: level, key: $0.id) == drop.selection.lead }
                    drop.cancel()
                    if vertical {
                        let target = index.map { $0 + (key.key == .downArrow ? 1 : -1) } ?? 0
                        let row = rows[min(rows.count - 1, max(0, target))]
                        let pick = Pick(level: level, key: row.id)
                        if extend { drop.selection.extend(to: pick, rows: rows) }
                        else { drop.selection.single(pick) }
                        reader.scrollTo(row.id)
                    } else if let index {
                        let row = rows[index]
                        // Key handlers run during SwiftUI's update pass.
                        let open = key.key == .return, fold = key.key == .leftArrow
                        Task { @MainActor in
                            guard model.workspace?.session == workspace.session,
                                  model.workspace?.state.generation == workspace.state.generation,
                                  model.navigation?.inMatrix == true else { return }
                            if open { model.selection = row.id }
                            else { model.foldMatrixTask(row.id, in: level, folded: fold) }
                        }
                    } else { return .ignored }
                    return .handled
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background, in: RoundedRectangle(cornerRadius: 10))
        .background(MatrixDropSite(drop: drop, level: level, key: nil))
        .overlay {
            let valid = drop.destination == level && drop.available
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(valid || drop.active == nil && focused == level ? Color.accentColor : .secondary.opacity(0.16), lineWidth: valid ? 2 : 1)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title).accessibilityIdentifier("quadrant-tasks-\(level)")
    }

    private func addButton(_ level: Int) -> some View {
        let label = ru ? "Добавить задачу" : "Add task"
        return MatrixAddButton(level: level, label: label, editing: drafts[level] != nil) {
            guard model.canChangeMatrixTask else { return }
            if drafts[level] == nil { drafts[level] = Draft(rules: matrix.rules) }
            else { drafts[level]?.focus = UUID() }
        }
        .frame(width: 22, height: 22)
        .disabled(!model.canChangeMatrixTask || drafts[level]?.saving == true)
    }

    private func input(_ level: Int, draft: Draft) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            MatrixTitleInput(level: level, title: draft.text, label: ru ? "Новая задача" : "New task",
                             error: draft.error, focus: draft.focus, change: { value in
                drafts[level]?.text = value
                drafts[level]?.error = nil
            }, submit: { submit(level) }, cancel: { dismiss(level) })
            .disabled(draft.saving)
            if let error = draft.error {
                Text(verbatim: error).font(.caption).foregroundStyle(.red).lineLimit(3).help(error)
            }
        }.padding(.horizontal, 12)
    }

    private func dismiss(_ level: Int) {
        drafts[level] = nil
    }

    private func submit(_ level: Int) {
        guard let draft = drafts[level], !draft.saving, model.canChangeMatrixTask,
              !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        drafts[level]?.saving = true
        Task { @MainActor in
            do {
                try await model.createMatrixTask(draft.text, level: level, rules: draft.rules)
                dismiss(level)
            } catch {
                drafts[level]?.saving = false
                drafts[level]?.error = creationMessage(error)
                drafts[level]?.focus = UUID()
            }
        }
    }

    private func creationMessage(_ error: Error) -> String {
        switch error {
        case PersonalMatrix.CreationIssue.destination:
            return ru ? "Выберите доступный список для квадранта." : "Choose an available list for the quadrant."
        case PersonalMatrix.CreationIssue.notePriority:
            return ru ? "У заметок нет приоритета." : "Notes cannot have a priority."
        case PersonalMatrix.CreationIssue.conditions:
            return ru ? "Элемент не соответствует условиям квадранта." : "This item cannot satisfy the quadrant conditions."
        case PersonalMatrix.CreationIssue.title:
            return ru ? "Укажите название до 1024 символов." : "Enter a title of up to 1024 characters."
        case ReplicaError.staleRecord:
            return ru ? "Условия изменились. Закройте поле и откройте его снова." : "The rules changed. Close the field and reopen it."
        default: return MacAccount.describe(error)
        }
    }

    private func pickRows(_ pick: Pick, modifiers: NSEvent.ModifierFlags, open: Bool) -> AccountMatrixDrop.Source? {
        focused = pick.level
        guard let card = matrix.quadrants.first(where: { $0.id == pick.level }) else { return nil }
        let rows = visibleRows(card)
        drop.cancel()
        drop.selection.press(pick, in: rows, modifiers: modifiers, open: open)
        if open { model.selection = pick.key; return nil }
        let keys = drop.selection.keys
        guard model.canChangeMatrix, matrix.rules.canEdit(in: workspace), keys.contains(pick.key) else { return nil }
        return .init(matrix: matrix, keys: keys, level: pick.level)
    }

    private func task(_ row: PersonalMatrix.Row, level: Int) -> some View {
        let pick = Pick(level: level, key: row.id)
        let selected = drop.selection.contains(pick)
        let content = compactHeaders
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
            : AnyLayout(HStackLayout(spacing: 5))
        return HStack(spacing: 6) {
            if row.hasChildren {
                let folded = navigation.folded.contains(row.id.id)
                Button { model.foldMatrixTask(row.id, in: level, folded: !folded) } label: {
                    Image(systemName: folded ? "chevron.right" : "chevron.down").frame(width: 12)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(folded ? (ru ? "Развернуть" : "Expand") : (ru ? "Свернуть" : "Collapse"))
            }
            if row.record.isNote {
                Image(systemName: "note.text").foregroundStyle(.secondary).frame(width: 26)
            } else {
                CompletionControl(item: row.record, identifier: "matrix-complete-\(row.id.id)", ru: ru, allowsChoices: false) { _ in
                    model.completeMatrixTask(row.record)
                }
                .frame(width: 26, height: 26)
                .disabled(!model.canChangeMatrixTask || row.record.schema == 3 && !model.canComplete(row.record))
            }
            content {
                Text(verbatim: row.record.title ?? "").strikethrough(row.record.isCompleted).lineLimit(2)
                if !compactHeaders { Spacer(minLength: 0) }
                if let day = row.start {
                    Text(verbatim: TaskDateText.day(day, ru: ru, year: false)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if !compactHeaders && !row.inbox {
                    ViewThatFits(in: .horizontal) {
                        Text(verbatim: row.projectName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Color.clear.frame(width: 0, height: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 29, alignment: .leading)
            .padding(.vertical, compactHeaders ? 3 : 0)
            .overlay {
                MatrixDragInput(drop: drop, model: model, select: { modifiers, open in
                    pickRows(pick, modifiers: modifiers, open: open)
                }, single: {
                    drop.selection.single(pick)
                }).accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            .accessibilityAction { model.selection = row.id }
            .accessibilityIdentifier("matrix-task-\(row.id.id)")
        }
        .padding(.leading, CGFloat(min(row.depth, 5)) * 12 + 8).padding(.trailing, 8)
        .background(selected ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .overlay { MatrixDropSite(drop: drop, level: level, key: row.id).allowsHitTesting(false) }
        .overlay(alignment: .top) {
            if drop.destination == level, drop.available, drop.target == row.id {
                Color.accentColor.frame(height: 2).allowsHitTesting(false)
            }
        }
    }

    private func message(_ issue: PersonalMatrix.TransferIssue) -> String {
        switch issue {
        case .destination: return ru ? "Выберите доступный список для квадранта." : "Choose an available list for the quadrant."
        case .notePriority: return ru ? "У заметок нет приоритета." : "Notes cannot have a priority."
        case .noteConversion:
            return ru ? "Нельзя превратить завершённую, повторяющуюся или вложенную задачу в заметку."
                : "A completed, repeating or nested task cannot be converted to a note."
        case .conditions:
            return ru ? "Элемент не соответствует условиям квадранта." : "This item cannot satisfy the quadrant conditions."
        case .occurrence:
            return ru ? "Измените это повторение в настройках повтора." : "Use the repeat settings to change this occurrence."
        case .limit: return ru ? "Переместите часть задач отдельно." : "Move some items separately."
        case .unavailable: return ru ? "Перемещение недоступно." : "Move unavailable."
        }
    }

    private func title(_ quadrant: PersonalMatrix.Quadrant) -> String {
        let name = quadrant.name.isEmpty ? AccountMatrixEditor.heading(quadrant.id, ru: ru) : quadrant.name
        return quadrant.emoji.isEmpty ? name : "\(quadrant.emoji) \(name)"
    }

    private func caption(_ section: PersonalMatrix.Section) -> String {
        switch section {
        case .pinned: return ru ? "Закреплено" : "Pinned"
        case .open: return ru ? "Не закреплено" : "Unpinned"
        case .closed: return ru ? "Завершено и не будет выполнено" : "Completed & Won't Do"
        case .undated: return ru ? "Нет даты" : "No Date"
        case .overdue: return ru ? "Просрочено" : "Overdue"
        case .today: return ru ? "Сегодня" : "Today"
        case .tomorrow: return ru ? "Завтра" : "Tomorrow"
        case .week: return ru ? "Следующие 7 дней" : "Next 7 Days"
        case .later: return ru ? "Позже" : "Later"
        case .notes: return ru ? "Заметка" : "Note"
        case .untagged: return ru ? "Без тегов" : "No Tags"
        case let .priority(value):
            switch value {
            case 5: return ru ? "Высокая" : "High"
            case 3: return ru ? "Средняя" : "Medium"
            case 1: return ru ? "Низкая" : "Low"
            default: return ru ? "Обычная" : "None"
            }
        case let .project(id, name): return id == workspace.inbox ? (ru ? "Входящие" : "Inbox") : name
        case let .tag(_, name): return name
        }
    }
}

// Return keyboard focus even when macOS skips ordinary buttons in the Tab loop.
private struct MatrixAddButton: NSViewRepresentable {
    let level: Int
    let label: String
    let editing: Bool
    let start: () -> Void

    final class Add: NSButton {
        var owner: MatrixAddButton?
        override var acceptsFirstResponder: Bool { isEnabled }
        override var canBecomeKeyView: Bool { isEnabled }
        @objc func open() { owner?.start() }
        override func keyDown(with event: NSEvent) {
            if event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty,
               [36, 49, 76].contains(event.keyCode) { performClick(nil) }
            else { super.keyDown(with: event) }
        }
    }

    func makeNSView(context: Context) -> Add {
        let button = Add()
        button.isBordered = false
        button.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
        button.imagePosition = .imageOnly
        button.target = button
        button.action = #selector(Add.open)
        return button
    }

    func updateNSView(_ button: Add, context: Context) {
        let returning = !editing && button.owner?.editing == true
        button.owner = self
        button.setAccessibilityIdentifier("matrix-add-\(level)")
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.isEnabled = context.environment.isEnabled
        if returning {
            DispatchQueue.main.async { [weak button] in
                guard let button, button.isEnabled, button.owner?.editing == false else { return }
                button.window?.makeFirstResponder(button)
            }
        }
    }
}

// The account rail can claim default focus during the insertion pass.
// Request the editor once after attachment, including on failed submission.
private struct MatrixTitleInput: NSViewRepresentable {
    let level: Int
    let title, label: String
    let error: String?
    let focus: UUID
    let change: (String) -> Void
    let submit, cancel: () -> Void

    final class Field: NSTextField, NSTextFieldDelegate {
        var owner: MatrixTitleInput?
        var applied: UUID?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            requestFocus()
        }

        func requestFocus() {
            guard window != nil, let focus = owner?.focus, applied != focus else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.owner?.focus == focus, self.applied != focus,
                      self.isEnabled, let window = self.window, window.attachedSheet == nil,
                      window.makeFirstResponder(self) else { return }
                self.applied = focus
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            guard (currentEditor() as? NSTextView)?.hasMarkedText() != true else { return }
            owner?.change(stringValue)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText(), let owner else { return false }
            if selector == #selector(NSResponder.cancelOperation(_:)) {
                owner.cancel()
                return true
            }
            if selector == #selector(NSResponder.insertNewline(_:)) {
                owner.change(stringValue)
                owner.submit()
                return true
            }
            return false
        }
    }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.delegate = field
        field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setAccessibilityIdentifier("matrix-title-\(level)")
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        field.owner = self
        field.isEnabled = context.environment.isEnabled
        field.placeholderString = label
        field.setAccessibilityLabel(label)
        field.setAccessibilityHelp(error)
        if field.currentEditor() == nil && !field.stringValue.utf8.elementsEqual(title.utf8) { field.stringValue = title }
        field.requestFocus()
    }
}

// Group expansion belongs to the mounted card, separately from task folds.
struct MatrixSectionDisclosure: NSViewRepresentable {
    let level: Int
    let section: PersonalMatrix.Section
    let title: String
    let count: Int
    let expanded, ru: Bool
    let toggle: () -> Void

    final class Disclosure: NSButton {
        var owner: MatrixSectionDisclosure?
        override var acceptsFirstResponder: Bool { isEnabled }
        override var canBecomeKeyView: Bool { isEnabled }

        @objc func activate() {
            window?.makeFirstResponder(self)
            owner?.toggle()
        }

        override func keyDown(with event: NSEvent) {
            if event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty,
               [36, 49, 76].contains(event.keyCode) { activate() }
            else { super.keyDown(with: event) }
        }
    }

    func makeNSView(context: Context) -> Disclosure {
        let button = Disclosure()
        button.isBordered = false
        button.title = ""
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentHuggingPriority(.defaultLow, for: .vertical)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.target = button
        button.action = #selector(Disclosure.activate)
        return button
    }

    func updateNSView(_ button: Disclosure, context: Context) {
        button.owner = self
        button.isEnabled = context.environment.isEnabled
        button.toolTip = title
        button.setAccessibilityIdentifier("matrix-group-\(level)-\(title)")
        button.setAccessibilityLabel("\(title), \(count)")
        button.setAccessibilityValue(expanded ? (ru ? "Развернуто" : "Expanded") : (ru ? "Свернуто" : "Collapsed"))
    }
}
