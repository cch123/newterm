// Renders the background of the installer disk image window.
// Usage: swift scripts/make-dmg-background.swift <output.tiff>
//
// Window layout in points, origin at the top left (see scripts/dmg-settings.py):
//
//     ┌──────────────────────── 620 × 420 ────────────────────────┐
//     │   [ NewTerm ]        ❯ ❯ ❯        [ Applications ]         │
//     │    (165,190)                         (455,190)             │
//     │              Drag NewTerm to Applications                  │
//     └────────────────────────────────────────────────────────────┘
import AppKit

let size = CGSize(width: 620, height: 420)
let iconCenters = [CGPoint(x: 165, y: 190), CGPoint(x: 455, y: 190)]

func render(scale: CGFloat) -> NSBitmapImageRep {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let cg = context.cgContext
    // Draw in top-left-origin points, matching Finder's icon coordinates.
    cg.translateBy(x: 0, y: size.height)
    cg.scaleBy(x: 1, y: -1)
    let rgb = CGColorSpaceCreateDeviceRGB()

    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(red: r, green: g, blue: b, alpha: a)
    }
    func gradient(_ colors: [CGColor]) -> CGGradient {
        CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: nil)!
    }

    // Slate backdrop with the app's green and blue glows.
    cg.drawLinearGradient(
        gradient([color(0.125, 0.14, 0.185), color(0.065, 0.072, 0.095)]),
        start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
    cg.drawRadialGradient(
        gradient([color(0.30, 0.87, 0.56, 0.16), color(0.30, 0.87, 0.56, 0)]),
        startCenter: CGPoint(x: 60, y: 0), startRadius: 0,
        endCenter: CGPoint(x: 60, y: 0), endRadius: 380, options: [])
    cg.drawRadialGradient(
        gradient([color(0.25, 0.50, 1.0, 0.13), color(0.25, 0.50, 1.0, 0)]),
        startCenter: CGPoint(x: size.width, y: size.height), startRadius: 0,
        endCenter: CGPoint(x: size.width, y: size.height), endRadius: 380, options: [])

    // Dot grid.
    cg.setFillColor(color(1, 1, 1, 0.05))
    var y: CGFloat = 11
    while y < size.height {
        var x: CGFloat = 11
        while x < size.width {
            cg.fillEllipse(in: CGRect(x: x, y: y, width: 1.2, height: 1.2))
            x += 22
        }
        y += 22
    }

    // Tiles behind the two icons. Finder draws the icon labels in black or
    // white depending on the system appearance, so the tiles use a mid tone
    // on which both stay legible.
    for center in iconCenters {
        let tile = CGRect(x: center.x - 92, y: center.y - 82, width: 184, height: 186)
        let path = CGPath(roundedRect: tile, cornerWidth: 22, cornerHeight: 22, transform: nil)
        cg.addPath(path)
        cg.setFillColor(color(0.47, 0.52, 0.60))
        cg.fillPath()
        cg.addPath(path)
        cg.setStrokeColor(color(1, 1, 1, 0.22))
        cg.setLineWidth(1)
        cg.strokePath()
    }

    // Three chevrons pointing from the app to the Applications folder.
    cg.setLineCap(.round)
    cg.setLineJoin(.round)
    cg.setLineWidth(5)
    for (index, alpha) in [CGFloat(0.35), 0.65, 1.0].enumerated() {
        let x = 284 + CGFloat(index) * 22
        cg.move(to: CGPoint(x: x, y: 174))
        cg.addLine(to: CGPoint(x: x + 14, y: 190))
        cg.addLine(to: CGPoint(x: x, y: 206))
        cg.setStrokeColor(color(0.30, 0.87, 0.56, alpha))
        cg.strokePath()
    }

    // Caption. Text is drawn with AppKit, which expects an unflipped context.
    cg.saveGState()
    cg.translateBy(x: 0, y: size.height)
    cg.scaleBy(x: 1, y: -1)
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let caption = NSAttributedString(
        string: "Drag NewTerm to Applications  ·  将 NewTerm 拖入“应用程序”",
        attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor(white: 1, alpha: 0.72),
            .paragraphStyle: paragraph,
        ])
    caption.draw(in: CGRect(x: 0, y: size.height - 352, width: size.width, height: 20))
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return bitmap
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-dmg-background.swift <output.tiff>\n".utf8))
    exit(1)
}
// One TIFF holding the 1x and 2x representations, as Finder expects for Retina displays.
let image = NSImage(size: size)
image.addRepresentation(render(scale: 1))
image.addRepresentation(render(scale: 2))
guard let tiff = image.tiffRepresentation else { exit(1) }
try tiff.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
