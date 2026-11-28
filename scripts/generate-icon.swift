#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let args = CommandLine.arguments
let outputICNS = args.count > 1 ? args[1] : "Resources/AppIcon.icns"

let fm = FileManager.default
let tempDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AirChalk-\(UUID().uuidString).iconset")
try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tempDir) }

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func renderIcon(size px: Int) -> CGImage? {
    let s = CGFloat(px)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = s * 0.08
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()
    let bgColors = [
        CGColor(srgbRed: 0.11, green: 0.14, blue: 0.24, alpha: 1.0),
        CGColor(srgbRed: 0.06, green: 0.08, blue: 0.15, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
            options: []
        )
    }

    let glowColors = [
        CGColor(srgbRed: 0.26, green: 0.72, blue: 1.0, alpha: 0.35),
        CGColor(srgbRed: 0.26, green: 0.72, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let radial = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        let center = CGPoint(x: s * 0.72, y: s * 0.72)
        ctx.drawRadialGradient(radial, startCenter: center, startRadius: 0, endCenter: center, endRadius: s * 0.48, options: [])
    }
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16))
    ctx.setLineWidth(max(1.0, s * 0.015))
    ctx.strokePath()
    ctx.restoreGState()

    let strokePath = CGMutablePath()
    strokePath.move(to: CGPoint(x: s * 0.24, y: s * 0.32))
    strokePath.addCurve(
        to: CGPoint(x: s * 0.56, y: s * 0.64),
        control1: CGPoint(x: s * 0.34, y: s * 0.76),
        control2: CGPoint(x: s * 0.44, y: s * 0.22)
    )
    strokePath.addCurve(
        to: CGPoint(x: s * 0.78, y: s * 0.68),
        control1: CGPoint(x: s * 0.64, y: s * 0.84),
        control2: CGPoint(x: s * 0.72, y: s * 0.56)
    )

    ctx.saveGState()
    ctx.setLineWidth(max(2.0, s * 0.095))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.addPath(strokePath)
    ctx.replacePathWithStrokedPath()
    ctx.clip()

    let inkColors = [
        CGColor(srgbRed: 1.00, green: 0.36, blue: 0.45, alpha: 1.0),
        CGColor(srgbRed: 1.00, green: 0.74, blue: 0.22, alpha: 1.0),
        CGColor(srgbRed: 0.20, green: 0.84, blue: 0.96, alpha: 1.0)
    ] as CFArray
    if let inkGrad = CGGradient(colorsSpace: colorSpace, colors: inkColors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawLinearGradient(
            inkGrad,
            start: CGPoint(x: s * 0.20, y: s * 0.30),
            end: CGPoint(x: s * 0.82, y: s * 0.72),
            options: []
        )
    }
    ctx.restoreGState()

    let tip = CGPoint(x: s * 0.78, y: s * 0.68)
    let ringR = s * 0.09
    let ringRect = CGRect(x: tip.x - ringR, y: tip.y - ringR, width: ringR * 2, height: ringR * 2)
    ctx.saveGState()
    ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.22))
    ctx.fillEllipse(in: ringRect)
    ctx.setStrokeColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.9))
    ctx.setLineWidth(max(1.0, s * 0.022))
    ctx.strokeEllipse(in: ringRect)
    ctx.restoreGState()

    return ctx.makeImage()
}

for (name, size) in specs {
    guard let cgImage = renderIcon(size: size) else {
        fputs("Failed to render \(name)\n", stderr)
        exit(1)
    }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to encode \(name)\n", stderr)
        exit(1)
    }
    try png.write(to: tempDir.appendingPathComponent(name))
}

let outURL = URL(fileURLWithPath: outputICNS)
try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tempDir.path, "-o", outURL.path]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus != 0 {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}
print("Generated \(outURL.path)")
