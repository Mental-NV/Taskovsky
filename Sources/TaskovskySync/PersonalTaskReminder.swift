import Foundation

/// The protocol stores reminder offsets as elapsed minutes from one resolved
/// endpoint. Only the all-day editor asks for a day and civil clock time.
public struct PersonalTaskReminder: Identifiable, Equatable, Sendable {
    public enum Anchor: String, Sendable { case start, due }
    public enum Alarm: Equatable, Sendable { case original, skipped, snoozed(Date) }
    public let id: String
    public let anchor: Anchor
    public let minutes: Int
    public let alarm: Alarm

    init?(_ wire: WireValue) {
        guard let id = wire["id"]?.string, let anchor = wire["anchor"]?.string.flatMap(Anchor.init),
              let minutes = wire["offsetMinutes"]?.integer else { return nil }
        self.id = id
        self.anchor = anchor
        self.minutes = Int(minutes)
        if let snooze = wire["snooze"] {
            if let text = snooze["fireAt"]?.string {
                alarm = .snoozed(Self.instant(text))
            } else { alarm = .skipped }
        } else { alarm = .original }
    }

    static func occurrence(_ schedule: WireValue, anchor: Anchor, minutes: Int) -> String {
        var parts = ["mode", "timeZone", "start", "due"].map { schedule[$0]?.string ?? "" }
        parts += [anchor.rawValue, String(minutes)]
        return digest(parts.joined(separator: "\n"))
    }

    static func prune(_ rule: WireValue, schedule: WireValue, open: Bool) -> WireValue {
        guard let saved = rule["snooze"], var fields = rule.object, let row = Self(rule) else { return rule }
        if !open || saved["occurrence"]?.string != occurrence(schedule, anchor: row.anchor, minutes: row.minutes) {
            fields["snooze"] = nil
        }
        return .object(fields)
    }

    // Only for validated wire instants, including years before the Gregorian reform.
    static func instant(_ text: String) -> Date {
        let p = AccountClock(zone: .gmt).position(text, mode: "instant")
        return p.day.utcMidnight.addingTimeInterval(Double(p.second))
    }

    static func stamp(_ value: Date) throws -> String {
        guard value.timeIntervalSince1970.isFinite else { throw Issue.outsideRange }
        let p = AccountClock(zone: .gmt).local(value)
        let second = value.timeIntervalSince1970.rounded(.down)
        guard second == p.day.utcMidnight.timeIntervalSince1970 + Double(p.second) else { throw Issue.outsideRange }
        return p.day.value + String(format: "T%02d:%02d:%02dZ", p.second / 3600, p.second / 60 % 60, p.second % 60)
    }

    static func fire(_ schedule: WireValue, anchor: Anchor, minutes: Int, device: TimeZone) throws -> Date {
        guard let text = schedule[anchor.rawValue]?.string, let mode = schedule["mode"]?.string else {
            throw Issue.missingAnchor
        }
        let base: Date
        if mode == "instant" {
            base = instant(text)
        } else {
            let zone = schedule["timeZone"]?.string.flatMap(TimeZone.init(identifier:)) ?? device
            let clock = AccountClock(zone: zone)
            let p = clock.position(text, mode: mode)
            guard let resolved = clock.resolve(p.day, second: p.second) else { throw Issue.outsideRange }
            base = resolved
        }
        let result = base.addingTimeInterval(Double(minutes) * 60)
        _ = try stamp(result)
        return result
    }

    public enum Issue: Error, Equatable {
        case missingAnchor, outsideRange, invalidTime, invalidDays, invalidWeeks, invalidAmount, limit, duplicate
    }
}

public struct PersonalReminderForm: Equatable, Sendable {
    public typealias Rule = PersonalTaskReminder
    public enum Unit: Int, Sendable { case minutes = 1, hours = 60, days = 1440, weeks = 10080 }
    public static let dayPresets = [0, 1, 2, 3, 7]
    public static let timedPresets = [0, -5, -15, -30, -60, -1440]
    public let existing: Rule?
    public let allDay: Bool
    public let device: TimeZone
    public let zone: TimeZone
    public var anchor: Rule.Anchor
    public var preset: Int?
    public var amount = "0"
    public var unit = Unit.minutes
    public var after = false
    public var time = "09:00"
    public var advance = "0"
    public var weeks = false
    public private(set) var hasRelative = false
    public var relative = false
    let schedule: WireValue

    public init(_ draft: PersonalTaskDate, existing: Rule? = nil, custom: Bool = false, device: TimeZone) throws {
        self.existing = existing
        self.device = device
        schedule = try draft.schedule()
        zone = draft.zone.flatMap(TimeZone.init(identifier:)) ?? device
        allDay = draft.allDay
        anchor = draft.start == nil || (existing?.anchor == .due && draft.due != nil) ? .due : .start
        let minutes = existing?.minutes ?? 0
        amount = String(abs(minutes))
        after = minutes > 0
        if allDay, existing != nil {
            if let text = schedule[anchor.rawValue]?.string, let day = AccountDay(text),
               let fire = try? Rule.fire(schedule, anchor: anchor, minutes: minutes, device: device) {
                let p = AccountClock(zone: zone).local(fire)
                let days = p.day.days(until: day)
                let wholeWeeks = days > 0 && days % 7 == 0
                if days >= 0, days <= 60 || wholeWeeks && days <= 84,
                   (try? civilOffset(days: days, second: p.second)) == minutes {
                    advance = String(wholeWeeks ? days / 7 : days)
                    weeks = wholeWeeks
                    time = String(format: "%02d:%02d", p.second / 3600, p.second / 60 % 60)
                    if p.second == 32400 && Self.dayPresets.contains(days) { preset = days }
                    return
                }
            }
            // Older rules and the later occurrence of a repeated hour can be
            // impossible to express as a day count plus an earlier wall time.
            hasRelative = true
            relative = true
        } else if !custom, Self.timedPresets.contains(minutes) {
            preset = minutes
        }
    }

    private func civilOffset(days: Int, second: Int) throws -> Int {
        guard let text = schedule[anchor.rawValue]?.string, let day = AccountDay(text) else { throw Rule.Issue.missingAnchor }
        let clock = AccountClock(zone: zone)
        guard let target = day.adding(days: -days), let start = clock.resolve(day, second: 0),
              let fire = clock.resolve(target, second: second) else { throw Rule.Issue.outsideRange }
        return Int(fire.timeIntervalSince(start) / 60)
    }

    func offset() throws -> Int {
        guard schedule[anchor.rawValue]?.string != nil else { throw Rule.Issue.missingAnchor }
        if allDay && !relative {
            if let preset {
                guard Self.dayPresets.contains(preset) else { throw Rule.Issue.invalidDays }
                return try civilOffset(days: preset, second: 32400)
            }
            guard let count = Int(advance.trimmingCharacters(in: .whitespacesAndNewlines)),
                  (0...(weeks ? 12 : 60)).contains(count) else {
                throw weeks ? Rule.Issue.invalidWeeks : Rule.Issue.invalidDays
            }
            let parts = time.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, (1...2).contains(parts[0].count), parts[1].count == 2,
                  parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
                  let hour = Int(parts[0]), hour < 24, let minute = Int(parts[1]), minute < 60 else {
                throw Rule.Issue.invalidTime
            }
            return try civilOffset(days: count * (weeks ? 7 : 1), second: hour * 3600 + minute * 60)
        }
        if let preset, !allDay, Self.timedPresets.contains(preset) { return preset }
        guard !allDay || hasRelative, let n = Int(amount.trimmingCharacters(in: .whitespacesAndNewlines)),
              (0...525600 / unit.rawValue).contains(n) else { throw Rule.Issue.invalidAmount }
        return n * unit.rawValue * (after ? 1 : -1)
    }

    public func preview() throws -> Date {
        try Rule.fire(schedule, anchor: anchor, minutes: offset(), device: device)
    }
}

extension PersonalTaskDate {
    public var rules: [PersonalTaskReminder] {
        let wire = (try? schedule()) ?? .null
        return reminders.compactMap { PersonalTaskReminder(PersonalTaskReminder.prune($0, schedule: wire, open: canSnooze)) }
    }

    private func index(of rule: PersonalTaskReminder) throws -> Int {
        guard let i = reminders.firstIndex(where: { $0["id"]?.string == rule.id }),
              rules.indices.contains(i), rules[i] == rule else { throw ReplicaError.staleRecord }
        return i
    }

    @discardableResult
    public mutating func saveReminder(_ form: PersonalReminderForm) throws -> String {
        guard try schedule() == form.schedule else { throw ReplicaError.staleRecord }
        let offset = try form.offset()
        let previous = form.existing
        let target = try previous.map { try index(of: $0) }
        if previous?.anchor == form.anchor, previous?.minutes == offset, let previous { return previous.id }
        guard !rules.contains(where: { $0.anchor == form.anchor && $0.minutes == offset }) else {
            throw PersonalTaskReminder.Issue.duplicate
        }
        let id = previous?.id ?? UUID().uuidString.lowercased()
        let replacement = WireValue.object(["id": .string(id), "anchor": .string(form.anchor.rawValue),
                                            "offsetMinutes": .integer(Int64(offset))])
        if let target { reminders[target] = replacement }
        else {
            guard reminders.count < 16 else { throw PersonalTaskReminder.Issue.limit }
            reminders.append(replacement)
        }
        return id
    }

    public mutating func removeReminder(_ rule: PersonalTaskReminder) throws {
        let i = try index(of: rule)
        reminders.remove(at: i)
    }

    public mutating func setAlarm(_ alarm: PersonalTaskReminder.Alarm, on rule: PersonalTaskReminder) throws {
        let i = try index(of: rule)
        let wire = try schedule()
        guard canSnooze, wire[rule.anchor.rawValue]?.string != nil,
              var fields = reminders[i].object else { throw PersonalTaskReminder.Issue.missingAnchor }
        if alarm == .original {
            fields["snooze"] = nil
        } else {
            let hash = PersonalTaskReminder.occurrence(wire, anchor: rule.anchor, minutes: rule.minutes)
            let fire: WireValue
            if case .snoozed(let value) = alarm { fire = .string(try PersonalTaskReminder.stamp(value)) }
            else { fire = .null }
            fields["snooze"] = .object(["occurrence": .string(hash), "fireAt": fire])
        }
        reminders[i] = .object(fields)
    }
}
