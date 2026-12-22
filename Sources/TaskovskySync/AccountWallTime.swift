import Foundation

/// A task time is a wall-clock value. Resolve the date and zone only when saving.
public enum AccountWallTime {
    public static func seconds(_ text: String, twelveHour: Bool) -> Int? {
        var clock = text.trimmingCharacters(in: .whitespacesAndNewlines)[...]
        var period: Int?
        if twelveHour, clock.count >= 3 {
            let suffix = clock.suffix(3)
            if let space = suffix.first, " \u{00a0}\u{202f}".contains(space) {
                switch suffix.dropFirst().uppercased() {
                case "AM": period = 0
                case "PM": period = 12
                default: return nil
                }
                clock = clock.dropLast(3)
            }
        }
        let parts = clock.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count), (1...2).contains(parts[0].utf8.count),
              parts.dropFirst().allSatisfy({ $0.utf8.count == 2 }),
              parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
              var hour = Int(parts[0]), hour < 24, let minute = Int(parts[1]), minute < 60 else { return nil }
        if let period {
            guard hour <= 12 else { return nil }
            hour = hour % 12 + period
        }
        let second = parts.count == 3 ? Int(parts[2]) ?? 60 : 0
        guard second < 60 else { return nil }
        return hour * 3600 + minute * 60 + second
    }
}
