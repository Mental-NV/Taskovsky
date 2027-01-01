import SwiftUI
import TaskovskySync

/// The repeat sheet holds all choices until Apply. Its date grid is independent
/// of the outer start-date picker, including the month currently being browsed.
struct AccountPatternPicker: View {
    @Bindable var editor: AccountRepeatEditor
    let ru: Bool
    @Environment(\.locale) private var locale
    @FocusState private var gridFocused: Bool

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar
    }

    var body: some View {
        if editor.frequency == .custom {
            custom
        } else if editor.frequency == .weekly {
            weekdayButtons
        } else {
            if editor.frequency == .yearly {
                Picker(ru ? "Месяц" : "Month", selection: $editor.month) {
                    ForEach(1...12, id: \.self) { month in
                        Text(verbatim: calendar.standaloneMonthSymbols[month - 1].capitalized(with: locale)).tag(month)
                    }
                }.accessibilityIdentifier("RepeatMonth")
            }
            Picker(ru ? "Повторять" : "Repeat by", selection: $editor.mode) {
                Text(ru ? "По датам" : "By date").tag(AccountRepeatEditor.Mode.dates)
                Text(ru ? "По дню недели" : "By weekday").tag(AccountRepeatEditor.Mode.weekday)
                if editor.frequency == .monthly {
                    Text(ru ? "По рабочему дню" : "By workday").tag(AccountRepeatEditor.Mode.workday)
                }
            }.labelsHidden().frame(maxWidth: .infinity).accessibilityIdentifier("MonthMode")
            switch editor.mode {
            case .workday:
                Picker(ru ? "Рабочий день" : "Workday", selection: $editor.workday) {
                    Text(ru ? "Первый рабочий день" : "First workday").tag(PersonalTaskRepeat.Workday.first)
                    Text(ru ? "Последний рабочий день" : "Last workday").tag(PersonalTaskRepeat.Workday.last)
                }.labelsHidden().frame(maxWidth: .infinity).accessibilityIdentifier("Workday")
            case .weekday:
                weekdays
            case .dates:
                monthDays
            }
        }
    }

    private var weekdays: some View {
        let labels = ru
            ? ["Первый", "Второй", "Третий", "Четвёртый", "Пятый", "Последний", "Второй с конца",
               "Третий с конца", "Четвёртый с конца", "Пятый с конца"]
            : ["First", "Second", "Third", "Fourth", "Fifth", "Last", "Second to last", "Third to last",
               "Fourth to last", "Fifth to last"]
        return VStack(spacing: 8) {
            Picker(ru ? "Порядок" : "Position", selection: $editor.ordinal) {
                ForEach(0..<10, id: \.self) { i in
                    Text(verbatim: labels[i]).tag(i < 5 ? i + 1 : 4 - i)
                }
            }.labelsHidden().accessibilityIdentifier("RepeatOrdinal")
            weekdayButtons
        }
    }

    private var weekdayButtons: some View {
        HStack(spacing: 3) {
            ForEach(0..<7, id: \.self) { index in
                let day = (editor.firstISO - 1 + index) % 7 + 1
                choice(calendar.shortStandaloneWeekdaySymbols[day % 7], selected: editor.weekdays.contains(day)) {
                    if !editor.weekdays.insert(day).inserted { editor.weekdays.remove(day) }
                }
                .accessibilityLabel(calendar.standaloneWeekdaySymbols[day % 7])
                .accessibilityIdentifier("RepeatWeekday\(day)")
            }
        }
    }

    private var monthDays: some View {
        VStack(alignment: .leading, spacing: 4) {
            Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                ForEach(0..<4, id: \.self) { week in
                    GridRow {
                        ForEach(1...7, id: \.self) { day in monthDay(week * 7 + day) }
                    }
                }
                GridRow {
                    ForEach(29...31, id: \.self) { day in monthDay(day) }
                    monthDay(-1).gridCellColumns(4)
                }
            }
            if !editor.extraDays.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 3) {
                        ForEach(editor.extraDays, id: \.self) { day in monthDay(day).frame(width: 38) }
                    }
                }.frame(height: 35)
            }
        }
    }

    private func monthDay(_ day: Int) -> some View {
        let caption = day == -1 ? (ru ? "Последний" : "Last") : String(day)
        let label = day > 0 ? (ru ? "День \(day)" : "Day \(day)")
            : (ru ? "День \(-day) с конца месяца" : "Day \(-day) from month end")
        return choice(caption, selected: editor.monthDays.contains(day)) {
            if !editor.monthDays.insert(day).inserted { editor.monthDays.remove(day) }
        }.accessibilityLabel(label).accessibilityIdentifier("RepeatMonthDay\(day)")
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title).font(.callout.monospacedDigit())
                .foregroundStyle(selected ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 26)
                .background(selected ? Color.accentColor : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var custom: some View {
        let start = editor.pivot.monthStart
        let offset = (start.weekday + 8 - editor.firstWeekday) % 7
        let first = editor.start.adding(days: 1) ?? editor.start
        return VStack(spacing: 5) {
            HStack {
                Text(start.utcMidnight.formatted(Date.FormatStyle(locale: locale, calendar: calendar,
                                                                   timeZone: .gmt).month(.wide).year()))
                    .fontWeight(.medium)
                Spacer()
                Button { move(months: -1) } label: { Image(systemName: "chevron.left").frame(width: 24, height: 24) }
                    .disabled(start <= first).accessibilityLabel(ru ? "Назад" : "Previous month")
                    .accessibilityIdentifier("CustomDatesPrevious")
                Button { move(months: 1) } label: { Image(systemName: "chevron.right").frame(width: 24, height: 24) }
                    .disabled(start.moving(months: 1).monthStart == start)
                    .accessibilityLabel(ru ? "Вперёд" : "Next month").accessibilityIdentifier("CustomDatesNext")
            }.buttonStyle(.plain)
            Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                GridRow {
                    ForEach(0..<7, id: \.self) { i in
                        Text(verbatim: AccountCalendarWeekday.label((editor.firstWeekday - 1 + i) % 7, locale: locale))
                            .frame(maxWidth: .infinity).font(.caption).foregroundStyle(.secondary)
                    }
                }
                ForEach(0..<6, id: \.self) { row in
                    GridRow {
                        ForEach(0..<7, id: \.self) { col in
                            if let date = start.adding(days: row * 7 + col - offset) {
                                dateButton(date, currentMonth: start)
                            } else { Color.clear.frame(height: 26) }
                        }
                    }
                }
            }
            .focusable(true, interactions: .edit).focused($gridFocused).focusEffectDisabled()
            .onKeyPress(.space) { editor.toggle(editor.pivot); return .handled }
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .pageUp, .pageDown],
                        phases: [.down, .repeat]) { key in
                if key.key == .pageUp || key.key == .pageDown { move(months: key.key == .pageUp ? -1 : 1) }
                else {
                    let delta = key.key == .leftArrow ? -1 : key.key == .rightArrow ? 1 : key.key == .upArrow ? -7 : 7
                    if let day = editor.pivot.adding(days: delta), day > editor.start { editor.pivot = day }
                }
                return .handled
            }
            .accessibilityIdentifier("CustomDates")
            Text(ru ? "Выбрано дат: \(editor.dates.count)" : "Selected dates: \(editor.dates.count)")
                .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("CustomDatesCount")
        }
    }

    private func move(months: Int) {
        let first = editor.start.adding(days: 1) ?? editor.start
        editor.pivot = max(first, editor.pivot.moving(months: months))
    }

    private func dateButton(_ day: AccountDay, currentMonth: AccountDay) -> some View {
        let selected = editor.dates.contains(day)
        return choice(String(day.components.day), selected: selected) {
            editor.pivot = day
            editor.toggle(day)
            gridFocused = true
        }
        .disabled(day <= editor.start).focusable(false)
        .opacity(day <= editor.start ? 0.32 : day.monthStart == currentMonth || selected ? 1 : 0.6)
        .overlay {
            if gridFocused && day == editor.pivot {
                RoundedRectangle(cornerRadius: 7).strokeBorder(selected ? Color.primary : Color.accentColor, lineWidth: 1.5)
            }
        }
        .accessibilityIdentifier("CustomDate-" + day.value).accessibilityLabel(day.value)
    }
}
