// Draws the app icon. Usage: swift make-icon.swift <folder.iconset>
import AppKit

let folder = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
        let unit = CGFloat(pixels) / 1024
        NSGraphicsContext.current!.cgContext.scaleBy(x: unit, y: unit)
        NSColor(srgbRed: 0.07, green: 0.22, blue: 0.18, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186).fill()
        // The forecast: a line that widens into a range
        let range = NSBezierPath()
        range.move(to: NSPoint(x: 470, y: 470))
        range.line(to: NSPoint(x: 800, y: 740))
        range.line(to: NSPoint(x: 800, y: 460))
        range.close()
        NSColor(srgbRed: 0.56, green: 0.89, blue: 0.75, alpha: 0.28).setFill()
        range.fill()
        let line = NSBezierPath()
        line.move(to: NSPoint(x: 224, y: 640))
        line.line(to: NSPoint(x: 470, y: 470))
        line.line(to: NSPoint(x: 800, y: 600))
        line.lineWidth = 52
        line.lineCapStyle = .round
        line.lineJoinStyle = .round
        NSColor(srgbRed: 0.56, green: 0.89, blue: 0.75, alpha: 1).setStroke()
        line.stroke()
        NSColor(srgbRed: 0.95, green: 0.97, blue: 0.95, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: 412, y: 412, width: 116, height: 116)).fill()
        NSGraphicsContext.current!.flushGraphics()
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try image.representation(using: .png, properties: [:])!.write(to: URL(filePath: "\(folder)/\(name)"))
    }
}
