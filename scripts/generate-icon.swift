#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-icns-path>\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])
let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("xclock-icon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

let specs: [(name: String, px: Int)] = [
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

func renderIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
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
    guard let ctx = NSGraphicsContext.current?.cgContext else { return nil }

    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = rect.width * 0.23
    let bgPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Layered Apple Liquid Glass Blue Gradient
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let colors = [
        NSColor(calibratedRed: 0.24, green: 0.66, blue: 1.00, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.02, green: 0.42, blue: 0.94, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.02, green: 0.24, blue: 0.68, alpha: 1.0).cgColor,
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
    }

    // Specular top glass sheen
    let sheenRect = CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height * 0.55)
    let sheenColors = [
        NSColor.white.withAlphaComponent(0.32).cgColor,
        NSColor.white.withAlphaComponent(0.0).cgColor,
    ] as CFArray
    if let sheenGrad = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            sheenGrad,
            start: CGPoint(x: sheenRect.midX, y: sheenRect.maxY),
            end: CGPoint(x: sheenRect.midX, y: sheenRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // Subtle glass rim
    ctx.addPath(bgPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.42).cgColor)
    ctx.setLineWidth(max(1, s * 0.014))
    ctx.strokePath()

    // Clock Face Dial
    let center = CGPoint(x: s / 2, y: s / 2)
    let dialRadius = rect.width * 0.34
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.14).cgColor)
    ctx.addArc(center: center, radius: dialRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.fillPath()

    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.95).cgColor)
    ctx.setLineWidth(max(1.2, s * 0.036))
    ctx.addArc(center: center, radius: dialRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // 4 Cardinal Ticks
    if size >= 64 {
        ctx.setLineCap(.round)
        ctx.setLineWidth(max(1, s * 0.02))
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.65).cgColor)
        for i in 0..<4 {
            let angle = CGFloat(i) * (.pi / 2)
            let p1 = CGPoint(x: center.x + cos(angle) * dialRadius * 0.78, y: center.y + sin(angle) * dialRadius * 0.78)
            let p2 = CGPoint(x: center.x + cos(angle) * dialRadius * 0.64, y: center.y + sin(angle) * dialRadius * 0.64)
            ctx.move(to: p1)
            ctx.addLine(to: p2)
            ctx.strokePath()
        }
    }

    // Hour & Minute hands (10:10 aesthetic)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(max(1.5, s * 0.045))
    ctx.move(to: center)
    ctx.addLine(to: CGPoint(x: center.x - dialRadius * 0.38, y: center.y + dialRadius * 0.24))
    ctx.strokePath()

    ctx.setLineWidth(max(1.3, s * 0.036))
    ctx.move(to: center)
    ctx.addLine(to: CGPoint(x: center.x + dialRadius * 0.50, y: center.y + dialRadius * 0.36))
    ctx.strokePath()

    // Center hub
    let hubR = max(1.2, s * 0.04)
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.addArc(center: center, radius: hubR, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.fillPath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for spec in specs {
    if let data = renderIcon(size: spec.px) {
        try data.write(to: tempDir.appendingPathComponent(spec.name))
    }
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", tempDir.path, "-o", outputICNS.path]
try process.run()
process.waitUntilExit()
try? FileManager.default.removeItem(at: tempDir)

if process.terminationStatus != 0 {
    fputs("iconutil failed with status \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}
