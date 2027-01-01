import SwiftUI
import TaskovskySync

struct AccountMatrixView: View {
    @ObservedObject var model: MacAccount
    let matrix: PersonalMatrix
    let navigation: AccountNavigation
    let workspace: AccountWorkspace
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var scheme
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    private struct Pick: Hashable {
        let level: Int
        let key: RecordKey
    }
    @State private var selection: Pick?
    @FocusState private var focused: Int?

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(ru ? "Матрица Эйзенхауэра" : "Eisenhower Matrix")
                    .font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                Menu {
                    Button(matrix.rules.showCompleted ? (ru ? "Скрыть выполненные" : "Hide Completed")
                            : (ru ? "Показать выполненные" : "Show Completed")) {
                        model.changeMatrix(.toggleCompleted, rules: matrix.rules)
                    }
                    .accessibilityIdentifier("MatrixShowCompleted")
                    if workspace.state.schema < 3 {
                        Divider()
                        Button(ru ? "Простые правила" : "Simple rules") { model.changeMatrix(.simple, rules: matrix.rules) }
                            .accessibilityIdentifier("MatrixSimple")
                        Button(ru ? "Сложные правила" : "Complex rules") { model.changeMatrix(.complex, rules: matrix.rules) }
                            .accessibilityIdentifier("MatrixComplex")
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(ru ? "Меню матрицы" : "Matrix menu")
                .accessibilityIdentifier("MatrixMenu")
                .disabled(!model.canChangeMatrix || !matrix.rules.canEdit(in: workspace))
            }
            if let error = model.matrixError {
                Text(verbatim: error).foregroundStyle(.red).accessibilityIdentifier("MatrixError")
            }
            ForEach(0..<2) { line in
                HStack(spacing: 10) {
                    ForEach(matrix.quadrants.dropFirst(line * 2).prefix(2)) { quadrant in
                        panel(quadrant)
                    }
                }
            }
        }
        .padding(14)
        .background(Color(nsColor: .windowBackgroundColor))
        .disabled(model.matrixTask != nil)
        .onChange(of: matrix.quadrants.map { $0.rows.map(\.id) }) { _, _ in
            if let selection, !matrix.quadrants.contains(where: { quadrant in
                quadrant.id == selection.level && quadrant.rows.contains { $0.id == selection.key }
            }) { self.selection = nil }
        }
    }

    private func panel(_ quadrant: PersonalMatrix.Quadrant) -> some View {
        let level = quadrant.id
        let tint: Color = scheme == .dark ? [.red, .orange, .blue, .green][level - 1] : [
            Color(red: 0.77, green: 0.18, blue: 0.19), Color(red: 0.63, green: 0.34, blue: 0.02),
            Color(red: 0.10, green: 0.36, blue: 0.73), Color(red: 0.09, green: 0.46, blue: 0.24)
        ][level - 1]
        let rows = quadrant.rows
        let title = title(quadrant)
        return VStack(spacing: 2) {
            HStack(spacing: 6) {
                Text(verbatim: title).font(.headline).foregroundStyle(tint).lineLimit(2)
                Text(String(rows.count)).font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }.padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 4)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            if quadrant.showSections && (index == 0 || rows[index - 1].section != row.section) {
                                Text(verbatim: caption(row.section)).font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary).lineLimit(1)
                                    .padding(.leading, 8).padding(.top, 8).padding(.bottom, 2)
                            }
                            task(row, level: level).id(row.id)
                        }
                    }.padding(.horizontal, 5).padding(.bottom, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    if rows.isEmpty { Text(ru ? "Нет задач" : "No tasks").foregroundStyle(.secondary) }
                }
                .focusable().focused($focused, equals: level).focusEffectDisabled()
                .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .return]) { key in
                    guard key.modifiers.isDisjoint(with: [.command, .control, .shift, .option]), !rows.isEmpty else { return .ignored }
                    let index = rows.firstIndex { Pick(level: level, key: $0.id) == selection }
                    if key.key == .upArrow || key.key == .downArrow {
                        let target = index.map { $0 + (key.key == .downArrow ? 1 : -1) } ?? 0
                        let row = rows[min(rows.count - 1, max(0, target))]
                        selection = Pick(level: level, key: row.id)
                        reader.scrollTo(row.id)
                    } else if let index {
                        let row = rows[index]
                        // Key handlers run during SwiftUI's update pass.
                        let open = key.key == .return, fold = key.key == .leftArrow
                        Task { @MainActor in
                            guard model.workspace?.session == workspace.session,
                                  model.workspace?.state.generation == workspace.state.generation,
                                  model.navigation?.inMatrix == true else { return }
                            if open { model.selection = row.id }
                            else { model.foldMatrixTask(row.id, in: level, folded: fold) }
                        }
                    } else { return .ignored }
                    return .handled
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(focused == level ? Color.accentColor : .secondary.opacity(0.16)) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title).accessibilityIdentifier("quadrant-tasks-\(level)")
    }

    private func task(_ row: PersonalMatrix.Row, level: Int) -> some View {
        let pick = Pick(level: level, key: row.id)
        let selected = selection == pick
        return HStack(spacing: 6) {
            if row.hasChildren {
                let folded = navigation.folded.contains(row.id.id)
                Button { model.foldMatrixTask(row.id, in: level, folded: !folded) } label: {
                    Image(systemName: folded ? "chevron.right" : "chevron.down").frame(width: 12)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(folded ? (ru ? "Развернуть" : "Expand") : (ru ? "Свернуть" : "Collapse"))
            }
            HStack(spacing: 5) {
                if row.record.isNote { Image(systemName: "note.text").foregroundStyle(.secondary) }
                Text(verbatim: row.record.title ?? "").strikethrough(row.record.isCompleted).lineLimit(2)
                Spacer(minLength: 0)
                if !row.inbox {
                    ViewThatFits(in: .horizontal) {
                        Text(verbatim: row.projectName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Color.clear.frame(width: 0, height: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 29, alignment: .leading)
            .overlay {
                MatrixRowInput { open in
                    focused = level
                    selection = pick
                    if open { model.selection = row.id }
                }.accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            .accessibilityAction { model.selection = row.id }
            .accessibilityIdentifier("matrix-task-\(row.id.id)")
        }
        .padding(.leading, CGFloat(min(row.depth, 5)) * 12 + 8).padding(.trailing, 8)
        .background(selected ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 6))
    }

    private func title(_ quadrant: PersonalMatrix.Quadrant) -> String {
        let titles = ru ? ["Срочно и важно", "Не срочно, но важно", "Срочно, но не важно", "Не срочно и не важно"]
            : ["Urgent & Important", "Not Urgent & Important", "Urgent & Unimportant", "Not Urgent & Unimportant"]
        let name = quadrant.name.isEmpty ? titles[quadrant.id - 1] : quadrant.name
        return quadrant.emoji.isEmpty ? name : "\(quadrant.emoji) \(name)"
    }

    private func caption(_ section: PersonalMatrix.Section) -> String {
        switch section {
        case .pinned: return ru ? "Закреплено" : "Pinned"
        case .open: return ru ? "Не закреплено" : "Unpinned"
        case .closed: return ru ? "Завершено и не будет выполнено" : "Completed & Won't Do"
        case .undated: return ru ? "Нет даты" : "No Date"
        case .overdue: return ru ? "Просрочено" : "Overdue"
        case .today: return ru ? "Сегодня" : "Today"
        case .tomorrow: return ru ? "Завтра" : "Tomorrow"
        case .week: return ru ? "Следующие 7 дней" : "Next 7 Days"
        case .later: return ru ? "Позже" : "Later"
        case .notes: return ru ? "Заметка" : "Note"
        case .untagged: return ru ? "Без тегов" : "No Tags"
        case let .priority(value):
            switch value {
            case 5: return ru ? "Высокая" : "High"
            case 3: return ru ? "Средняя" : "Medium"
            case 1: return ru ? "Низкая" : "Low"
            default: return ru ? "Обычная" : "None"
            }
        case let .project(id, name): return id == workspace.inbox ? (ru ? "Входящие" : "Inbox") : name
        case let .tag(_, name): return name
        }
    }
}

// The first click must select synchronously. Waiting for the double-click
// interval can send the next keystroke to a different task.
private struct MatrixRowInput: NSViewRepresentable {
    let select: (Bool) -> Void

    func makeNSView(context: Context) -> Target { Target() }
    func updateNSView(_ view: Target, context: Context) {
        view.select = context.environment.isEnabled ? select : nil
    }

    final class Target: NSView {
        var select: ((Bool) -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { select?(event.clickCount == 2) }
    }
}
