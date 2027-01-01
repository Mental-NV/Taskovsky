import AppKit
import SwiftUI
import TaskovskySync

extension CapturePriority {
    var flagColor: Color {
        switch self {
        case .high: Color(hex: "#E13E39")
        case .medium: Color(hex: "#FBA80E")
        case .low: Color(hex: "#4772FA")
        case .none: .secondary
        }
    }
}

/// The usual window field editor is shared with the title, email and search
/// fields. Quick Add needs its own undo stack to restore a choice and its text
/// together and discard both at commit without clearing anybody else's undo.
private final class CaptureTextView: NSTextView {
    let history = UndoManager()
    weak var owner: AccountCaptureEditor?
    var replacement: NSRange?

    override func becomeFirstResponder() -> Bool {
        allowsUndo = false
        let accepted = super.becomeFirstResponder()
        if accepted { updateBoardFocus() }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let left = super.resignFirstResponder()
        if left { updateBoardFocus() }
        return left
    }

    private func updateBoardFocus() {
        guard let board = owner?.board else { return }
        Task { @MainActor [weak self, weak board] in
            guard let self, let board, self.owner?.board === board else { return }
            board.titleFocused = self.window?.firstResponder === self
        }
    }

    override func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?) -> Bool {
        let allowed = super.shouldChangeText(in: affectedCharRange, replacementString: replacementString)
        if allowed && replacementString != nil { replacement = affectedCharRange }
        return allowed
    }

    override func paste(_ sender: Any?) {
        guard isEditable, !hasMarkedText(), let text = NSPasteboard.general.string(forType: .string),
              let link = owner?.pasteLink(text) else { super.paste(sender); return }
        insertText(link, replacementRange: selectedRange())
    }

    @objc(undo:) private func undoDraft(_ sender: Any?) { history.undo() }
    @objc(redo:) private func redoDraft(_ sender: Any?) { history.redo() }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(undoDraft(_:)): return isEditable && !hasMarkedText() && history.canUndo
        case #selector(redoDraft(_:)): return isEditable && !hasMarkedText() && history.canRedo
        default: return super.validateUserInterfaceItem(item)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self, isEditable, !hasMarkedText(),
           event.characters?.lowercased() == "z" || event.charactersIgnoringModifiers?.lowercased() == "z" {
            switch event.modifierFlags.intersection([.command, .control, .option, .shift]) {
            case .command: history.undo(); return true
            case [.command, .shift]: history.redo(); return true
            default: break
            }
        }
        if window?.firstResponder === self, isEditable, !hasMarkedText(),
           event.characters?.lowercased() == "d" || event.charactersIgnoringModifiers?.lowercased() == "d" {
            switch event.modifierFlags.intersection([.command, .control, .option, .shift]) {
            case .command: return owner?.openDate() == true
            case [.command, .shift]: return owner?.commitDay(nil) == true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if !hasMarkedText(), event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           event.characters == " ", let exact = owner?.menu?.exact {
            owner?.accept(exact)
            return
        }
        super.keyDown(with: event)
    }
}

private final class CaptureCell: NSTextFieldCell {
    let input = CaptureTextView()
    override func fieldEditor(for controlView: NSView) -> NSTextView? {
        input.isFieldEditor = true
        return input
    }
}

struct AccountCaptureField: NSViewRepresentable {
    @ObservedObject var model: MacAccount
    let editor: AccountCaptureEditor
    var composer: AccountComposer?
    var board: AccountBoardCapture?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.locale) private var locale

    static func addLabel(note: Bool, russian: Bool) -> String {
        if note { return russian ? "Добавить заметку" : "Add note" }
        return russian ? "Добавить задачу" : "Add task"
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        let cell = CaptureCell(textCell: "")
        field.cell = cell
        field.isEditable = true
        field.isSelectable = true
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: composer == nil ? 14 : 18)
        field.usesSingleLineMode = true
        cell.isScrollable = true
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let identifier = board?.current.map { "board-input-" + ($0.column?.id ?? "") }
        field.setAccessibilityIdentifier(identifier ?? (composer == nil ? "QuickAdd" : "CaptureTitle"))
        editor.board = board
        editor.composer = composer
        editor.attach(model, field: field, input: cell.input)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        editor.russian = locale.language.languageCode?.identifier == "ru"
        let label = composer == nil || editor.isNoteDestination
            ? Self.addLabel(note: editor.isNoteDestination, russian: editor.russian)
            : (editor.russian ? "Что бы вы хотели сделать?" : "What would you like to do?")
        field.placeholderString = label
        field.setAccessibilityLabel(label)
        field.isEnabled = enabled
        editor.display(board?.draft ?? composer?.draft ?? model.capture, in: field)
    }
}

@MainActor final class AccountCaptureEditor: NSObject, ObservableObject, NSTextFieldDelegate {
    @Published private(set) var menu: CaptureDraft.Menu?
    @Published private(set) var selected = 0
    @Published private(set) var anchor: CGFloat = 0
    @Published var showingDate = false {
        didSet { if !showingDate { stagedDate = nil } }
    }
    private(set) var stagedDate: AccountCaptureDate?
    @Published var repeatEditor: AccountRepeatEditor?
    var repetition: PersonalTaskRepeat? { draft.repetition }
    var isNoteDestination: Bool {
        if let board {
            return (board.draft.destinations.first { !$0.isTag } ?? board.current?.project)?.isNoteList == true
        }
        return (composer?.selectedList ?? model?.inlineCaptureDestination)?.isNoteList == true
    }

    var allowsRepeat: Bool {
        guard board == nil, model?.workspace?.state.schema == 3 else { return false }
        return !isNoteDestination || repetition != nil
    }

    func openRepeat() {
        guard allowsRepeat, !showingDate, input?.hasMarkedText() != true else { return }
        menu = nil
        let inherited = composer == nil ? model?.smartCaptureDay : nil
        repeatEditor = AccountRepeatEditor(repetition, start: inherited ?? draft.day ?? today(),
                                           firstWeekday: model?.workspace?.firstWeekday ?? 2)
        if let field, field.currentEditor() === input { field.window?.makeFirstResponder(nil) }
    }

    func commitRepeat(_ rule: PersonalTaskRepeat?, from editor: AccountRepeatEditor) {
        guard repeatEditor === editor, allowsRepeat, input?.hasMarkedText() != true else { return }
        var value = draft
        value.repetition = rule
        repeatEditor = nil
        if value != draft { replace(with: value, selection: selection) }
    }

    @Published var today: () -> AccountDay = { CaptureMoment().today }
    var russian = false
    weak var composer: AccountComposer?
    weak var board: AccountBoardCapture?
    private var draft: CaptureDraft {
        get { board?.draft ?? composer?.draft ?? model?.capture ?? CaptureDraft() }
        set {
            if let board { board.draft = newValue }
            else if let composer { composer.draft = newValue }
            else { model?.capture = newValue }
        }
    }

    func focusTitle() {
        guard let field, let input, field.isEnabled else { return }
        field.window?.makeFirstResponder(field)
        let end = NSRange(location: draft.text.utf16.count, length: 0)
        if field.currentEditor() === input, input.string.utf16.count >= end.location {
            input.setSelectedRange(end)
            input.scrollRangeToVisible(end)
        }
    }

    func applyToolbar(_ value: CaptureDraft) {
        if value != draft { replace(with: value, selection: NSRange(location: value.text.utf16.count, length: 0)) }
        focusTitle()
        menu = nil
    }

    private weak var field: NSTextField?
    private weak var input: CaptureTextView?
    private weak var model: MacAccount?
    private var applying = false
    private var selection = NSRange(location: 0, length: 0)

    fileprivate func attach(_ model: MacAccount, field: NSTextField, input: CaptureTextView) {
        NotificationCenter.default.removeObserver(self)
        self.model = model
        self.field = field
        self.input = input
        input.owner = self
        input.history.levelsOfUndo = 100
        field.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(selectionChanged),
            name: NSTextView.didChangeSelectionNotification, object: input)
    }

    @discardableResult
    func openDate() -> Bool {
        guard model?.workspace?.state.schema == 3, input?.hasMarkedText() != true else { return false }
        menu = nil
        if allowsRepeat, let owner = model?.workspace {
            let current = today()
            let inherited = composer == nil ? model?.smartCaptureDay : nil
            stagedDate = AccountCaptureDate(day: inherited ?? owner.captureDay(draft, today: current) ?? current, rule: repetition,
                                            firstWeekday: owner.firstWeekday, additional: owner.additionalCalendar)
        }
        showingDate = true
        if let field, field.currentEditor() === input { field.window?.makeFirstResponder(nil) }
        return true
    }

    @discardableResult
    func commitDay(_ day: AccountDay?) -> Bool {
        commitDate(day, repetition: day == nil ? nil : repetition)
    }

    @discardableResult
    func commitDate(_ day: AccountDay?, repetition: PersonalTaskRepeat?) -> Bool {
        guard let model, model.workspace?.state.schema == 3, input?.hasMarkedText() != true else { return false }
        let current = self.draft
        var draft = current.settingDay(day)
        draft.repetition = day == nil ? nil : repetition
        showingDate = false
        if current != draft {
            var caret = selection.location
            if let range = current.dateRange, caret > range.location {
                caret = max(range.location, caret - (current.text.utf16.count - draft.text.utf16.count))
            }
            replace(with: draft, selection: NSRange(location: caret, length: 0))
        }
        menu = nil
        return true
    }

    func restoreFocus() {
        guard let field, let input, field.isEnabled, !showingDate, repeatEditor == nil else { return }
        let caret = selection
        field.window?.makeFirstResponder(field)
        if field.currentEditor() === input, NSMaxRange(caret) <= input.string.utf16.count {
            input.setSelectedRange(caret)
            input.scrollRangeToVisible(caret)
        }
        menu = nil
    }

    func reset() {
        repeatEditor = nil
        showingDate = false
        menu = nil
        input?.history.removeAllActions()
        input?.replacement = nil
    }

    func display(_ draft: CaptureDraft, in field: NSTextField) {
        guard self.field === field, input?.hasMarkedText() != true else { return }
        let active = field.currentEditor() as? NSTextView
        let visible = active?.string ?? field.stringValue
        if !visible.utf8.elementsEqual(draft.text.utf8) {
            applying = true
            field.stringValue = draft.text
            active?.string = draft.text
            selection = NSRange(location: draft.text.utf16.count, length: 0)
            active?.setSelectedRange(selection)
            if draft.text.isEmpty { input?.history.removeAllActions() }
            applying = false
        }
        if let input, field.currentEditor() === input { highlight(draft, in: input) }
    }

    private func highlight(_ draft: CaptureDraft, in view: NSTextView) {
        guard !view.hasMarkedText(), view.string.utf8.elementsEqual(draft.text.utf8),
              let layout = view.layoutManager else { return }
        let all = NSRange(location: 0, length: view.string.utf16.count)
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: all)
        layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: all)
        for range in draft.referenceRanges {
            let color = NSColor.controlAccentColor
            layout.addTemporaryAttributes([.foregroundColor: color, .backgroundColor: color.withAlphaComponent(0.10)],
                                          forCharacterRange: range)
        }
        if let range = draft.dateRange {
            let color = NSColor.controlAccentColor
            layout.addTemporaryAttributes([.foregroundColor: color, .backgroundColor: color.withAlphaComponent(0.10)],
                                          forCharacterRange: range)
        }
        if let range = draft.priorityRange {
            let color = NSColor((draft.priority ?? .none).flagColor)
            layout.addTemporaryAttributes([.foregroundColor: color, .backgroundColor: color.withAlphaComponent(0.1)],
                                          forCharacterRange: range)
        }
    }

    @objc private func selectionChanged(_ notification: Notification) {
        guard !applying, let input, field?.currentEditor() === input, input.replacement == nil,
              model != nil, input.string.utf8.elementsEqual(draft.text.utf8) else { return }
        selection = input.selectedRange()
        suggest()
    }

    private func suggest() {
        guard !showingDate, let input, let model, let workspace = model.workspace, !input.hasMarkedText(),
              field?.currentEditor() === input, field?.isEnabled == true,
              let next = draft.menu(selection: selection, schema: workspace.state.schema, russian: russian,
                                            today: today(), workspace: workspace, allowNewTag: composer == nil && board == nil,
                                            noteDestination: isNoteDestination)
        else { menu = nil; return }
        if let field, let window = field.window {
            let rect = input.firstRect(forCharacterRange: selection, actualRange: nil)
            if !rect.isEmpty || rect.height > 0 {
                anchor = field.convert(window.convertFromScreen(rect), from: nil).minX + 24
            }
        }
        selected = 0
        menu = next
    }

    func controlTextDidBeginEditing(_ notification: Notification) {
        guard let input else { return }
        input.allowsUndo = false
        selection = input.selectedRange()
        suggest()
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        if menu != nil { menu = nil }
    }

    func controlTextDidChange(_ notification: Notification) {
        guard !applying, let input, model != nil, field?.currentEditor() === input else { return }
        let range = input.replacement
        input.replacement = nil
        guard !input.hasMarkedText() else { menu = nil; return }
        let current = self.draft
        let next = current.changingText(to: input.string, replacing: range)
        remember(current, selection: selection)
        selection = input.selectedRange()
        draft = next
        highlight(next, in: input)
        suggest()
    }

    private func remember(_ draft: CaptureDraft, selection: NSRange) {
        input?.history.registerUndo(withTarget: self) { target in
            let current = target.draft
            let restored = target.input?.history.isUndoing == true ? draft.restoringAfterUndo(of: current) : draft
            target.replace(with: restored, selection: selection)
        }
    }

    private func replace(with draft: CaptureDraft, selection next: NSRange) {
        guard let input, model != nil, let field else { return }
        remember(self.draft, selection: selection)
        applying = true
        input.replacement = nil
        self.draft = draft
        field.stringValue = draft.text
        if field.currentEditor() !== input { field.window?.makeFirstResponder(field) }
        input.string = draft.text
        selection = NSMaxRange(next) <= draft.text.utf16.count ? next : NSRange(location: draft.text.utf16.count, length: 0)
        input.setSelectedRange(selection)
        input.scrollRangeToVisible(selection)
        highlight(draft, in: input)
        applying = false
        suggest()
    }

    func pasteLink(_ text: String) -> String? {
        model?.workspace?.pastedCaptureLink(text, russian: russian)
    }

    func accept(_ choice: CaptureDraft.Choice) {
        guard let menu, let model, !model.creatingTag else { return }
        if case .createTag(let name) = choice {
            guard menu.choices.contains(choice) else { return }
            let caret = selection
            Task { @MainActor [weak self] in
                guard let self, self.model === model, self.menu == menu,
                      let tag = await model.createCaptureTag(name),
                      self.model === model, self.menu == menu, selection == caret,
                      let result = self.draft.accept(choice, from: menu, created: tag) else { return }
                replace(with: result.draft, selection: NSRange(location: result.caret, length: 0))
            }
            return
        }
        guard let result = self.draft.accept(choice, from: menu) else { return }
        replace(with: result.draft, selection: NSRange(location: result.caret, length: 0))
    }

    func cancel() -> Bool {
        if showingDate { showingDate = false; return true }
        if menu != nil { menu = nil; return true }
        if let board { board.cancel(); return true }
        if let composer { composer.dismiss(); return true }
        guard let input, field?.currentEditor() === input, let model,
              model.sectionCapture != nil || model.capture != CaptureDraft() else { return false }
        reset()
        model.cancelListCapture()
        if let field { display(model.capture, in: field) }
        return true
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        if showingDate {
            if selector == #selector(NSResponder.cancelOperation(_:)) { return cancel() }
            return selector == #selector(NSResponder.insertNewline(_:))
        }
        if let event = NSApp.currentEvent, event.type == .keyDown,
           !event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
            if let composer, selector == #selector(NSResponder.insertNewline(_:)), menu == nil,
               event.modifierFlags.intersection([.command, .option, .control, .shift]) == .shift {
                composer.focusBody()
                return true
            }
            // Modified Return belongs to the extended capture controls.
            // Do not submit a task while the user is trying to add a body.
            return selector == #selector(NSResponder.insertNewline(_:))
        }
        if let menu {
            let count = menu.choices.count
            switch selector {
            case #selector(NSResponder.moveDown(_:)): selected = (selected + 1) % count
            case #selector(NSResponder.moveUp(_:)): selected = (selected + count - 1) % count
            case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertNewline(_:)):
                accept(menu.choices[selected])
            case #selector(NSResponder.cancelOperation(_:)): self.menu = nil
            default: return false
            }
            return true
        }
        if selector == #selector(NSResponder.cancelOperation(_:)) { return cancel() }
        if let board, selector == #selector(NSResponder.insertTab(_:)) {
            board.dateFocusRequest += 1
            return true
        }
        if let composer {
            if selector == #selector(NSResponder.insertTab(_:)) { composer.focusBody(); return true }
            if selector == #selector(NSResponder.insertNewline(_:)) {
                if composer.expanded { composer.focusBody() }
                else { composer.submit() }
                return true
            }
        }
        if selector == #selector(NSResponder.insertNewline(_:)) {
            if let board { model?.submitBoard(board) }
            else { model?.add() }
            return true
        }
        return false
    }
}

struct AccountCaptureSuggestions: View {
    let menu: CaptureDraft.Menu
    let selected: Int
    let priority: CapturePriority
    let choose: (CaptureDraft.Choice) -> Void

    var body: some View {
        Group {
            if menu.choices.count > 5 {
                ScrollViewReader { reader in
                    ScrollView { rows }
                        .frame(height: 170)
                        .onChange(of: selected) { _, index in reader.scrollTo(index) }
                        .onChange(of: menu) { _, _ in reader.scrollTo(0) }
                }
            } else { rows }
        }
        .padding(5)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.quaternary))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(menu.choices.indices, id: \.self) { index in
                let choice = menu.choices[index]
                let active = index == selected
                Button { choose(choice) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: icon(choice))
                            .foregroundStyle(color(choice)).accessibilityHidden(true)
                        Text(choice.caption(russian: menu.russian)).lineLimit(1)
                        Spacer(minLength: 0)
                        if choice == .priority(priority) {
                            Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                        }
                    }
                    .padding(.horizontal, 12).frame(height: 34)
                    .background(active ? Color.accentColor.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityRemoveTraits(active ? [] : .isSelected)
                .help(choice.caption(russian: menu.russian))
                .id(active)
                .id(index)
            }
        }
    }

    private func icon(_ choice: CaptureDraft.Choice) -> String {
        switch choice {
        case .priority: "flag.fill"
        case .priorityCommand: "flag"
        case .dateCommand, .date: "calendar"
        case .listCommand: "list.bullet"
        case .tagsCommand: "tag"
        case .reference(let target): target.isTag ? "tag" : "list.bullet"
        case .createTag: "plus"
        }
    }

    private func color(_ choice: CaptureDraft.Choice) -> Color {
        switch choice {
        case .priority(let priority): priority.flagColor
        default: .secondary
        }
    }
}

struct CaptureDateButton: View {
    @ObservedObject var editor: AccountCaptureEditor
    let day: AccountDay?
    let firstWeekday: Int
    var identifier = "QuickScheduleButton"
    @Environment(\.locale) private var locale

    var body: some View {
        let russian = locale.language.languageCode?.identifier == "ru"
        let name = russian ? "Дата" : "Date"
        Button { editor.openDate() } label: {
            HStack(spacing: 4) {
                Image(systemName: editor.repetition == nil || editor.composer != nil ? "calendar" : "repeat")
                if let day {
                    Text(day.captureCaption(today: editor.today(), russian: russian))
                        .font(.callout).lineLimit(1)
                }
            }
            .padding(.horizontal, 4).frame(minWidth: 24, minHeight: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(day == nil ? Color.secondary : Color.accentColor)
        .accessibilityLabel(name).accessibilityValue([day?.value, editor.repetition?.label(ru: russian)]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityIdentifier(identifier).help(name + " (⌘D)")
        // The title field's AppKit editor can keep Return and Escape in a
        // SwiftUI popover. A sheet gives the calendar its own key window.
        .sheet(isPresented: $editor.showingDate, onDismiss: editor.restoreFocus) {
            CaptureDatePanel(day: day, today: editor.today(), firstWeekday: firstWeekday, russian: russian,
                              cancel: { editor.showingDate = false }, commit: { editor.commitDay($0) },
                              repeatOwner: editor.allowsRepeat ? editor : nil)
        }
        .sheet(item: $editor.repeatEditor, onDismiss: editor.restoreFocus) { form in
            AccountRepeatPanel(editor: form, ru: russian, cancel: { editor.repeatEditor = nil }) {
                editor.commitRepeat($0, from: form)
            }
        }
    }
}

struct CaptureDatePanel: View {
    let day: AccountDay?
    let today: AccountDay
    let firstWeekday: Int
    let russian: Bool
    let cancel: () -> Void
    let commit: (AccountDay?) -> Void
    let repeatOwner: AccountCaptureEditor?
    @State private var picked: AccountDay?
    @State private var staged: AccountCaptureDate?

    init(day: AccountDay?, today: AccountDay, firstWeekday: Int, russian: Bool, cancel: @escaping () -> Void,
         commit: @escaping (AccountDay?) -> Void, repeatOwner: AccountCaptureEditor? = nil) {
        self.day = day
        self.today = today
        self.firstWeekday = firstWeekday
        self.russian = russian
        self.cancel = cancel
        self.commit = commit
        self.repeatOwner = repeatOwner
        _staged = State(initialValue: repeatOwner.map {
            $0.stagedDate ?? AccountCaptureDate(day: day ?? today, rule: $0.repetition, firstWeekday: firstWeekday, additional: .none)
        })
    }

    var body: some View {
        let value = staged?.day ?? picked ?? day ?? today
        VStack(spacing: 4) {
            Text(value.value).font(.headline).monospacedDigit().accessibilityIdentifier("QuickDate")
            if let staged {
                AccountCaptureDateView(draft: staged, ru: russian, today: today)
            } else {
                AccountDatePicker(initial: value, firstWeekday: firstWeekday, label: russian ? "Дата" : "Date") { picked = $0 }
            }
            HStack {
                Button(russian ? "Очистить" : "Clear") { commit(nil) }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .accessibilityIdentifier("DateClear")
                Spacer()
                Button(russian ? "Отмена" : "Cancel", action: cancel).keyboardShortcut(.cancelAction)
                // SwiftUI can retain the original default-action closure.
                // Read the live selection when Return activates that closure.
                Button(russian ? "Готово" : "Apply") {
                    let chosen = picked ?? day ?? today
                    if let repeatOwner, let staged {
                        guard !staged.invalid, staged.form == nil, staged.ending == nil else { return }
                        repeatOwner.commitDate(staged.day, repetition: staged.rule)
                    } else { commit(chosen) }
                }
                .disabled(staged?.invalid == true)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("DateApply")
            }
        }
        .padding(14).frame(minWidth: 294, maxWidth: staged == nil ? nil : 340)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
