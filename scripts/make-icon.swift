// Renders the app icon and writes App/AppIcon.icns.
// Usage: swift scripts/make-icon.swift <output.icns>
import AppKit

/// Draws the icon on a 1024x1024 canvas scaled to `pixels`.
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

    // macOS icon grid: 824pt rounded square centered on a 1024pt canvas.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)

    // Drop shadow under the body.
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -12), blur: 28,
                 color: CGColor(gray: 0, alpha: 0.35))
    cg.addPath(shape)
    cg.setFillColor(CGColor(gray: 0.1, alpha: 1))
    cg.fillPath()
    cg.restoreGState()

    // Body: dark vertical gradient.
    cg.saveGState()
    cg.addPath(shape)
    cg.clip()
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let background = CGGradient(
        colorsSpace: colorSpace,
        colors: [CGColor(red: 0.20, green: 0.23, blue: 0.30, alpha: 1),
                 CGColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1)] as CFArray,
        locations: [0, 1])!
    cg.drawLinearGradient(background, start: CGPoint(x: 0, y: body.maxY),
                          end: CGPoint(x: 0, y: body.minY), options: [])
    // Thin top highlight.
    cg.addPath(CGPath(roundedRect: body.insetBy(dx: 3, dy: 3), cornerWidth: 183,
                      cornerHeight: 183, transform: nil))
    cg.setStrokeColor(CGColor(gray: 1, alpha: 0.10))
    cg.setLineWidth(6)
    cg.strokePath()
    cg.restoreGState()

    cg.setLineCap(.round)
    cg.setLineJoin(.round)
    cg.setLineWidth(84)

    // Chevron ">" in green.
    cg.move(to: CGPoint(x: 290, y: 690))
    cg.addLine(to: CGPoint(x: 500, y: 512))
    cg.addLine(to: CGPoint(x: 290, y: 334))
    cg.setStrokeColor(CGColor(red: 0.30, green: 0.87, blue: 0.56, alpha: 1))
    cg.strokePath()

    // Cursor "_" in white.
    cg.move(to: CGPoint(x: 560, y: 334))
    cg.addLine(to: CGPoint(x: 740, y: 334))
    cg.setStrokeColor(CGColor(gray: 0.96, alpha: 1))
    cg.strokePath()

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
