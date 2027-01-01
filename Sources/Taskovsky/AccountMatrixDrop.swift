import AppKit
import SwiftUI
import TaskovskySync

/// One drag in one account window. Measure live, clipped row rectangles in
/// window coordinates so an offscreen row cannot intercept a drop.
@MainActor @Observable
final class AccountMatrixDrop: AccountDragScroller {
    struct Source {
        let matrix: PersonalMatrix
        let keys: Set<RecordKey>
        let level: Int
    }
    @ObservationIgnored let sites = NSHashTable<MatrixDropSite.Area>.weakObjects()
    @ObservationIgnored private(set) weak var window: NSWindow?
    @ObservationIgnored weak var scroll: NSScrollView?
    @ObservationIgnored private var location = CGPoint.zero
    @ObservationIgnored private var placement: PersonalMatrixRules.Placement?
    private(set) var active: Source?
    private(set) var target: RecordKey?
    private(set) var available = false
    private(set) var edge: CGSize = .zero

    func begin(_ source: Source, in window: NSWindow) {
        self.window = window
        active = source
    }

    func update(_ point: CGPoint) {
        location = point
        edge = .zero
        target = nil
        available = false
        placement = nil
        guard let source = active, let window else { return }
        let areas = sites.allObjects.filter { $0.window === window && $0.level == source.level && !$0.isHiddenOrHasHiddenAncestor }
        guard let panel = areas.first(where: { $0.key == nil }), panel.contains(point) else { return }
        scroll = areas.lazy.compactMap(\.enclosingScrollView).first
        if let clip = scroll?.contentView {
            let bounds = clip.convert(clip.bounds, to: nil)
            if bounds.contains(point) {
                if point.y > bounds.maxY - 20 { edge.height = -14 }
                else if point.y < bounds.minY + 20 { edge.height = 14 }
            }
        }
        target = areas.first(where: { $0.key != nil && $0.contains(point) })?.key
        placement = source.matrix.placement(level: source.level, moving: source.keys, before: target)
        available = placement != nil
        // The client appends the selection if the hit row is itself moving.
        if let target, source.keys.contains(target) { self.target = nil }
    }

    func tick() {
        guard active != nil, edge != .zero else { return }
        advance(by: edge)
        update(location)
    }

    func release(at point: CGPoint, model: MacAccount) {
        update(point)
        defer { cancel() }
        guard let active, let placement else { return }
        model.changeMatrix(.move(placement), rules: active.matrix.rules)
    }

    func cancel() {
        active = nil
        target = nil
        placement = nil
        available = false
        edge = .zero
        scroll = nil
        window = nil
    }
}

struct MatrixDropSite: NSViewRepresentable {
    let drop: AccountMatrixDrop
    let level: Int
    let key: RecordKey?

    final class Area: NSView {
        var level = 0
        var key: RecordKey?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        // SwiftUI may expose the entire scroll viewport as the visible rect.
        var clippedBounds: CGRect { bounds.intersection(visibleRect) }
        func contains(_ point: CGPoint) -> Bool { clippedBounds.contains(convert(point, from: nil)) }
    }

    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ view: Area, context: Context) {
        view.level = level
        view.key = key
        drop.sites.add(view)
    }
}

struct MatrixRowInput: NSViewRepresentable {
    let drop: AccountMatrixDrop
    let model: MacAccount
    let select: (NSEvent.ModifierFlags, Bool) -> AccountMatrixDrop.Source?
    let single: () -> Void

    func makeNSView(context: Context) -> Target { Target() }
    func updateNSView(_ view: Target, context: Context) {
        view.owner = context.environment.isEnabled ? self : nil
    }

    final class Target: NSView {
        var owner: MatrixRowInput?
        private var start: CGPoint?
        private var source: AccountMatrixDrop.Source?
        private var tracking = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            tracking = false
            start = event.locationInWindow
            source = owner?.select(event.modifierFlags, event.clickCount == 2)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let owner, let source, let start, let window else { return }
            let point = event.locationInWindow
            if !tracking {
                guard max(abs(point.x - start.x), abs(point.y - start.y)) >= 5 else { return }
                tracking = true
                owner.drop.begin(source, in: window)
            }
            owner.drop.update(point)
        }

        override func mouseUp(with event: NSEvent) {
            defer { tracking = false; source = nil; start = nil }
            guard let owner else { return }
            if tracking {
                owner.drop.release(at: event.locationInWindow, model: owner.model)
            } else if source != nil && event.modifierFlags.intersection([.command, .shift]).isEmpty {
                owner.single()
            }
        }
    }
}
