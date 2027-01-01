import SwiftUI
import TaskovskySync

struct AccountCountdownSelection: Identifiable {
    let row: AccountRecord
    let item: AccountCountdown
    var id: String { row.calendarID }
}

/// Display options take effect immediately. Escape closes the sheet without
/// undoing changes already saved by the active Calendar account.
struct AccountCalendarVisibility: View {
    @Binding var showFuture: Bool
    @Binding var showCountdowns: Bool
    @Binding var activity: AccountCalendarActivity
    let close: () -> Void
    @Environment(\.locale) private var locale
    private enum Field: CaseIterable { case completed, future, countdowns, habits, focus, close }
    @FocusState private var focus: Field?

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        VStack(alignment: .leading, spacing: 14) {
            Text(ru ? "Отображение календаря" : "Calendar display options").font(.headline)
            Text(ru ? "Видимость" : "Visibility").font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Toggle(ru ? "Показывать выполненные" : "Show completed", isOn: $activity.completed)
                .focusable(true, interactions: .edit).focused($focus, equals: .completed)
                .onKeyPress(.space) { activity.completed.toggle(); return .handled }
                .accessibilityIdentifier("CalendarDisplayCompleted")
            Toggle(ru ? "Показывать будущие повторения" : "Show future occurrences", isOn: $showFuture)
                .focusable(true, interactions: .edit).focused($focus, equals: .future)
                .onKeyPress(.space) { showFuture.toggle(); return .handled }
                .accessibilityIdentifier("CalendarDisplayFuture")
            Toggle(ru ? "Показывать обратный отсчёт" : "Show countdowns", isOn: $showCountdowns)
                .focusable(true, interactions: .edit).focused($focus, equals: .countdowns)
                .onKeyPress(.space) { showCountdowns.toggle(); return .handled }
                .accessibilityIdentifier("CalendarDisplayCountdowns")
            Toggle(ru ? "Показывать привычки" : "Show habits", isOn: $activity.habits)
                .focusable(true, interactions: .edit).focused($focus, equals: .habits)
                .onKeyPress(.space) { activity.habits.toggle(); return .handled }
                .accessibilityIdentifier("CalendarDisplayHabits")
            Toggle(ru ? "Показывать фокус-сессии" : "Show focus records", isOn: $activity.focus)
                .focusable(true, interactions: .edit).focused($focus, equals: .focus)
                .onKeyPress(.space) { activity.focus.toggle(); return .handled }
                .accessibilityIdentifier("CalendarDisplayFocus")
            Divider()
            HStack {
                Spacer()
                Button(ru ? "Закрыть" : "Close", action: close)
                    .focusable(true, interactions: .edit).focused($focus, equals: .close)
                    .onKeyPress(keys: [.space, .return]) { _ in close(); return .handled }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CloseCalendarDisplay")
            }
        }
        .toggleStyle(.checkbox).padding(18).frame(width: 344)
        .onAppear { focus = .completed }
        .onKeyPress(keys: [.tab]) { event in
            let fields = Field.allCases
            let i = fields.firstIndex(of: focus ?? .completed) ?? 0
            focus = fields[(i + (event.modifiers.contains(.shift) ? fields.count - 1 : 1)) % fields.count]
            return .handled
        }
    }
}

struct AccountCountdownPanel: View {
    let item: AccountCountdown
    let size: CGSize
    let now: () -> Date
    let close: () -> Void
    @Environment(\.locale) private var locale
    @FocusState private var closing: Bool
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var kind: String {
        switch item.type {
        case "birthday": return ru ? "День рождения" : "Birthday"
        case "holiday": return ru ? "Праздник" : "Holiday"
        case "anniversary": return ru ? "Годовщина" : "Anniversary"
        default: return ru ? "Обратный отсчёт" : "Countdown"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(kind).font(.headline).foregroundStyle(.secondary)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(verbatim: item.name).font(.title2.weight(.semibold))
                        .accessibilityIdentifier("CountdownName")
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        let display = item.display(at: now())
                        VStack(alignment: .leading, spacing: 6) {
                            Text(Self.summary(display, ru: ru))
                                .font(.title.weight(.medium)).monospacedDigit().foregroundStyle(Color.accentColor)
                                .accessibilityIdentifier("CountdownRemaining")
                            Text(verbatim: target(display)).foregroundStyle(.secondary)
                                .accessibilityIdentifier("CountdownTarget")
                        }
                    }
                    if !item.remark.isEmpty {
                        Divider()
                        Text(verbatim: item.remark).textSelection(.enabled)
                            .accessibilityIdentifier("CountdownRemark")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            Divider()
            HStack {
                Spacer()
                Button(ru ? "Закрыть" : "Close", action: close)
                    .focusable(true, interactions: .edit).focused($closing).keyboardShortcut(.cancelAction)
                    .onKeyPress(keys: [.space, .return]) { _ in close(); return .handled }
                    .accessibilityIdentifier("CloseCountdownDetail")
            }
        }
        .padding(18)
        .frame(width: max(300, min(412, size.width - 30)), height: max(230, min(item.remark.isEmpty ? 244 : 338, size.height - 54)))
        .onAppear { closing = true }
    }

    private func target(_ display: AccountCountdown.Display) -> String {
        let day = display.target, p = day.components
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let month = calendar.monthSymbols[p.month - 1]
        let weekday = calendar.weekdaySymbols[day.weekday]
        var result = ru ? "\(p.day) \(month)" : "\(month) \(p.day)"
        if !item.ignoreYear {
            result = weekday + ", " + result + (ru ? " \(p.year) г." : ", \(p.year)")
        }
        if let age = display.age { result += (ru ? " · Возраст " : " · Age ") + String(age) }
        return result + " · " + item.timeZone
    }

    static func summary(_ state: AccountCountdown.Display, ru: Bool) -> String {
        if let time = state.remaining {
            if time == 0 { return ru ? "Сейчас" : "Now" }
            let n = Int(abs(time))
            let clock = String(format: "%d.%02d:%02d:%02d", n / 86400, n / 3600 % 24, n / 60 % 60, n % 60)
            return clock + (time < 0 ? (ru ? " прошло" : " elapsed") : (ru ? " осталось" : " remaining"))
        }
        let n = abs(state.days)
        if n == 0 { return ru ? "Сегодня" : "Today" }
        if ru {
            let unit = (11...14).contains(n % 100) ? "дней" :
                n % 10 == 1 ? "день" : (2...4).contains(n % 10) ? "дня" : "дней"
            return (state.days < 0 ? "Прошло " : "Осталось ") + "\(n) \(unit)"
        }
        return String(n) + (n == 1 ? " day" : " days") + (state.days < 0 ? " elapsed" : " remaining")
    }
}
