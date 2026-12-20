// Draws the app icon and writes Resources/AppIcon.icns.
// Run from the repo root: swift tool/build_icon.swift
import AppKit

let canvas: CGFloat = 1024

func master() -> NSImage {
    NSImage(size: NSSize(width: canvas, height: canvas), flipped: false) { _ in
        // The macOS icon grid: an 824 pt tile centred on the 1024 canvas.
        let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
        let shape = NSBezierPath(roundedRect: tile, xRadius: 186, yRadius: 186)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowOffset = NSSize(width: 0, height: -12)
        shadow.shadowBlurRadius = 28
        shadow.set()
        NSColor(white: 0.17, alpha: 1).setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()

        // Graphite, one neutral with a small tone shift from top to bottom.
        NSGradient(starting: NSColor(srgbRed: 0.29, green: 0.30, blue: 0.33, alpha: 1),
                   ending: NSColor(srgbRed: 0.14, green: 0.15, blue: 0.17, alpha: 1))!
            .draw(in: shape, angle: -90)
        NSColor.white.withAlphaComponent(0.08).setStroke()
        let rim = NSBezierPath(roundedRect: tile.insetBy(dx: 2, dy: 2), xRadius: 184, yRadius: 184)
        rim.lineWidth = 4
        rim.stroke()

        // The shield of the menu bar, large: a blue shield with a white lock.
        let config = NSImage.SymbolConfiguration(pointSize: 600, weight: .semibold)
            .applying(.init(paletteColors: [.white, NSColor(srgbRed: 0.04, green: 0.52, blue: 1.0, alpha: 1)]))
        let symbol = NSImage(systemSymbolName: "lock.shield.fill", accessibilityDescription: nil)!
            .withSymbolConfiguration(config)!
        let size = symbol.size
        let origin = NSPoint(x: (canvas - size.width) / 2, y: (canvas - size.height) / 2 - 6)
        NSGraphicsContext.saveGraphicsState()
        let glyphShadow = NSShadow()
        glyphShadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
        glyphShadow.shadowOffset = NSSize(width: 0, height: -8)
        glyphShadow.shadowBlurRadius = 18
        glyphShadow.set()
        symbol.draw(in: NSRect(origin: origin, size: size))
        NSGraphicsContext.restoreGraphicsState()
        return true
    }
}

func png(_ image: NSImage, pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let image = master()
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon-\(UUID()).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try png(image, pixels: points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try png(image, pixels: points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
try FileManager.default.removeItem(at: iconset)
if CommandLine.arguments.count > 1 {
    try png(image, pixels: 512).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
print("Wrote Resources/AppIcon.icns")
