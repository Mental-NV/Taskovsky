import SwiftUI
import TaskovskySync

/// The list owns the gesture so that scrolling a source grip out of the
/// lazy stack doesn't end a drag. All hit testing uses the unshifted rows.
@MainActor @Observable
final class AccountBranchDrop {
    enum Line: Equatable {
        case task(Int)
        case heading(PersonalListOrder.Section)
    }

    struct Drag {
        let session: UUID
        let lines: [Line]
        let tree: PersonalTaskBranch
        let selection: RecordKey?
        let rows: [PersonalLists.Row]
        let origin: CGPoint?
    }

    struct Preview {
        let position: PersonalTaskBranch.Position
        let index: Int
        let top: CGFloat
        let moving: [Int]
        let crossing: Bool

        func shift(_ row: Int) -> CGFloat {
            guard !crossing else { return 0 }
            return 40 * CGFloat((row >= index ? 1 : 0) - moving.filter { $0 < row }.count)
        }
    }

    @ObservationIgnored var grips: [RecordKey: CGRect] = [:]
    private(set) var drag: Drag?
    private(set) var preview: Preview?
    private(set) var pointer: CGPoint?
    private(set) var viewport: CGRect = .zero
    private(set) var content: CGRect = .zero
    private var keyboardIndex = 0
    var overlayEdge: CGFloat? {
        didSet { if let pointer { update(pointer) } }
    }

    var exposed: CGRect {
        // The scroll viewport is inset on both sides. Intersect it with
        // the actual overlay edge in the shared list/detail coordinate space.
        let end = min(viewport.maxX, overlayEdge ?? viewport.maxX)
        return CGRect(x: viewport.minX, y: viewport.minY, width: max(0, end - viewport.minX), height: viewport.height)
    }

    func frame(_ value: CGRect, viewport: Bool) {
        if viewport { self.viewport = value } else { content = value }
        if let pointer { update(pointer) }
    }

    func begin(_ item: AccountRecord, in model: MacAccount, at start: CGPoint? = nil) {
        cancel()
        guard model.canChangeLists, let owner = model.workspace, let nav = model.navigation,
              nav.project == item.projectID, !nav.inCalendar, nav.searchQuery == nil, nav.closedView == nil,
              model.lists?.boards[nav.project] == nil,
              let index = model.visibleRows.firstIndex(where: { $0.record.key == item.key }) else { return }
        let draft = model.detailDraft
        if draft != nil { model.saveDetail() }
        guard let tree = try? PersonalTaskBranch(item, in: owner.state, saving: draft?.text,
                                                 of: draft?.original) else { return }
        let sections = model.lists.map { nav.taskSections(in: $0) } ?? []
        var lines = [Line]()
        if sections.isEmpty { lines = model.visibleRows.indices.map(Line.task) }
        else {
            var next = 0
            for section in sections {
                lines.append(.heading(section.heading.id))
                for row in section.rows {
                    guard model.visibleRows.indices.contains(next), model.visibleRows[next].id == row.id else { return }
                    lines.append(.task(next))
                    next += 1
                }
            }
        }
        guard let line = lines.firstIndex(of: .task(index)) else { return }
        drag = Drag(session: owner.session, lines: lines, tree: tree, selection: model.selection, rows: model.visibleRows, origin: start)
        keyboardIndex = line
        if start == nil { choose(index: line, below: false, requested: tree.depth) }
    }

    static func depth(initial: Int, origin: CGFloat, x: CGFloat) -> Int {
        guard x >= 20 else { return 0 }
        let step: CGFloat = x < origin && origin < CGFloat(40 + 20 * initial) ? 20 : 40
        return initial + Int((x - origin) / step)
    }

    func update(_ point: CGPoint) {
        guard let drag, let origin = drag.origin else { return }
        pointer = point
        guard exposed.contains(point), content.contains(point) else { preview = nil; return }
        let y = point.y - content.minY
        let depth = Self.depth(initial: drag.tree.depth, origin: origin.x - viewport.minX, x: point.x - viewport.minX)
        choose(index: Int(y / 40), below: y.truncatingRemainder(dividingBy: 40) >= 20, requested: depth)
    }

    var edge: Int {
        guard preview?.position.isHeading == false, let pointer, viewport.contains(pointer) else { return 0 }
        if pointer.y < viewport.minY + 16 { return -1 }
        if pointer.y > viewport.maxY - 16 { return 1 }
        return 0
    }

    func scrollTarget(_ direction: Int) -> String? {
        guard let drag, let position = preview?.position,
              let current = drag.rows.firstIndex(where: { $0.id == position.target }) else { return nil }
        let index = current + direction
        guard drag.rows.indices.contains(index), !drag.rows[index].record.isClosed else { return nil }
        return drag.rows[index].id
    }

    func step(vertical: Int = 0, horizontal: Int = 0) {
        guard let drag, drag.origin == nil else { return }
        var index = keyboardIndex
        if vertical != 0 {
            while true {
                index += vertical
                guard drag.lines.indices.contains(index) else { return }
                if case .task(let row) = drag.lines[index], drag.tree.members.contains(drag.rows[row].id) { continue }
                break
            }
        }
        let requested = (preview?.position.depth ?? drag.tree.depth) + horizontal
        let below = horizontal == 0 ? vertical > 0 : preview?.position.below == true
        choose(index: index, below: below, requested: requested)
    }

    private func choose(index: Int, below: Bool, requested: Int) {
        guard let drag, drag.lines.indices.contains(index) else { preview = nil; return }
        keyboardIndex = index
        let resolved: PersonalTaskBranch.Position?
        let at: Int
        switch drag.lines[index] {
        case .task(let row):
            resolved = drag.tree.placement(rows: drag.rows, target: drag.rows[row].id,
                                           below: below, requested: requested)
            at = row + (below ? 1 : 0)
        case .heading(let section):
            resolved = drag.tree.placement(heading: section)
            at = drag.lines.prefix(index).reduce(0) { count, line in
                if case .task = line { return count + 1 }
                return count
            }
        }
        guard let position = resolved else { preview = nil; return }
        let indices = drag.rows.indices.filter { drag.tree.members.contains(drag.rows[$0].id) && !drag.rows[$0].record.isClosed }
        let crossing = position.group != nil || position.section != drag.tree.root.taskSectionID
        let line = index + (position.below ? 1 : 0)
        let top = CGFloat(line - (crossing ? 0 : indices.filter { $0 < at }.count)) * 40
        preview = Preview(position: position, index: at, top: top, moving: indices, crossing: crossing)
    }

    func label(_ ru: Bool) -> String {
        guard let drag, let point = preview?.position else { return "" }
        func title(_ id: String) -> String { drag.rows.first { $0.id == id }?.record.title ?? "" }
        if let group = point.group?.fieldTitle(ru) { return (ru ? "Переместить в группу «" + group + "»" : "Move to " + group) }
        if let before = point.before { return (ru ? "Переместить перед " : "Move before ") + title(before) }
        if let parent = point.parent { return (ru ? "Переместить в " : "Move inside ") + title(parent) }
        return ru ? "Переместить в конец раздела" : "Move to the end of the section"
    }

    func release(in model: MacAccount) {
        defer { cancel() }
        guard let drag, let preview else { return }
        model.finishBranchMove(drag, to: preview.position)
    }

    func cancel() {
        drag = nil
        preview = nil
        pointer = nil
    }
}

struct AccountBranchGesture: ViewModifier {
    @ObservedObject var model: MacAccount
    let overlayEdge: CGFloat?
    let scroll: (String, Int) -> Void
    @Environment(\.locale) private var locale
    @GestureState private var tracking = false
    @State private var started = false
    private var tree: AccountBranchDrop { model.branchDrop }
    private var checklist: AccountChecklistDrop { model.checklistDrop }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("AccountChecklistDrop")) } action: {
                tree.frame($0, viewport: true)
            }
            .overlay(alignment: .topLeading) {
                if let drag = tree.drag {
                    ZStack(alignment: .topLeading) { guide(drag) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: overlayEdge, initial: true) { _, value in tree.overlayEdge = value }
            .simultaneousGesture(gesture)
            .onChange(of: tracking) { _, active in
                if !active && started { stop() }
            }
            .onChange(of: model.visibleRows.map(\.id)) { _, _ in model.cancelTaskDrag() }
            .onChange(of: model.workspace?.state.sequence) { _, _ in model.cancelTaskDrag() }
            .onDisappear(perform: stop)
            .task(id: tree.edge) {
                let direction = tree.edge
                guard direction != 0 else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
                    guard tree.edge == direction, let id = tree.scrollTarget(direction) else { return }
                    scroll(id, direction)
                }
            }
    }

    private var gesture: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("AccountChecklistDrop"))
            .updating($tracking) { _, state, _ in state = true }
            .onChanged { value in
                if !started {
                    started = true
                    guard tree.exposed.contains(value.startLocation),
                          let task = model.visibleRows.first(where: { tree.grips[$0.record.key]?.contains(value.startLocation) == true })?.record
                    else { return }
                    tree.begin(task, in: model, at: value.startLocation)
                    checklist.begin(task, in: model)
                }
                tree.update(value.location)
                checklist.update(value.location)
            }
            .onEnded { value in
                defer { stop() }
                guard started else { return }
                checklist.update(value.location)
                if checklist.spot != nil { checklist.release(in: model) }
                else { tree.update(value.location); tree.release(in: model) }
            }
    }

    private func stop() {
        started = false
        model.cancelTaskDrag()
    }

    @ViewBuilder private func guide(_ drag: AccountBranchDrop.Drag) -> some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        if let preview = tree.preview, checklist.spot == nil {
            let left = 28 + CGFloat(preview.position.depth * 20)
            let y = tree.content.minY - tree.viewport.minY + preview.top
            RoundedRectangle(cornerRadius: preview.crossing ? 2 : 10)
                .fill(Color.accentColor.opacity(preview.crossing ? 1 : 0.18))
                .frame(width: max(0, tree.viewport.width - left - 9), height: preview.crossing ? 4 : 40)
                .overlay(alignment: .leading) {
                    if drag.origin == nil && !preview.crossing {
                        Text(tree.label(ru)).font(.callout).lineLimit(1).padding(.horizontal, 10)
                    }
                }
                .offset(x: left, y: y)
                .accessibilityElement(children: .ignore).accessibilityLabel(tree.label(ru))
                .accessibilityIdentifier("BranchInsertion")
        }
        // The source stays visible across sections. A floating copy
        // would cover the destination title and the four-point boundary.
        if tree.preview?.crossing != true, let point = tree.pointer, tree.exposed.contains(point) {
            Label(drag.tree.root.title ?? "", systemImage: tree.preview == nil ? "nosign" : "line.3.horizontal")
                .lineLimit(1).font(.system(size: 13)).padding(8)
                .frame(maxWidth: min(210, tree.viewport.width - 12), alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.15), radius: 4, y: 1)
                .offset(x: max(4, min(tree.viewport.width - 216, point.x - tree.viewport.minX + 10)),
                        y: max(0, min(tree.viewport.height - 36, point.y - tree.viewport.minY + 10)))
                .accessibilityHidden(true)
        }
    }
}

struct AccountTaskGrip: View {
    @ObservedObject var model: MacAccount
    let task: AccountRecord
    let checklist: Bool
    let hierarchy: Bool
    let hovered: Bool
    @Environment(\.locale) private var locale
    @FocusState private var focused: Bool
    private var drop: AccountChecklistDrop { model.checklistDrop }
    private var tree: AccountBranchDrop { model.branchDrop }
    private var moving: Bool { tree.drag?.tree.root.key == task.key }
    private var converting: Bool { drop.drag?.source.key == task.key }

    private var handle: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let label = checklist ? (ru ? "Переместить задачу в чек-лист" : "Move task into checklist")
                              : (ru ? "Переместить ветку" : "Move branch")
        let tint = moving || converting ? Color.accentColor : (hovered || focused || checklist ? Color.secondary : Color.clear)
        return Image(systemName: "line.3.horizontal")
            .font(.system(size: 12)).foregroundStyle(tint)
            .frame(width: 20, height: 36).contentShape(Rectangle())
            .accessibilityLabel(label + " · " + (task.title ?? ""))
            .accessibilityIdentifier("grip-" + task.key.id)
            .accessibilityValue(position(ru))
            .accessibilityAddTraits(.isButton).accessibilityAction { choose(branch: !checklist) }
            .help(checklist ? (ru ? "Return — чек-лист. Shift-Return — ветка." : "Return for checklist. Shift-Return for branch.")
                            : (ru ? "Return, затем стрелки и Return. Esc — отмена." : "Return, then arrows and Return. Escape cancels."))
    }

    var body: some View {
        handle.focusable(true, interactions: .edit).focused($focused)
            .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .return, .space], action: handleKey)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("AccountChecklistDrop")) } action: {
                tree.grips[task.key] = $0
            }
            .onChange(of: focused) { _, value in if !value { stopKeyboardMove() } }
            .onDisappear {
                tree.grips.removeValue(forKey: task.key)
                stopKeyboardMove()
            }
    }

    private func stopKeyboardMove() {
        if (moving || converting) && tree.pointer == nil { model.cancelTaskDrag() }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .return, .space: choose(branch: !checklist || press.modifiers.contains(.shift))
        case .upArrow where moving: tree.step(vertical: -1)
        case .downArrow where moving: tree.step(vertical: 1)
        case .leftArrow where moving: tree.step(horizontal: -1)
        case .rightArrow where moving: tree.step(horizontal: 1)
        case .upArrow where converting: drop.step(-1)
        case .downArrow where converting: drop.step(1)
        default: return .ignored
        }
        return .handled
    }

    private func choose(branch: Bool) {
        if moving { tree.release(in: model) }
        else if converting { drop.release(in: model) }
        else {
            focused = true
            model.cancelTaskDrag()
            if branch && hierarchy { tree.begin(task, in: model) }
            else if checklist { drop.begin(task, in: model); drop.step(1) }
        }
    }

    private func position(_ ru: Bool) -> String {
        if moving { return tree.label(ru) }
        guard converting, let spot = drop.spot, let target = drop.drag?.destination,
              let entry = PersonalChecklist(target)?.entries.first(where: { $0.id == spot.id }) else { return "" }
        return (spot.above ? (ru ? "Вставить выше " : "Insert above ") : (ru ? "Вставить ниже " : "Insert below ")) + entry.title
    }
}
