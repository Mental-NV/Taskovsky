import Foundation

/// A pending or delivered alert is bound to the exact rule and both endpoints.
/// A title edit updates the visible name without scheduling another delivery.
public struct PersonalTaskAlert: Identifiable, Equatable, Sendable {
    public let id: String
    public let key: RecordKey
    public let rule: PersonalTaskReminder
    public let title: String
    public let fire: Date
    public let repeats: Bool
    private let schedule: WireValue
    private let sortID: String

    public func sameOccurrence(as other: Self) -> Bool {
        id == other.id && key == other.key && repeats == other.repeats && rule == other.rule && schedule == other.schedule
    }

    public func due(at now: Date) -> Bool { (0...86400).contains(now.timeIntervalSince(fire)) }

    public static func plan(_ state: ReplicaSnapshot, zone: TimeZone) -> [Self] {
        guard state.schema == 3, !state.paused else { return [] }
        var active = Set<String>(), linked = Set<String>()
        for item in state.records.values where item.key.scope == .personal {
            if item.key.kind == "project", item.payload["archived"] == .bool(false) { active.insert(item.key.id) }
            if item.key.kind == "series", let id = item.payload["linkedTaskId"]?.string { linked.insert(id) }
        }
        var alerts: [Self] = []
        for task in state.planningRecords where task.key.scope == .personal {
            let p = task.payload
            if task.key.kind == "task" {
                guard p["status"] == .string("open"), p["lifecycle"] == .string("active"),
                      let list = task.projectID, active.contains(list),
                      task.occurrence != nil || !linked.contains(task.key.id) else { continue }
            } else if !task.isSingleCalendarEvent { continue }
            guard let schedule = p["schedule"], schedule != .null else { continue }
            for raw in p["reminders"]?.array ?? [] {
                guard let rule = PersonalTaskReminder(raw), schedule[rule.anchor.rawValue]?.string != nil,
                      PersonalTaskReminder.prune(raw, schedule: schedule, open: true) == raw else { continue }
                let fire: Date
                let identifier: String
                switch rule.alarm {
                case .skipped: continue
                case .original:
                    guard let resolved = try? PersonalTaskReminder.fire(schedule, anchor: rule.anchor, minutes: rule.minutes,
                                                                       device: zone) else { continue }
                    fire = resolved
                    identifier = rule.id
                case .snoozed(let value):
                    guard let stamp = raw["snooze"]?["occurrence"]?.string else { continue }
                    fire = value
                    identifier = rule.id + ":" + stamp
                }
                guard let instant = try? PersonalTaskReminder.stamp(fire) else { continue }
                let owner = task.key.profile
                let id = digest([owner.origin.value, owner.account.uuidString.lowercased(), "personal", task.key.kind,
                                 task.key.id, identifier, instant].joined(separator: "\n"))
                alerts.append(Self(id: id, key: task.key, rule: rule, title: task.title ?? "",
                                   fire: fire, repeats: task.occurrence != nil, schedule: schedule, sortID: identifier))
            }
        }
        return alerts.sorted {
            if $0.fire != $1.fire { return $0.fire < $1.fire }
            if $0.key.kind != $1.key.kind { return $0.key.kind < $1.key.kind }
            if $0.key.id != $1.key.id { return $0.key.id < $1.key.id }
            return $0.sortID < $1.sortID
        }
    }

    public func change(_ alarm: PersonalTaskReminder.Alarm, in owner: AccountWorkspace, zone: TimeZone,
                       now: Date) throws -> PersonalTaskDate {
        guard !repeats, let current = Self.plan(owner.state, zone: zone).first(where: { sameOccurrence(as: $0) }),
              current.due(at: now), let task = owner.state.records[key] else { throw ReplicaError.staleRecord }
        if case .snoozed(let time) = alarm, time.timeIntervalSince1970.rounded(.down) <= now.timeIntervalSince1970 {
            throw PersonalTaskReminder.Issue.invalidTime
        }
        let today = AccountClock(zone: zone).local(now).day
        var draft = try task.isSingleCalendarEvent
            ? PersonalTaskDate(event: key, source: task.payload, day: today)
            : PersonalTaskDate(task, in: owner, today: today)
        try draft.setAlarm(alarm, on: rule)
        return draft
    }

    /// The civil choices come from the delivered reminder's clock for the next
    /// checkpoint and the present clock for Tomorrow.
    public func later(at now: Date, zone: TimeZone) -> (slot: Date?, tomorrow: Date?) {
        let clock = AccountClock(zone: zone)
        let at = clock.local(fire), today = clock.local(now)
        let hour = [9, 13, 17, 20].first { $0 * 3600 > at.second } ?? 33
        let next = at.day.adding(days: hour / 24).flatMap { clock.resolve($0, second: hour % 24 * 3600) }
        let tomorrow = today.day.adding(days: 1).flatMap { clock.resolve($0, second: today.second) }
        return (next.flatMap { $0 > now ? $0 : nil }, tomorrow)
    }
}

public struct TaskAlertSweep: Sendable {
    public let handled: Set<String>
    public let deliveries: [PersonalTaskAlert]
}

extension ProfileReplica {
    func claimTaskAlerts(generation: String, now: Date, zone: TimeZone) throws -> TaskAlertSweep {
        guard now.timeIntervalSince1970.isFinite else { throw PersonalTaskReminder.Issue.invalidTime }
        return try db.transaction {
            let state = try readSnapshot()
            guard state.generation == generation, !state.paused else { throw ReplicaError.staleRecord }
            let due = PersonalTaskAlert.plan(state, zone: zone).prefix { $0.fire <= now }
            var posted = Set<RecordKey>(), deliveries: [PersonalTaskAlert] = []
            // Most recent unhandled instant per owner wins, then greatest
            // ordinal reminder ID. Claim older and expired alarms atomically.
            for item in due.reversed() {
                let show = item.due(at: now) && !posted.contains(item.key)
                try db.run("INSERT OR IGNORE INTO task_alerts(identity,state) VALUES(?,?)",
                           [.text(item.id), .text(show ? "fired" : "missed")])
                if show, try db.rows("SELECT changes()").first?.first?.number == 1 {
                    posted.insert(item.key)
                    deliveries.append(item)
                }
            }
            return TaskAlertSweep(handled: Set(due.map(\.id)), deliveries: deliveries)
        }
    }

    func dismissTaskAlert(_ alert: PersonalTaskAlert, generation: String) throws {
        try db.transaction {
            guard alert.key.profile == profile, try position().generation == generation else { throw ReplicaError.staleRecord }
            try db.run("UPDATE task_alerts SET state='dismissed' WHERE identity=? AND state='fired'", [.text(alert.id)])
        }
    }
}
