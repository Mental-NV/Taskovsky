import SwiftUI
import TaskovskySync

private typealias Term = AdvancedFilter.Expression

extension FilterLabels {
    func logic(_ op: AdvancedFilter.Logic?) -> String {
        switch op {
        case .all: ru ? "И" : "AND"
        case .any: ru ? "ИЛИ" : "OR"
        case nil: ru ? "Условие" : "Logic"
        }
    }

    func describe(_ term: AdvancedFilter.Expression) -> String {
        switch term {
        case .keyword(let text): "“" + text + "”"
        case .choice(let item): label(item)
        case .not(let inner): (ru ? "НЕ " : "NOT ") + describe(inner)
        case .group(let op, let terms): "(" + terms.map(describe).joined(separator: " " + logic(op) + " ") + ")"
        }
    }
}

struct AdvancedFilterFields: View {
    @Binding var filter: AdvancedFilter
    @Binding var card: Int?
    let options: FilterChoices
    let team: Bool
    let firstWeekday: Int
    let ru: Bool
    @FocusState private var focused: Int?
    private var labels: FilterLabels { FilterLabels(options: options, ru: ru) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(filter.cards.indices, id: \.self) { index in
                if index > 0 { logic(before: index) }
                if filter.cards.indices.contains(index) { trigger(index, term: filter.cards[index]) }
            }
            if filter.cards.count < 3 {
                Button { filter.add(); focused = filter.cards.count - 1 } label: {
                    Label(ru ? "Больше фильтров" : "More Filters", systemImage: "plus")
                }.buttonStyle(.link).accessibilityIdentifier("MoreFilters").padding(.top, 6)
            }
        }.padding(4)
            .onChange(of: card) { old, new in
                if let old, new == nil { focused = min(old, filter.cards.count - 1) }
            }
    }

    private func trigger(_ index: Int, term: Term?) -> some View {
        let title = term.map(labels.describe) ?? (ru ? "Фильтр" : "Filter")
        func show() { card = index }
        return Button(action: show) {
            HStack {
                Text(verbatim: title).foregroundStyle(term == nil ? Color.secondary : Color.primary).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary)
            }.padding(.horizontal, 10).frame(height: 35)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).focusable(true, interactions: .edit).focused($focused, equals: index)
            .onKeyPress(keys: [.return, .space]) { _ in show(); return .handled }
            .help(title).accessibilityIdentifier("FilterCard-\(index)")
            .popover(isPresented: Binding(get: { card == index }, set: { if !$0 && card == index { card = nil } })) {
                FilterCardPicker(root: term, labels: labels, team: team, firstWeekday: firstWeekday, cancel: { card = nil }) { path, replacement in
                    card = nil
                    filter.replace(index, path: path, with: replacement)
                }
            }
    }

    @ViewBuilder private func logic(before index: Int) -> some View {
        if filter.operators.indices.contains(index - 1) {
            let op = filter.operators[index - 1]
            Menu(labels.logic(op)) {
                Button(labels.logic(.all)) { filter.connect(.all, before: index) }.accessibilityIdentifier("FilterLogic-all")
                Button(labels.logic(.any)) { filter.connect(.any, before: index) }.accessibilityIdentifier("FilterLogic-any")
                if op != nil {
                    Button(ru ? "Очистить" : "Clear") { filter.connect(nil, before: index) }.accessibilityIdentifier("FilterLogic-clear")
                }
            }.fixedSize().accessibilityIdentifier("FilterLogic-\(index)")
        }
    }
}

struct FilterCardPicker: View {
    let root: AdvancedFilter.Expression?
    let labels: FilterLabels
    let team: Bool
    let firstWeekday: Int
    let cancel: () -> Void
    let replace: ([Int], AdvancedFilter.Expression?) -> Void
    @State private var path = [Int]()
    @State private var category: PersonalFilterRule.Field?
    @State private var words = ""
    @FocusState private var keywordFocused: Bool
    @FocusState private var focus: String?
    private var ru: Bool { labels.ru }
    private var term: Term? {
        path.reduce(root) { parent, index in
            guard let children = parent?.children, children.indices.contains(index) else { return nil }
            return children[index]
        }
    }

    var body: some View {
        if let category {
            if category == .keyword { keyword }
            else {
                let selected = term?.included.selection.filter { $0.field == category } ?? []
                NormalFilterPicker(category: category, options: labels.options, firstWeekday: firstWeekday,
                                   draft: FilterSelectionDraft(selected), normal: false) { choices in
                    guard let choices else { cancel(); return }
                    commit(Term.combine(choices.map(Term.choice)))
                }
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if let term {
                        command(term.excluded ? (ru ? "Включить" : "Include") : (ru ? "Исключить" : "Exclude"),
                                id: "FilterCardNegate") { replace(path, term.toggled) }
                        command(ru ? "Удалить" : "Remove", id: "FilterCardRemove") { replace(path, nil) }
                        ForEach(Array(term.children.enumerated()), id: \.offset) { index, child in
                            command(labels.describe(child), id: "FilterChild-\(index)") { path.append(index) }
                        }
                        Divider()
                    }
                    ForEach(PersonalFilterRule.Field.allCases, id: \.self) { field in
                        if field != .assignee || team {
                            command(labels.title(field), id: "FilterField-" + field.rawValue) {
                                if case .keyword(let existing) = term?.included { words = existing }
                                category = field
                            }
                        }
                    }
                }.padding(10)
            }.frame(width: 270, height: min(382, 268 + CGFloat(term.map { 73 + 31 * $0.children.count } ?? 0)))
                .onExitCommand(perform: cancel)
                .onChange(of: path, initial: true) { _, _ in focus = term == nil ? "FilterField-lists" : "FilterCardNegate" }
        }
    }

    private func command(_ text: String, id: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(verbatim: text).lineLimit(1).padding(.horizontal, 8).frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 29).contentShape(Rectangle())
        }.buttonStyle(.plain).focusable(true, interactions: .edit).focused($focus, equals: id)
            .onKeyPress(keys: [.space, .return]) { _ in run(); return .handled }
            .help(text).accessibilityIdentifier(id)
    }

    private func commit(_ value: Term?) {
        replace(path, term?.excluded == true ? value.map(Term.not) : value)
    }

    private var keyword: some View {
        let trimmed = words.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 14) {
            TextField(labels.title(.keyword), text: Binding(get: { words }, set: { if $0.utf16.count <= 256 { words = $0 } }))
                .textFieldStyle(.roundedBorder).focused($keywordFocused).accessibilityIdentifier("CardKeyword")
                .onSubmit { if !trimmed.isEmpty { commit(.keyword(trimmed)) } }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("OK") { commit(.keyword(trimmed)) }.keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty).accessibilityIdentifier("FilterChoiceApply")
            }
        }.padding(14).frame(width: 300)
            // The category button relinquishes focus after this branch appears.
            .task { await Task.yield(); keywordFocused = true }
            .onExitCommand(perform: cancel)
    }
}
