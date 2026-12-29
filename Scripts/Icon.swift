import AppKit

// A play triangle nested inside a continuous mint playback ring.
func icon(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let scale = CGFloat(pixels) / 1024
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()
    let tile = NSBezierPath(roundedRect: NSRect(x: 88, y: 88, width: 848, height: 848), xRadius: 190, yRadius: 190)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.34)
    shadow.shadowBlurRadius = 28 * scale
    shadow.shadowOffset = NSSize(width: 0, height: -12 * scale)
    shadow.set()
    NSColor.black.setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: 1),
               ending: NSColor(srgbRed: 0.23, green: 0.29, blue: 0.41, alpha: 1))!.draw(in: tile, angle: 65)
    NSColor.white.withAlphaComponent(0.24).setStroke()
    tile.lineWidth = 5
    tile.stroke()
    let ring = NSBezierPath()
    ring.appendArc(withCenter: NSPoint(x: 512, y: 512), radius: 278, startAngle: 49, endAngle: 375)
    ring.lineWidth = 67
    ring.lineCapStyle = .round
    NSColor(srgbRed: 0.32, green: 0.94, blue: 0.70, alpha: 1).setStroke()
    ring.stroke()
    let play = NSBezierPath()
    play.move(to: NSPoint(x: 453, y: 394))
    play.line(to: NSPoint(x: 637, y: 512))
    play.line(to: NSPoint(x: 453, y: 630))
    play.close()
    play.lineJoinStyle = .round
    play.lineWidth = 52
    NSColor.white.set()
    play.fill()
    play.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}
for points in [16, 32, 128, 256, 512] {
    for factor in 1...2 {
        let suffix = factor == 1 ? "" : "@2x"
        let file = "icon_\(points)x\(points)\(suffix).png"
        try icon(pixels: points * factor).write(to: URL(fileURLWithPath: CommandLine.arguments[1] + "/" + file))
    }
}
