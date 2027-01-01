import Foundation
import CoreGraphics
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

struct Frame {
    let png: Data
    let width, height: Int
    var digest: String { SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined() }

    init(_ image: CGImage, expected: CGSize) throws {
        guard image.width == Int(expected.width), image.height == Int(expected.height) else {
            throw QAError("Unexpected pixel bounds. No resizing is allowed.")
        }
        width = image.width
        height = image.height
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw QAError("Cannot prepare a PNG.")
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest),
              let source = CGImageSourceCreateWithData(data, nil),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              CGImageSourceGetCount(source) == 1,
              let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil),
              decoded.width == width && decoded.height == height else { throw QAError("Invalid PNG result.") }
        let pixels = try Self.rgba(decoded)
        guard stride(from: 3, to: pixels.count, by: 4).allSatisfy({ pixels[$0] == 255 }) else {
            throw QAError("The window has transparent pixels. Use an opaque capture background.")
        }
        guard try Self.rgba(image) == pixels else { throw QAError("PNG did not preserve the original pixels.") }
        png = data as Data
    }

    static func rgba(_ image: CGImage) throws -> [UInt8] {
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        try pixels.withUnsafeMutableBytes { bytes in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 4 * width, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                          CGBitmapInfo.byteOrder32Big.rawValue) else {
                throw QAError("Unable to inspect the sRGB capture.")
            }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return pixels
    }
}

struct EvidenceStore {
    static var home: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Taskovsky Visual QA", isDirectory: true)
    }

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }

    static func save<T: Encodable>(_ frames: [Frame], metadata: T, root: URL = home) throws -> URL {
        let fm = FileManager.default
        let attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        if !fm.fileExists(atPath: root.path) {
            try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: attributes)
        }
        let info = try fm.attributesOfItem(atPath: root.path)
        guard info[.type] as? FileAttributeType == .typeDirectory,
              info[.ownerAccountID] as? UInt32 == getuid(),
              info[.posixPermissions] as? Int == 0o700 else {
            throw QAError("The local capture directory must be private, owned by you and not a symbolic link.")
        }
        let path = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: path, withIntermediateDirectories: false, attributes: attributes)
        func write(_ data: Data, _ file: String) throws {
            let url = path.appendingPathComponent(file)
            try data.write(to: url, options: .withoutOverwriting)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
        do {
            for (i, frame) in frames.enumerated() { try write(frame.png, "frame-\(i + 1).png") }
            try write(encode(metadata), "capture.json")
            return path
        } catch {
            try? fm.removeItem(at: path)
            throw error
        }
    }
}
