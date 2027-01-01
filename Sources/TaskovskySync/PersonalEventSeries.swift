import Foundation

/// A v3 event has one durable identity. Segment boundaries and overrides
/// are absolute indices, even when a replacement moves to a different day.
struct PersonalEventSeries {
    typealias Issue = PersonalCalendarEvent.Issue
    typealias Scope = PersonalOccurrenceEdit.Scope

    struct Part {
        let start: Int
        let end: Int
        let fields: WireValue
        let raw: WireValue
        let clock: WireValue?
        let rule: PersonalTaskRepeat?

        init(start: Int, end: Int, fields: WireValue, rule: WireValue) throws {
            self.start = start
            self.end = end
            self.fields = fields
            self.raw = rule
            guard rule != .null else { self.rule = nil; clock = nil; return }
            guard let cadence = rule.object, let schedule = fields["schedule"],
                  !(fields["reminders"]?.array ?? []).contains(where: { $0["snooze"] != nil }) else {
                throw Issue.invalidRule
            }
            var series = try PersonalTaskRepeat.recurrenceClock(schedule)
            series.merge(cadence) { _, value in value }
            series["endBeforeIndex"] = .integer(Int64(end - start))
            if series["pattern"] != nil { series["cursorStart"] = series["originStart"] }
            let value = WireValue.object(series)
            guard let parsed = PersonalTaskRepeat(value), parsed.anchor == .scheduled,
                  PersonalTaskRepeat.schedule(value, index: 0) == schedule else { throw Issue.invalidRule }
            self.clock = value
            self.rule = parsed
        }

        func replacingDate(_ value: WireValue) -> WireValue {
            var copy = fields.object ?? [:]
            copy["schedule"] = value
            return .object(copy)
        }
    }

    let source: WireValue
    let parts: [Part]
    let exceptions: [Int: WireValue]
    let archived: Set<Int>

    static func fields(_ row: WireValue) throws -> WireValue {
        guard let title = row["title"], let schedule = row["schedule"], let reminders = row["reminders"] else {
            throw Issue.invalidEvent
        }
        return .object(["title": title, "schedule": schedule, "reminders": reminders])
    }

    init(_ source: WireValue) throws {
        self.source = source
        let details = source["details"]
        guard details?["course"]?.object == nil else { throw Issue.invalidEvent }
        let limit = AccountDay.last + 1
        var parts = [Part](), start = 0
        var fields = try Self.fields(source), rule = details?["rule"] ?? .null
        for segment in details?["segments"]?.array ?? [] {
            guard let key = segment["index"]?.integer.map(Int.init), key > start, key < limit,
                  let next = segment["fields"], let cadence = segment["rule"] else { throw Issue.invalidRule }
            parts.append(try Part(start: start, end: key, fields: fields, rule: rule))
            start = key
            fields = next
            rule = cadence
        }
        parts.append(try Part(start: start, end: limit, fields: fields, rule: rule))
        self.parts = parts
        var exceptions = [Int: WireValue](), previous = -1
        for row in details?["exceptions"]?.array ?? [] {
            guard let key = row["index"]?.integer.map(Int.init), key > previous, key < limit,
                  let override = row["fields"] else { throw Issue.invalidEvent }
            exceptions[key] = override
            previous = key
        }
        self.exceptions = exceptions
        let keys = (details?["archivedIndexes"]?.array ?? []).compactMap { $0.integer.map(Int.init) }
        archived = Set(keys)
        guard keys == archived.sorted() else { throw Issue.invalidEvent }
    }

    func part(at index: Int) throws -> Part {
        guard index >= 0, let part = parts.first(where: { index < $0.end }) else { throw Issue.invalidEvent }
        return part
    }

    func at(_ index: Int) -> WireValue? {
        if let override = exceptions[index] { return override == .null ? nil : override }
        guard let part = try? part(at: index) else { return nil }
        if index == part.start { return part.fields }
        guard let clock = part.clock,
              let date = PersonalTaskRepeat.schedule(clock, index: index - part.start) else { return nil }
        return part.replacingDate(date)
    }

    func entries(_ root: AccountRecord, first: AccountDay, last: AccountDay, clock: AccountClock)
        -> [AccountCalendarPage.Entry] {
        var rows = [AccountCalendarPage.Entry]()
        func append(_ index: Int, _ fields: WireValue) {
            guard !archived.contains(index), let value = fields["schedule"],
                  let date = AccountSchedule(value, clock: clock), date.start.day <= last,
                  (date.due ?? date.start).day >= first else { return }
            rows.append(.init(record: .init(event: root, index: index, fields: fields), schedule: date))
        }
        for part in parts {
            if exceptions[part.start] == nil { append(part.start, part.fields) }
            guard let rule = part.rule, let series = part.clock else { continue }
            for (offset, schedule) in rule.futureDates(series, first: first, last: last, clock: clock) {
                let index = offset + part.start
                if exceptions[index] == nil { append(index, part.replacingDate(schedule)) }
            }
        }
        // Overrides have their own schedule and may move into the viewport
        // from a part whose nominal dates lie entirely outside it.
        for (index, fields) in exceptions where fields != .null { append(index, fields) }
        return rows
    }

    static var emptyDetails: [String: WireValue] {
        ["archived": .bool(false), "segments": .array([]), "exceptions": .array([]), "rule": .null]
    }

    func archive(_ index: Int?, to flag: Bool) throws -> WireValue {
        var result = source.object ?? [:]
        var details = source["details"]?.object ?? Self.emptyDetails
        if let index {
            guard at(index) != nil, archived.contains(index) != flag else { throw ReplicaError.staleRecord }
            var keys = archived
            if flag { keys.insert(index) } else { keys.remove(index) }
            details["archivedIndexes"] = keys.isEmpty ? nil : .array(keys.sorted().map { .integer(Int64($0)) })
        } else {
            guard (details["archived"] == .bool(true)) != flag else { throw ReplicaError.staleRecord }
            details["archived"] = .bool(flag)
        }
        result["details"] = .object(details)
        return .object(result)
    }

    static func prepareRule(_ value: WireValue, fields: inout [String: WireValue], subtract: Int = 0) -> WireValue {
        guard var rule = value.object else { return .null }
        if var pattern = rule["pattern"]?.object, fields["schedule"]?["mode"] == .string("instant") {
            pattern["anchorZone"] = fields["schedule"]?["timeZone"]
            rule["pattern"] = .object(pattern)
        }
        if subtract > 0, let count = rule["count"]?.integer {
            rule["count"] = .integer(max(1, count - Int64(subtract)))
        }
        fields["reminders"] = .array((fields["reminders"]?.array ?? []).map {
            var row = $0.object ?? [:]
            row["snooze"] = nil
            return .object(row)
        })
        return .object(rule)
    }

    func revise(_ index: Int, proposed: WireValue, scope: Scope, change: WireValue?) throws -> WireValue {
        guard let selected = at(index), !archived.contains(index),
              source["details"]?["archived"] != .bool(true),
              var result = source.object, var details = source["details"]?.object else {
            throw ReplicaError.staleRecord
        }
        func upsert(_ key: Int, field: String, row: WireValue?) {
            var values = details[field]?.array ?? []
            let id = Int64(key)
            values.removeAll { $0["index"]?.integer == id }
            if let row {
                let position = values.firstIndex { ($0["index"]?.integer ?? 0) > id } ?? values.count
                values.insert(row, at: position)
            }
            details[field] = .array(values)
        }
        if scope == .this {
            guard change == nil else { throw Issue.scope }
            upsert(index, field: "exceptions", row: .object(["index": .integer(Int64(index)), "fields": proposed]))
        } else {
            let part = try part(at: index)
            let anchor = scope == .future ? index : part.start
            guard var fields = proposed.object else { throw Issue.scope }
            if anchor < index {
                if fields["schedule"] == selected["schedule"] {
                    fields["schedule"] = part.fields["schedule"]
                } else {
                    guard let schedule = fields["schedule"], let start = Self.day(part.fields["schedule"]),
                          let current = Self.day(selected["schedule"]) else { throw Issue.invalidRule }
                    fields["schedule"] = try PersonalOccurrenceEdit.shift(schedule, days: current.days(until: start))
                }
            }
            let rule = Self.prepareRule(change ?? part.raw, fields: &fields,
                                        subtract: change == nil ? anchor - part.start : 0)
            if anchor == 0 {
                result.merge(fields) { _, new in new }
                details["rule"] = rule
            } else {
                upsert(anchor, field: "segments", row: .object([
                    "index": .integer(Int64(anchor)), "fields": .object(fields), "rule": rule
                ]))
            }
            upsert(index, field: "exceptions", row: nil)
        }
        result["details"] = .object(details)
        return .object(result)
    }

    static func day(_ value: WireValue?) -> AccountDay? {
        guard let text = value?["start"]?.string ?? value?["due"]?.string, let mode = value?["mode"]?.string else { return nil }
        return AccountClock(zone: value?["timeZone"]?.string.flatMap(TimeZone.init(identifier:)) ?? .gmt)
            .position(text, mode: mode).day
    }
}
