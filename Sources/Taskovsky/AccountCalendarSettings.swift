import SwiftUI
import TaskovskySync

extension AccountAlternateCalendar {
    func label(_ ru: Bool) -> String {
        switch self {
        case .none: ru ? "Нет" : "None"
        case .lunar: ru ? "Китайский лунный" : "Chinese Lunar"
        case .hebcal: ru ? "Иврит" : "Hebrew"
        case .hijri: ru ? "Исламский (Гражданский)" : "Hijri (Civil)"
        case .kuwaiti: ru ? "Исламский (Кувейтский)" : "Hijri (Kuwaiti)"
        case .saudi: ru ? "Исламский (Саудовский)" : "Hijri (Saudi)"
        case .korean: ru ? "Корейский лунный" : "Korean Lunar"
        case .shaka: ru ? "Индийский" : "Indian"
        case .persian: ru ? "Персидский календарь" : "Persian Calendar"
        case .vietnam: ru ? "Вьетнамский лунный" : "Vietnamese Lunar"
        }
    }
}

struct AccountCalendarSettings: View {
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var calendars: [AccountAlternateCalendar] {
        [.none] + AccountAlternateCalendar.allCases.dropFirst().sorted {
            $0.label(ru).compare($1.label(ru), options: .caseInsensitive, locale: locale) == .orderedAscending
        }
    }

    var body: some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let names = calendar.standaloneWeekdaySymbols
        let days = (1...7).filter { workspace.supportsAllWeekStarts || $0 <= 2 || $0 == workspace.firstWeekday }
        return Section(ru ? "Календарь" : "Calendar") {
            Picker(ru ? "Первый день недели" : "Start week on", selection: Binding(
                get: { workspace.firstWeekday },
                set: { model.setCalendarPreference(.startWeek($0), in: workspace) }
            )) {
                ForEach(days, id: \.self) { day in
                    Text(names[day - 1].capitalized(with: locale)).tag(day)
                        .disabled(day > 2 && !workspace.supportsAllWeekStarts)
                }
            }.disabled(!model.canChangeLists).accessibilityIdentifier("weekStart")
            VStack(alignment: .leading, spacing: 5) {
                let name = ru ? "Дополнительный календарь" : "Additional calendar"
                Text(name).accessibilityHidden(true)
                Picker(name, selection: Binding(
                    get: { workspace.additionalCalendar },
                    set: { model.setCalendarPreference(.additional($0), in: workspace) }
                )) {
                    ForEach(calendars, id: \.self) { calendar in Text(calendar.label(ru)).tag(calendar) }
                }.labelsHidden().disabled(!workspace.supportsAlternateCalendar || !model.canChangeLists)
                    .accessibilityIdentifier("alternateCalendar")
            }
            Toggle(ru ? "Показывать номера недель" : "Show week numbers", isOn: Binding(
                get: { model.navigation?.showWeekNumbers == true },
                set: { model.setWeekNumbers($0, session: workspace.session) }
            )).accessibilityIdentifier("showWeekNumbers")
        }
    }
}
