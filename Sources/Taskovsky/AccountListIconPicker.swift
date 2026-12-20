import AppKit
import SwiftUI
import TaskovskySync

struct AccountListIconPicker: View {
    private typealias Icon = ListIconCatalog.Icon
    let catalog: ListIconCatalog
    let recent: [String]
    let selected: String
    let apply: (String?, Bool) -> Void
    var maxHeight: Double = 363
    @State var query = ""
    @State private var collapsed = Set<String>()
    @State private var category: String?
    @State private var topRow: String?
    @State private var hovered: Icon?
    @State private var source = CGRect.zero
    @FocusState private var searching: Bool
    @State private var requestTone: String?

    private struct Section: Identifiable {
        let id: String
        let icons: [Icon]
    }

    private static let categories = [
        "RecentUse": ("Frequently Used", "clock"),
        "PeopleAndBody": ("People & Body", "face.smiling"),
        "AnimalsAndNature": ("Animals & Nature", "pawprint"),
        "FoodAndDrink": ("Food & Drink", "fork.knife"),
        "Activities": ("Activities", "soccerball"),
        "TravelAndPlaces": ("Travel & Places", "car"),
        "Objects": ("Objects", "lightbulb"),
        "Symbols": ("Symbols", "heart"),
        "Flags": ("Flags", "flag")
    ]

    private var sections: [Section] {
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let hits = catalog.search(query)
            return hits.isEmpty ? [] : [Section(id: "Search", icons: hits)]
        }
        let history = catalog.recent(recent)
        let groups = catalog.groups.map { Section(id: $0.id, icons: $0.icons) }
        return history.isEmpty ? groups : [Section(id: "RecentUse", icons: history)] + groups
    }

    var body: some View {
        let results = sections
        let browsing = results.first?.id != "Search" && !results.isEmpty
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $query)
                    .focused($searching).textFieldStyle(.plain)
                    .accessibilityIdentifier("IconSearch")
                    .onSubmit {
                        if !browsing, let first = results.first?.icons.first { apply(first.glyph, true) }
                    }
                    .onKeyPress { press in
                        guard press.key == KeyEquivalent("\u{F70D}"), press.modifiers.contains(.shift),
                              let first = results.first?.icons.first,
                              let tone = first.tones?.first else { return .ignored }
                        source = CGRect(x: 12, y: 0, width: 32, height: 32)
                        hovered = first
                        searching = false
                        requestTone = tone
                        return .handled
                    }
                if !query.isEmpty {
                    Button { query = ""; searching = true } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 16).padding(.vertical, 8)
            if browsing { categories(results) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows(results)) { row in
                        VStack(spacing: 0) {
                            if row.icons.isEmpty {
                                header(row.id)
                            } else {
                                HStack(spacing: 0) {
                                    ForEach(row.icons) { icon in cell(icon) }
                                }
                            }
                        }
                        .id(row.id)
                    }
                }.scrollTargetLayout().frame(width: 288)
            }
            .scrollPosition(id: $topRow, anchor: .top)
            .frame(height: min(275, maxHeight - (browsing ? 88 : 48)))
            .overlay {
                if results.isEmpty { ContentUnavailableView("No result", systemImage: "magnifyingglass") }
            }
            .overlay(alignment: .topLeading) {
                if let tones = hovered?.tones { toneChoices(tones) }
            }
            .coordinateSpace(name: "ListIconResults")
        }
        .frame(width: 310)
        .defaultFocus($searching, true)
        .task {
            await Task.yield()
            searching = true
        }
        .onChange(of: query) { _, value in
            var limited = ""
            for character in value {
                if limited.utf16.count + String(character).utf16.count > 20 { break }
                limited.append(character)
            }
            if value != limited { query = limited }
            category = nil
            requestTone = nil
            hovered = nil
            topRow = browsing ? results.first?.id : "Search-0"
        }
        .onExitCommand {
            if hovered != nil { closeTones() }
            else { apply(nil, true) }
        }
    }

    // Each header must be a direct child with a stable ID. A nested
    // lazy stack cannot find an offscreen category until it has rendered.
    private func rows(_ sections: [Section]) -> [Section] {
        var visible: [Section] = []
        for section in sections {
            if section.id != "Search" { visible.append(Section(id: section.id, icons: [])) }
            guard !collapsed.contains(section.id) else { continue }
            for start in stride(from: 0, to: section.icons.count, by: 9) {
                let icons = Array(section.icons[start..<min(start + 9, section.icons.count)])
                visible.append(Section(id: section.id + "-" + String(start), icons: icons))
            }
        }
        return visible
    }

    private func header(_ id: String) -> some View {
        Button {
            if !collapsed.insert(id).inserted { collapsed.remove(id) }
            requestTone = nil
            hovered = nil
            category = id
            topRow = id
        } label: {
            HStack {
                Text(Self.categories[id]?.0 ?? id)
                Spacer()
                Image(systemName: collapsed.contains(id) ? "chevron.right" : "chevron.down")
            }.frame(height: 30).contentShape(Rectangle())
        }
        .buttonStyle(.plain).font(.callout.weight(.medium)).foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .accessibilityIdentifier("IconGroup-" + id)
    }

    private func categories(_ groups: [Section]) -> some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(groups) { group in
                        let (name, symbol) = Self.categories[group.id] ?? (group.id, "circle")
                        Button {
                            collapsed.remove(group.id)
                            category = group.id
                            requestTone = nil
                            hovered = nil
                            topRow = group.id
                        } label: {
                            Image(systemName: symbol).frame(width: 24, height: 26).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .focusable(true, interactions: .edit)
                        .foregroundStyle(category == group.id ? Color.accentColor : Color.secondary)
                        .accessibilityAddTraits(category == group.id ? .isSelected : [])
                        .accessibilityIdentifier("IconCategory-" + group.id)
                        .accessibilityLabel(name).help(name)
                    }
                }
            }
            .frame(width: 168)
            Divider().frame(height: 15)
            Button("Random") { apply(catalog.random()?.glyph, false) }
                .accessibilityIdentifier("IconRandom")
                .focusable(true, interactions: .edit)
            Button("Reset") { apply("", true) }.disabled(selected.isEmpty)
                .accessibilityIdentifier("IconReset")
                .focusable(true, interactions: .edit)
        }
        .buttonStyle(.borderless).font(.callout).padding(.horizontal, 12).frame(height: 36)
        .padding(.bottom, 4)
    }

    private func closeTones() {
        requestTone = nil
        hovered = nil
        searching = true
    }

    private func toneChoices(_ tones: [String]) -> some View {
        let width = CGFloat(tones.count * 30 + 8)
        return HStack(spacing: 0) {
            ForEach(tones, id: \.self) { glyph in
                ToneButton(glyph: glyph, focus: requestTone == glyph, choose: { apply(glyph, true) },
                           cancel: closeTones) { delta in
                    guard let index = tones.firstIndex(of: glyph) else { return }
                    requestTone = tones[(index + delta + tones.count) % tones.count]
                }.frame(width: 30, height: 28)
            }
        }
        .padding(4).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
        .offset(x: max(4, min(306 - width, source.midX - width / 2)),
                y: source.minY < 36 ? source.maxY : source.minY - 36)
    }

    private func cell(_ icon: Icon) -> some View {
        GeometryReader { proxy in
            Button { apply(icon.glyph, true) } label: {
                Text(icon.glyph).font(.system(size: 16)).frame(width: 32, height: 32)
                    .background(selected == icon.glyph ? Color.accentColor.opacity(0.22) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(icon.label)
            .accessibilityIdentifier("Emoji-" + icon.glyph)
            .accessibilityLabel(icon.label)
            .onHover { inside in
                guard inside, requestTone == nil else { return }
                if icon.tones != nil { source = proxy.frame(in: .named("ListIconResults")) }
                if hovered?.glyph != icon.glyph { hovered = icon.tones == nil ? nil : icon }
            }
            .contextMenu {
                if let tones = icon.tones {
                    ForEach(tones, id: \.self) { glyph in Button(glyph) { apply(glyph, true) } }
                }
            }
        }
        .frame(width: 32, height: 32)
    }
}

/// Make the actual tone button the first responder. Otherwise AppKit can
/// send the arrow keys to the search field's editor behind the palette.
private struct ToneButton: NSViewRepresentable {
    let glyph: String
    let focus: Bool
    let choose: () -> Void
    let cancel: () -> Void
    let move: (Int) -> Void

    final class Choice: NSButton {
        var owner: ToneButton?
        override var acceptsFirstResponder: Bool { true }
        @objc func pick() { owner?.choose() }
        override func keyDown(with event: NSEvent) {
            switch event.keyCode {
            case 123: owner?.move(-1)
            case 124: owner?.move(1)
            case 36, 76, 49: pick()
            case 53: owner?.cancel()
            default: super.keyDown(with: event)
            }
        }
    }

    func makeNSView(context: Context) -> Choice {
        let button = Choice()
        button.font = .systemFont(ofSize: 16)
        button.isBordered = false
        button.target = button
        button.action = #selector(Choice.pick)
        return button
    }

    func updateNSView(_ button: Choice, context: Context) {
        let newlyFocused = focus && button.owner?.focus != true
        button.owner = self
        button.title = glyph
        button.setAccessibilityIdentifier("Skin-" + glyph)
        if newlyFocused {
            DispatchQueue.main.async { [weak button] in
                guard let button, button.owner?.focus == true else { return }
                button.window?.makeFirstResponder(button)
            }
        }
    }
}
