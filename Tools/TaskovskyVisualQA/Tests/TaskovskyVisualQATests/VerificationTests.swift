import XCTest
import AppKit
@testable import TaskovskyVisualQA

final class VerificationTests: XCTestCase {
    private var example: [String] {
        ["taskovsky", "56", "11,12", "1440x900@1", "TIME1-01/staged", "en-US", "1",
         String(repeating: "a", count: 64), String(repeating: "b", count: 40), "--private-qa"]
    }

    func testOnlyKnownTargetsAndReviewedInputs() throws {
        let request = try CaptureRequest(example)
        XCTAssertEqual(request.target.bundle, "local.taskovsky.mac")
        XCTAssertEqual(request.ids, [11, 12])
        XCTAssertEqual(request.dimensions.pixels.width, 1440)
        for (field, replacement) in [(0, "desktop"), (1, "0"), (2, "11,11"), (2, "12,0"), (2, "12,"),
                                      (3, "1440x900@3"), (4, "../../escape"), (4, "TIME1-01/staged\n"),
                                      (5, "unknown"), (6, "3"), (7, "unreviewed"), (8, "main"), (9, "")] {
            var invalid = example
            invalid[field] = replacement
            XCTAssertThrowsError(try CaptureRequest(invalid), "\(field)")
        }
        XCTAssertThrowsError(try Command(["capture"] + example.dropLast()))
        XCTAssertThrowsError(try Command(["windows", "finder"]))
        XCTAssertThrowsError(try Command(["request"]))
        XCTAssertNoThrow(try Command(["status"]))
        XCTAssertNoThrow(try Command(["self-test"]))
        XCTAssertNoThrow(try Command(["self-test", "1"]))
        XCTAssertNoThrow(try Command(["self-test", "2"]))
        XCTAssertThrowsError(try Command(["self-test", "3"]))
        XCTAssertNoThrow(try Command(["windows", "ticktick"]))
        XCTAssertNoThrow(try Command(["capture"] + example))
    }

    func testDimensionsRejectResizingAndOverflow() throws {
        let dims = try Dimensions("1024x768@2")
        XCTAssertEqual(dims.pixels, CGSize(width: 2048, height: 1536))
        for bad in ["0x1@1", "1x1@0", "1x1@1x", "1@1@1", "01x1@1", "-1x2@1",
                    "99x9223372036854775807@2", "8192x8192@2"] {
            XCTAssertThrowsError(try Dimensions(bad))
        }
        XCTAssertThrowsError(try dims.check(CGRect(x: 0.5, y: 0, width: 1024, height: 768), scale: 2))
    }

    func testPinnedReference() throws {
        XCTAssertNoThrow(try Target.ticktick.validate(version: "8.2.20", build: "922"))
        XCTAssertThrowsError(try Target.ticktick.validate(version: "8.2.20", build: "923"))
        XCTAssertThrowsError(try Target.ticktick.validate(version: "8.2.21", build: "922"))
        XCTAssertThrowsError(try Target.ticktick.validate(version: nil, build: nil))
    }

    func testWindowOwnershipBoundsScaleAndCompanion() throws {
        let main = WindowInfo(id: 11, pid: 56, frame: CGRect(x: -1500, y: 15, width: 1440, height: 900), layer: 0)
        let panel = WindowInfo(id: 12, pid: 56, frame: CGRect(x: -930, y: 90, width: 310, height: 510), layer: 8)
        let display = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let request = try CaptureRequest(example)
        let foreign = WindowInfo(id: 12, pid: 128, frame: panel.frame, layer: 0)
        let another = WindowInfo(id: 14, pid: 56, frame: panel.frame, layer: 0)
        XCTAssertEqual(try request.resolve([panel, main], scale: 1, display: display), [main, panel])
        XCTAssertThrowsError(try request.resolve([main], scale: 1, display: display))
        XCTAssertThrowsError(try request.resolve([main, foreign], scale: 1, display: display))
        XCTAssertThrowsError(try request.resolve([main, panel, another], scale: 1, display: display))
        XCTAssertThrowsError(try request.resolve([main, panel], scale: 2, display: display))
        XCTAssertThrowsError(try request.resolve([main, panel], scale: 1, display: display.offsetBy(dx: 500, dy: 0)))
        let overflow = WindowInfo(id: 12, pid: 56, frame: panel.frame.offsetBy(dx: 580, dy: 0), layer: 8)
        XCTAssertThrowsError(try request.resolve([main, overflow], scale: 1, display: display))
    }

    private func image(alpha: CGFloat) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: 40, height: 25, bitsPerComponent: 8, bytesPerRow: 160,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0.95, green: 0.05, blue: 0.2, alpha: alpha)
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 25))
        return try XCTUnwrap(context.makeImage())
    }

    func testOpaqueLosslessFrames() throws {
        let size = CGSize(width: 40, height: 25)
        let frame = try Frame(image(alpha: 1), expected: size)
        XCTAssertEqual(Array(frame.png.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
        XCTAssertEqual(frame.digest.count, 64)
        XCTAssertThrowsError(try Frame(image(alpha: 0.5), expected: size)) { error in
            XCTAssertTrue(error.localizedDescription.contains("Nonopaque pixels 1000"))
            XCTAssertTrue(error.localizedDescription.contains("x 0…39, y 0…24"))
        }
        XCTAssertThrowsError(try Frame(image(alpha: 1), expected: CGSize(width: 20, height: 25)))
    }

    func testRejectedPixelsUseTopLeftNativeCoordinatesAndExcludeOpaqueInterior() throws {
        let width = 9, height = 7
        let size = CGSize(width: width, height: height)
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for index in stride(from: 3, to: rgba.count, by: 4) { rgba[index] = 255 }
        func check(_ report: String) throws {
            let bytes = try XCTUnwrap(CGDataProvider(data: Data(rgba) as CFData))
            let source = try XCTUnwrap(CGImage(width: width, height: height, bitsPerComponent: 8,
                bitsPerPixel: 32, bytesPerRow: 4 * width, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: bytes, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
            XCTAssertThrowsError(try Frame(source, expected: size)) { error in
                XCTAssertEqual(error.localizedDescription, "Capture rejected. Nonopaque pixels \(report) from top left.")
            }
        }
        rgba[4 * (width + 6) + 3] = 254
        try check("1, alpha 254…254, inclusive bounds x 6…6, y 1…1")
        rgba[4 * (3 * width + 2) + 3] = 0
        rgba[4 * (2 * width + 3) + 3] = 91
        try check("3, alpha 0…254, inclusive bounds x 2…6, y 1…3")
    }

    func testOwnerOnlyStorageNoReuseOrLinks() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: base, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: base) }
        let root = base.appendingPathComponent("private")
        let frame = try Frame(image(alpha: 1), expected: .init(width: 40, height: 25))
        let output = try EvidenceStore.save([frame], metadata: ["sample"], root: root)
        XCTAssertNotEqual(output, try EvidenceStore.save([frame], metadata: ["sample"], root: root))
        let file = output.appendingPathComponent("frame-1.png")
        XCTAssertEqual(try Data(contentsOf: file), frame.png)
        for item in [root, output, file, output.appendingPathComponent("capture.json")] {
            let attributes = try fm.attributesOfItem(atPath: item.path)
            let mode = try XCTUnwrap(attributes[.posixPermissions] as? Int)
            XCTAssertEqual(mode & 0o077, 0)
        }
        let link = base.appendingPathComponent("link")
        try fm.createSymbolicLink(at: link, withDestinationURL: root)
        XCTAssertThrowsError(try EvidenceStore.save([frame], metadata: ["link"], root: link))
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)
        XCTAssertThrowsError(try EvidenceStore.save([frame], metadata: ["unsafe"], root: root))
    }
}
