// Draws the app icons for iOS and macOS and the icon shown in the README: a page with blacked-out
// parts, like the animation shown during analysis, on a coloured background.
//
// Run from the repository root:  swift scripts/make-icon.swift

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// A line of "text" on the page. Widths and positions are fractions of the page's text width.
struct Line {
    let width: CGFloat
    var redaction: (start: CGFloat, length: CGFloat)?
}

let lines: [Line] = [
    Line(width: 0.55, redaction: (0, 0.55)),
    Line(width: 0.70, redaction: (0, 0.48)),
    Line(width: 1.00, redaction: (0.62, 0.38)),
    Line(width: 0.90),
    Line(width: 1.00, redaction: (0.30, 0.45)),
    Line(width: 0.85, redaction: (0.50, 0.35)),
]

enum Shape {
    /// Fills the square, without transparency. iOS rounds the corners itself.
    case square
    /// Fills the square, with rounded corners.
    case rounded
    /// What macOS expects: rounded corners, a transparent border around the icon and a soft shadow.
    case mac
}

func icon(size: Int, shape: Shape) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let alpha = shape == .square ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast
    let context = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: alpha.rawValue)!
    // Everything below is drawn in a square of 1024 with the origin at the top left. On macOS the
    // icon takes up 824 of 1024 points of the image.
    let border: CGFloat = shape == .mac ? 100 : 0
    let scale = (CGFloat(size) - 2 * border * CGFloat(size) / 1024) / 1024
    context.translateBy(x: border * CGFloat(size) / 1024, y: CGFloat(size) - border * CGFloat(size) / 1024)
    context.scaleBy(x: scale, y: -scale)

    if shape != .square {
        let outline = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 1024, height: 1024), cornerWidth: 230, cornerHeight: 230, transform: nil)
        if shape == .mac {
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 24 * scale, color: color(0x000000, alpha: 0.30))
            context.setFillColor(color(0x4F8CFF))
            context.addPath(outline)
            context.fillPath()
            context.restoreGState()
        }
        context.addPath(outline)
        context.clip()
    }
    let background = CGGradient(colorsSpace: space, colors: [color(0x4F8CFF), color(0x7A3CF0)] as CFArray, locations: nil)!
    context.drawLinearGradient(background, start: .zero, end: CGPoint(x: 1024, y: 1024), options: [])

    let page = CGRect(x: 232, y: 152, width: 560, height: 720)
    context.saveGState()
    // The shadow is not affected by the context's scale, so it is scaled by hand.
    context.setShadow(offset: CGSize(width: 0, height: -14 * scale), blur: 40 * scale, color: color(0x000000, alpha: 0.30))
    context.setFillColor(color(0xFFFFFF))
    context.addPath(CGPath(roundedRect: page, cornerWidth: 48, cornerHeight: 48, transform: nil))
    context.fillPath()
    context.restoreGState()

    let margin: CGFloat = 76, textWidth = page.width - 2 * margin
    let lineHeight: CGFloat = 62, strokeHeight: CGFloat = 30
    let lineSpacing = (page.height - 2 * margin - CGFloat(lines.count) * lineHeight) / CGFloat(lines.count - 1)
    for (index, line) in lines.enumerated() {
        let top = page.minY + margin + CGFloat(index) * (lineHeight + lineSpacing)
        let stroke = CGRect(x: page.minX + margin, y: top + (lineHeight - strokeHeight) / 2, width: textWidth * line.width, height: strokeHeight)
        context.setFillColor(color(0x000000, alpha: 0.16))
        context.addPath(CGPath(roundedRect: stroke, cornerWidth: strokeHeight / 2, cornerHeight: strokeHeight / 2, transform: nil))
        context.fillPath()
        if let redaction = line.redaction {
            let box = CGRect(x: page.minX + margin + textWidth * redaction.start, y: top, width: textWidth * redaction.length, height: lineHeight)
            context.setFillColor(color(0x111111))
            context.addPath(CGPath(roundedRect: box, cornerWidth: 8, cornerHeight: 8, transform: nil))
            context.fillPath()
        }
    }
    return context.makeImage()!
}

func write(_ image: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path)
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Cannot write \(path). Run this script from the repository root.")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Cannot write \(path)") }
    print("Wrote \(path)")
}

let iconSet = "App/Assets.xcassets/AppIcon.appiconset"
write(icon(size: 1024, shape: .square), to: "\(iconSet)/icon-ios.png")
for size in [16, 32, 64, 128, 256, 512, 1024] {
    write(icon(size: size, shape: .mac), to: "\(iconSet)/icon-mac-\(size).png")
}
write(icon(size: 512, shape: .rounded), to: "docs/icon.png")
