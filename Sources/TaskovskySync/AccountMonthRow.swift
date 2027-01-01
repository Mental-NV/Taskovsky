import Foundation

extension AccountCalendarPage.Entry {
    fileprivate var order: Int64 { record.payload["sortOrder"]?.string.flatMap(Int64.init) ?? 0 }
    fileprivate var priority: Int64 { record.payload["priority"]?.integer ?? 0 }
    fileprivate var sortKey: String { record.calendarID }

    // Month cards for short overnights remain on their start day.
    fileprivate var spansDays: Bool {
        guard let due = schedule.due, schedule.start.day < schedule.lastDay else { return false }
        return schedule.allDay || schedule.start.day.days(until: schedule.lastDay) > 1 || due.second > 5 * 3600
    }

    fileprivate static func monthOrder(_ a: Self, _ b: Self) -> Bool {
        if a.spansDays != b.spansDays { return a.spansDays }
        let leftDone = a.record.calendarDone
        let rightDone = b.record.calendarDone
        if leftDone != rightDone { return !leftDone }
        if a.schedule.allDay != b.schedule.allDay { return !a.schedule.allDay }
        if a.schedule.start != b.schedule.start { return a.schedule.start < b.schedule.start }
        if a.schedule.due != b.schedule.due {
            guard let due = a.schedule.due else { return false }
            return b.schedule.due.map { due > $0 } ?? true
        }
        if a.priority != b.priority { return a.priority > b.priority }
        if a.order != b.order { return a.order < b.order }
        return a.sortKey.utf16.lexicographicallyPrecedes(b.sortKey.utf16)
    }

    fileprivate static func agendaOrder(_ a: Self, _ b: Self) -> Bool {
        if a.schedule.start != b.schedule.start { return a.schedule.start < b.schedule.start }
        if a.order != b.order { return a.order < b.order }
        return a.sortKey.utf16.lexicographicallyPrecedes(b.sortKey.utf16)
    }
}

/// A spanning bar occupies all of its columns on the same row. Reserve
/// space for the overflow button in any column that runs out of rows.
public struct AccountMonthRow: Identifiable, Sendable {
    public let days: [AccountDay]
    public var id: AccountDay { days[0] }
    public let visible: [AccountCalendarPage.Span]
    public let overflow: [Int: Int]
    public let items: [Int: [AccountCalendarPage.Entry]]

    init(days: [AccountDay], entries: [AccountCalendarPage.Entry], capacity: Int) {
        self.days = days
        let first = days[0], last = days[days.count - 1]
        let intersecting = entries.filter { $0.schedule.start.day <= last && $0.schedule.lastDay >= first }
        let sorted = intersecting.sorted(by: AccountCalendarPage.Entry.monthOrder)
        var used: [Set<Int>] = [], cards: [AccountCalendarPage.Span] = []
        var byDay = [Int: [AccountCalendarPage.Entry]]()
        for item in sorted {
            let end = item.spansDays ? item.schedule.lastDay : item.schedule.start.day
            guard let from = days.firstIndex(where: { $0 >= item.schedule.start.day }),
                  let to = days.lastIndex(where: { $0 <= end }), from <= to else { continue }
            let columns = from...to
            let row = used.firstIndex { $0.isDisjoint(with: columns) } ?? used.count
            if row == used.count { used.append([]) }
            used[row].formUnion(columns)
            cards.append(.init(entry: item, columns: columns, row: row))
        }
        let limit = max(0, capacity)
        let full = Set(cards.filter { $0.row >= limit }.flatMap(\.columns))
        var shown: [AccountCalendarPage.Span] = [], hidden: [Int: Int] = [:]
        for card in cards {
            let footer = !full.isDisjoint(with: card.columns)
            if card.row < limit - (footer ? 1 : 0) { shown.append(card) }
            else {
                for column in card.columns { hidden[column, default: 0] += 1 }
            }
        }
        visible = shown
        overflow = hidden
        // The popup includes every intersecting entry, even an overnight
        // card whose only visible label is on the preceding day.
        for column in hidden.keys {
            let day = days[column]
            byDay[column] = intersecting.filter { $0.schedule.start.day <= day && $0.schedule.lastDay >= day }
                .sorted(by: AccountCalendarPage.Entry.agendaOrder)
        }
        items = byDay
    }
}

extension AccountCalendarPage {
    public func monthRows(capacity: Int) -> [AccountMonthRow] {
        stride(from: 0, to: days.count, by: 7).compactMap { offset in
            let visible = days[offset..<min(offset + 7, days.count)].filter { display.includes(weekday: $0.weekday, in: .month) }
            guard !visible.isEmpty else { return nil }
            return AccountMonthRow(days: visible, entries: entries, capacity: capacity)
        }
    }

    public struct AgendaDay: Identifiable, Sendable {
        public let id: AccountDay
        public let entries: [Entry]
    }

    public func agenda(selected: AccountDay) -> [AgendaDay] {
        var grouped = Dictionary(grouping: entries, by: { $0.schedule.start.day })
        if grouped[selected] == nil { grouped[selected] = [] }
        return grouped.keys.sorted().map { AgendaDay(id: $0, entries: grouped[$0, default: []].sorted(by: Entry.agendaOrder)) }
    }

    public func occupiedDays() -> Set<AccountDay> {
        guard let first = days.first, let last = days.last else { return [] }
        var result = Set<AccountDay>()
        for item in entries {
            let from = max(item.schedule.start.day, first), to = min(item.schedule.lastDay, last)
            guard from <= to else { continue }
            for n in 0...from.days(until: to) {
                if let day = from.adding(days: n) { result.insert(day) }
            }
        }
        return result
    }
}
