// Renders Resources/dmg-background.tiff (640x400 pt, 1x + 2x) for the installer DMG.
// Usage: swift tools/make_dmg_background.swift
// Layout matches tools/dmg_settings.py: app icon at x=170, Applications at x=470, y=200 (from top).
import AppKit

let W: CGFloat = 640, H: CGFloat = 400
let coral = NSColor(red: 0.93, green: 0.31, blue: 0.29, alpha: 1)

func render(scale: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: W, height: H)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let all = NSRect(x: 0, y: 0, width: W, height: H)
    // Warm paper background (Finder draws icon labels in dark text, so the window stays light).
    NSGradient(colors: [NSColor(red: 1.0, green: 0.985, blue: 0.975, alpha: 1),
                        NSColor(red: 0.965, green: 0.935, blue: 0.925, alpha: 1)])!.draw(in: all, angle: -90)
    func text(_ s: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat) {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        let rounded = font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? font
        let p = NSMutableParagraphStyle(); p.alignment = .center
        let a: [NSAttributedString.Key: Any] = [.font: rounded, .foregroundColor: color, .paragraphStyle: p, .kern: -0.2]
        NSAttributedString(string: s, attributes: a).draw(in: NSRect(x: 0, y: H - y - size * 1.3, width: W, height: size * 1.6))
    }
    text("Saystroke", size: 26, weight: .bold, color: NSColor(white: 0.12, alpha: 1), y: 34)
    text("Voice commands for your games", size: 13, weight: .regular, color: NSColor(white: 0.42, alpha: 1), y: 70)

    // Arrow from the app to Applications.
    let y = H - 200, x0: CGFloat = 250, x1: CGFloat = 390
    let shaft = NSBezierPath()
    shaft.move(to: NSPoint(x: x0, y: y)); shaft.line(to: NSPoint(x: x1 - 6, y: y))
    shaft.lineWidth = 3; shaft.lineCapStyle = .round
    shaft.setLineDash([0.1, 9], count: 2, phase: 0)
    coral.withAlphaComponent(0.85).setStroke(); shaft.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: x1 - 12, y: y + 9)); head.line(to: NSPoint(x: x1, y: y)); head.line(to: NSPoint(x: x1 - 12, y: y - 9))
    head.lineWidth = 3; head.lineCapStyle = .round; head.lineJoinStyle = .round
    head.stroke()

    text("Drag Saystroke into Applications", size: 13, weight: .medium, color: NSColor(white: 0.30, alpha: 1), y: 318)
    text("Then open it from Applications. It lives in the menu bar.", size: 11, weight: .regular, color: NSColor(white: 0.50, alpha: 1), y: 340)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

// Write 1x and 2x PNGs, then join them into one HiDPI TIFF with tiffutil.
let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
let p1 = tmp.appendingPathComponent("dmg-bg.png"), p2 = tmp.appendingPathComponent("dmg-bg@2x.png")
try! render(scale: 1).representation(using: .png, properties: [:])!.write(to: p1)
try! render(scale: 2).representation(using: .png, properties: [:])!.write(to: p2)
let t = Process()
t.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
t.arguments = ["-cathidpicheck", p1.path, p2.path, "-out", "Resources/dmg-background.tiff"]
try! t.run(); t.waitUntilExit()
print("wrote Resources/dmg-background.tiff")
