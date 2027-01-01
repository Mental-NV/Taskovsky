import Foundation

/// Selection of one civil day in a private habit. Retain the last visible
/// images so a delayed sheet cannot undo a newer check-in.
public struct PersonalHabitDay: Sendable {
    public enum Issue: Error { case amount, log, outsidePeriod }
    public enum Action: Sendable {
        case quick
        case skip
        case record(amount: String, log: String, decimalSeparator: String)
    }
    public let session: UUID
    let generation: String
    let source: AccountRecord
    let previous: AccountRecord?
    public let key: RecordKey
    public let day: AccountDay
    public let name: String
    public let unit: String
    public let log: String
    public let measured: Bool
    public let canRecord: Bool
    public let completed: Bool
    public let skipped: Bool
    private let manual: Bool
    private let logEnabled: Bool
    private let goal: Decimal
    private let value: Decimal
    private let step: Decimal?
    private let firstWeekday: Int

    public init?(_ row: AccountRecord, in owner: AccountWorkspace, now: Date) {
        guard let day = row.activityDay, owner.hasCurrentActivity(row), let current = owner.state.records[row.key],
              let tracker = AccountHabit(current, history: Array(owner.state.records.values), firstWeekday: owner.firstWeekday),
              let name = current.payload["name"]?.string,
              let key = try? RecordKey(profile: owner.profile, scope: .personal, kind: "checkIn",
                                       id: digest(row.key.id + "/" + day.value)) else { return nil }
        let entry = tracker.history[day]
        guard entry?.payload == row.activityCheckIn else { return nil }
        let today = tracker.clock.local(now).day
        self.key = key
        self.name = name
        self.day = day
        session = owner.session
        generation = owner.state.generation
        firstWeekday = owner.firstWeekday
        source = current
        previous = entry
        completed = entry.map(AccountHabit.complete) ?? false
        skipped = entry.map(AccountHabit.skipped) ?? false
        canRecord = !owner.state.paused && day <= today && (tracker.scheduled(day, today: today) || entry != nil)
        unit = entry?.payload["details"]?["unit"]?.string ?? tracker.unit
        log = entry?.payload["details"]?["log"]?.string ?? ""
        goal = AccountHabit.amount(entry?.payload["goal"] ?? current.payload["goal"])
        value = AccountHabit.amount(entry?.payload["value"])
        let details = tracker.details
        let quantity = details?["measure"] == .string("quantity") || (details == nil && goal != 1)
        measured = quantity || (entry != nil && (unit != "count" || goal != 1 || value > 0 && value < 1))
        manual = details?["entry"] == .string("manual") || (details == nil && quantity)
        logEnabled = details?["logEnabled"] == .bool(true)
        step = details?["entry"] == .string("step") ? AccountHabit.amount(details?["step"]) : nil
    }

    private var increment: Decimal { step.map { min(value + $0, goal) } ?? goal }
    public var promptsForRecord: Bool { !completed && (manual || (logEnabled && increment >= goal)) }
    public var progress: String { "\(value) / \(goal) \(unit)" }
    public func initialAmount(quick: Bool) -> String {
        let amount = quick && !manual ? increment : previous == nil ? goal : value
        return String(describing: amount)
    }

    public func refreshed(in owner: AccountWorkspace, now: Date) -> Self? {
        guard session == owner.session, generation == owner.state.generation,
              let current = owner.state.records[source.key] else { return nil }
        let row = current.onCalendarDay(day, checkIn: owner.state.records[key]?.payload)
        return Self(row, in: owner, now: now)
    }

    static func parse(_ input: String, separator: String) throws -> Decimal {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if separator != "." && !separator.isEmpty { text = text.replacingOccurrences(of: separator, with: ".") }
        guard text.range(of: #"^(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)$"#, options: .regularExpression) != nil else {
            throw Issue.amount
        }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let whole = parts[0].drop(while: { $0 == "0" })
        var decimals = parts.count > 1 ? parts[1] : ""
        while decimals.last == "0" { decimals.removeLast() }
        guard whole.count <= 7, decimals.count <= 6,
              let result = Decimal(string: "0" + whole + "." + decimals, locale: Locale(identifier: "en_US_POSIX")),
              result <= 1_000_000 else { throw Issue.amount }
        return result
    }

    func payload(_ action: Action, records: [RecordKey: AccountRecord], now: Date) throws -> WireValue {
        guard canRecord, let current = records[source.key], current.payload == source.payload, !current.deleted,
              let tracker = AccountHabit(current, history: Array(records.values), firstWeekday: firstWeekday),
              records[key]?.payload == previous?.payload else { throw ReplicaError.staleRecord }
        let today = tracker.clock.local(now).day
        guard day <= today, day >= tracker.start, day <= tracker.end else { throw Issue.outsidePeriod }
        guard previous != nil || tracker.scheduled(day, today: today) else { throw ReplicaError.staleRecord }
        let amount: Decimal
        var note = log
        var skip = false
        switch action {
        case .quick:
            guard !promptsForRecord else { throw Issue.amount }
            amount = completed ? 0 : increment
        case .skip:
            amount = 0
            skip = !skipped
            note = ""
        case .record(let input, let text, let separator):
            amount = measured ? try Self.parse(input, separator: separator) : 1
            note = text
        }
        guard note.utf16.count <= 8192 else { throw Issue.log }
        let whole = NSDecimalNumber(decimal: amount).int64Value
        let quantity: WireValue = amount == Decimal(whole) ? .integer(whole) : .string(String(describing: amount))
        guard let originalGoal = previous?.payload["goal"] ?? source.payload["goal"] else { throw ReplicaError.staleRecord }
        return .object(["habitId": .string(source.key.id), "date": .string(day.value), "value": quantity,
                        "goal": originalGoal, "details": .object(["unit": .string(unit), "log": .string(note),
                                                                  "state": .string(skip ? "skipped" : "recorded")])])
    }
}
