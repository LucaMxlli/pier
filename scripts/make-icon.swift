import AppKit
// Draws the Pier app icon: gradient squircle with a stylised dock bar.
let out = CommandLine.arguments[1]
let sizes = [16, 32, 64, 128, 256, 512, 1024]
let fm = FileManager.default
try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
for px in sizes {
    let img = NSImage(size: NSSize(width: px, height: px), flipped: false) { r in
        let s = r.width
        let inset = s * 0.1
        let rect = r.insetBy(dx: inset, dy: inset)
        let path = NSBezierPath(roundedRect: rect, xRadius: s * 0.2, yRadius: s * 0.2)
        NSGradient(colors: [NSColor(calibratedRed: 0.13, green: 0.47, blue: 1, alpha: 1),
                            NSColor(calibratedRed: 0.42, green: 0.22, blue: 0.95, alpha: 1)])!.draw(in: path, angle: -60)
        // dock bar
        let bar = NSRect(x: rect.minX + s * 0.12, y: rect.minY + s * 0.14, width: rect.width - s * 0.24, height: s * 0.2)
        NSColor.white.withAlphaComponent(0.25).setFill()
        NSBezierPath(roundedRect: bar, xRadius: s * 0.06, yRadius: s * 0.06).fill()
        let colors: [NSColor] = [.systemYellow, .systemGreen, .systemPink, .white]
        let w = (bar.width - s * 0.05 * 5) / 4
        for (i, c) in colors.enumerated() {
            let t = NSRect(x: bar.minX + s * 0.05 + CGFloat(i) * (w + s * 0.05), y: bar.minY + s * 0.035, width: w, height: bar.height - s * 0.07)
            c.setFill()
            NSBezierPath(roundedRect: t, xRadius: s * 0.03, yRadius: s * 0.03).fill()
        }
        // big widget tile
        let tile = NSRect(x: rect.minX + s * 0.12, y: bar.maxY + s * 0.06, width: rect.width - s * 0.24, height: rect.maxY - bar.maxY - s * 0.18)
        NSColor.white.withAlphaComponent(0.92).setFill()
        NSBezierPath(roundedRect: tile, xRadius: s * 0.07, yRadius: s * 0.07).fill()
        let ring = NSBezierPath()
        ring.appendArc(withCenter: NSPoint(x: tile.minX + tile.height * 0.55, y: tile.midY), radius: tile.height * 0.28, startAngle: 90, endAngle: -160, clockwise: true)
        ring.lineWidth = s * 0.035; ring.lineCapStyle = .round
        NSColor(calibratedRed: 0.2, green: 0.4, blue: 1, alpha: 1).setStroke(); ring.stroke()
        for (j, frac) in [0.75, 0.5].enumerated() {
            let l = NSRect(x: tile.minX + tile.height * 1.05, y: tile.midY + (j == 0 ? s * 0.02 : -s * 0.06), width: (tile.width - tile.height * 1.25) * frac, height: s * 0.035)
            NSColor(white: 0.3, alpha: 0.5).setFill()
            NSBezierPath(roundedRect: l, xRadius: s * 0.017, yRadius: s * 0.017).fill()
        }
        return true
    }
    let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
    let png = rep.representation(using: .png, properties: [:])!
    for (name, scale) in [("icon_\(px)x\(px).png", 1), ("icon_\(px/2)x\(px/2)@2x.png", 2)] where px / scale >= 16 && (scale == 1 ? px <= 512 : true) {
        try! png.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
    }
}
