import Foundation

/// One editor for the dated subset. Mixed all-day and timed shifts use whole days only.
public struct PersonalBatchShift: Sendable {
    public let selection: PersonalBatchSelection
    private let drafts: [PersonalTaskDate]
    public let includesAllDay: Bool
    public let commonZone: String?
    public var count: Int { drafts.count }
    public var initial: PersonalTaskAdjustment { PersonalTaskAdjustment(.shift, for: drafts[0]) }

    public init?(_ selection: PersonalBatchSelection) {
        let items = selection.dated
        guard !items.isEmpty, let dates = try? items.map({ try PersonalTaskDate(shifting: $0) }) else { return nil }
        self.selection = selection
        drafts = dates
        includesAllDay = dates.contains(where: \.allDay)
        let zone = dates[0].zone
        commonZone = !includesAllDay && dates.allSatisfy { $0.zone == zone } ? zone : nil
    }

    public enum Preview: Sendable {
        case single(PersonalTaskDate)
        case multiple(count: Int, minutes: Int)
    }

    public func preview(_ input: PersonalTaskAdjustment) throws -> Preview {
        guard input.kind == .shift else { throw PersonalTaskDate.Issue.invalidRange }
        let minutes = try input.minutes(allDay: includesAllDay)
        if count == 1 { return .single(try drafts[0].adjusted(by: input)) }
        // A multi-row preview describes the amount. Apply validates every endpoint.
        return .multiple(count: count, minutes: minutes)
    }

    public func prepare(_ input: PersonalTaskAdjustment) throws -> Change {
        _ = try preview(input)
        let items = selection.dated
        var images = [RecordKey: WireValue]()
        for (item, draft) in zip(items, drafts) {
            guard var fields = item.payload.object else { throw ReplicaError.staleRecord }
            try draft.adjusted(by: input).apply(to: item, fields: &fields)
            if item.payload != .object(fields) { images[item.key] = .object(fields) }
        }
        return Change(selection: selection, images: images)
    }

    public struct Change: Sendable {
        let selection: PersonalBatchSelection
        fileprivate let images: [RecordKey: WireValue]
        public var session: UUID { selection.session }
        public var keys: Set<RecordKey> { Set(images.keys) }

        func changes(in state: ReplicaSnapshot, undo: Bool) throws -> [(AccountRecord, WireValue)] {
            guard state.schema == 3, !state.paused, state.generation == selection.generation else {
                throw ReplicaError.staleRecord
            }
            // Undo concerns only changed rows. New edits to unaffected peers must survive it.
            let checked = selection.selection.filter { undo ? images[$0.key] != nil : $0.occurrence == nil }
            let writable = PersonalBatchSelection.writable(checked, in: state)
            let ordinary = PersonalBatchSelection.ordinary(writable, in: state)
            guard Set(ordinary.map(\.key)) == (undo ? keys : selection.dateKeys) else { throw ReplicaError.staleRecord }
            var changes = [(AccountRecord, WireValue)]()
            for original in checked {
                let image = images[original.key]
                let expected = undo ? (image ?? original.payload) : original.payload
                guard let record = state.records[original.key], record.schema == 3, !record.deleted,
                      try record.payload.encoded() == expected.encoded() else { throw ReplicaError.staleRecord }
                if let image { changes.append((record, undo ? original.payload : image)) }
            }
            return changes
        }
    }
}
