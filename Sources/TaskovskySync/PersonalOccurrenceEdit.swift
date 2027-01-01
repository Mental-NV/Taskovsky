import Foundation

/// A proposal is bound to one observed head or preview. The choice is made
/// before any write. An omitted rule and an explicit stop are distinct on wire.
public struct PersonalOccurrenceEdit: Sendable {
    public enum Scope: String, Sendable, CaseIterable { case this, future, all }
    public enum Rule: Sendable { case keep, stop, replace(PersonalTaskRepeat) }
    public enum Issue: Error, Sendable { case title, unchanged, scope, invalidRule }

    public let target: PersonalOccurrenceSkip
    public let scopes: [Scope]
    public let before: AccountDay?
    public let after: AccountDay?
    public let rule: Rule
    let replacement: WireValue

    public init(_ target: PersonalOccurrenceSkip, text: PersonalTaskText? = nil,
                change: PersonalTaskChange? = nil, rule: Rule = .keep, calendar: Bool = false) throws {
        self.target = target
        self.rule = rule
        let task = target.task
        var fields = try (text ?? PersonalTaskText(task)).fields(for: task)
        if let change {
            let changed = try change.applying(to: task)
            for key in ["schedule", "reminders", "pinned", "progress", "priority"] {
                fields[key] = changed[key]
            }
        }
        let contract = try Contract.load(3)
        guard let title = fields["title"], contract.accepts("Title", title) else { throw Issue.title }
        replacement = .object(fields)
        guard contract.acceptsPayload("task", replacement), try replacement.encoded().count <= 65_536 else {
            throw WireError.unsupported("task")
        }
        let keep: Bool
        if case .keep = rule {
            keep = true
            guard try replacement.encoded() != task.payload.encoded() else { throw Issue.unchanged }
        } else { keep = false }
        let old = task.payload["schedule"], new = replacement["schedule"]
        before = Self.day(old)
        after = Self.day(new)
        scopes = try Self.choices(old: old, new: new, keep: keep, future: target.future, calendar: calendar)
    }

    static func choices(old: WireValue?, new: WireValue?, keep: Bool, future: Bool, calendar: Bool) throws -> [Scope] {
        let before = day(old), after = day(new)
        let sameDay = before != nil && before == after && old?["timeZone"] == new?["timeZone"] &&
            old?["mode"] == new?["mode"] && (calendar || new?["mode"] != .string("allDay"))
        var choices: [Scope] = []
        if keep { choices.append(.this) }
        if !keep || after != nil {
            if future { choices.append(.future) }
            if !future || old == new || sameDay { choices.append(.all) }
        }
        guard !choices.isEmpty else { throw Issue.scope }
        return choices
    }

    static func day(_ timing: WireValue?) -> AccountDay? {
        guard let start = timing?["start"]?.string, let mode = timing?["mode"]?.string else { return nil }
        let clock = AccountClock(zone: timing?["timeZone"]?.string.flatMap(TimeZone.init(identifier:)) ?? .gmt)
        return clock.position(start, mode: mode).day
    }

    struct Plan {
        let body: WireValue
        let series: AccountRecord
        let next: WireValue
        var effects: [(AccountRecord, WireValue)] = []
    }

    func plan(in state: ReplicaSnapshot, scope: Scope, now: Date, successor: UUID = UUID()) throws -> Plan {
        guard scopes.contains(scope) else { throw Issue.scope }
        let (series, linked) = try target.validate(state)
        let source = series.payload
        guard let current = source["nextIndex"]?.integer, let cadence = PersonalTaskRepeat(source),
              var fields = replacement.object else { throw ReplicaError.staleRecord }
        let split = scope == .future && target.future
        let key = Int64(target.index)
        let begin = split ? key : current
        var request: [String: WireValue] = [
            "occurrenceKey": .string(String(key)), "changedAt": .string(try PersonalTaskReminder.stamp(now)),
            "scope": .string(scope.rawValue), "replacement": replacement
        ]
        let stop: Bool
        let chosen: PersonalTaskRepeat
        switch rule {
        case .keep:
            stop = false
            chosen = cadence
        case .stop:
            stop = true
            chosen = cadence
            request["rule"] = .null
        case .replace(let value):
            stop = false
            chosen = value
            var options = value.ruleFields
            if var pattern = value.pattern?.object, replacement["schedule"]?["mode"] == .string("instant") {
                pattern["anchorZone"] = replacement["schedule"]?["timeZone"]
                options["pattern"] = .object(pattern)
            }
            request["rule"] = .object(options)
        }
        if split && !stop { request["successorId"] = .string(successor.uuidString.lowercased()) }
        let body = WireValue.object(request)
        try Contract.load(3).validate("EditOccurrence", body)
        let schedule = fields["schedule"] ?? .null
        fields["reminders"] = .array((fields["reminders"]?.array ?? []).map {
            PersonalTaskReminder.prune($0, schedule: schedule, open: true)
        })

        // A detached current linked task keeps its real ID. For any other
        // detached occurrence the server assigns the deterministic logical ID.
        if scope == .this || stop {
            let detachedIndex = scope == .this ? key : begin
            if scope != .this && !split && target.future {
                try Self.rebase(&fields, source: source, selected: target.task, current: Int(current))
            }
            var result = scope == .this ? try target.plan(in: state, resolvedAt: now).next :
                try Self.truncate(source, at: begin)
            let task = WireValue.object(fields)
            var detached: AccountRecord
            if let linked, detachedIndex == current {
                guard var unlinked = result.object else { throw Issue.invalidRule }
                unlinked["linkedTaskId"] = nil
                result = .object(unlinked)
                detached = linked
            } else {
                detached = try PersonalTaskRepeat.occurrenceTask(series.key, Int(detachedIndex), payload: task)
                guard state.records[detached.key] == nil else { throw ReplicaError.staleRecord }
            }
            return Plan(body: body, series: series, next: result, effects: [(detached, task)])
        }

        let moved = fields["schedule"] != target.task.payload["schedule"]
        if !split && target.future {
            try Self.rebase(&fields, source: source, selected: target.task, current: Int(current))
        }
        fields["reminders"] = .array((fields["reminders"]?.array ?? []).map { reminder in
            var row = reminder.object ?? [:]
            row["snooze"] = nil
            return .object(row)
        })
        var next: [String: WireValue]
        if !split && request["rule"] == nil && !moved {
            guard let original = source.object else { throw Issue.invalidRule }
            next = original
            fields["schedule"] = source["template"]?["schedule"]
            next["template"] = .object(fields)
        } else {
            guard var rebuilt = try chosen.create(.object(fields)).object else { throw Issue.invalidRule }
            if request["rule"] == nil, let count = source["count"]?.integer {
                rebuilt["count"] = .integer((source["anchorIndex"]?.integer ?? 0) + count - begin)
            }
            let offset = split ? begin : 0
            if !split && begin > 0 {
                rebuilt["anchorIndex"] = .integer(begin)
                rebuilt["nextIndex"] = .integer(begin)
            }
            if let end = source["endBeforeIndex"]?.integer { rebuilt["endBeforeIndex"] = .integer(end - offset) }
            let excluded = Self.exclusions(source).filter { $0 > begin }.map { WireValue.integer($0 - offset) }
            if !excluded.isEmpty { rebuilt["excludedIndexes"] = .array(excluded) }
            next = rebuilt
        }
        if !split { next["linkedTaskId"] = source["linkedTaskId"] }
        let value = WireValue.object(next)
        let contract = try Contract.load(3)
        guard contract.acceptsPayload("series", value) else { throw Issue.invalidRule }
        if split {
            let child = try AccountRecord(image: .object([
                "kind": .string("series"), "entityId": .string(successor.uuidString.lowercased()),
                "version": .string("1"), "schemaVersion": .integer(3), "deleted": .bool(false), "payload": value
            ]), profile: series.key.profile, contract: contract)
            guard state.records[child.key] == nil else { throw ReplicaError.staleRecord }
            return Plan(body: body, series: series, next: try Self.truncate(source, at: begin), effects: [(child, value)])
        }
        var result = Plan(body: body, series: series, next: value)
        if let linked {
            guard var task = value["template"]?.object,
                  let schedule = PersonalTaskRepeat.schedule(value, index: Int(current)) else { throw Issue.invalidRule }
            task["schedule"] = schedule
            let updated = WireValue.object(task)
            if try updated.encoded() != linked.payload.encoded() { result.effects.append((linked, updated)) }
        }
        return result
    }

    private static func exclusions(_ source: WireValue) -> [Int64] {
        source["excludedIndexes"]?.array?.compactMap(\.integer) ?? []
    }

    private static func truncate(_ source: WireValue, at cut: Int64) throws -> WireValue {
        guard var next = source.object else { throw Issue.invalidRule }
        next["endBeforeIndex"] = .integer(cut)
        if source["nextIndex"]?.integer == cut {
            next["finished"] = .bool(true)
            next["linkedTaskId"] = nil
            if next["cursorStart"] != nil { next["cursorStart"] = .null }
        }
        let keep = exclusions(source).filter { $0 < cut }.map(WireValue.integer)
        next["excludedIndexes"] = keep.isEmpty ? nil : .array(keep)
        return .object(next)
    }

    private static func rebase(_ fields: inout [String: WireValue], source: WireValue,
                               selected: AccountRecord, current: Int) throws {
        guard let revised = fields["schedule"], revised.object != nil else { return }
        guard let head = PersonalTaskRepeat.schedule(source, index: current),
              let first = day(head), let chosen = day(selected.payload["schedule"]) else { throw Issue.invalidRule }
        if fields["schedule"] == selected.payload["schedule"] {
            fields["schedule"] = head
            return
        }
        fields["schedule"] = try shift(revised, days: chosen.days(until: first))
    }

    static func shift(_ schedule: WireValue, days: Int) throws -> WireValue {
        guard var revised = schedule.object, let mode = revised["mode"]?.string else { throw Issue.invalidRule }
        let clock = AccountClock(zone: revised["timeZone"]?.string.flatMap(TimeZone.init(identifier:)) ?? .gmt)
        for key in ["start", "due"] {
            guard let old = revised[key]?.string else { continue }
            let point = clock.position(old, mode: mode)
            guard let shifted = point.day.adding(days: days) else { throw Issue.invalidRule }
            let text: String
            if mode == "instant" {
                guard let value = clock.resolve(shifted, second: point.second) else { throw Issue.invalidRule }
                text = try PersonalTaskReminder.stamp(value)
            } else {
                text = mode == "allDay" ? shifted.value : PersonalTaskRepeat.wall(shifted, point.second)
            }
            revised[key] = .string(text)
        }
        if let start = revised["start"]?.string, let due = revised["due"]?.string, start > due {
            revised["due"] = .string(start)
        }
        return .object(revised)
    }
}
