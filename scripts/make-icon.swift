import AppKit
import Foundation

// Generates Resources/AppIcon.icns: a glassy rounded tile with a clipboard glyph.
// Run with: swift scripts/make-icon.swift
// Requires an AppKit-capable session (this CLI runs headless but AppKit drawing works).

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent(".build/AppIcon.iconset", isDirectory: true)
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func drawIcon(size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    defer { image.unlockFocus() }

    let inset = size * 0.09
    let rect = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = rect.width * 0.235
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

    // Glassy gradient body.
    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.44, green: 0.36, blue: 0.95, alpha: 1.0),
        NSColor(srgbRed: 0.18, green: 0.55, blue: 0.90, alpha: 1.0),
        NSColor(srgbRed: 0.12, green: 0.74, blue: 0.70, alpha: 1.0),
    ])
    gradient?.draw(in: path, angle: -60)

    // Specular sheen on the upper half.
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    let sheen = NSGradient(colors: [
        NSColor.white.withAlphaComponent(0.42),
        NSColor.white.withAlphaComponent(0.0),
    ])
    sheen?.draw(in: NSRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Hairline rim.
    NSColor.white.withAlphaComponent(0.45).setStroke()
    let rim = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
    rim.lineWidth = max(1, size * 0.006)
    rim.stroke()

    // Clipboard sheet.
    let sheetW = rect.width * 0.46
    let sheetH = rect.height * 0.56
    let sheet = NSRect(
        x: rect.midX - sheetW / 2,
        y: rect.midY - sheetH / 2 - rect.height * 0.02,
        width: sheetW,
        height: sheetH
    )
    let sheetPath = NSBezierPath(roundedRect: sheet, xRadius: sheetW * 0.16, yRadius: sheetW * 0.16)
    NSColor.white.withAlphaComponent(0.94).setFill()
    sheetPath.fill()

    // Clip at the top of the sheet.
    let clipW = sheetW * 0.52
    let clipH = sheetH * 0.13
    let clipRect = NSRect(
        x: sheet.midX - clipW / 2,
        y: sheet.maxY - clipH * 0.55,
        width: clipW,
        height: clipH
    )
    let clipPath = NSBezierPath(roundedRect: clipRect, xRadius: clipH * 0.45, yRadius: clipH * 0.45)
    NSColor(srgbRed: 0.16, green: 0.42, blue: 0.78, alpha: 1.0).setFill()
    clipPath.fill()

    // Text lines inside the sheet.
    NSColor(srgbRed: 0.24, green: 0.34, blue: 0.55, alpha: 0.85).setFill()
    let lineHeight = max(1.5, size * 0.018)
    for index in 0..<3 {
        let widthFactor: CGFloat = index == 2 ? 0.52 : 0.68
        let lineW = sheetW * widthFactor
        let lineRect = NSRect(
            x: sheet.minX + sheetW * 0.16,
            y: sheet.minY + sheetH * (0.30 + CGFloat(2 - index) * 0.18),
            width: lineW,
            height: lineHeight
        )
        NSBezierPath(roundedRect: lineRect, xRadius: lineHeight / 2, yRadius: lineHeight / 2).fill()
    }

    return image
}

func pngData(_ image: NSImage, pixelSize: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

// iconutil wants a matching set; regenerate cleanly for the standard sizes.
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    let image = drawIcon(size: CGFloat(base))
    if let data = pngData(image, pixelSize: base) {
        try data.write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    }
    if let data = pngData(image, pixelSize: base * 2) {
        try data.write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
    }
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try process.run()
process.waitUntilExit()
print(process.terminationStatus == 0 ? "AppIcon.icns written" : "iconutil failed: \(process.terminationStatus)")