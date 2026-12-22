#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-icns-path>\n", stderr)
    exit(1)
}

let outputIcnsPath = CommandLine.arguments[1]
let fm = FileManager.default
let tempIconset = fm.temporaryDirectory.appendingPathComponent("Janus-\(UUID().uuidString).iconset", isDirectory: true)
try fm.createDirectory(at: tempIconset, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tempIconset) }

func drawIcon(pixelSize: Int) -> Data {
    let rep = NSBitmapImageRep(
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
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(pixelSize)
    let inset = s * 0.08
    let bgRect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = bgRect.width * 0.225

    // Deep twilight indigo/slate macOS squircle backdrop
    let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: cornerRadius, yRadius: cornerRadius)
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.24, alpha: 1.0),
        NSColor(calibratedRed: 0.06, green: 0.08, blue: 0.14, alpha: 1.0),
    ])!
    gradient.draw(in: bgPath, angle: -90)

    // Subtle rim light
    NSColor.white.withAlphaComponent(0.16).setStroke()
    bgPath.lineWidth = max(1, s * 0.012)
    bgPath.stroke()

    // Warm gold / bronze + cool cyan split glow inside the arch (two realms!)
    let archLeft = s * 0.27
    let archRight = s * 0.73
    let archBottom = s * 0.23
    let archSpring = s * 0.54
    let archRadius = (archRight - archLeft) / 2.0
    let archCenter = NSPoint(x: s * 0.5, y: archSpring)

    // Left portal fill (warm amber/gold)
    let leftPortal = NSBezierPath()
    leftPortal.move(to: NSPoint(x: archLeft, y: archBottom))
    leftPortal.line(to: NSPoint(x: archLeft, y: archSpring))
    leftPortal.appendArc(withCenter: archCenter, radius: archRadius, startAngle: 180, endAngle: 90, clockwise: true)
    leftPortal.line(to: NSPoint(x: s * 0.5, y: archBottom))
    leftPortal.close()

    let leftGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.99, green: 0.67, blue: 0.28, alpha: 0.92),
        NSColor(calibratedRed: 0.88, green: 0.36, blue: 0.24, alpha: 0.85),
    ])!
    leftGrad.draw(in: leftPortal, angle: -75)

    // Right portal fill (cool sapphire/teal)
    let rightPortal = NSBezierPath()
    rightPortal.move(to: NSPoint(x: s * 0.5, y: archBottom))
    rightPortal.line(to: NSPoint(x: s * 0.5, y: archSpring + archRadius))
    rightPortal.appendArc(withCenter: archCenter, radius: archRadius, startAngle: 90, endAngle: 0, clockwise: true)
    rightPortal.line(to: NSPoint(x: archRight, y: archBottom))
    rightPortal.close()

    let rightGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.27, green: 0.78, blue: 0.96, alpha: 0.92),
        NSColor(calibratedRed: 0.23, green: 0.42, blue: 0.92, alpha: 0.88),
    ])!
    rightGrad.draw(in: rightPortal, angle: -105)

    // Crisp white Janus doorway frame & center divider
    NSColor.white.withAlphaComponent(0.96).setStroke()

    let archStroke = NSBezierPath()
    archStroke.lineWidth = max(1.5, s * 0.042)
    archStroke.lineCapStyle = .round
    archStroke.lineJoinStyle = .round
    archStroke.move(to: NSPoint(x: archLeft, y: archBottom))
    archStroke.line(to: NSPoint(x: archLeft, y: archSpring))
    archStroke.appendArc(withCenter: archCenter, radius: archRadius, startAngle: 180, endAngle: 0, clockwise: true)
    archStroke.line(to: NSPoint(x: archRight, y: archBottom))
    archStroke.stroke()

    let divider = NSBezierPath()
    divider.lineWidth = max(1.5, s * 0.038)
    divider.lineCapStyle = .round
    divider.move(to: NSPoint(x: s * 0.5, y: archBottom))
    divider.line(to: NSPoint(x: s * 0.5, y: archSpring + archRadius))
    divider.stroke()

    let threshold = NSBezierPath()
    threshold.lineWidth = max(1.5, s * 0.042)
    threshold.lineCapStyle = .round
    threshold.move(to: NSPoint(x: s * 0.20, y: archBottom))
    threshold.line(to: NSPoint(x: s * 0.80, y: archBottom))
    threshold.stroke()

    // Opposing chevrons inside each half
    let chevrons = NSBezierPath()
    chevrons.lineWidth = max(1.2, s * 0.036)
    chevrons.lineCapStyle = .round
    chevrons.lineJoinStyle = .round

    // Left-pointing chevron
    chevrons.move(to: NSPoint(x: s * 0.425, y: s * 0.51))
    chevrons.line(to: NSPoint(x: s * 0.345, y: s * 0.435))
    chevrons.line(to: NSPoint(x: s * 0.425, y: s * 0.36))

    // Right-pointing chevron
    chevrons.move(to: NSPoint(x: s * 0.575, y: s * 0.51))
    chevrons.line(to: NSPoint(x: s * 0.655, y: s * 0.435))
    chevrons.line(to: NSPoint(x: s * 0.575, y: s * 0.36))
    chevrons.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (filename, px) in sizes {
    let data = drawIcon(pixelSize: px)
    try data.write(to: tempIconset.appendingPathComponent(filename))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tempIconset.path, "-o", outputIcnsPath]
try proc.run()
proc.waitUntilExit()

if proc.terminationStatus != 0 {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}
