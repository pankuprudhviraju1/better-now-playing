import AppKit

// Run from the project root. The same transparent lion is used as the menu
// template and on the dark tile used by Finder and Brave.
let mark = NSImage(contentsOfFile: "Resources/LionMark.png")!
let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let exportBrand = CommandLine.arguments.contains("--export-brand")
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

func icon(pixels: Int, browser: Bool = false, template: Bool = false) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current?.imageInterpolation = .high
    let scale = CGFloat(pixels) / 1024
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()
    let canvas = CGRect(x: 0, y: 0, width: 1024, height: 1024)
    if template {
        mark.draw(in: canvas, from: .zero, operation: .sourceOver, fraction: 1)
        NSColor.black.setFill()
        canvas.fill(using: .sourceAtop)
    } else {
        let inset: CGFloat = browser ? 6 : 88
        let tile = NSBezierPath(roundedRect: canvas.insetBy(dx: inset, dy: inset), xRadius: 190, yRadius: 190)
        if !browser {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.34)
            shadow.shadowBlurRadius = 28 * scale
            shadow.shadowOffset = NSSize(width: 0, height: -12 * scale)
            shadow.set()
            NSColor.black.setFill()
            tile.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGradient(starting: NSColor(srgbRed: 0.055, green: 0.055, blue: 0.07, alpha: 1),
                   ending: NSColor(srgbRed: 0.245, green: 0.235, blue: 0.25, alpha: 1))!.draw(in: tile, angle: 120)
        NSColor.white.withAlphaComponent(0.15).setStroke()
        tile.lineWidth = 4
        tile.stroke()

        // An ivory backing shows through the play-shaped opening in the mane.
        let side: CGFloat = browser ? 900 : 732
        let rect = CGRect(x: (1024 - side) / 2, y: (1024 - side) / 2, width: side, height: side)
        func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            NSPoint(x: rect.minX + side * x, y: rect.maxY - side * y)
        }
        let triangle = NSBezierPath()
        triangle.move(to: point(0.265, 0.23))
        triangle.line(to: point(0.685, 0.51))
        triangle.line(to: point(0.265, 0.779))
        triangle.close()
        NSColor(srgbRed: 1, green: 0.986, blue: 0.95, alpha: 1).setFill()
        triangle.fill()
        mark.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
    }
    return bitmap.representation(using: .png, properties: [:])!
}

for points in [16, 32, 128, 256, 512] {
    for factor in 1...2 {
        let suffix = factor == 1 ? "" : "@2x"
        let file = "icon_\(points)x\(points)\(suffix).png"
        try icon(pixels: points * factor).write(to: destination.appendingPathComponent(file))
    }
}
try icon(pixels: 72, template: true).write(to: destination.deletingLastPathComponent().appendingPathComponent("LionTemplate.png"))
if exportBrand {
    for size in [16, 32, 48, 128] {
        try icon(pixels: size, browser: true).write(to: URL(fileURLWithPath: "Extension/icon\(size).png"))
    }
    try icon(pixels: 512).write(to: URL(fileURLWithPath: "Docs/LionPlay.png"))
}
