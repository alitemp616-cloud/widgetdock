// Draws Resources/AppIcon.icns. Run: swift make-icon.swift
import AppKit

func draw(_ s: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(s), pixelsHigh: Int(s), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let k = s / 1024
    func R(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect { NSRect(x: x*k, y: y*k, width: w*k, height: h*k) }
    func P(_ r: NSRect, _ c: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: c*k, yRadius: c*k) }

    // Tile: the standard 824pt macOS icon square, with a soft drop shadow.
    let tile = P(R(100, 100, 824, 824), 185)
    NSGraphicsContext.saveGraphicsState()
    let sh = NSShadow(); sh.shadowColor = NSColor.black.withAlphaComponent(0.35); sh.shadowBlurRadius = 24*k; sh.shadowOffset = NSSize(width: 0, height: -10*k)
    sh.set(); NSColor.black.setFill(); tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSColor.white.setFill(); tile.fill()
    NSColor(white: 0, alpha: 0.08).setStroke(); tile.lineWidth = 2*k; tile.stroke() // hairline so the white tile reads on white backgrounds

    // The floating bar.
    let bar = P(R(132, 372, 760, 280), 92)
    NSGraphicsContext.saveGraphicsState()
    let bs = NSShadow(); bs.shadowColor = NSColor.black.withAlphaComponent(0.30); bs.shadowBlurRadius = 30*k; bs.shadowOffset = NSSize(width: 0, height: -14*k)
    bs.set(); NSColor(red: 0.075, green: 0.06, blue: 0.11, alpha: 1).setFill(); bar.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [NSColor(red: 0.20, green: 0.15, blue: 0.27, alpha: 1), NSColor(red: 0.08, green: 0.07, blue: 0.13, alpha: 1)])!.draw(in: bar, angle: -90)

    // Three tiles: progress ring, sun, 2x2 apps.
    let ink = NSColor.white
    let y: CGFloat = 408, t: CGFloat = 208
    for (i, x) in [170, 408, 646].map({ CGFloat($0) }).enumerated() {
        ink.withAlphaComponent(0.10).setFill(); P(R(x, y, t, t), 58).fill()
        let c = NSPoint(x: (x + t/2)*k, y: (y + t/2)*k)
        switch i {
        case 0:
            let ring = { (a0: CGFloat, a1: CGFloat, col: NSColor) in
                let p = NSBezierPath(); p.appendArc(withCenter: c, radius: 60*k, startAngle: a0, endAngle: a1, clockwise: true)
                p.lineWidth = 24*k; p.lineCapStyle = .round; col.setStroke(); p.stroke() }
            ring(90, -270, ink.withAlphaComponent(0.2)); ring(90, -90 + 0, NSColor(red: 0.20, green: 0.78, blue: 0.45, alpha: 1))
        case 1:
            NSColor(red: 1.0, green: 0.72, blue: 0.15, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: c.x - 38*k, y: c.y - 38*k, width: 76*k, height: 76*k)).fill()
            NSColor(red: 1.0, green: 0.72, blue: 0.15, alpha: 1).setStroke()
            for a in stride(from: 0.0, to: 360.0, by: 45.0) {
                let r = a * .pi / 180, p = NSBezierPath()
                p.move(to: NSPoint(x: c.x + cos(r)*56*k, y: c.y + sin(r)*56*k)); p.line(to: NSPoint(x: c.x + cos(r)*76*k, y: c.y + sin(r)*76*k))
                p.lineWidth = 13*k; p.lineCapStyle = .round; p.stroke()
            }
        default:
            let cols = [NSColor(red: 0.20, green: 0.52, blue: 1, alpha: 1), NSColor(red: 1, green: 0.30, blue: 0.40, alpha: 1),
                        NSColor(red: 0.20, green: 0.78, blue: 0.45, alpha: 1), NSColor(red: 1, green: 0.72, blue: 0.15, alpha: 1)]
            for j in 0..<4 {
                cols[j].setFill()
                P(R(x + 32 + CGFloat(j % 2) * 76, y + 32 + CGFloat(j / 2) * 76, 68, 68), 19).fill()
            }
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let set = "Resources/AppIcon.iconset"
try? FileManager.default.removeItem(atPath: set)
try! FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try! draw(CGFloat(base * scale)).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(set)/\(name)"))
    }
}
