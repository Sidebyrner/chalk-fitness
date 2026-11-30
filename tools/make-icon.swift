// Draws Chalk's app icon: a chalk tick on slate, in the Night Shift palette.
//
//   swift tools/make-icon.swift
//
// Writes the iOS icon (full-bleed square, the system rounds it) and the Mac icons
// (the rounded tile drawn in, on the 1024 grid with margins, at every size).
import AppKit
import CoreGraphics
import Foundation

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let iosSet = root.appendingPathComponent("App/Chalk/Assets.xcassets/AppIcon.appiconset")
let macSet = root.appendingPathComponent("App/ChalkMac/Assets.xcassets/AppIcon.appiconset")

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

/// Deterministic noise, so every run draws the same chalk.
struct Rand {
    var state: UInt64
    mutating func next() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((state >> 33) & 0xFFFFFF) / CGFloat(0xFFFFFF)
    }
}

/// Draws the artwork into a square of side `s` at the context's origin.
func drawArt(_ ctx: CGContext, side s: CGFloat) {
    // Slate: Night Shift paper to surface, lit from the top left.
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [rgb(0x26303F), rgb(0x151B26)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])

    // Faint wiped-chalk haze across the slate.
    var r = Rand(state: 7)
    for _ in 0..<900 {
        let x = r.next() * s, y = r.next() * s
        let d = (0.6 + r.next() * 2.2) * s / 1024
        ctx.setFillColor(rgb(0xECE6D8, 0.025 + r.next() * 0.035))
        ctx.fillEllipse(in: CGRect(x: x, y: y, width: d, height: d))
    }

    // The tick, as a chalk stroke: a dense core of dabs along the path, ragged edges,
    // and dust that falls away from it. Coordinates on a 1024 grid, y up.
    let k = s / 1024
    let points: [(CGFloat, CGFloat)] = [(262, 548), (430, 380), (772, 702)]
    func along(_ t: CGFloat) -> CGPoint {
        // Two straight legs, the second longer, joined at the bottom of the tick.
        let a = points[0], b = points[1], c = points[2]
        let l1 = hypot(b.0 - a.0, b.1 - a.1), l2 = hypot(c.0 - b.0, c.1 - b.1)
        let d = t * (l1 + l2)
        if d <= l1 { let u = d / l1; return CGPoint(x: a.0 + (b.0 - a.0) * u, y: a.1 + (b.1 - a.1) * u) }
        let u = (d - l1) / l2
        return CGPoint(x: b.0 + (c.0 - b.0) * u, y: b.1 + (c.1 - b.1) * u)
    }
    let width: CGFloat = 104
    var rr = Rand(state: 42)
    // Core: overlapping dabs, slightly thinner at the start and end of the stroke.
    for i in 0..<16000 {
        let t = CGFloat(i) / 16000
        let p = along(t)
        let taper = 0.78 + 0.22 * sin(.pi * min(1, t * 1.15))
        let w = width * taper
        let ox = (rr.next() - 0.5) * w, oy = (rr.next() - 0.5) * w
        // Fewer dabs reach the edges, which leaves them ragged like chalk on stone.
        if hypot(ox, oy) > w * 0.5 * (0.78 + rr.next() * 0.3) { continue }
        let d = (2 + rr.next() * 5) * k
        ctx.setFillColor(rgb(0xF2EEE4, 0.42 + rr.next() * 0.5))
        ctx.fillEllipse(in: CGRect(x: (p.x + ox) * k - d / 2, y: (p.y + oy) * k - d / 2, width: d, height: d))
    }
    // Grain: small dark gaps where the chalk skipped over the slate.
    for _ in 0..<900 {
        let p = along(rr.next())
        let ox = (rr.next() - 0.5) * width * 0.9, oy = (rr.next() - 0.5) * width * 0.9
        let d = (1.5 + rr.next() * 4) * k
        ctx.setFillColor(rgb(0x1B2230, 0.25 + rr.next() * 0.35))
        ctx.fillEllipse(in: CGRect(x: (p.x + ox) * k - d / 2, y: (p.y + oy) * k - d / 2, width: d, height: d))
    }
    // Dust falling below the stroke.
    for _ in 0..<700 {
        let p = along(rr.next())
        let ox = (rr.next() - 0.5) * width * 1.6
        let oy = -(width * 0.5 + rr.next() * 120)
        let d = (1 + rr.next() * 3.5) * k
        ctx.setFillColor(rgb(0xECE6D8, 0.06 + rr.next() * 0.18 * (1 - min(1, -oy / 170))))
        ctx.fillEllipse(in: CGRect(x: (p.x + ox) * k - d / 2, y: (p.y + oy) * k - d / 2, width: d, height: d))
    }
    // One amber fleck, the Night Shift accent.
    ctx.setFillColor(rgb(0xE3A43C, 0.95))
    ctx.fillEllipse(in: CGRect(x: 792 * k, y: 742 * k, width: 34 * k, height: 34 * k))
}

func context(_ px: Int, opaque: Bool = false) -> CGContext {
    CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: (opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast).rawValue)!
}

func write(_ ctx: CGContext, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

/// iOS: one 1024 square, full bleed, no alpha. The system applies the mask.
func iosIcon() -> CGContext {
    let ctx = context(1024, opaque: true)
    drawArt(ctx, side: 1024)
    return ctx
}

/// Mac: the tile drawn in, 824 on the 1024 grid, with the system's corner radius and a soft shadow.
func macIcon(_ px: Int) -> CGContext {
    let ctx = context(px)
    let s = CGFloat(px), tile = s * 824 / 1024, inset = (s - tile) / 2
    let rect = CGRect(x: inset, y: inset + s * 0.01, width: tile, height: tile)
    let path = CGPath(roundedRect: rect, cornerWidth: tile * 0.225, cornerHeight: tile * 0.225, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03, color: rgb(0x000000, 0.35))
    ctx.addPath(path); ctx.setFillColor(rgb(0x151B26)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    ctx.translateBy(x: inset, y: inset + s * 0.01)
    drawArt(ctx, side: tile)
    ctx.restoreGState()
    return ctx
}

let fm = FileManager.default
try? fm.createDirectory(at: iosSet, withIntermediateDirectories: true)
try? fm.createDirectory(at: macSet, withIntermediateDirectories: true)

write(iosIcon(), to: iosSet.appendingPathComponent("icon-1024.png"))
try! """
{
  "images" : [
    { "filename" : "icon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
""".write(to: iosSet.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

var images: [String] = []
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = size * scale, name = "mac-\(size)@\(scale)x.png"
        write(macIcon(px), to: macSet.appendingPathComponent(name))
        images.append(#"    { "filename" : "\#(name)", "idiom" : "mac", "scale" : "\#(scale)x", "size" : "\#(size)x\#(size)" }"#)
    }
}
try! """
{
  "images" : [
\(images.joined(separator: ",\n"))
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
""".write(to: macSet.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

for set in [iosSet.deletingLastPathComponent(), macSet.deletingLastPathComponent()] {
    try! #"{ "info" : { "author" : "xcode", "version" : 1 } }"#.write(to: set.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
}
print("Wrote \(iosSet.path) and \(macSet.path)")
