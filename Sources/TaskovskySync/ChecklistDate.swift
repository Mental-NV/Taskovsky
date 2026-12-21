import Foundation

/// A step has a single optional start. A new time floats unless the original
/// schedule already supplied a zone. Clearing time drops that zone as well.
public struct ChecklistDate: Sendable {
    public let entry: PersonalChecklist.Entry
    public private(set) var day: AccountDay?
    public private(set) var second: Int?
    public private(set) var zone: String?
    private let initialDay: AccountDay?
    private let initialSecond: Int?

    public init(_ entry: PersonalChecklist.Entry) {
        self.entry = entry
        zone = entry.date?["timeZone"]?.string
        let clock = AccountClock(zone: zone.flatMap(TimeZone.init(identifier:)) ?? .gmt)
        let date = entry.schedule(clock: clock)
        day = date?.start.day
        second = date?.allDay == false ? date?.start.second : nil
        initialDay = day
        initialSecond = second
    }

    public func replacingDay(_ day: AccountDay) -> Self {
        var next = self
        next.day = day
        return next
    }

    public func at(minute: Int) throws -> Self {
        guard day != nil, (0..<1440).contains(minute) else { throw WireError.malformed }
        var next = self
        next.second = minute * 60
        return next
    }

    public func allDay() -> Self {
        var next = self
        next.zone = nil
        next.second = nil
        return next
    }

    public func cleared() -> Self {
        var next = allDay()
        next.day = nil
        return next
    }

    func schedule() throws -> WireValue? {
        guard let day else { return nil }
        // In particular, keep the later occurrence of a repeated hour intact.
        if day == initialDay && second == initialSecond && zone == entry.date?["timeZone"]?.string {
            return entry.date
        }
        let mode: String
        let start: String
        if let second {
            if let zone {
                guard let tz = TimeZone(identifier: zone),
                      let instant = AccountClock(zone: tz).resolve(day, second: second) else { throw WireError.malformed }
                mode = "instant"
                start = ISO8601DateFormatter().string(from: instant)
            } else {
                mode = "floating"
                start = day.value + String(format: "T%02d:%02d:%02d", second / 3600, second / 60 % 60, second % 60)
            }
        } else {
            mode = "allDay"
            start = day.value
        }
        return .object(["mode": .string(mode), "start": .string(start), "due": .null,
                        "timeZone": zone.map(WireValue.string) ?? .null])
    }
}

public struct ChecklistAlarm: Equatable, Sendable, Identifiable {
    public struct ID: Hashable, Codable, Sendable {
        public let task: String
        public let entry: String
        public let instant: Date
    }

    public let id: ID
    public let taskTitle: String
    public let title: String

    public static func plan(_ state: ReplicaSnapshot, zone: TimeZone) -> [Self] {
        guard !state.paused, state.schema == 3 else { return [] }
        let clock = AccountClock(zone: zone)
        var alarms = [Self]()
        for task in state.records.values {
            guard task.key.kind == "task", task.key.scope == .personal,
                  task.payload["status"] == .string("open"), task.payload["lifecycle"] == .string("active"),
                  let list = task.projectID,
                  let project = try? RecordKey(profile: task.key.profile, scope: .personal, kind: "project", id: list),
                  state.records[project]?.payload["archived"] == .bool(false),
                  let entries = PersonalChecklist(task)?.entries else { continue }
            for entry in entries where !entry.completed {
                guard let value = entry.date, let text = value["start"]?.string else { continue }
                let instant: Date
                switch value["mode"]?.string {
                case "instant":
                    guard let date = ISO8601DateFormatter().date(from: text) else { continue }
                    instant = date
                case "floating":
                    let position = clock.position(text, mode: "floating")
                    guard let date = clock.resolve(position.day, second: position.second) else { continue }
                    instant = date
                default: continue
                }
                let id = ID(task: task.key.id, entry: entry.id, instant: instant)
                alarms.append(Self(id: id, taskTitle: task.title ?? "", title: entry.title))
            }
        }
        return alarms.sorted { ($0.id.instant, $0.id.task, $0.id.entry) < ($1.id.instant, $1.id.task, $1.id.entry) }
    }

    public func due(at now: Date) -> Bool { (0...86400).contains(now.timeIntervalSince(id.instant)) }
}
