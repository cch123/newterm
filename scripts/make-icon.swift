// Renders the app icon and writes App/AppIcon.icns.
// Usage: swift scripts/make-icon.swift <output.icns>
import AppKit

/// Draws the icon on a 1024x1024 canvas scaled to `pixels`.
///
/// Layers, back to front:
///     drop shadow ─ slate body ─ green and blue glows ─ window dots
///     ─ glowing chevron ─ cursor ─ glass highlight ─ rim light
func renderIcon(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let cg = context.cgContext
    cg.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let rgb = CGColorSpaceCreateDeviceRGB()

    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(red: r, green: g, blue: b, alpha: a)
    }
    func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: locations)!
    }

    // macOS icon grid: 824pt rounded square centered on a 1024pt canvas.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let radius: CGFloat = 186
    let shape = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Drop shadow under the body.
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: color(0, 0, 0, 0.42))
    cg.addPath(shape)
    cg.setFillColor(color(0.08, 0.09, 0.12))
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(shape)
    cg.clip()

    // Body: slate gradient, lighter at the top.
    cg.drawLinearGradient(
        gradient([color(0.215, 0.245, 0.325), color(0.105, 0.118, 0.160), color(0.045, 0.050, 0.070)],
                 [0, 0.55, 1]),
        start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: body.minY), options: [])

    // Green glow behind the chevron, blue glow in the opposite corner.
    cg.drawRadialGradient(
        gradient([color(0.30, 0.87, 0.56, 0.38), color(0.30, 0.87, 0.56, 0)], [0, 1]),
        startCenter: CGPoint(x: 380, y: 500), startRadius: 0,
        endCenter: CGPoint(x: 380, y: 500), endRadius: 430, options: [])
    cg.drawRadialGradient(
        gradient([color(0.25, 0.50, 1.0, 0.22), color(0.25, 0.50, 1.0, 0)], [0, 1]),
        startCenter: CGPoint(x: 860, y: 200), startRadius: 0,
        endCenter: CGPoint(x: 860, y: 200), endRadius: 420, options: [])

    // Window controls: the body reads as a terminal window.
    for (index, dot) in [color(1.0, 0.37, 0.34), color(1.0, 0.74, 0.18), color(0.16, 0.79, 0.25)].enumerated() {
        cg.setFillColor(dot)
        cg.fillEllipse(in: CGRect(x: 196 + CGFloat(index) * 70, y: 778, width: 44, height: 44))
    }

    // Chevron ">": soft glow first, then the gradient stroke on top.
    let chevron = CGMutablePath()
    chevron.move(to: CGPoint(x: 292, y: 652))
    chevron.addLine(to: CGPoint(x: 492, y: 482))
    chevron.addLine(to: CGPoint(x: 292, y: 312))
    let chevronStroke = chevron.copy(
        strokingWithWidth: 88, lineCap: .round, lineJoin: .round, miterLimit: 10)

    cg.saveGState()
    cg.setShadow(offset: .zero, blur: 70, color: color(0.30, 0.95, 0.60, 0.85))
    cg.addPath(chevronStroke)
    cg.setFillColor(color(0.30, 0.87, 0.56))
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(chevronStroke)
    cg.clip()
    cg.drawLinearGradient(
        gradient([color(0.62, 1.0, 0.78), color(0.28, 0.86, 0.55), color(0.10, 0.68, 0.42)], [0, 0.5, 1]),
        start: CGPoint(x: 292, y: 700), end: CGPoint(x: 420, y: 270), options: [])
    cg.restoreGState()

    // Cursor "_": white with a faint glow.
    let cursor = CGPath(
        roundedRect: CGRect(x: 520, y: 270, width: 222, height: 84),
        cornerWidth: 42, cornerHeight: 42, transform: nil)
    cg.saveGState()
    cg.setShadow(offset: .zero, blur: 46, color: color(1, 1, 1, 0.45))
    cg.addPath(cursor)
    cg.setFillColor(color(0.97, 0.98, 1.0))
    cg.fillPath()
    cg.restoreGState()

    // Glass highlight: a soft sheen over the upper half.
    cg.saveGState()
    let sheen = CGMutablePath()
    sheen.move(to: CGPoint(x: body.minX, y: body.maxY))
    sheen.addLine(to: CGPoint(x: body.maxX, y: body.maxY))
    sheen.addLine(to: CGPoint(x: body.maxX, y: 640))
    sheen.addQuadCurve(to: CGPoint(x: body.minX, y: 560), control: CGPoint(x: 512, y: 500))
    sheen.closeSubpath()
    cg.addPath(sheen)
    cg.clip()
    cg.drawLinearGradient(
        gradient([color(1, 1, 1, 0.16), color(1, 1, 1, 0.02)], [0, 1]),
        start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: 540), options: [])
    cg.restoreGState()

    cg.restoreGState()  // body clip

    // Rim light: bright along the top edge, fading out towards the bottom.
    cg.saveGState()
    let rim = CGPath(roundedRect: body.insetBy(dx: 4, dy: 4), cornerWidth: radius - 4,
                     cornerHeight: radius - 4, transform: nil)
    cg.addPath(rim.copy(strokingWithWidth: 8, lineCap: .butt, lineJoin: .round, miterLimit: 10))
    cg.clip()
    cg.drawLinearGradient(
        gradient([color(1, 1, 1, 0.42), color(1, 1, 1, 0.06), color(1, 1, 1, 0.10)], [0, 0.45, 1]),
        start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: body.minY), options: [])
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <output.icns>\n".utf8))
    exit(1)
}
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let iconset = FileManager.default.temporaryDirectory
    .appendingPathComponent("NewTerm-\(ProcessInfo.processInfo.processIdentifier).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@2x"
        let file = iconset.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        try renderIcon(pixels: points * scale).write(to: file)
    }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", "-o", output.path, iconset.path]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
