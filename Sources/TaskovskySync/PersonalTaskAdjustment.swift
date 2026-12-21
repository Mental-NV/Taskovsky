import Foundation

/// Input for the schedule adjustment dialog. Custom fields are untrusted text
/// until the same validation used for preview and Apply has succeeded.
public struct PersonalTaskAdjustment: Equatable, Sendable {
    public enum Kind: Sendable { case duration, shift }
    public enum Unit: CaseIterable, Sendable {
        case minutes, hours, days, weeks
        var scale: (limit: Int, factor: Int) {
            switch self {
            case .minutes: (59, 1)
            case .hours: (23, 60)
            case .days: (30, 1440)
            case .weeks: (8, 10080)
            }
        }
    }
    public enum Field: Sendable { case amount, days, hours, minutes }
    public struct Invalid: Error {
        public let field: Field
        public let range: ClosedRange<Int>
    }
    public let kind: Kind
    public var advance = false
    public var preset: Int?
    public var amount = "1"
    public var unit = Unit.days
    public var days: String
    public var hours: String
    public var minutes: String

    public static func presets(allDay: Bool) -> [Int] {
        allDay ? [1440, 10080] : [15, 30, 60, 120, 1440, 10080]
    }

    public init(_ kind: Kind, for draft: PersonalTaskDate) {
        self.kind = kind
        let span: Int
        if let a = draft.start, let b = draft.due {
            span = max(0, b.total - a.total) / 60 + (draft.allDay ? 1440 : 0)
        } else {
            span = draft.allDay ? 1440 : 60
        }
        days = String(span / 1440)
        hours = String(span / 60 % 24)
        minutes = String(span % 60)
        let suggested = kind == .duration ? span : 1440
        preset = Self.presets(allDay: draft.allDay).contains(suggested) ? suggested : nil
    }

    func minutes(allDay: Bool) throws -> Int {
        func read(_ text: String, _ field: Field, _ range: ClosedRange<Int>) throws -> Int {
            guard text.utf8.allSatisfy({ (48...57).contains($0) }),
                  let n = Int(text), range.contains(n) else { throw Invalid(field: field, range: range) }
            return n
        }
        let value: Int
        if let preset {
            guard Self.presets(allDay: allDay).contains(preset) else { throw PersonalTaskDate.Issue.invalidRange }
            value = preset
        } else if kind == .shift {
            guard !allDay || unit == .days || unit == .weeks else { throw PersonalTaskDate.Issue.invalidRange }
            value = try read(amount, .amount, 1...unit.scale.limit) * unit.scale.factor
        } else {
            let dayMinutes = try read(days, .days, (allDay ? 1 : 0)...3652059) * 1440
            if allDay { return dayMinutes }
            let h = try read(hours, .hours, 0...23)
            let m = try read(minutes, .minutes, 0...59)
            return max(5, dayMinutes + h * 60 + m)
        }
        return kind == .shift && advance ? -value : value
    }
}
