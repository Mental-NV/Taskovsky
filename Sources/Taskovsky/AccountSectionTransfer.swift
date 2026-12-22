import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountSectionTransfer: Identifiable {
    let id = UUID()
    let draft: PersonalSectionTransfer
    var search = ""
    var options: [AccountRecord] { draft.matches(search) }
    init(_ draft: PersonalSectionTransfer) { self.draft = draft }
}

struct SectionTransferCommand: View {
    @ObservedObject var model: MacAccount
    let key: RecordKey
    let fromList: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        if let owner = model.workspace, owner.supportsSectionTransfers {
            Button(locale.language.languageCode?.identifier == "ru" ? "Переместить в" : "Move to") {
                model.chooseSectionDestination(key, fromList: fromList)
            }
            .accessibilityIdentifier("SectionMoveTo")
            .disabled(model.lists?.entries.contains { $0.id != model.navigation?.project && !$0.archived } != true)
        }
    }
}

struct SectionTransferPresentation: ViewModifier {
    @ObservedObject var model: MacAccount
    let id: String
    let fromList: Bool

    private var prompt: AccountSectionTransfer? {
        guard let picker = model.sectionTransfer, picker.draft.column.key.id == id,
              picker.draft.fromList == fromList else { return nil }
        return picker
    }

    func body(content: Content) -> some View {
        content.popover(item: Binding(get: { prompt }, set: { showing in
            if showing == nil, let picker = prompt { model.closeSectionTransfer(picker) }
        })) { picker in
            AccountSectionDestination(model: model, picker: picker)
                .onDisappear { model.closeSectionTransfer(picker) }
        }
    }
}

struct AccountSectionDestination: View {
    @ObservedObject var model: MacAccount
    let picker: AccountSectionTransfer
    @Environment(\.locale) private var locale
    private enum Focus: Hashable { case search, choice(RecordKey) }
    @FocusState private var focus: Focus?

    private func select(_ row: AccountRecord) { model.transferSection(picker, to: row.key) }

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let draft = picker.draft
        let matches = picker.options
        let current = (ru ? "Текущий список · " : "Current list · ") + draft.name(draft.source)
        let displayed = draft.displayed(picker.search)
        let visible = displayed.count
        VStack(alignment: .leading, spacing: 5) {
            AccountQueryField(text: picker.search, hint: ru ? "Найти списки" : "Search lists", tabMoves: false,
                change: { picker.search = $0 },
                move: { step in if step > 0, let row = picker.options.first { focus = .choice(row.key) } },
                cancel: { model.closeSectionTransfer(picker) },
                enter: { if picker.options.count == 1, let row = picker.options.first { select(row) } },
                tabTraverses: true)
                .focused($focus, equals: .search).accessibilityIdentifier("SectionFindProject")
                .padding(.horizontal, 7).frame(height: 30)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
            if draft.fromList {
                Text(current).foregroundStyle(.secondary).lineLimit(1).help(current)
                    .padding(.horizontal, 7).accessibilityIdentifier("SectionTransferSource")
            }
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if matches.isEmpty {
                            Text(ru ? "Списки не найдены" : "No matching lists")
                                .foregroundStyle(.secondary).frame(height: 32)
                                .accessibilityIdentifier("SectionTransferEmpty")
                        }
                        ForEach(displayed, id: \.key) { row in
                            if row.key == draft.source.key {
                                Label(draft.name(row), systemImage: "checkmark").lineLimit(1)
                                    .foregroundStyle(Color.accentColor).padding(.horizontal, 7).frame(height: 32)
                                    .accessibilityLabel(current).accessibilityIdentifier("SectionTransferSource")
                            } else {
                                Button { select(row) } label: {
                                    Label(draft.name(row), systemImage: row.isInbox ? "tray" : "list.bullet")
                                        .lineLimit(1).padding(.horizontal, 7)
                                        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .background(focus == .choice(row.key) ? Color.accentColor.opacity(0.15) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 5))
                                .focusable(true, interactions: .edit).focusEffectDisabled()
                                .focused($focus, equals: .choice(row.key))
                                .overlay {
                                    if focus == .choice(row.key) {
                                        RoundedRectangle(cornerRadius: 5).strokeBorder(Color.accentColor, lineWidth: 2)
                                            .allowsHitTesting(false)
                                    }
                                }
                                .onKeyPress(keys: [.upArrow, .downArrow, .return, .space]) { key in
                                    guard let index = matches.firstIndex(where: { $0.key == row.key }) else { return .ignored }
                                    switch key.key {
                                    case .upArrow: focus = index == 0 ? .search : .choice(matches[index - 1].key)
                                    case .downArrow: focus = .choice(matches[min(matches.count - 1, index + 1)].key)
                                    default: select(row)
                                    }
                                    return .handled
                                }
                                .help(draft.name(row)).accessibilityIdentifier("section-to-" + row.key.id)
                            }
                        }
                    }
                }
                .frame(height: CGFloat(min(286, max(1, visible) * 32)))
                .onChange(of: focus) { _, value in if case .choice(let key) = value { reader.scrollTo(key) } }
            }
        }
        .padding(9).frame(width: draft.fromList ? 236 : 202)
        .onExitCommand { model.closeSectionTransfer(picker) }
    }
}
