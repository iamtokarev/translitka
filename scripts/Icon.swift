import AppKit

// Draw a geometric Я with an arrow for the diagonal, at every iconset scale.
let directory = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
        let tile = NSBezierPath(roundedRect: NSRect(x: 96, y: 96, width: 832, height: 832),
                                xRadius: 187, yRadius: 187)
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -12)
        shadow.shadowBlurRadius = 24
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.black.setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting: NSColor(srgbRed: 0.06, green: 0.12, blue: 0.25, alpha: 1),
                   ending: NSColor(srgbRed: 0.12, green: 0.32, blue: 0.48, alpha: 1))!
            .draw(in: tile, angle: 76)
        NSColor.white.withAlphaComponent(0.22).setStroke()
        tile.lineWidth = 5
        tile.stroke()
        let stem = NSBezierPath()
        stem.move(to: NSPoint(x: 672, y: 290))
        stem.line(to: NSPoint(x: 672, y: 734))
        stem.line(to: NSPoint(x: 468, y: 734))
        stem.appendArc(withCenter: NSPoint(x: 468, y: 607), radius: 127,
                       startAngle: 90, endAngle: 270)
        stem.line(to: NSPoint(x: 670, y: 480))
        stem.lineWidth = 97
        stem.lineCapStyle = .round
        stem.lineJoinStyle = .round
        NSColor.white.setStroke()
        stem.stroke()
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: 523, y: 478))
        arrow.line(to: NSPoint(x: 330, y: 285))
        arrow.lineWidth = 88
        arrow.lineCapStyle = .round
        let mint = NSColor(srgbRed: 0.32, green: 0.95, blue: 0.79, alpha: 1)
        mint.setStroke()
        arrow.stroke()
        let tip = NSBezierPath()
        tip.move(to: NSPoint(x: 289, y: 242))
        tip.line(to: NSPoint(x: 289, y: 401))
        tip.line(to: NSPoint(x: 448, y: 242))
        tip.close()
        tip.lineJoinStyle = .round
        tip.lineWidth = 28
        tip.stroke()
        mint.setFill()
        tip.fill()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name))
    }
}
