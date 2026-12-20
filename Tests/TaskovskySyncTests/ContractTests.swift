import Foundation
import XCTest
@testable import TaskovskySync

func fixture(_ name: String) throws -> Data {
    try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")))
}

func profile() throws -> ProfileID {
    try ProfileID(origin: ServerOrigin("https://one.example.invalid"), account: UUID())
}

final class ContractTests: XCTestCase {
    func testPinnedSwiftVectors() throws {
        let contract = try Contract.load(1)
        // The vector file itself includes an intentionally unsafe JSON number.
        let rows = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture("vectors")) as? [[String: Any]])
        XCTAssertEqual(rows.count, 104)
        for row in rows {
            let id = try XCTUnwrap(row["id"] as? String)
            let name = try XCTUnwrap(row["schema"] as? String)
            let bytes = try JSONSerialization.data(withJSONObject: XCTUnwrap(row["value"]), options: .fragmentsAllowed)
            let valid = try XCTUnwrap(row["valid"] as? Bool)
            let input = try? WireValue.parse(bytes)
            XCTAssertEqual(input.map { contract.accepts(name, $0) } ?? false, valid, id)
            if valid {
                let data = try XCTUnwrap(input).encoded()
                XCTAssertEqual(try WireValue.parse(data).encoded(), data, id)
            }
        }
    }

    func testAllServerImagesAndVersionIsolation() throws {
        let user = try profile()
        for (name, version) in [("v1", Int64(1)), ("v2", 2), ("populated", 3)] {
            let page = try WireValue.parse(fixture(name))
            for n in 1...3 { XCTAssertEqual(try Contract.load(Int64(n)).accepts("Snapshot", page), n == version) }
            let items = try XCTUnwrap(page["entities"]?.array)
            let contract = try Contract.load(version)
            XCTAssertEqual(Set(items.compactMap { $0["kind"]?.string }).count, version == 3 ? 19 : 1)
            for image in items {
                let record = try AccountRecord(image: image, profile: user, contract: contract)
                let put = try Mutation(key: record.key, schema: version, base: record.version, operation: .put, payload: record.payload)
                let received = try WireValue.parse(put.bytes)
                XCTAssertEqual(try received["payload"]?.encoded(), try record.payload.encoded(), record.key.kind)
                var extra = try XCTUnwrap(record.payload.object)
                extra["unrecognized"] = .null
                XCTAssertFalse(contract.acceptsPayload(record.key.kind, .object(extra)), record.key.kind)
                for key in contractKeys(record.key.kind) {
                    var missing = try XCTUnwrap(record.payload.object)
                    missing.removeValue(forKey: key)
                    XCTAssertFalse(contract.acceptsPayload(record.key.kind, .object(missing)), key)
                }
            }
        }
        XCTAssertThrowsError(try Contract.load(4))
    }

    private func contractKeys(_ kind: String) -> [String] {
        switch kind {
        case "task": return ["completedAt", "schedule", "projectId"]
        case "project": return ["color", "isInbox"]
        default: return []
        }
    }

    func testRetitlePreservesExactBytesAndPresence() throws {
        let images = try XCTUnwrap(WireValue.parse(fixture("populated"))["entities"]?.array)
        let contract = try Contract.load(3)
        for id in ["A-root", "A-note", "A-Inbox", "A-trash"] {
            let image = try XCTUnwrap(images.first { $0["entityId"] == .string(id) })
            let record = try AccountRecord(image: image, profile: profile(), contract: contract)
            XCTAssertThrowsError(try record.retitled(" \t\r\n"))
            if id == "A-trash" { XCTAssertThrowsError(try record.retitled("x")); continue }
            if id == "A-root" {
                XCTAssertEqual(record.rank, 9_007_199_254_740_993)
                XCTAssertTrue(record.content?.utf8.contains(13) == true)
            }
            let title = "e\u{301} / 📷"
            let mutation = try WireValue.parse(record.retitled(title).bytes)
            XCTAssertEqual(mutation["entityId"], .string(id))
            XCTAssertEqual(mutation["baseVersion"], image["version"])
            var expected = try XCTUnwrap(record.payload.object)
            expected["title"] = .string(title)
            XCTAssertEqual(try mutation["payload"]?.encoded(), try WireValue.object(expected).encoded())
        }
    }

    func testStrictReader() throws {
        for invalid in [#"{"x":1,"\u0078":2}"#, #"[{"k":0,"k":1}]"#, #""\uD800""#, #""\u0000""#,
                        #"{"\u0000":false}"#, #"{"a":1,}"#, "[1,]", "true false", "01", "-",
                        "9007199254740992", "-9007199254740992", "1.000000000000000001", "2e-7"] {
            XCTAssertThrowsError(try WireValue.parse(Data(invalid.utf8)), invalid)
        }
        XCTAssertThrowsError(try WireValue.parse(Data([34, 0xFF, 34])))
        XCTAssertThrowsError(try WireValue.parse(Data(repeating: 91, count: 200)))
        XCTAssertThrowsError(try WireValue.parse(Data(repeating: 0, count: 24 * 1024 * 1024 + 1)))
        let original = #"{"d":null,"b":false,"a":"\uD83C\uDF32\r\n\/","c":9007199254740991}"#
        let expected = #"{"a":"🌲\r\n/","b":false,"c":9007199254740991,"d":null}"#
        XCTAssertEqual(try WireValue.parse(Data(original.utf8)).encoded(), Data(expected.utf8))
    }

    func testOriginAndScope() throws {
        for (input, expected) in [("HTTPS://EXAMPLE.org:443/", "https://example.org"),
                                  ("https://пример.рф", "https://xn--e1afmkfd.xn--p1ai"),
                                  ("http://[::1]:1234", "http://[::1]:1234"),
                                  ("http://LOCALHOST:80", "http://localhost")] {
            XCTAssertEqual(try ServerOrigin(input).value, expected)
        }
        for input in ["", "http://example.org", "http://127.1", "http://127.0.0.2", "http://localhost.evil",
                      "https://user@host", "https://host?", "https://host/#", "https://host/..", "https://host:70000",
                      "https://host:0", "https://host:", "https://host\\a", "https://host\n", "https://%61"] {
            XCTAssertThrowsError(try ServerOrigin(input), input)
        }
        let user = try profile()
        func key(_ id: String, _ scope: RecordKey.Scope = .personal) throws -> RecordKey {
            try RecordKey(profile: user, scope: scope, kind: "task", id: id)
        }
        let shared = try key("A", .shared(list: UUID()))
        XCTAssertNotEqual(try key("A"), shared)
        XCTAssertNotEqual(try key("A"), try key("a"))
        XCTAssertThrowsError(try key("A\n"))
        XCTAssertThrowsError(try key("shared/list/A"))
        XCTAssertThrowsError(try Mutation(key: shared, schema: 3, base: 2, operation: .delete, payload: .null))
    }

    func testSpecialOperationsRequireCorrectShapeVersionScopeAndBase() throws {
        let user = try profile()
        let key = try RecordKey(profile: user, scope: .personal, kind: "series", id: "A-daily")
        let skip = WireValue.object(["occurrenceKey": .string("1"), "skippedAt": .string("2026-03-02T14:00:00Z")])
        let m = try Mutation(key: key, schema: 3, base: 1, operation: .skipOccurrence, payload: skip)
        XCTAssertEqual(try WireValue.parse(m.bytes)["payload"], skip)
        for op in Mutation.Operation.allCases where op.target != nil && op != .purgeTrashedSeries {
            let target = try RecordKey(profile: user, scope: .personal, kind: XCTUnwrap(op.target), id: "x")
            XCTAssertThrowsError(try Mutation(key: target, schema: 3, base: op == .copySeries ? nil : 1, operation: op, payload: .object([:])))
        }
        XCTAssertThrowsError(try Mutation(key: key, schema: 2, base: 1, operation: .skipOccurrence, payload: skip))
        XCTAssertThrowsError(try Mutation(key: key, schema: 3, base: nil, operation: .skipOccurrence, payload: skip))
        let dep = UUID()
        XCTAssertThrowsError(try Mutation(key: key, schema: 3, base: 1, operation: .skipOccurrence, payload: skip, dependencies: [dep, dep]))
    }
}
