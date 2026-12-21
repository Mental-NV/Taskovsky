import SwiftUI
import TaskovskySync

/// The list and the detail overlay share one coordinate space, including
/// when only the left edge of the source list is exposed.
@MainActor @Observable
final class AccountChecklistDrop {
    struct Spot: Equatable {
        let id: String
        let above: Bool
    }

    struct Drag {
        let owner: AccountWorkspace
        let source: AccountRecord
        let destination: AccountRecord
        let draft: PersonalTaskText?
    }

    private(set) var destination: RecordKey?
    private(set) var drag: Drag?
    private(set) var spot: Spot?
    @ObservationIgnored var viewport = CGRect.zero
    @ObservationIgnored var rows = [String: CGRect]()

    func show(_ key: RecordKey) {
        if destination != key { cancel(); destination = key }
    }

    func hide(_ key: RecordKey) {
        if destination == key { cancel(); destination = nil }
    }

    func begin(_ source: AccountRecord, in model: MacAccount) {
        cancel()
        guard let owner = model.workspace, let destination, destination == model.selection,
              let target = owner.state.records[destination], model.canChangeLists,
              PersonalChecklistTransfer.accepts(source, destination: target, in: owner) else { return }
        drag = Drag(owner: owner, source: source, destination: target, draft: model.detailDraft?.text)
        if model.detailDraft != nil { model.saveDetail() }
    }

    func hit(_ point: CGPoint, ids: [String]) -> Spot? {
        guard viewport.contains(point),
              let id = ids.first(where: { rows[$0]?.contains(point) == true }), let row = rows[id] else { return nil }
        return Spot(id: id, above: point.y < row.midY)
    }

    func update(_ point: CGPoint) {
        guard let drag, let entries = PersonalChecklist(drag.destination)?.entries else { return }
        spot = hit(point, ids: entries.map(\.id))
    }

    func step(_ delta: Int) {
        guard let drag, let entries = PersonalChecklist(drag.destination)?.entries else { return }
        let choices = entries.filter { rows[$0.id]?.intersects(viewport) == true }.flatMap {
            [Spot(id: $0.id, above: true), Spot(id: $0.id, above: false)]
        }
        guard !choices.isEmpty else { return }
        let current = spot.flatMap { choices.firstIndex(of: $0) } ?? (delta > 0 ? -1 : 0)
        spot = choices[(current + delta + choices.count) % choices.count]
    }

    func release(in model: MacAccount) {
        defer { cancel() }
        guard let drag, let spot else { return }
        model.requestChecklistTransfer(drag, at: spot)
    }

    func cancel() {
        drag = nil
        spot = nil
    }
}

struct AccountChecklistSource: View {
    @ObservedObject var model: MacAccount
    let task: AccountRecord
    @Environment(\.locale) private var locale
    @FocusState private var focused: Bool
    @State private var dragging = false

    private var drop: AccountChecklistDrop { model.checklistDrop }
    private var active: Bool { drop.drag?.source.key == task.key }

    private var handle: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let label = ru ? "Переместить задачу в чек-лист" : "Move task into checklist"
        return Image(systemName: "line.3.horizontal")
            .font(.system(size: 12)).foregroundStyle(active ? Color.accentColor : Color.secondary)
            .frame(width: 20, height: 36).contentShape(Rectangle())
            .accessibilityLabel(label + " · " + (task.title ?? ""))
            .accessibilityIdentifier("grip-" + task.key.id)
            .accessibilityValue(position(ru))
            .accessibilityAddTraits(.isButton).accessibilityAction { choose() }
            .help(ru ? "Перетащите на пункт или нажмите Return и выберите место стрелками."
                     : "Drag onto an item, or press Return and use the arrow keys to choose a position.")
    }

    var body: some View {
        handle.focusable(true, interactions: .edit).focused($focused)
            .onKeyPress(keys: [.upArrow, .downArrow, .return, .space], action: handleKey)
            .onChange(of: focused) { _, value in if !value && !dragging { stop() } }
            .onDisappear(perform: stop)
            .highPriorityGesture(grip)
    }

    private func stop() { if active { drop.cancel() } }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .return, .space: choose()
        case .upArrow where active: drop.step(-1)
        case .downArrow where active: drop.step(1)
        default: return .ignored
        }
        return .handled
    }

    private var grip: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("AccountChecklistDrop"))
            .onChanged { value in
                if !dragging {
                    dragging = true
                    focused = true
                    drop.begin(task, in: model)
                }
                if active { drop.update(value.location) }
            }
            .onEnded { value in
                dragging = false
                if active { drop.update(value.location); drop.release(in: model) }
            }
    }

    private func choose() {
        if active {
            drop.release(in: model)
        } else {
            focused = true
            drop.begin(task, in: model)
            drop.step(1)
        }
    }

    private func position(_ ru: Bool) -> String {
        guard active, let spot = drop.spot, let target = drop.drag?.destination,
              let entry = PersonalChecklist(target)?.entries.first(where: { $0.id == spot.id }) else { return "" }
        return (spot.above ? (ru ? "Вставить выше " : "Insert above ") : (ru ? "Вставить ниже " : "Insert below ")) + entry.title
    }
}

@MainActor
final class AccountChecklistTransferPrompt: ObservableObject, Identifiable {
    let move: PersonalChecklistTransfer
    @Published var error: String?
    init(_ move: PersonalChecklistTransfer) { self.move = move }
}

struct AccountChecklistTransferSheet: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var prompt: AccountChecklistTransferPrompt
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let title = prompt.move.roots.first?.title ?? ""
        let anchor = prompt.move.anchorTitle
        let position = prompt.move.above ? (ru ? "перед пунктом" : "above") : (ru ? "после пункта" : "below")
        let message = ru ? "Вставить «\(title)» \(position) «\(anchor)»? Оригиналы с вложениями переместятся в корзину."
                         : "Insert “\(title)” \(position) “\(anchor)”? The originals and their attachments will go to Trash."
        AccountTaskConfirmation(model: model,
                                title: ru ? "Переместить задачи в чек-лист" : "Move tasks into checklist",
                                message: message, action: ru ? "Переместить" : "Move",
                                error: prompt.error, errorID: "ChecklistTransferError",
                                cancel: { model.cancelChecklistTransfer(prompt) },
                                confirm: { model.confirmChecklistTransfer(prompt) })
    }
}
