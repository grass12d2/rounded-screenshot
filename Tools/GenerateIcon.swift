// Generates the layer artwork for RoundedScreenshot/AppIcon.icon.
// Usage: swift Tools/GenerateIcon.swift <output-assets-directory>
// Draws only with CoreGraphics; nothing is downloaded.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let space = CGColorSpace(name: CGColorSpace.displayP3)!

func makeContext() -> CGContext {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    return ctx
}

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}

func save(_ ctx: CGContext, to url: URL) {
    let image = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("Could not write \(url.path)") }
}

// Coordinates are CoreGraphics (origin bottom-left).
let card = CGRect(x: 196, y: 256, width: 632, height: 512)
let cardRadius: CGFloat = 96

// Layer 1: the "screenshot" — a landscape card with rounded corners.
func drawScreenshot() -> CGContext {
    let ctx = makeContext()
    let path = CGPath(roundedRect: card, cornerWidth: cardRadius, cornerHeight: cardRadius, transform: nil)
    ctx.addPath(path)
    ctx.clip()

    // Sky.
    let sky = CGGradient(colorsSpace: space,
                         colors: [color(0.62, 0.84, 1.0), color(0.93, 0.97, 1.0)] as CFArray,
                         locations: [0, 1])!
    ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: card.maxY), end: CGPoint(x: 0, y: card.minY), options: [])

    // Sun.
    ctx.setFillColor(color(1.0, 0.80, 0.30))
    ctx.fillEllipse(in: CGRect(x: card.minX + 112, y: card.maxY - 210, width: 104, height: 104))

    // Back hill.
    let back = CGMutablePath()
    back.move(to: CGPoint(x: card.minX, y: card.minY + 210))
    back.addCurve(to: CGPoint(x: card.maxX, y: card.minY + 150),
                  control1: CGPoint(x: card.minX + 220, y: card.minY + 340),
                  control2: CGPoint(x: card.minX + 420, y: card.minY + 120))
    back.addLine(to: CGPoint(x: card.maxX, y: card.minY))
    back.addLine(to: CGPoint(x: card.minX, y: card.minY))
    back.closeSubpath()
    ctx.addPath(back)
    ctx.setFillColor(color(0.36, 0.78, 0.70))
    ctx.fillPath()

    // Front hill.
    let front = CGMutablePath()
    front.move(to: CGPoint(x: card.minX, y: card.minY + 90))
    front.addCurve(to: CGPoint(x: card.maxX, y: card.minY + 230),
                   control1: CGPoint(x: card.minX + 260, y: card.minY + 40),
                   control2: CGPoint(x: card.minX + 440, y: card.minY + 280))
    front.addLine(to: CGPoint(x: card.maxX, y: card.minY))
    front.addLine(to: CGPoint(x: card.minX, y: card.minY))
    front.closeSubpath()
    ctx.addPath(front)
    ctx.setFillColor(color(0.18, 0.62, 0.48))
    ctx.fillPath()
    return ctx
}

// Layer 2: the corner guide, drawn just outside the card — a dashed outline of the
// original sharp corner, a solid arc showing the new rounded corner, and a handle.
func drawCorner() -> CGContext {
    let ctx = makeContext()
    let gap: CGFloat = 44
    let corner = CGPoint(x: card.maxX + gap, y: card.maxY + gap)
    let radius = cardRadius + gap
    let reach: CGFloat = 230

    // The sharp corner that gets cut away.
    ctx.setStrokeColor(color(1, 1, 1, 0.7))
    ctx.setLineWidth(14)
    ctx.setLineCap(.butt)
    ctx.setLineDash(phase: 0, lengths: [26, 18])
    ctx.move(to: CGPoint(x: corner.x - radius, y: corner.y))
    ctx.addLine(to: corner)
    ctx.addLine(to: CGPoint(x: corner.x, y: corner.y - radius))
    ctx.strokePath()

    // The new rounded outline: straight edges flowing into the arc.
    ctx.setLineDash(phase: 0, lengths: [])
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(color(1, 1, 1))
    ctx.setLineWidth(26)
    let center = CGPoint(x: corner.x - radius, y: corner.y - radius)
    ctx.move(to: CGPoint(x: corner.x - reach, y: corner.y))
    ctx.addArc(tangent1End: corner, tangent2End: CGPoint(x: corner.x, y: corner.y - reach), radius: radius)
    ctx.addLine(to: CGPoint(x: corner.x, y: corner.y - reach))
    ctx.strokePath()

    let mid = CGPoint(x: center.x + radius * cos(.pi / 4), y: center.y + radius * sin(.pi / 4))
    ctx.setFillColor(color(1, 1, 1))
    ctx.fillEllipse(in: CGRect(x: mid.x - 46, y: mid.y - 46, width: 92, height: 92))
    ctx.setFillColor(color(0.20, 0.40, 0.98))
    ctx.fillEllipse(in: CGRect(x: mid.x - 22, y: mid.y - 22, width: 44, height: 44))
    return ctx
}

let args = CommandLine.arguments
guard args.count == 2 else {
    FileHandle.standardError.write("usage: swift GenerateIcon.swift <assets-dir>\n".data(using: .utf8)!)
    exit(2)
}
let dir = URL(fileURLWithPath: args[1], isDirectory: true)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
save(drawScreenshot(), to: dir.appendingPathComponent("screenshot.png"))
save(drawCorner(), to: dir.appendingPathComponent("corner.png"))
print("Wrote layers to \(dir.path)")
