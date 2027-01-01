import AppKit
import SwiftUI
import TaskovskySync

/// The selected IDs belong to one quadrant, even if a task matches two.
/// Keep the range anchor stable while the keyboard lead moves back and forth.
struct MatrixRowSelection {
    struct Pick: Hashable {
        let level: Int
        let key: RecordKey
    }

    private(set) var lead: Pick?
    private var anchor: Pick?
    private(set) var keys: Set<RecordKey> = []

    func contains(_ pick: Pick) -> Bool {
        lead?.level == pick.level && keys.contains(pick.key)
    }

    mutating func single(_ pick: Pick) {
        lead = pick
        anchor = pick
        keys = [pick.key]
    }

    mutating func retain(_ rows: [PersonalMatrix.Row], level: Int) {
        guard lead?.level == level else { return }
        keys.formIntersection(rows.map(\.id))
        if let lead, !keys.contains(lead.key) {
            self.lead = rows.first(where: { keys.contains($0.id) }).map { Pick(level: level, key: $0.id) }
        }
        if let anchor, !keys.contains(anchor.key) { self.anchor = lead }
    }

    mutating func extend(to pick: Pick, rows: [PersonalMatrix.Row]) {
        guard let anchor, anchor.level == pick.level,
              let a = rows.firstIndex(where: { $0.id == anchor.key }),
              let b = rows.firstIndex(where: { $0.id == pick.key }) else {
            single(pick)
            return
        }
        keys = Set(rows[min(a,b)...max(a,b)].map(\.id))
        lead = pick
    }

    mutating func press(_ pick: Pick, in rows: [PersonalMatrix.Row], modifiers: NSEvent.ModifierFlags, open: Bool) {
        if open || pick.level != lead?.level { single(pick) }
        else if modifiers.contains(.shift) { extend(to: pick, rows: rows) }
        else if modifiers.contains(.command) {
            if !keys.insert(pick.key).inserted {
                keys.remove(pick.key)
                retain(rows, level: pick.level)
            } else { lead = pick }
            anchor = lead
        } else if !contains(pick) {
            single(pick)
        }
        // Plain mouse-down on an existing member keeps the batch for drag.
        // Only a mouse-up without dragging reduces the selection to one.
    }
}

/// One drag in one account window. Measure live, clipped row rectangles in
/// window coordinates so an offscreen row cannot intercept a drop.
@MainActor @Observable
final class AccountMatrixDrop: AccountDragScroller {
    struct Source {
        let matrix: PersonalMatrix
        let keys: Set<RecordKey>
        let level: Int
        var header = false
    }
    @ObservationIgnored let sites = NSHashTable<MatrixDropSite.Area>.weakObjects()
    @ObservationIgnored private(set) weak var window: NSWindow?
    @ObservationIgnored weak var scroll: NSScrollView?
    @ObservationIgnored private var location = CGPoint.zero
    @ObservationIgnored private var placement: PersonalMatrixRules.Placement?
    var selection = MatrixRowSelection()
    private(set) var active: Source?
    private(set) var target: RecordKey?
    private(set) var available = false
    private(set) var destination: Int?
    private(set) var issue: PersonalMatrix.TransferIssue?
    @ObservationIgnored private var hit: RecordKey?
    private(set) var edge: CGSize = .zero

    func begin(_ source: Source, in window: NSWindow) {
        clearTarget()
        self.window = window
        active = source
    }

    func update(_ point: CGPoint) {
        location = point
        edge = .zero
        guard let source = active, let window else { return }
        let visible = sites.allObjects.filter { $0.window === window && !$0.isHiddenOrHasHiddenAncestor }
        guard let panel = visible.first(where: { $0.key == nil && $0.contains(point) }) else {
            clearTarget()
            return
        }
        if source.header {
            destination = panel.level
            available = panel.level != source.level
            return
        }
        let areas = visible.filter { $0.level == panel.level }
        scroll = areas.lazy.compactMap(\.enclosingScrollView).first
        if let clip = scroll?.contentView {
            let bounds = clip.convert(clip.bounds, to: nil)
            if bounds.contains(point) {
                if point.y > bounds.maxY - 20 { edge.height = -14 }
                else if point.y < bounds.minY + 20 { edge.height = 14 }
            }
        }
        let row = areas.first(where: { $0.key != nil && $0.contains(point) })?.key
        guard destination != panel.level || hit != row else { return }
        destination = panel.level
        hit = row
        issue = nil
        placement = nil
        if source.level == panel.level {
            placement = source.matrix.placement(level: panel.level, moving: source.keys, before: row)
        } else {
            do {
                placement = try source.matrix.transfer(from: source.level, to: panel.level, moving: source.keys, before: row)
            } catch { issue = error as? PersonalMatrix.TransferIssue ?? .unavailable }
        }
        available = placement != nil
        // An unranked cross-quadrant move updates fields without inserting
        // at a particular row. Keep the card outline but omit the line.
        target = row.flatMap { source.keys.contains($0) || placement?.showsInsertion == false ? nil : $0 }
    }

    func tick() {
        guard active != nil, edge != .zero else { return }
        advance(by: edge)
        update(location)
    }

    func release(at point: CGPoint, model: MacAccount) {
        update(point)
        guard let active else { return }
        // Keep a failed drop's reason readable after mouse-up. A new
        // interaction or Escape dismisses it. No proposal survives release.
        let rejection = issue
        defer {
            cancel()
            issue = rejection
        }
        if active.header {
            guard available, let destination else { return }
            model.changeMatrix(.swap(active.level, destination), rules: active.matrix.rules)
            return
        }
        guard let placement, let navigation = model.navigation,
              placement.acceptsDrop(now: model.localNow(), clock: AccountClock(zone: model.lists?.smart?.zone ?? .current),
                                    folded: navigation.folded) else { return }
        model.changeMatrix(.move(placement), rules: active.matrix.rules)
    }

    func cancel() {
        active = nil
        clearTarget()
        window = nil
    }

    private func clearTarget() {
        destination = nil
        issue = nil
        hit = nil
        target = nil
        placement = nil
        available = false
        edge = .zero
        scroll = nil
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

struct MatrixDragInput: NSViewRepresentable {
    let drop: AccountMatrixDrop
    let model: MacAccount
    let select: (NSEvent.ModifierFlags, Bool) -> AccountMatrixDrop.Source?
    let single: () -> Void
    var header: Int? = nil

    func makeNSView(context: Context) -> Target { Target() }
    func updateNSView(_ view: Target, context: Context) {
        let previous = view.owner?.header
        view.owner = context.environment.isEnabled ? self : nil
        if previous != view.owner?.header { view.window?.invalidateCursorRects(for: view) }
    }

    final class Target: NSView {
        var owner: MatrixDragInput?
        private var start: CGPoint?
        private var source: AccountMatrixDrop.Source?
        private var tracking = false

        override func resetCursorRects() {
            if owner?.header != nil { addCursorRect(bounds, cursor: .openHand) }
        }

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
