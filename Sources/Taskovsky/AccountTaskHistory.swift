import SwiftUI
import TaskovskySync

extension ClosedTaskView {
    func title(russian: Bool) -> String {
        switch self {
        case .completed: russian ? "Выполненные" : "Completed"
        case .trash: russian ? "Корзина" : "Trash"
        case .abandoned: russian ? "Отменённые" : "Abandoned"
        }
    }

    var symbol: String {
        switch self {
        case .completed: "checkmark.circle"
        case .abandoned: "xmark.circle"
        case .trash: "trash"
        }
    }

    var identifier: String {
        switch self {
        case .completed: "CompletedAction"
        case .abandoned: "AbandonedAction"
        case .trash: "TrashViewAction"
        }
    }
}

struct CompletionHeading: View {
    let section: PersonalTaskHistory.Section
    let folded: Bool
    let toggle: () -> Void
    @Environment(\.locale) private var locale

    static func label(_ day: AccountDay?, today: AccountDay, russian: Bool) -> String {
        guard let day else { return russian ? "Дата выполнения неизвестна" : "Unknown completion date" }
        let parts = day.components
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let date = calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day)) else {
            return day.value
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: russian ? "ru_RU" : "en_US")
        formatter.timeZone = calendar.timeZone
        formatter.calendar = calendar
        if parts.year == today.components.year { formatter.dateFormat = russian ? "d MMM, EEE" : "MMM d, EEE" }
        else { formatter.dateStyle = .full }
        return formatter.string(from: date)
    }

    var body: some View {
        let label = Self.label(section.day, today: AccountClock(zone: .current).local(Date()).day,
                               russian: locale.language.languageCode?.identifier == "ru")
        Button(action: toggle) {
            HStack(spacing: 8) {
                Image(systemName: folded ? "chevron.right" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold)).frame(width: 12)
                Text(label).fontWeight(.medium).lineLimit(1)
                Text(String(section.rows.count)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(String(section.rows.count))
        .accessibilityIdentifier("fold-section-" + section.id)
        .focusable(true, interactions: .edit)
        .onKeyPress(keys: [.space, .return]) { _ in toggle(); return .handled }
    }
}
