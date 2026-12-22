import SwiftUI
import TaskovskySync

extension PersonalSmartView {
    func title(russian: Bool) -> String {
        switch self {
        case .all: russian ? "Все" : "All"
        case .today: russian ? "Сегодня" : "Today"
        case .tomorrow: russian ? "Завтра" : "Tomorrow"
        case .week: russian ? "Следующие 7 дней" : "Next 7 Days"
        }
    }

    var symbol: String {
        switch self {
        case .all: "tray.full"
        case .today: "sun.max"
        case .tomorrow: "sunrise"
        case .week: "calendar"
        }
    }

    var identifier: String {
        switch self {
        case .all: "AllAction"
        case .today: "TodayAction"
        case .tomorrow: "TomorrowAction"
        case .week: "UpcomingAction"
        }
    }
}

struct AccountSmartSettings: View {
    @ObservedObject var model: MacAccount
    @Environment(\.locale) private var locale

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        Section(ru ? "Смарт-списки" : "Smart Lists") {
            ForEach(PersonalSmartView.allCases, id: \.self) { view in
                Toggle(view.title(russian: ru), isOn: Binding(
                    get: { model.smartSidebar.contains(view) },
                    set: { model.setSmartVisibility(view, show: $0) }
                )).accessibilityIdentifier("ShowSmart-" + view.rawValue)
            }
        }.disabled(!model.canChangeLists)
    }
}
