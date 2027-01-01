// Render an actual AppKit button offscreen with a deliberate three-point error.
import AppKit

_ = NSApplication.shared
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let canvas = NSView(frame: NSRect(x: 0, y: 0, width: 480, height: 240))
let button = NSButton(title: "Cancel", target: nil, action: nil)
button.bezelStyle = .rounded
canvas.addSubview(button)
var frames = [[Int]]()
for (name, x) in [("before", 40), ("after", 43)] {
    button.frame = NSRect(x: x, y: 100, width: 90, height: 30)
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 480, pixelsHigh: 240,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                  isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    NSColor.white.setFill()
    canvas.bounds.fill()
    context.cgContext.translateBy(x: button.frame.minX, y: canvas.bounds.height - button.frame.minY)
    context.cgContext.scaleBy(x: 1, y: -1)
    button.draw(button.bounds)
    NSGraphicsContext.restoreGraphicsState()
    let rect = button.frame
    frames.append([rect.minX, rect.minY, rect.maxX, rect.maxY].map { Int($0) })
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name + ".png"))
}
print(String(decoding: try JSONEncoder().encode(frames), as: UTF8.self))
