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
