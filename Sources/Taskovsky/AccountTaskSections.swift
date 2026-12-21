import SwiftUI
import TaskovskySync

extension PersonalListOrder.Section {
    var localID: String {
        switch self {
        case .unassigned: "unassigned"
        case .pinned: "pinned"
        case .column(let id): "column-" + id
        case .priority(let level): "priority-" + String(level.rawValue)
        case .due(let day): "due-" + (day?.value ?? "none")
        }
    }

    func fieldTitle(_ ru: Bool) -> String? {
        switch self {
        case .priority(.none): ru ? "Без приоритета" : "No priority"
        case .priority(let level): level.detailLabel(ru)
        case .due(let day): day?.value ?? (ru ? "Без даты" : "No due date")
        default: nil
        }
    }
}

struct AccountTaskSection {
    let heading: PersonalListOrder.Heading
    let folded: Bool
    var rows: [PersonalLists.Row] { folded ? [] : heading.rows }
}

struct AccountSectionHeading: View {
    let section: AccountTaskSection
    let toggle: () -> Void
    @Environment(\.locale) private var locale

    private var title: String {
        let ru = locale.language.languageCode?.identifier == "ru"
        switch section.heading.id {
        case .pinned: return ru ? "Закреплённые" : "Pinned"
        case .unassigned: return ru ? "Без раздела" : "Unassigned"
        case .column: return section.heading.name
        case .priority, .due: return section.heading.id.fieldTitle(ru) ?? ""
        }
    }

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                Image(systemName: section.folded ? "chevron.right" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold)).frame(width: 14)
                Text(title).lineLimit(1).fontWeight(.semibold)
                Text(String(section.heading.rows.count)).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
            }
            .padding(.horizontal, 10).frame(height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(title)
        .focusable(true, interactions: .edit)
        .onKeyPress(keys: [.space, .return]) { _ in toggle(); return .handled }
        .accessibilityValue(section.folded ? "Collapsed" : "Expanded")
        .accessibilityIdentifier("fold-section-" + section.heading.id.localID)
    }
}

struct AccountListOrderMenu: View {
    let order: PersonalListOrder
    let choose: (PersonalListOrder.Choice) -> Void
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    var body: some View {
        Menu(ru ? "Группировать по" : "Group by") {
            if order.supportsSections {
                choice(ru ? "Разделы" : "Section", id: "ListGroupBy-section", marked: order.group == .section) {
                    choose(.group(.section))
                }
            }
            choice(ru ? "Дата" : "Date", id: "ListGroupBy-due", marked: order.group == .due) {
                choose(.group(.due))
            }
            choice(ru ? "Приоритет" : "Priority", id: "ListGroupBy-priority", marked: order.group == .priority) {
                choose(.group(.priority))
            }
            choice(ru ? "Нет" : "None", id: "ListGroupBy-none", marked: order.group == PersonalListOrder.Group.none) {
                choose(.group(.none))
            }
        }
        .accessibilityIdentifier("ListGroupBy")
        Menu(ru ? "Сортировать по" : "Sort by") {
            choice(ru ? "Вручную" : "Custom", id: "ListOrderBy-manual", marked: order.sort == .manual) {
                choose(.sort(.manual))
            }
            choice(ru ? "Название" : "Title", id: "ListOrderBy-title", marked: order.sort == .title) {
                choose(.sort(.title))
            }
        }
        .accessibilityIdentifier("ListOrderBy")
    }

    private func choice(_ name: String, id: String, marked: Bool, apply: @escaping () -> Void) -> some View {
        Button(action: apply) {
            if marked { Label(name, systemImage: "checkmark") }
            else { Text(name) }
        }.accessibilityIdentifier(id)
    }
}
