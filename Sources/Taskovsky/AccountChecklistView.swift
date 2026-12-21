import SwiftUI
import TaskovskySync

/// Positions here are visual rows. The shared editor only receives a final
/// destination when the pointer leaves a valid insertion point on mouse-up.
struct ChecklistReorder: Equatable {
    let source: String
    let ids: [String]
    var cancelled = false
    var slot: Int?
    var line: CGFloat = 0

    mutating func update(_ location: CGPoint, frames: [String: CGRect]) {
        slot = nil
        guard !cancelled, let index = ids.firstIndex(of: source),
              let hit = ids.firstIndex(where: { frames[$0]?.contains(location) == true }),
              let frame = frames[ids[hit]] else { return }
        let above = location.y < frame.midY
        let target = hit + (above ? 0 : 1)
        if target != index && target != index + 1 {
            slot = target
            line = above ? frame.minY : frame.maxY
        }
    }

    mutating func cancel() { cancelled = true; slot = nil }

    func destination(in current: [String]) -> Int? {
        guard !cancelled, ids == current, let slot, let from = ids.firstIndex(of: source) else { return nil }
        return slot > from ? slot - 1 : slot
    }
}

private struct ChecklistFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, latest in latest }
    }
}

struct AccountChecklistView: View {
    @ObservedObject var model: MacAccount
    let task: AccountRecord
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var zone
    @FocusState private var dateFocus: String?
    @State private var dateOwner: String?
    @State private var returnTo: String?
    @FocusState private var addFocused: Bool
    @State private var blank: PersonalChecklist.Insertion?
    @State private var request: AccountChecklistField.Focus?
    @State private var error: String?
    @State private var drag: ChecklistReorder?
    @State private var frames = ChecklistFrames.defaultValue

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var editable: Bool { model.workspace?.canEditTitle(task) == true }
    private var current: PersonalChecklist? {
        if let draft = model.detailDraft, draft.original.key == task.key { return draft.text.checklist }
        return PersonalChecklist(task)
    }

    private func rows(_ list: PersonalChecklist) -> [PersonalChecklist.Entry] {
        var entries = list.entries
        if let blank, !entries.contains(where: { $0.id == blank.entry.id }) {
            entries.insert(blank.entry, at: min(blank.index, entries.count))
        }
        return entries
    }

    var body: some View {
        if let list = current {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(ru ? "Чек-лист" : "Checklist").fontWeight(.medium)
                    Spacer()
                    Text("\(list.checkedCount)/\(list.entries.count)").monospacedDigit()
                        .accessibilityIdentifier("ChecklistCount")
                }
                .font(.callout).foregroundStyle(.secondary).padding(.bottom, 4)
                .accessibilityElement(children: .contain)
                VStack(spacing: 0) {
                    ForEach(rows(list)) { entry in row(entry) }
                }
                .coordinateSpace(name: "ChecklistRows")
                .onPreferenceChange(ChecklistFrames.self) { frames = $0 }
                .overlay(alignment: .top) {
                    if let drag, drag.slot != nil {
                        Rectangle().fill(Color.accentColor).frame(height: 2)
                            .offset(y: drag.line - 1)
                            .allowsHitTesting(false)
                    }
                }
                .background {
                    if drag != nil {
                        CompactSidebarEscapeInput { drag?.cancel() }.frame(width: 0, height: 0)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("Checklist")
                .accessibilityValue(preview(list))
                if editable {
                    Button(action: add) {
                        Label(ru ? "Добавить пункт" : "Add item", systemImage: "plus")
                            .frame(height: 30)
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                    .focusable(true, interactions: .edit).focused($addFocused)
                    .onKeyPress(keys: [.return, .space]) { _ in add(); return .handled }
                    .accessibilityIdentifier("AddCheck")
                }
                if let error {
                    Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("ChecklistError")
                }
            }
            .disabled(model.operation != nil || model.adding)
            .onChange(of: editable && !task.isClosed && !list.entries.isEmpty, initial: true) { _, enabled in
                if enabled { model.checklistDrop.show(task.key) } else { model.checklistDrop.hide(task.key) }
            }
            .onDisappear { model.checklistDrop.hide(task.key) }
            .task(id: model.operation == nil ? model.lastConversion?.id : nil) {
                await Task.yield()
                guard !Task.isCancelled, model.operation == nil, model.takeChecklistFocus(for: task) else { return }
                if let first = list.entries.first { focus(first.id) } else { addFocused = true }
            }
            .onChange(of: model.detailDraft?.checklistError) { _, id in
                if let id { focus(id) }
            }
            .sheet(item: Binding(get: { model.checklistDate }, set: { showing in
                if showing == nil, let editor = model.checklistDate { model.cancelChecklistDate(editor) }
            }), onDismiss: { dateFocus = dateOwner }) { editor in
                AccountChecklistDateSheet(model: model, editor: editor)
            }
            .onChange(of: list.entries.map(\.id)) { _, ids in
                if let drag, ids != drag.ids { self.drag?.cancel() }
            }
        }
    }

    private func preview(_ list: PersonalChecklist) -> String {
        guard let slot = drag?.slot, !list.entries.isEmpty else { return "" }
        if slot == list.entries.count {
            return (ru ? "Переместить после " : "Move after ") + list.entries[slot - 1].title
        }
        return (ru ? "Переместить перед " : "Move before ") + list.entries[slot].title
    }

    private func row(_ entry: PersonalChecklist.Entry) -> some View {
        let id = entry.id
        let temporary = blank?.entry.id == id
        return HStack(spacing: 4) {
            Button { toggle(id) } label: {
                Image(systemName: entry.completed ? "checkmark.square.fill" : "square")
                    .foregroundStyle(entry.completed ? Color.accentColor : Color.secondary)
                    .font(.system(size: 15)).frame(width: 25, height: 36).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(true, interactions: .edit)
            .onKeyPress(keys: [.return, .space]) { _ in toggle(id); return .handled }
            .accessibilityIdentifier("ChecklistCheck-" + id)
            .accessibilityLabel(entry.title)
            .accessibilityValue(entry.completed ? (ru ? "Выполнено" : "Checked") : (ru ? "Не выполнено" : "Unchecked"))
            .disabled(!editable || temporary)
            VStack(alignment: .leading, spacing: 1) {
                if editable {
                    AccountChecklistField(id: id, title: entry.title, checked: entry.completed,
                                          placeholder: ru ? "Пункт чек-листа" : "Checklist item", request: request,
                                          edit: { rename(id, $0) }, finish: { finish(id) },
                                          split: { split(id, caret: $0) }, merge: { merge(id) },
                                          cancel: cancel, move: { step(id, by: $0) })
                        .frame(maxWidth: .infinity, minHeight: 18)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(entry.title)
                } else {
                    Text(verbatim: entry.title).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).help(entry.title)
                }
                if let date = entry.schedule(clock: AccountClock(zone: zone)) {
                    Text(caption(date)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        .accessibilityIdentifier("ChecklistDate-" + id)
                }
            }
            if editable {
                if !temporary { dateButton(entry) }
                Button { remove(id) } label: {
                    Image(systemName: "minus.circle").frame(width: 22, height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .focusable(true, interactions: .edit)
                .onKeyPress(keys: [.return, .space]) { _ in remove(id); return .handled }
                .accessibilityLabel((ru ? "Удалить пункт" : "Remove item") + " · " + entry.title)
                .accessibilityIdentifier("RemoveCheck-" + id)
                if !temporary { grip(id) }
            }
        }
        .padding(.vertical, 3)
        .frame(minHeight: 42)
        .background(GeometryReader { proxy in
            Color.clear.preference(key: ChecklistFrames.self, value: [id: proxy.frame(in: .named("ChecklistRows"))])
        })
        .overlay(alignment: .bottom) { Divider() }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("AccountChecklistDrop")) } action: {
            model.checklistDrop.rows[id] = $0
        }
        .onDisappear { model.checklistDrop.rows[id] = nil }
        .overlay {
            if let spot = model.checklistDrop.spot, spot.id == id {
                Color.accentColor.frame(height: 3)
                    .frame(maxHeight: .infinity, alignment: spot.above ? .top : .bottom)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("ChecklistInsertionCue")
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("ChecklistRow-" + id)
    }

    private func dateButton(_ entry: PersonalChecklist.Entry) -> some View {
        let date = entry.schedule(clock: AccountClock(zone: zone))
        let timed = date?.allDay == false && !entry.completed && !task.isClosed
        let label = date.map(caption) ?? (ru ? "Задать дату" : "Set date")
        let name = timed ? (ru ? "Напоминание · " : "Reminder · ") + label : label
        func open() {
            dateOwner = entry.id
            model.chooseChecklistDate(entry.id, in: task, zone: zone)
        }
        return Button(action: open) {
            Image(systemName: timed ? "bell.fill" : "calendar")
                .foregroundStyle(date == nil ? Color.secondary : Color.accentColor)
                .frame(width: 24, height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(true, interactions: .edit).focused($dateFocus, equals: entry.id)
        .onKeyPress(keys: [.return, .space]) { _ in open(); return .handled }
        .accessibilityLabel(name + " · " + entry.title)
        .accessibilityIdentifier("SetCheckDate-" + entry.id).help(name)
    }

    private func caption(_ date: AccountSchedule) -> String {
        let parts = date.start.day.components
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let time = date.start.second
        let components = DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: time / 3600,
                                        minute: time / 60 % 60, second: time % 60)
        guard let wall = calendar.date(from: components) else { return date.start.day.value }
        let format = DateFormatter()
        format.locale = locale
        format.timeZone = calendar.timeZone
        format.dateStyle = .short
        format.timeStyle = date.allDay ? .none : .short
        return format.string(from: wall)
    }

    private func grip(_ id: String) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 12)).foregroundStyle(.secondary)
            .frame(width: 24, height: 36).contentShape(Rectangle())
            .accessibilityLabel(ru ? "Переместить пункт" : "Reorder checklist item")
            .accessibilityIdentifier("ChecklistGrip-" + id)
            .accessibilityAction(named: Text(ru ? "Выше" : "Move up")) { step(id, by: -1) }
            .accessibilityAction(named: Text(ru ? "Ниже" : "Move down")) { step(id, by: 1) }
            .focusable(true, interactions: .edit)
            .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
                guard press.modifiers.intersection([.command, .option, .shift, .control]) == [.command, .option]
                else { return .ignored }
                step(id, by: press.key == .upArrow ? -1 : 1)
                return .handled
            }
            .highPriorityGesture(DragGesture(minimumDistance: 5, coordinateSpace: .named("ChecklistRows"))
                .onChanged { value in
                    guard blank == nil, let list = current else { return }
                    if drag == nil { drag = ChecklistReorder(source: id, ids: list.entries.map(\.id)) }
                    drag?.update(value.location, frames: frames)
                }
                .onEnded { value in
                    defer { drag = nil }
                    drag?.update(value.location, frames: frames)
                    guard let list = current, let target = drag?.destination(in: list.entries.map(\.id)) else { return }
                    move(id, to: target)
                })
    }

    private func focus(_ id: String, at caret: Int = 0) {
        request = AccountChecklistField.Focus(id: id, offset: caret)
    }

    private func add() {
        guard let list = current else { return }
        do {
            if blank == nil {
                blank = try list.blank(at: list.entries.count)
                returnTo = nil
            }
            if let blank { focus(blank.entry.id) }
            error = nil
        } catch { self.error = MacAccount.describe(error) }
    }

    private func cancel() {
        let insertion = blank != nil
        blank = nil
        error = nil
        model.cancelDetail()
        if insertion {
            if let returnTo, current?.entries.contains(where: { $0.id == returnTo }) == true {
                focus(returnTo)
            } else {
                addFocused = true
            }
        }
    }

    private func finish(_ id: String) {
        if blank?.entry.id == id { blank = nil }
        if model.detailDraft?.original.key == task.key, model.detailDraft?.introducesStructure == false {
            model.saveDetail()
        }
    }

    private func rename(_ id: String, _ text: String) {
        guard var list = current else { return }
        do {
            if let blank, blank.entry.id == id {
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                try list.insert(blank, title: text)
                self.blank = nil
            } else {
                try list.rename(id, to: text)
            }
            error = nil
            model.changeChecklist(list, of: task, commit: false)
        } catch { self.error = MacAccount.describe(error) }
    }

    private func split(_ id: String, caret: Int) {
        guard var list = current, blank?.entry.id != id else { return }
        do {
            guard let next = try list.split(id, at: caret) else { model.saveDetail(); return }
            error = nil
            returnTo = id
            blank = list.entries.contains { $0.id == next.entry.id } ? nil : next
            model.changeChecklist(list, of: task, commit: true)
            focus(next.entry.id)
        } catch { self.error = MacAccount.describe(error) }
    }

    private func merge(_ id: String) -> Bool {
        guard var list = current else { return false }
        do {
            let previous: PersonalChecklist.Entry
            if let blank, blank.entry.id == id {
                guard blank.index > 0, list.entries.indices.contains(blank.index - 1) else { return false }
                previous = list.entries[blank.index - 1]
                self.blank = nil
            } else {
                guard let earlier = try list.mergeIntoPrevious(id) else { return false }
                previous = earlier
                model.changeChecklist(list, of: task, commit: true)
            }
            error = nil
            focus(previous.id, at: previous.title.utf16.count)
        } catch { self.error = MacAccount.describe(error) }
        return true
    }

    private func toggle(_ id: String) {
        guard var list = current else { return }
        do {
            try list.toggle(id)
            error = nil
            model.changeChecklist(list, of: task, commit: true)
        } catch { self.error = MacAccount.describe(error) }
    }

    private func remove(_ id: String) {
        if blank?.entry.id == id { blank = nil; return }
        guard var list = current else { return }
        do {
            try list.remove(id)
            error = nil
            model.changeChecklist(list, of: task, commit: true)
        } catch { self.error = MacAccount.describe(error) }
    }

    private func step(_ id: String, by amount: Int) {
        guard let list = current, let i = list.entries.firstIndex(where: { $0.id == id }),
              list.entries.indices.contains(i + amount) else { return }
        move(id, to: i + amount)
    }

    private func move(_ id: String, to destination: Int) {
        guard let list = current else { return }
        error = nil
        model.moveChecklistItem(id, to: destination, in: list, of: task)
    }
}
