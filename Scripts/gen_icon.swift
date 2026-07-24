// Generates the neobrutalist app icon (Bawa palette) → AppIcon.iconset PNGs.
// Run: swift Scripts/gen_icon.swift <output-iconset-dir>
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func color(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

let ink = color(0x111111)
let offwhite = color(0xF2EFE5)
let red = color(0xED1C24)
let pink = color(0xF8C1E1)
let green = color(0x2F9E54)

func draw(size: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let s = size / 1024.0

    // ---- base card with hard offset shadow ----
    let inset: CGFloat = 100 * s
    let shadowOff: CGFloat = 26 * s
    let radius: CGFloat = 180 * s
    let border: CGFloat = 30 * s

    let cardRect = NSRect(x: inset, y: inset + shadowOff,
                          width: size - 2 * inset - shadowOff,
                          height: size - 2 * inset - shadowOff)
    let shadowRect = cardRect.offsetBy(dx: shadowOff, dy: -shadowOff)

    ink.setFill()
    NSBezierPath(roundedRect: shadowRect, xRadius: radius, yRadius: radius).fill()

    offwhite.setFill()
    let card = NSBezierPath(roundedRect: cardRect, xRadius: radius, yRadius: radius)
    card.fill()
    ink.setStroke()
    card.lineWidth = border
    card.stroke()

    // ---- rotated red tile with its own hard shadow ----
    let tile: CGFloat = 470 * s
    let cx = cardRect.midX, cy = cardRect.midY + 20 * s
    let t = NSAffineTransform()
    t.translateX(by: cx, yBy: cy)
    t.rotate(byDegrees: -8)
    t.translateX(by: -cx, yBy: -cy)
    t.concat()

    let tileRect = NSRect(x: cx - tile / 2, y: cy - tile / 2, width: tile, height: tile)
    let tileShadow = tileRect.offsetBy(dx: 22 * s, dy: -22 * s)
    ink.setFill()
    NSBezierPath(roundedRect: tileShadow, xRadius: 90 * s, yRadius: 90 * s).fill()
    red.setFill()
    let tilePath = NSBezierPath(roundedRect: tileRect, xRadius: 90 * s, yRadius: 90 * s)
    tilePath.fill()
    ink.setStroke()
    tilePath.lineWidth = 24 * s
    tilePath.stroke()

    // ---- sparkle glyph on the tile ----
    if let sym = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil) {
        let cfg = NSImage.SymbolConfiguration(pointSize: 300 * s, weight: .black)
        if let symC = sym.withSymbolConfiguration(cfg) {
            let sz = symC.size
            let scale = (300 * s) / max(sz.width, sz.height)
            let w = sz.width * scale, h = sz.height * scale
            let rect = NSRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
            let tinted = NSImage(size: NSSize(width: w, height: h))
            tinted.lockFocus()
            NSColor.white.set()
            symC.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
            NSRect(x: 0, y: 0, width: w, height: h).fill(using: .sourceAtop)
            tinted.unlockFocus()
            tinted.draw(in: rect)
        }
    }

    img.unlockFocus()
    return img
}

func savePNG(_ image: NSImage, px: Int, name: String) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: px, height: px),
               from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: "\(outDir)/\(name).png"))
}

let sizes: [(Int, String)] = [
    (16, "icon_16x16"), (32, "icon_16x16@2x"),
    (32, "icon_32x32"), (64, "icon_32x32@2x"),
    (128, "icon_128x128"), (256, "icon_128x128@2x"),
    (256, "icon_256x256"), (512, "icon_256x256@2x"),
    (512, "icon_512x512"), (1024, "icon_512x512@2x"),
]
for (px, name) in sizes {
    savePNG(draw(size: CGFloat(px)), px: px, name: name)
}
print("iconset written to \(outDir)")
