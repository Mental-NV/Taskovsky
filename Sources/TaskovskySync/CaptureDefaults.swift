import Foundation

/// A snapshot of both preferences. Preserve any fields which this form does
/// not edit and compare both payloads again inside the replica transaction.
public struct CaptureDefaults: Sendable {
    public enum DateChoice: String, CaseIterable, Sendable {
        case none, today, tomorrow, dayAfterTomorrow, nextWeek
    }
    public enum DateMode: String, CaseIterable, Sendable { case date, duration }
    public enum Placement: String, CaseIterable, Sendable { case top, bottom }
    public enum Issue: Error, Equatable, Sendable { case duration, stale }

    let profile: ProfileID
    let generation: String
    let original: WireValue?
    let originalPriority: WireValue?
    let inbox: String
    public let session: UUID
    public let supportsPlacement: Bool
    public let supportsDateMode: Bool
    public var destination: String
    public var priority: CapturePriority
    public var date: DateChoice
    public var usesDuration: Bool
    public var minutes: String
    public var timedReminder: Int64?
    public var allDayReminder: Int64?
    public var tags: [String]
    public var placement: Placement
    public var overduePlacement: Placement
    public var dateMode: DateMode { didSet { changedMode = true } }
    private var changedMode = false

    public init?(_ workspace: AccountWorkspace) {
        guard workspace.state.schema == 3, !workspace.state.paused,
              let target = PersonalLists(workspace).defaultProjectID else { return nil }
        profile = workspace.profile
        generation = workspace.state.generation
        session = workspace.session
        inbox = workspace.inbox
        original = workspace.preferencePayload("captureDefaults")
        originalPriority = workspace.preferencePayload("defaultPriority")
        let fields = original?["value"]
        supportsPlacement = workspace.supportsPlacement
        supportsDateMode = workspace.supportsCaptureDateMode
        destination = target
        priority = workspace.defaultPriority
        date = fields?["date"]?.string.flatMap(DateChoice.init(rawValue:)) ?? .none
        usesDuration = fields?["durationMinutes"]?.integer != nil
        minutes = String(fields?["durationMinutes"]?.integer ?? 60)
        timedReminder = fields?["timedReminder"]?.integer
        allDayReminder = fields?["allDayReminder"]?.integer
        tags = workspace.inheritedTags.map { $0.key.id }
        placement = fields?["placement"]?.string.flatMap(Placement.init(rawValue:)) ?? .top
        overduePlacement = fields?["overduePlacement"]?.string.flatMap(Placement.init(rawValue:)) ?? .top
        dateMode = fields?["dateMode"]?.string.flatMap(DateMode.init(rawValue:)) ?? (usesDuration ? .duration : .date)
    }

    public mutating func reset() {
        destination = inbox
        priority = .none
        date = .none
        usesDuration = false
        minutes = "60"
        timedReminder = 0
        allDayReminder = nil
        tags = []
        placement = .top
        dateMode = .date
        // ResetTaskDefaults deliberately keeps the overdue order.
    }

    public func duration() throws -> Int64? {
        guard usesDuration else { return nil }
        guard minutes.utf8.allSatisfy({ (48...57).contains($0) }), let number = Int64(minutes),
              (1...525600).contains(number) else { throw Issue.duration }
        return number
    }

    func payload() throws -> WireValue {
        var fields = original?["value"]?.object ?? ["recognizeDate": .bool(true)]
        fields["projectId"] = destination == inbox ? .null : .string(destination)
        fields["date"] = .string(date.rawValue)
        fields["durationMinutes"] = try duration().map(WireValue.integer) ?? .null
        if supportsDateMode && (changedMode || fields["dateMode"] != nil) { fields["dateMode"] = .string(dateMode.rawValue) }
        fields["timedReminder"] = timedReminder.map(WireValue.integer) ?? .null
        fields["allDayReminder"] = allDayReminder.map(WireValue.integer) ?? .null
        fields["tagIds"] = .array(tags.map(WireValue.string))
        if supportsPlacement {
            fields["placement"] = .string(placement.rawValue)
            fields["overduePlacement"] = .string(overduePlacement.rawValue)
        }
        return .object(["key": .string("captureDefaults"), "value": .object(fields)])
    }

    static func day(_ fields: WireValue?, today: AccountDay) -> AccountDay? {
        switch fields?["date"]?.string {
        case "today": return today
        case "tomorrow": return today.adding(days: 1)
        case "dayAfterTomorrow": return today.adding(days: 2)
        case "nextWeek": return today.adding(days: 7)
        default:
            if let duration = fields?["durationMinutes"]?.integer, !duration.isMultiple(of: 1440) { return today }
            return nil
        }
    }
}

extension AccountWorkspace {
    func preferencePayload(_ name: String) -> WireValue? {
        guard let key = try? RecordKey(profile: profile, scope: .personal, kind: "preference", id: name) else { return nil }
        return state.records[key]?.payload
    }

    public var hasDefaultDayReminder: Bool {
        preferencePayload("captureDefaults")?["value"]?["allDayReminder"]?.integer != nil
    }

    public var inheritedTags: [CaptureReference] {
        let ids = preferencePayload("captureDefaults")?["value"]?["tagIds"]?.array ?? []
        return ids.compactMap { id in
            guard let name = id.string,
                  let key = try? RecordKey(profile: profile, scope: .personal, kind: "tag", id: name),
                  let record = state.records[key] else { return nil }
            return CaptureReference(record, generation: state.generation, russian: false)
        }
    }

    public func captureDay(_ draft: CaptureDraft, today: AccountDay) -> AccountDay? {
        draft.day ?? (draft.repetition != nil ? today : draft.ignoresDefaultDay ? nil : CaptureDefaults.day(preferencePayload("captureDefaults")?["value"], today: today))
    }
}
