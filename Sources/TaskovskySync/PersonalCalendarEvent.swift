import Foundation

extension AccountRecord {
    /// A course or recurrence must be changed through its own editor.
    public var isSingleCalendarEvent: Bool {
        guard key.kind == "event", key.scope == .personal, schema == 3, !deleted else { return false }
        let details = payload["details"]
        return details?["archived"] != .bool(true) && details?["course"]?.object == nil &&
            details?["rule"]?.object == nil && details?["segments"]?.array?.isEmpty != false &&
            details?["exceptions"]?.array?.isEmpty != false
    }
}

public struct PersonalCalendarEvent: Sendable {
    public enum Issue: Error, Equatable { case title, missingDate, invalidEvent }

    public let session: UUID
    public let generation: String
    public let key: RecordKey
    public let original: AccountRecord?
    public var title: String
    public var date: PersonalTaskDate

    public init(in owner: AccountWorkspace, day: AccountDay, existing: AccountRecord? = nil) throws {
        guard owner.state.schema == 3, !owner.state.paused else { throw ReplicaError.staleRecord }
        if let existing {
            guard existing.isSingleCalendarEvent, existing.key.profile == owner.profile,
                  owner.state.records[existing.key]?.payload == existing.payload else {
                throw ReplicaError.staleRecord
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
    }

    func payload() throws -> WireValue {
        let contract = try Contract.load(3)
        guard contract.accepts("Title", .string(title)) else { throw Issue.title }
        var fields = original?.payload.object ?? ["sortOrder": .string("0")]
        fields["title"] = .string(title)
        try date.applyEvent(key, source: original?.payload, fields: &fields)
        let result = WireValue.object(fields)
        guard contract.acceptsPayload("event", result) else { throw Issue.invalidEvent }
        return result
    }
}
