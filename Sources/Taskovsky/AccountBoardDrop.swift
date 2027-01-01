import AppKit
import SwiftUI
import TaskovskySync

/// Keep the drag in this board. Coordinates are measured in the viewport,
/// so a stationary pointer can change its target while scrolling.
@MainActor @Observable
final class AccountBoardDrop: AccountDragScroller {
    enum Surface: Hashable {
        case card(RecordKey), lane(PersonalBoard.Target)
    }

    struct Frames: PreferenceKey {
        static var defaultValue: [Surface: CGRect] { [:] }
        static func reduce(value: inout [Surface: CGRect], nextValue: () -> [Surface: CGRect]) {
            value.merge(nextValue(), uniquingKeysWith: { _, last in last })
        }
    }

    struct Drag {
        let session: UUID
        let board: PersonalBoard
        let card: AccountRecord
    }

    @ObservationIgnored private(set) var frames = [Surface: CGRect]()
    @ObservationIgnored private var bounds = CGRect.zero
    @ObservationIgnored private var point: CGPoint?
    @ObservationIgnored weak var scroll: NSScrollView?
    private(set) var drag: Drag?
    private(set) var preview: PersonalBoardMove?
    private(set) var edge: CGSize = .zero

    var viewportSize: CGSize { bounds.size }

    func measure(_ frames: [Surface: CGRect], size: CGSize) {
        self.frames = frames
        bounds = CGRect(origin: .zero, size: size)
        if let point { update(point) }
    }

    func begin(_ start: CGPoint, board: PersonalBoard, in model: MacAccount) {
        guard bounds.contains(start), model.canChangeLists, let owner = model.workspace,
              let nav = model.navigation, nav.isProject,
              let row = board.lanes.lazy.flatMap(\.cards).first(where: { frames[.card($0.record.key)]?.contains(start) == true }),
              row.record.projectID == nav.project, model.lists?.boards[nav.project] != nil else { return }
        if model.hasTaskDraft { model.saveDetail(); return }
        model.cancelTaskDrag()
        drag = Drag(session: owner.session, board: board, card: row.record)
    }

    func update(_ location: CGPoint) {
        guard let drag else { return }
        point = location
        preview = nil
        guard bounds.contains(location) else { edge = .zero; return }
        func step(_ value: CGFloat, _ extent: CGFloat) -> CGFloat {
            value < 24 ? -16 : value > extent - 24 ? 16 : 0
        }
        edge = CGSize(width: step(location.x, bounds.width), height: step(location.y, bounds.height))
        guard let lane = drag.board.lanes.first(where: { frames[.lane($0.target)]?.contains(location) == true }) else { return }
        for row in lane.cards {
            guard let box = frames[.card(row.record.key)], box.insetBy(dx: 0, dy: -4).contains(location) else { continue }
            if row.record.key != drag.card.key {
                preview = PersonalBoardMove(drag.card, to: lane.target, anchor: row.record, after: location.y >= box.midY)
            }
            return
        }
        preview = PersonalBoardMove(drag.card, to: lane.target, anchor: nil, after: true)
    }

    func tick() {
        advance(by: edge)
    }

    func release(in model: MacAccount) {
        defer { cancel() }
        guard let drag, let preview else { return }
        model.finishBoardMove(preview, session: drag.session)
    }

    func cancel() {
        drag = nil
        point = nil
        preview = nil
        edge = .zero
    }
}

@MainActor protocol AccountDragScroller: AnyObject {
    var scroll: NSScrollView? { get set }
}

extension AccountDragScroller {
    func advance(by edge: CGSize) {
        guard edge != .zero, let scroll else { return }
        let clip = scroll.contentView
        let rect = clip.constrainBoundsRect(clip.bounds.offsetBy(dx: edge.width, dy: edge.height))
        clip.scroll(to: rect.origin)
        scroll.reflectScrolledClipView(clip)
    }
}

struct AccountDragScrollProbe: NSViewRepresentable {
    let drop: any AccountDragScroller
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.drop = drop; view.connect() }

    final class Probe: NSView {
        weak var drop: (any AccountDragScroller)?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); connect() }
        override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); connect() }
        func connect() {
            // A disappearing page can still have a superview after detaching.
            // Never replace the new viewport with that retiring scroll view.
            if window != nil, let scroll = enclosingScrollView { drop?.scroll = scroll }
        }
    }
}

extension View {
    func boardFrame(_ surface: AccountBoardDrop.Surface) -> some View {
        background {
            GeometryReader { geometry in
                Color.clear.preference(key: AccountBoardDrop.Frames.self,
                                       value: [surface: geometry.frame(in: .named("BoardViewport"))])
            }
        }
    }
}

struct AccountBoardGesture: ViewModifier {
    @ObservedObject var model: MacAccount
    let board: PersonalBoard
    let capturing: Bool
    @GestureState private var tracking = false
    @State private var started = false
    private var drop: AccountBoardDrop { model.boardDrop }

    func body(content: Content) -> some View {
        content
            .coordinateSpace(name: "BoardViewport")
            .background {
                if drop.drag != nil {
                    CompactSidebarEscapeInput { drop.cancel() }.frame(width: 0, height: 0)
                }
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { drop.measure(drop.frames, size: $0) }
            .onPreferenceChange(AccountBoardDrop.Frames.self) { drop.measure($0, size: drop.viewportSize) }
            .simultaneousGesture(
                DragGesture(minimumDistance: 5, coordinateSpace: .named("BoardViewport"))
                    .updating($tracking) { _, state, _ in state = true }
                    .onChanged { value in
                        if !started {
                            started = true
                            if !capturing { drop.begin(value.startLocation, board: board, in: model) }
                        }
                        drop.update(value.location)
                    }
                    .onEnded { value in
                        drop.update(value.location)
                        drop.release(in: model)
                        started = false
                    }
            )
            .onChange(of: tracking) { _, active in
                if !active && started { drop.cancel(); started = false }
            }
            .onChange(of: model.visibleRows.map(\.id)) { _, _ in drop.cancel() }
            .onChange(of: model.workspace?.state.sequence) { _, _ in drop.cancel() }
            .onDisappear { drop.cancel() }
            .task(id: drop.edge) {
                let edge = drop.edge
                guard edge != .zero else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(70)) } catch { return }
                    guard drop.edge == edge else { return }
                    drop.tick()
                }
            }
    }
}
