import SwiftUI
import TaskovskySync

struct AccountBatchShiftPanel: View {
    let shift: PersonalBatchShift
    let ru: Bool
    let cancel: () -> Void
    let apply: (PersonalBatchShift.Change) -> Void
    @State private var input: PersonalTaskAdjustment

    init(shift: PersonalBatchShift, ru: Bool, cancel: @escaping () -> Void,
         apply: @escaping (PersonalBatchShift.Change) -> Void) {
        self.shift = shift
        self.ru = ru
        self.cancel = cancel
        self.apply = apply
        _input = State(initialValue: shift.initial)
    }

    var body: some View {
        AccountScheduleAdjustment(change: $input, ru: ru, allDay: shift.includesAllDay, zone: shift.commonZone,
            preview: { input in
                guard let value = try? shift.preview(input) else { return nil }
                return Self.describe(value, ru: ru)
            }, cancel: cancel, commit: { apply(try shift.prepare($0)) })
            .padding(14).frame(width: 300)
    }

    static func describe(_ preview: PersonalBatchShift.Preview, ru: Bool) -> String {
        switch preview {
        case .single(let draft): return TaskDateText.preview(draft, ru: ru)
        case .multiple(let count, let minutes):
            let length = abs(minutes)
            let unit: (Int, String, String)
            if length % 10080 == 0 { unit = (10080, "week", "нед.") }
            else if length % 1440 == 0 { unit = (1440, "day", "дн.") }
            else if length % 60 == 0 { unit = (60, "hour", "ч") }
            else { unit = (1, "minute", "мин") }
            let value = length / unit.0
            if ru {
                return (minutes < 0 ? "Раньше" : "Позже") + " на \(value) \(unit.2) · задач \(count)"
            }
            let direction = minutes < 0 ? "Advance" : "Delay"
            return "\(direction) \(count) dated tasks by \(value) \(unit.1)" + (value == 1 ? "." : "s.")
        }
    }
}
