import Foundation

public enum WireError: Error, Equatable, Sendable {
    case malformed, duplicateMember, unsafeNumber, tooLarge, unsupported(String), invalidPosition
}

/// JSON shared by the account store and transport. Missing keys stay missing.
/// Keep counters and ranks as strings until the schema establishes their type.
enum WireValue: Equatable, Sendable {
    case null, bool(Bool), integer(Int64), string(String), array([WireValue]), object([String: WireValue])

    var object: [String: WireValue]? { if case .object(let value) = self { return value }; return nil }
    var array: [WireValue]? { if case .array(let value) = self { return value }; return nil }
    var string: String? { if case .string(let value) = self { return value }; return nil }
    var integer: Int64? { if case .integer(let value) = self { return value }; return nil }
    subscript(key: String) -> WireValue? { object?[key] }

    static func parse(_ data: Data) throws -> Self {
        guard data.count <= 24 * 1024 * 1024 else { throw WireError.tooLarge }
        var reader = Reader(bytes: Array(data))
        let value = try reader.read(depth: 0)
        reader.skipWhitespace()
        guard reader.index == data.count else { throw WireError.malformed }
        return value
    }

    /// Same compact UTF-8 and UTF-16 ordinal member order as Server/Wire.cs.
    func encoded() throws -> Data {
        try encoded(forStamp: false)
    }

    func encoded(forStamp: Bool) throws -> Data {
        var out = Data()
        try write(to: &out, forStamp: forStamp)
        return out
    }

    private func write(to out: inout Data, forStamp: Bool) throws {
        switch self {
        case .null: out.append(contentsOf: "null".utf8)
        case .bool(let b): out.append(contentsOf: (b ? "true" : "false").utf8)
        case .integer(let n):
            guard n.magnitude <= 9_007_199_254_740_991 else { throw WireError.unsafeNumber }
            out.append(contentsOf: String(n).utf8)
        case .string(let s):
            out.append(34)
            if forStamp {
                // JsonNode.ToJsonString uses the default System.Text.Json
                // encoder. Non-ASCII scalars are escaped one UTF-16 unit at
                // a time, including both halves of a supplementary scalar.
                for unit in s.utf16 {
                    switch unit {
                    case 0: throw WireError.malformed
                    case 8: out.append(contentsOf: [92, 98])
                    case 9: out.append(contentsOf: [92, 116])
                    case 10: out.append(contentsOf: [92, 110])
                    case 12: out.append(contentsOf: [92, 102])
                    case 13: out.append(contentsOf: [92, 114])
                    case 92: out.append(contentsOf: [92, 92])
                    case 1...31, 34, 38, 39, 43, 60, 62, 96, 127...65535:
                        out.append(contentsOf: String(format: "\\u%04X", unit).utf8)
                    default: out.append(UInt8(unit))
                    }
                }
            } else {
                for byte in s.utf8 {
                    switch byte {
                    case 0: throw WireError.malformed
                    case 34, 92: out.append(92); out.append(byte)
                    case 8: out.append(contentsOf: [92, 98])
                    case 9: out.append(contentsOf: [92, 116])
                    case 10: out.append(contentsOf: [92, 110])
                    case 12: out.append(contentsOf: [92, 102])
                    case 13: out.append(contentsOf: [92, 114])
                    case 1...31: out.append(contentsOf: String(format: "\\u%04x", byte).utf8)
                    default: out.append(byte)
                    }
                }
            }
            out.append(34)
        case .array(let values):
            out.append(91)
            for (i, value) in values.enumerated() {
                if i > 0 { out.append(44) }
                try value.write(to: &out, forStamp: forStamp)
            }
            out.append(93)
        case .object(let fields):
            out.append(123)
            for (i, key) in fields.keys.sorted(by: { $0.utf16.lexicographicallyPrecedes($1.utf16) }).enumerated() {
                if i > 0 { out.append(44) }
                try Self.string(key).write(to: &out, forStamp: forStamp)
                out.append(58)
                try fields[key]?.write(to: &out, forStamp: forStamp)
            }
            out.append(125)
        }
    }
}

// Foundation's keyed containers have already collapsed duplicate names. Inspect
// each member before insertion, including escaped spellings of the same key.
private struct Reader {
    let bytes: [UInt8]
    var index = 0
    var next: UInt8? { index < bytes.count ? bytes[index] : nil }

    mutating func skipWhitespace() {
        while let b = next, b == 32 || b == 9 || b == 10 || b == 13 { index += 1 }
    }

    mutating func take(_ b: UInt8) -> Bool {
        guard next == b else { return false }
        index += 1
        return true
    }

    mutating func read(depth: Int) throws -> WireValue {
        skipWhitespace()
        guard depth <= 64, let b = next else { throw WireError.malformed }
        switch b {
        case 123:
            index += 1
            skipWhitespace()
            var fields: [String: WireValue] = [:]
            if take(125) { return .object(fields) }
            repeat {
                skipWhitespace()
                let key = try string()
                guard fields[key] == nil else { throw WireError.duplicateMember }
                skipWhitespace()
                guard take(58) else { throw WireError.malformed }
                fields[key] = try read(depth: depth + 1)
                skipWhitespace()
            } while take(44)
            guard take(125) else { throw WireError.malformed }
            return .object(fields)
        case 91:
            index += 1
            skipWhitespace()
            var values: [WireValue] = []
            if take(93) { return .array(values) }
            repeat {
                values.append(try read(depth: depth + 1))
                skipWhitespace()
            } while take(44)
            guard take(93) else { throw WireError.malformed }
            return .array(values)
        case 34: return .string(try string())
        case 110: return try literal("null", .null)
        case 116: return try literal("true", .bool(true))
        case 102: return try literal("false", .bool(false))
        case 45, 48...57:
            let start = index
            _ = take(45)
            if !take(48) {
                guard let digit = next, (49...57).contains(digit) else { throw WireError.malformed }
                while let d = next, (48...57).contains(d) { index += 1 }
            }
            guard index - start <= 17, let n = Int64(String(decoding: bytes[start..<index], as: UTF8.self)),
                  n.magnitude <= 9_007_199_254_740_991 else { throw WireError.unsafeNumber }
            return .integer(n)
        default: throw WireError.malformed
        }
    }

    private mutating func literal(_ text: String, _ result: WireValue) throws -> WireValue {
        guard bytes[index...].starts(with: text.utf8) else { throw WireError.malformed }
        index += text.utf8.count
        return result
    }

    private mutating func string() throws -> String {
        guard take(34) else { throw WireError.malformed }
        let start = index
        var escaped = false
        while let b = next, b >= 32 {
            index += 1
            if b == 34 {
                if escaped {
                    guard let text = try? JSONDecoder().decode(String.self, from: Data(bytes[(start - 1)..<index])),
                          !text.utf8.contains(0) else { throw WireError.malformed }
                    return text
                }
                guard let text = String(bytes: bytes[start..<(index - 1)], encoding: .utf8) else { throw WireError.malformed }
                return text
            }
            if b == 92 {
                escaped = true
                guard next != nil else { throw WireError.malformed }
                index += 1
            }
        }
        throw WireError.malformed
    }
}
