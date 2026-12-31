// Compare opaque, unmasked Mac content captures at the same scale and bounds.
import CoreGraphics
import Foundation
import ImageIO

struct Frame {
    let width: Int
    let height: Int
    let rgba: [UInt8]

    init(width: Int, height: Int, rgba: [UInt8]) {
        self.width = width
        self.height = height
        self.rgba = rgba
    }

    init(png path: String) throws {
        let url = URL(fileURLWithPath: path)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetType(source) as String? == "public.png",
              CGImageSourceGetCount(source) == 1,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else {
            throw Failure("Expected a single PNG frame at \(path)")
        }
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        try pixels.withUnsafeMutableBytes { bytes in
            guard let ctx = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                          CGBitmapInfo.byteOrder32Big.rawValue) else {
                throw Failure("Cannot create sRGB context")
            }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        guard stride(from: 3, to: pixels.count, by: 4).allSatisfy({ pixels[$0] == 255 }) else {
            throw Failure("Use opaque captures with the original background")
        }
        self.init(width: w, height: h, rgba: pixels)
    }
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

struct Counts: Encodable {
    var compared: Int
    var different: Int
}

func compare(_ a: Frame, _ b: Frame) throws -> Counts {
    guard a.width == b.width, a.height == b.height else {
        throw Failure("Different pixel bounds. Repeat the capture at matching size and scale.")
    }
    var result = Counts(compared: a.width * a.height, different: 0)
    for i in stride(from: 0, to: a.rgba.count, by: 4) {
        for channel in i..<(i + 3) where abs(Int(a.rgba[channel]) - Int(b.rgba[channel])) > 16 {
            result.different += 1
            break
        }
    }
    return result
}

func selfTest() throws {
    func control(_ left: Int) -> Frame {
        var bytes = [UInt8](repeating: 255, count: 100 * 60 * 4)
        for y in 10..<40 {
            for x in left..<(left + 40) { bytes[4 * (y * 100 + x)] = 0 }
        }
        return Frame(width: 100, height: 60, rgba: bytes)
    }
    let reference = control(10)
    let same = try compare(reference, control(10))
    let shifted = try compare(reference, control(13))
    let threshold = try compare(Frame(width: 2, height: 1, rgba: [0,0,0,255, 0,0,0,255]),
                                Frame(width: 2, height: 1, rgba: [16,16,16,255, 0,0,17,255]))
    guard same.different == 0, shifted.compared == 6000, shifted.different == 180,
          threshold.different == 1 else { throw Failure("Pixel checks failed") }
    print("Synthetic control shift detected: 180 of 6000 pixels differ (97%). RGB 16/17 boundary passed.")
}

do {
    let arguments = CommandLine.arguments
    if arguments.count == 2, arguments[1] == "--self-test" {
        try selfTest()
    } else if arguments.count == 3 {
        let result = try compare(Frame(png: arguments[1]), Frame(png: arguments[2]))
        print(String(decoding: try JSONEncoder().encode(result), as: UTF8.self))
    } else {
        throw Failure("Usage: swift scripts/compare-parity.swift --self-test | reference.png candidate.png")
    }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
