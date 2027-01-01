import Foundation

extension AccountRecord {
    public var isEditableCalendarEvent: Bool { isSingleCalendarEvent || eventIndex != nil }

    public func eventOccurrence(_ index: Int) -> AccountRecord? {
        guard key.kind == "event", key.scope == .personal, schema == 3, !deleted, eventIndex == nil,
              payload["details"]?["archived"] == .bool(false), !isSingleCalendarEvent,
              let series = try? PersonalEventSeries(payload), !series.archived.contains(index),
              let fields = series.at(index) else { return nil }
        return .init(event: self, index: index, fields: fields)
    }

    /// A course or recurrence must be changed through its own editor.
    public var isSingleCalendarEvent: Bool {
        guard key.kind == "event", key.scope == .personal, schema == 3, !deleted, eventIndex == nil else { return false }
        let details = payload["details"]
        return details?["archived"] != .bool(true) && details?["course"]?.object == nil &&
            details?["rule"]?.object == nil && details?["segments"]?.array?.isEmpty != false &&
            details?["exceptions"]?.array?.isEmpty != false
    }
}

public struct PersonalCalendarEvent: Sendable {
    public enum Issue: Error, Equatable { case title, missingDate, invalidEvent, invalidRule, scope }
    public typealias Scope = PersonalOccurrenceEdit.Scope
    public struct Proposal: Sendable {
        public let before: AccountDay?
        public let after: AccountDay?
        public let scopes: [Scope]
    }
    private enum Action: Sendable { case edit(Scope?), archive(Bool), remove }

    public let session: UUID
    public let generation: String
    public let key: RecordKey
    public let original: AccountRecord?
    public var title: String
    public var date: PersonalTaskDate
    public var repetition: PersonalTaskRepeat?
    private let initialRule: PersonalTaskRepeat?
    private var action: Action = .edit(nil)

    public init(in owner: AccountWorkspace, day: AccountDay, existing: AccountRecord? = nil) throws {
        try self.init(in: owner, day: day, existing: existing, restoring: false)
    }

    private init(in owner: AccountWorkspace, day: AccountDay, existing: AccountRecord?, restoring: Bool) throws {
        guard owner.state.schema == 3, !owner.state.paused else { throw ReplicaError.staleRecord }
        if let existing {
            guard existing.key.profile == owner.profile, existing.key.kind == "event", existing.key.scope == .personal,
                  let root = owner.state.records[existing.key], !root.deleted, root.schema == 3,
                  root.payload["details"]?["course"]?.object == nil,
                  try root.payload.encoded() == (existing.eventSource ?? existing.payload).encoded() else {
                throw ReplicaError.staleRecord
            }
            if let index = existing.eventIndex {
                let series = try PersonalEventSeries(root.payload)
                guard series.archived.contains(index) == restoring, root.payload["details"]?["archived"] == .bool(false),
                      let fields = series.at(index),
                      try fields.encoded() == PersonalEventSeries.fields(existing.payload).encoded() else {
                    throw ReplicaError.staleRecord
                }
                repetition = try series.part(at: index).rule
            } else {
                guard restoring ? root.payload["details"]?["archived"] == .bool(true) : root.isSingleCalendarEvent
                else { throw ReplicaError.staleRecord }
            }
            key = existing.key
        } else {
            key = try RecordKey(profile: owner.profile, scope: .personal, kind: "event", id: UUID().uuidString.lowercased())
        }
        original = existing
        session = owner.session
        generation = owner.state.generation
        title = existing?.title ?? ""
        date = try PersonalTaskDate(event: key, source: existing?.payload, day: day)
        initialRule = repetition
        if restoring { action = .archive(false) }
    }

    public static func archived(in owner: AccountWorkspace) -> [Self] {
        var rows: [Self] = []
        func add(_ row: AccountRecord) {
            guard let day = PersonalEventSeries.day(row.payload["schedule"]),
                  let draft = try? Self(in: owner, day: day, existing: row, restoring: true) else { return }
            rows.append(draft)
        }
        for root in owner.state.records.values where root.key.kind == "event" && !root.deleted &&
            root.key.scope == .personal && root.payload["details"]?["course"]?.object == nil {
            if root.payload["details"]?["archived"] == .bool(true) { add(root); continue }
            guard root.payload["details"]?["archivedIndexes"] != nil,
                  let series = try? PersonalEventSeries(root.payload) else { continue }
            for index in series.archived.sorted() {
                if let fields = series.at(index) { add(.init(event: root, index: index, fields: fields)) }
            }
        }
        return rows.sorted { ($0.key.id, $0.original?.eventIndex ?? -1) < ($1.key.id, $1.original?.eventIndex ?? -1) }
    }

    public func archiving() -> Self {
        var copy = self
        copy.action = .archive(true)
        return copy
    }

    public func removingOccurrence() -> Self {
        var copy = self
        copy.action = .remove
        return copy
    }

    public func choosing(_ scope: Scope) -> Self {
        var copy = self
        copy.action = .edit(scope)
        return copy
    }

    private var ruleChange: WireValue? {
        guard initialRule != repetition else { return nil }
        return repetition.map { .object($0.ruleFields) } ?? .null
    }

    private func proposedFields() throws -> WireValue {
        let contract = try Contract.load(3)
        guard contract.accepts("Title", .string(title)) else { throw Issue.title }
        var fields: [String: WireValue] = ["title": .string(title)]
        try date.applyEvent(key, source: original?.payload, fields: &fields)
        guard contract.accepts("EventFields", .object(fields)) else { throw Issue.invalidEvent }
        if let repetition, ruleChange != nil {
            guard repetition.anchor == .scheduled, fields["schedule"]?["start"]?.string != nil else { throw Issue.invalidRule }
        }
        return .object(fields)
    }

    public func proposal() throws -> Proposal? {
        let proposed = try proposedFields()
        guard let original, let index = original.eventIndex, let source = original.eventSource else { return nil }
        let fields = try PersonalEventSeries.fields(original.payload)
        if ruleChange == nil, try proposed.encoded() == fields.encoded() { return nil }
        let part = try PersonalEventSeries(source).part(at: index)
        let old = fields["schedule"], new = proposed["schedule"]
        let choices = try PersonalOccurrenceEdit.choices(old: old, new: new, keep: ruleChange == nil,
                                                         future: index != part.start, calendar: true)
        return Proposal(before: PersonalEventSeries.day(old), after: PersonalEventSeries.day(new), scopes: choices)
    }

    func payload() throws -> WireValue {
        let result: WireValue
        switch action {
        case .archive(let flag):
            guard let original else { throw Issue.invalidEvent }
            result = try PersonalEventSeries(original.eventSource ?? original.payload).archive(original.eventIndex, to: flag)
        case .remove:
            guard let index = original?.eventIndex, let source = original?.eventSource else { throw Issue.scope }
            result = try PersonalEventSeries(source).revise(index, proposed: .null, scope: .this, change: nil)
        case .edit(let scope):
            if let index = original?.eventIndex, let source = original?.eventSource {
                guard let proposal = try proposal() else { return source }
                guard let scope, proposal.scopes.contains(scope) else { throw Issue.scope }
                result = try PersonalEventSeries(source).revise(index, proposed: proposedFields(),
                                                                scope: scope, change: ruleChange)
            } else {
                guard scope == nil else { throw Issue.scope }
                var fields = original?.payload.object ?? ["sortOrder": .string("0")]
                fields.merge(try proposedFields().object ?? [:]) { _, value in value }
                if let change = ruleChange {
                    var details = fields["details"]?.object ?? PersonalEventSeries.emptyDetails
                    details["rule"] = PersonalEventSeries.prepareRule(change, fields: &fields)
                    fields["details"] = .object(details)
                }
                result = .object(fields)
            }
        }
        guard try Contract.load(3).acceptsPayload("event", result) else { throw Issue.invalidEvent }
        _ = try PersonalEventSeries(result)
        return result
    }
}
