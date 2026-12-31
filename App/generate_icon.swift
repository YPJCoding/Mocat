#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Generates Mocat's macOS Mocat.icns (original monoline sitting-cat "Mocat" mark).
/// Usage: swift App/generate_icon.swift [output.icns] [optional-preview.png]
let outIcnsPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "App/Mocat.icns"
let previewPngPath = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : nil

let colorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

/// Draws Mocat inside a normalized 48×48 coordinate space (y-down).
func drawMocatGlyph(in ctx: CGContext, rect: CGRect, lineWidth: CGFloat) {
    ctx.saveGState()
    let sx = rect.width / 48.0
    let sy = rect.height / 48.0
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: sx, y: -sy)

    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(lineWidth / sx)

    let cx: CGFloat = 26.4
    let baseY: CGFloat = 41.4
    let leftBaseX: CGFloat = 12.2
    let rightBaseX: CGFloat = 40.6

    // Body + pointed ears
    let body = CGMutablePath()
    body.move(to: CGPoint(x: leftBaseX, y: baseY - 1.2))
    body.addQuadCurve(to: CGPoint(x: rightBaseX, y: baseY - 1.2), control: CGPoint(x: cx, y: baseY + 1.6))
    body.addCurve(
        to: CGPoint(x: 36.2, y: 5.6),
        control1: CGPoint(x: 40.4, y: 27.2),
        control2: CGPoint(x: 39.0, y: 12.0)
    )
    body.addQuadCurve(to: CGPoint(x: 31.5, y: 11.8), control: CGPoint(x: 33.0, y: 7.8))
    body.addQuadCurve(to: CGPoint(x: 21.3, y: 11.8), control: CGPoint(x: cx, y: 11.0))
    body.addQuadCurve(to: CGPoint(x: 16.6, y: 5.6), control: CGPoint(x: 19.8, y: 7.8))
    body.addCurve(
        to: CGPoint(x: leftBaseX, y: baseY - 1.2),
        control1: CGPoint(x: 13.8, y: 12.0),
        control2: CGPoint(x: 12.4, y: 27.2)
    )
    ctx.addPath(body)
    ctx.strokePath()

    // Curled tail on the bottom-left
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: leftBaseX, y: baseY - 1.2))
    tail.addCurve(
        to: CGPoint(x: 6.0, y: 36.2),
        control1: CGPoint(x: 9.2, y: 40.3),
        control2: CGPoint(x: 6.8, y: 39.0)
    )
    tail.addCurve(
        to: CGPoint(x: 10.2, y: 29.2),
        control1: CGPoint(x: 4.8, y: 32.8),
        control2: CGPoint(x: 6.8, y: 29.4)
    )
    ctx.addPath(tail)
    ctx.strokePath()

    // Crisp oval eyes
    let leftEye = CGRect(x: 18.6, y: 17.8, width: 3.6, height: 4.6)
    let rightEye = CGRect(x: 30.6, y: 17.8, width: 3.6, height: 4.6)
    ctx.strokeEllipse(in: leftEye)
    ctx.strokeEllipse(in: rightEye)

    // Cute "w" cat mouth
    let mouth = CGMutablePath()
    mouth.move(to: CGPoint(x: cx - 3.0, y: 25.4))
    mouth.addQuadCurve(to: CGPoint(x: cx, y: 24.8), control: CGPoint(x: cx - 1.5, y: 27.6))
    mouth.addQuadCurve(to: CGPoint(x: cx + 3.0, y: 25.4), control: CGPoint(x: cx + 1.5, y: 27.6))
    ctx.addPath(mouth)
    ctx.strokePath()

    ctx.restoreGState()
}

func renderIcon(pixelSize: Int) -> CGImage {
    let s = CGFloat(pixelSize)
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let plateSize = (s * 824.0 / 1024.0).rounded()
    let origin = ((s - plateSize) / 2.0).rounded()
    let plateRect = CGRect(x: origin, y: origin, width: plateSize, height: plateSize)
    let cornerRadius = plateSize * 0.225
    let squircle = CGPath(roundedRect: plateRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Soft outer shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -12.0 * s / 1024.0),
        blur: 24.0 * s / 1024.0,
        color: CGColor(colorSpace: colorSpace, components: [0, 0, 0, 0.30])!
    )
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.10, 0.14, 0.21, 1.0])!)
    ctx.addPath(squircle)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle and paint deep slate-indigo -> cool teal-slate gradient
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let gradColors = [
        CGColor(colorSpace: colorSpace, components: [0.16, 0.24, 0.34, 1.0])!,
        CGColor(colorSpace: colorSpace, components: [0.09, 0.15, 0.23, 1.0])!,
        CGColor(colorSpace: colorSpace, components: [0.07, 0.12, 0.18, 1.0])!,
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: plateRect.midX, y: plateRect.maxY),
        end: CGPoint(x: plateRect.midX, y: plateRect.minY),
        options: []
    )

    let glowColors = [
        CGColor(colorSpace: colorSpace, components: [0.35, 0.72, 0.76, 0.24])!,
        CGColor(colorSpace: colorSpace, components: [0.35, 0.72, 0.76, 0.0])!,
    ] as CFArray
    let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0])!
    ctx.drawRadialGradient(
        glow,
        startCenter: CGPoint(x: plateRect.midX, y: plateRect.midY + plateSize * 0.04),
        startRadius: 0,
        endCenter: CGPoint(x: plateRect.midX, y: plateRect.midY + plateSize * 0.04),
        endRadius: plateSize * 0.58,
        options: []
    )

    // Delicate inner edge highlight
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.15])!)
    ctx.setLineWidth(max(1.0, 2.0 * s / 1024.0))
    let insetRect = plateRect.insetBy(dx: max(0.5, 1.0 * s / 1024.0), dy: max(0.5, 1.0 * s / 1024.0))
    let innerPath = CGPath(roundedRect: insetRect, cornerWidth: cornerRadius - 1, cornerHeight: cornerRadius - 1, transform: nil)
    ctx.addPath(innerPath)
    ctx.strokePath()

    // One size larger Mocat glyph (inset 8.5% instead of 14.5%)
    let glyphInset = plateSize * 0.085
    let glyphRect = plateRect.insetBy(dx: glyphInset, dy: glyphInset)
    let strokeWidth = max(1.1, plateSize * 0.026)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -5.0 * s / 1024.0),
        blur: 14.0 * s / 1024.0,
        color: CGColor(colorSpace: colorSpace, components: [0, 0, 0, 0.36])!
    )
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [0.97, 0.99, 1.0, 1.0])!)
    drawMocatGlyph(in: ctx, rect: glyphRect, lineWidth: strokeWidth)
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    ctx.restoreGState()
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "generate_icon", code: 1)
    }
    try data.write(to: url)
}

let fm = FileManager.default
let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("mocat-icon-\(UUID().uuidString).iconset", isDirectory: true)
try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tmpDir) }

let entries: [(String, Int)] = [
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

var masterImage: CGImage?
for (name, size) in entries {
    let img = renderIcon(pixelSize: size)
    if size == 1024 { masterImage = img }
    try writePNG(img, to: tmpDir.appendingPathComponent(name))
}

if let previewPngPath, let masterImage {
    try writePNG(masterImage, to: URL(fileURLWithPath: previewPngPath))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tmpDir.path, "-o", outIcnsPath]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(1)
}
print("Generated \(outIcnsPath)")
