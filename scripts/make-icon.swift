import AppKit
import Foundation

// Generates Resources/AppIcon.icns from the MacClip mascot: a soft-edged blue
// blob with dash eyes, matching the desktop pet.
//
// Run with: swift scripts/make-icon.swift

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent(".build/AppIcon.iconset", isDirectory: true)

func drawIcon(size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    defer { image.unlockFocus() }

    let inset = size * 0.06
    let plate = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let plateRadius = plate.width * 0.225
    let platePath = NSBezierPath(roundedRect: plate, xRadius: plateRadius, yRadius: plateRadius)

    // Light plate so the character reads on both light and dark Dock backgrounds.
    let plateGradient = NSGradient(colors: [
        NSColor(srgbRed: 0.99, green: 0.99, blue: 1.00, alpha: 1.0),
        NSColor(srgbRed: 0.93, green: 0.95, blue: 1.00, alpha: 1.0),
    ])
    plateGradient?.draw(in: platePath, angle: -90)

    NSColor.white.withAlphaComponent(0.7).setStroke()
    platePath.lineWidth = max(0.6, size * 0.004)
    platePath.stroke()

    // Character: slightly taller than wide, centred.
    let bodyW = plate.width * 0.56
    let bodyH = bodyW * 1.10
    let bodyRect = NSRect(
        x: plate.midX - bodyW / 2,
        y: plate.midY - bodyH / 2 - plate.height * 0.01,
        width: bodyW,
        height: bodyH
    )
    let bodyRadius = bodyH * 0.40
    let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: bodyRadius, yRadius: bodyRadius)

    let bodyGradient = NSGradient(colors: [
        NSColor(srgbRed: 0.42, green: 0.62, blue: 1.00, alpha: 1.0),
        NSColor(srgbRed: 0.24, green: 0.39, blue: 0.95, alpha: 1.0),
    ])

    // Soft glow via NSShadow: a real Gaussian falloff, no stepped rings.
    let glowColor = NSColor(srgbRed: 0.30, green: 0.47, blue: 1.00, alpha: 1.0)
    for (blur, alpha) in [(bodyW * 0.20, 0.32), (bodyW * 0.075, 0.55)] {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = glowColor.withAlphaComponent(alpha)
        shadow.shadowBlurRadius = blur
        shadow.shadowOffset = .zero
        shadow.set()
        glowColor.withAlphaComponent(0.001).setFill()
        bodyPath.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    bodyGradient?.draw(in: bodyPath, angle: -90)

    // Top sheen.
    NSGraphicsContext.saveGraphicsState()
    bodyPath.addClip()
    let sheen = NSGradient(colors: [
        NSColor.white.withAlphaComponent(0.16),
        NSColor.white.withAlphaComponent(0.0),
    ])
    sheen?.draw(
        in: NSRect(x: bodyRect.minX, y: bodyRect.midY, width: bodyRect.width, height: bodyRect.height / 2),
        angle: -90
    )
    NSGraphicsContext.restoreGraphicsState()

    // Dash eyes.
    let eyeW = bodyW * 0.15
    let eyeH = max(size * 0.012, bodyW * 0.035)
    let gap = bodyW * 0.20
    let eyeY = bodyRect.midY - eyeH / 2
    NSColor.white.withAlphaComponent(0.96).setFill()
    for offset in [-1.0, 1.0] {
        let x = bodyRect.midX + CGFloat(offset) * (eyeW + gap) / 2 - eyeW / 2
        let eye = NSRect(x: x, y: eyeY, width: eyeW, height: eyeH)
        NSBezierPath(roundedRect: eye, xRadius: eyeH / 2, yRadius: eyeH / 2).fill()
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

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

// Preview PNG for inspection.
if let data = pngData(drawIcon(size: 1024), pixelSize: 1024) {
    try data.write(to: root.appendingPathComponent(".build/icon-preview.png"))
}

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
process.arguments = [
    "-c", "icns", iconset.path,
    "-o", root.appendingPathComponent("Resources/AppIcon.icns").path,
]
try process.run()
process.waitUntilExit()
print(process.terminationStatus == 0 ? "AppIcon.icns written" : "iconutil failed")
