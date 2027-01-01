import SwiftUI
import TaskovskySync

extension AccountWeekView {
    var clockUses24Hours: Bool {
        locale.hourCycle == .zeroToTwentyThree || locale.hourCycle == .oneToTwentyFour
    }

    func clockTitle(_ column: AccountCalendarZones.Column) -> String {
        if timeline.mode == .week, let offset = column.localNoonOffset {
            if offset % 3600 == 0 { return (offset < 0 ? "UTC−" : "UTC+") + String(abs(offset) / 3600) }
            return TaskDateText.offset(offset)
        }
        return (column.id.split(separator: "/").last.map(String.init) ?? column.id)
            .replacingOccurrences(of: "_", with: " ")
    }

    func clockHeaders(_ columns: [AccountCalendarZones.Column]) -> some View {
        HStack(spacing: 0) {
            ForEach(columns, id: \.id) { column in
                let caption = column.id + " · " + TaskDateText.day(date, ru: ru, year: true)
                Text(verbatim: clockTitle(column))
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                    .lineLimit(showWeekNumbers ? 1 : 2).multilineTextAlignment(.center)
                    .minimumScaleFactor(0.85).truncationMode(.tail)
                    .frame(width: Self.zoneWidth - 4).padding(.horizontal, 2)
                    .accessibilityElement(children: .ignore).accessibilityLabel(clockTitle(column))
                    .help(caption).accessibilityHint(caption)
                    .accessibilityIdentifier("CalendarZoneHeader-" + column.id)
            }
        }
    }

    func clockAxis(_ columns: [AccountCalendarZones.Column]) -> some View {
        let uses24 = clockUses24Hours
        return HStack(spacing: 0) {
            ForEach(columns, id: \.id) { column in
                VStack(spacing: 0) {
                    ForEach(0..<24, id: \.self) { index in
                        let time = column.seconds[index].map { TaskDateText.time($0, ru: uses24) } ?? ""
                        Text(verbatim: time).font(.system(size: 10)).monospacedDigit()
                            .lineLimit(1).foregroundStyle(.secondary)
                            .frame(width: Self.zoneWidth - 6, height: hour, alignment: .topTrailing)
                            .padding(.trailing, 6)
                            .accessibilityElement(children: .ignore).accessibilityLabel(time)
                            .accessibilityIdentifier("CalendarZone-" + column.id + "-" + String(index))
                    }
                }
            }
        }
    }

    func calendarHelp(_ title: String, record: AccountRecord, timed: Bool) -> String {
        guard timed, record.calendarStep == nil, let zone = record.calendarEditingZone else { return title }
        func text(_ point: AccountRecord.CalendarEditingZone.Endpoint, date: Bool) -> String {
            let day = date ? TaskDateText.day(point.position.day, ru: ru, year: true) + ", " : ""
            let time = TaskDateText.time(point.position.second, ru: clockUses24Hours)
            return day + time + (zone.showOffsets ? " (" + TaskDateText.offset(point.offset) + ")" : "")
        }
        var caption = zone.id + " · " + text(zone.first, date: true)
        if let end = zone.last {
            caption += " – " + text(end, date: end.position.day != zone.first.position.day)
        }
        return title + "\n" + caption
    }
}
