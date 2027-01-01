import Foundation

/// Profile-local clock order. Hidden clocks keep their places when re-enabled.
public struct AccountCalendarZones: Codable, Equatable, Sendable {
    public static let limit = 4
    public private(set) var ids: [String]
    public var visible: Bool

    public init(ids: [String] = [], visible: Bool = true, device: TimeZone = .current) {
        self.ids = []
        self.visible = visible
        for id in ids where self.ids.count < Self.limit {
            append(id, device: device)
        }
    }

    public func normalized(for device: TimeZone) -> Self {
        Self(ids: ids, visible: visible, device: device)
    }

    private static let catalog = pinnedIDs.filter { TimeZone(identifier: $0) != nil }

    public func choices(matching text: String, device: TimeZone) -> [String] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "_")
        return Self.catalog.filter {
            $0 != device.identifier && !ids.contains($0) &&
            (query.isEmpty || $0.range(of: query, options: .caseInsensitive) != nil)
        }
    }

    @discardableResult
    public mutating func append(_ id: String, device: TimeZone) -> Bool {
        guard ids.count < Self.limit, id != device.identifier, !ids.contains(id),
              Self.catalog.contains(id) else { return false }
        ids.append(id)
        return true
    }

    public mutating func move(_ id: String, up: Bool) {
        guard let index = ids.firstIndex(of: id) else { return }
        let next = index + (up ? -1 : 1)
        if ids.indices.contains(next) { ids.swapAt(index, next) }
    }

    /// Keep the same row selected, falling back to the last remaining entry.
    public mutating func remove(_ id: String) -> String? {
        guard let index = ids.firstIndex(of: id) else { return nil }
        ids.remove(at: index)
        return ids.indices.contains(index) ? ids[index] : ids.last
    }

    /// All day columns share the selected date's local hour axis. At a fold
    /// use the earlier instant, at a gap apply the pre-transition offset.
    public struct Column: Sendable {
        public let id: String
        public let seconds: [Int?]
        public let localNoonOffset: Int?
    }

    public func columns(on day: AccountDay, clock: AccountClock) -> [Column] {
        let localHours = (0..<24).map { $0 * 3600 }
        let zones = visible ? normalized(for: clock.zone).ids : []
        let instants = zones.isEmpty ? [] : localHours.map { clock.resolve(day, second: $0) }
        var columns = zones.compactMap { id -> Column? in
            guard let target = TimeZone(identifier: id) else { return nil }
            let seconds = instants.map { instant in
                instant.flatMap { value -> Int? in
                    let wall = value.timeIntervalSince1970 + Double(target.secondsFromGMT(for: value))
                    let epoch = AccountDay(ordinal: 0).utcMidnight.timeIntervalSince1970
                    guard wall >= epoch, wall < epoch + Double(AccountDay.last + 1) * 86400 else { return nil }
                    return AccountClock(zone: target).local(value).second
                }
            }
            return Column(id: id, seconds: seconds, localNoonOffset: nil)
        }
        let offset = instants.isEmpty ? nil : instants[12].map { clock.zone.secondsFromGMT(for: $0) }
        columns.append(Column(id: clock.zone.identifier, seconds: localHours, localNoonOffset: offset))
        return columns
    }
}

extension AccountRecord {
    /// Use saved endpoints, including which occurrence of a repeated time the
    /// user chose. Re-resolving the display position can lose that distinction.
    public struct CalendarEditingZone: Sendable {
        public struct Endpoint: Sendable {
            public let position: AccountClock.Position
            public let offset: Int
            fileprivate let repeated: Bool

            fileprivate init(_ instant: Date, in zone: TimeZone) {
                let clock = AccountClock(zone: zone)
                position = clock.local(instant)
                let offset = zone.secondsFromGMT(for: instant)
                self.offset = offset
                let wall = position.day.utcMidnight.addingTimeInterval(Double(position.second))
                repeated = [-86400.0, 86400.0].contains { delta in
                    let alternate = zone.secondsFromGMT(for: instant.addingTimeInterval(delta))
                    return alternate != offset &&
                        zone.secondsFromGMT(for: wall.addingTimeInterval(-Double(alternate))) == alternate
                }
            }
        }

        public let id: String
        public let first: Endpoint
        public let last: Endpoint?
        public var showOffsets: Bool {
            first.repeated || (last.map { $0.repeated || first.offset != $0.offset } ?? false)
        }
    }

    public var calendarEditingZone: CalendarEditingZone? {
        guard let schedule = payload["schedule"], schedule["mode"]?.string == "instant",
              let id = schedule["timeZone"]?.string, AccountCalendarZones.pinnedIDs.contains(id),
              let zone = TimeZone(identifier: id),
              let start = schedule["start"]?.string ?? schedule["due"]?.string else { return nil }
        let first = PersonalTaskReminder.instant(start)
        let last = schedule["due"]?.string.map(PersonalTaskReminder.instant)
        return CalendarEditingZone(id: id, first: .init(first, in: zone),
                                   last: last.flatMap { $0 == first ? nil : .init($0, in: zone) })
    }
}
