import AppKit

// The viewfinder distinguishes the helper from the production checkmark.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let icons = out.deletingLastPathComponent().appendingPathComponent("VisualQA.iconset")
try FileManager.default.createDirectory(at: icons, withIntermediateDirectories: false)
defer { try? FileManager.default.removeItem(at: icons) }
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        let c = context.cgContext
        c.scaleBy(x: CGFloat(n) / 100, y: CGFloat(n) / 100)
        let square = NSBezierPath(roundedRect: CGRect(x: 6, y: 6, width: 88, height: 88), xRadius: 20, yRadius: 20)
        NSGradient(starting: NSColor(srgbRed: 0.08, green: 0.33, blue: 0.69, alpha: 1),
                   ending: NSColor(srgbRed: 0.03, green: 0.09, blue: 0.32, alpha: 1))!.draw(in: square, angle: -64)
        c.translateBy(x: 50, y: 50)
        c.setLineWidth(5.8)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        c.setStrokeColor(NSColor.white.cgColor)
        for _ in 0..<4 {
            c.move(to: CGPoint(x: -27, y: 14))
            c.addLine(to: CGPoint(x: -27, y: 20))
            c.addQuadCurve(to: CGPoint(x: -20, y: 27), control: CGPoint(x: -27, y: 27))
            c.addLine(to: CGPoint(x: -14, y: 27))
            c.strokePath()
            c.rotate(by: .pi / 2)
        }
        c.setStrokeColor(NSColor(srgbRed: 0.29, green: 0.99, blue: 0.79, alpha: 1).cgColor)
        c.setLineWidth(7)
        c.move(to: CGPoint(x: -13, y: -1))
        c.addLine(to: CGPoint(x: -4, y: -10))
        c.addLine(to: CGPoint(x: 14, y: 10))
        c.strokePath()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        try bitmap.representation(using: .png, properties: [:])!
            .write(to: icons.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["--convert", "icns", "--output", out.path, icons.path]
try iconutil.run()
iconutil.waitUntilExit()
if iconutil.terminationStatus != 0 { exit(iconutil.terminationStatus) }
