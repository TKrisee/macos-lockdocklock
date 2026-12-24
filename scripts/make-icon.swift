// Draws the app icon and writes Resources/AppIcon.icns and Resources/AppIcon.png.
// Run from the project folder: swift scripts/make-icon.swift
import AppKit
import SwiftUI

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
        green: CGFloat(hex >> 8 & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
}

func fill(_ context: CGContext, _ path: CGPath, top: CGColor, bottom: CGColor) {
    let bounds = path.boundingBox
    let gradient = CGGradient(colorsSpace: nil, colors: [bottom, top] as CFArray, locations: [0, 1])!
    context.saveGState()
    context.addPath(path)
    context.clip()
    context.drawLinearGradient(
        gradient,
        start: CGPoint(x: bounds.midX, y: bounds.minY),
        end: CGPoint(x: bounds.midX, y: bounds.maxY),
        options: []
    )
    context.restoreGState()
}

/// Draws on a 1024 x 1024 canvas with the origin at the bottom left.
func drawIcon(_ context: CGContext) {
    let pixelsPerPoint = context.ctm.a
    func shadow(_ blur: CGFloat, _ drop: CGFloat, _ alpha: CGFloat) {
        // Shadows ignore the context's scale.
        context.setShadow(
            offset: CGSize(width: 0, height: -drop * pixelsPerPoint),
            blur: blur * pixelsPerPoint,
            color: color(0x04163A, alpha)
        )
    }

    // Background, on Apple's icon grid.
    let background = rounded(CGRect(x: 100, y: 100, width: 824, height: 824), 185)
    context.saveGState()
    shadow(24, 10, 0.35)
    context.addPath(background)
    context.setFillColor(color(0x0B3D91))
    context.fillPath()
    context.restoreGState()
    fill(context, background, top: color(0x4DB5F7), bottom: color(0x0B3A8C))

    // Dock.
    let dock = rounded(CGRect(x: 186, y: 276, width: 652, height: 204), 64)
    context.addPath(dock)
    context.setFillColor(color(0xFFFFFF, 0.24))
    context.fillPath()
    context.addPath(dock)
    context.setStrokeColor(color(0xFFFFFF, 0.5))
    context.setLineWidth(5)
    context.strokePath()

    // Apps on either side.
    let apps: [(CGFloat, UInt32, UInt32)] = [(222, 0xFF9A76, 0xF2553D), (670, 0xFFD968, 0xF7A81B)]
    for (x, top, bottom) in apps {
        fill(context, rounded(CGRect(x: x, y: 312, width: 132, height: 132), 32), top: color(top), bottom: color(bottom))
    }

    // Padlock, enlarged like a magnified Dock icon.
    let body = CGRect(x: 388, y: 312, width: 248, height: 212)
    context.saveGState()
    shadow(30, 12, 0.45)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    let shackle = CGMutablePath()
    shackle.move(to: CGPoint(x: 436, y: body.maxY - 20))
    shackle.addLine(to: CGPoint(x: 436, y: body.maxY + 76))
    shackle.addArc(center: CGPoint(x: 512, y: body.maxY + 76), radius: 76, startAngle: .pi, endAngle: 0, clockwise: true)
    shackle.addLine(to: CGPoint(x: 588, y: body.maxY - 20))
    context.addPath(shackle)
    context.setStrokeColor(color(0xE3EDFA))
    context.setLineWidth(46)
    context.strokePath()
    fill(context, rounded(body, 52), top: color(0xFFFFFF), bottom: color(0xD5E3F7))
    context.endTransparencyLayer()
    context.restoreGState()

    // Keyhole.
    context.setFillColor(color(0x0F4299))
    context.fillEllipse(in: CGRect(x: 484, y: 412, width: 56, height: 56))
    context.addPath(rounded(CGRect(x: 499, y: 362, width: 26, height: 80), 13))
    context.fillPath()
}

func png(pixels: Int) -> Data {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)
    drawIcon(context)
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

let files = FileManager.default
let iconset = files.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).iconset")
try files.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try png(pixels: size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try png(pixels: size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
try files.removeItem(at: iconset)
guard iconutil.terminationStatus == 0 else { exit(1) }
try png(pixels: 512).write(to: URL(fileURLWithPath: "Resources/AppIcon.png"))
print("Wrote Resources/AppIcon.icns and Resources/AppIcon.png")
