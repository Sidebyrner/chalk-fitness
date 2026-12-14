import SwiftUI
import CoreGraphics

// The hand-made pieces of "Chalk on stone" (DESIGN.md section 5): the tally of the week,
// a chalk stroke, and the grain that sits on every surface. Shared with the widgets.

// MARK: - Seeded randomness

/// A small deterministic generator, so a stroke wobbles the same way every time it draws.
struct ChalkRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }

    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
    }

    /// -1 to 1.
    mutating func wobble() -> Double { next() * 2 - 1 }
}

// MARK: - Chalk stroke

/// One hand-drawn line from `start` to `end`, in unit coordinates of its frame, with a slight
/// bow and uneven ends. Animate `.trim` to draw it in.
struct ChalkStroke: Shape {
    var start: CGPoint
    var end: CGPoint
    var seed: UInt64 = 1
    /// How far the middle may bow, as a fraction of the stroke's length.
    var bow: Double = 0.035

    func path(in rect: CGRect) -> Path {
        var rng = ChalkRandom(seed: seed)
        func point(_ p: CGPoint) -> CGPoint { CGPoint(x: rect.minX + p.x * rect.width, y: rect.minY + p.y * rect.height) }
        let a = point(start), b = point(end)
        let dx = b.x - a.x, dy = b.y - a.y
        let length = max(1, hypot(dx, dy))
        let nx = -dy / length, ny = dx / length
        let jitter = { (scale: Double) -> CGFloat in CGFloat(rng.wobble() * scale) }
        let a2 = CGPoint(x: a.x + jitter(length * 0.02), y: a.y + jitter(length * 0.02))
        let b2 = CGPoint(x: b.x + jitter(length * 0.02), y: b.y + jitter(length * 0.02))
        let bend = CGFloat(rng.wobble() * bow) * length
        let c1 = CGPoint(x: a2.x + dx * 0.33 + nx * bend, y: a2.y + dy * 0.33 + ny * bend)
        let c2 = CGPoint(x: a2.x + dx * 0.66 + nx * bend * 0.6, y: a2.y + dy * 0.66 + ny * bend * 0.6)
        var path = Path()
        path.move(to: a2)
        path.addCurve(to: b2, control1: c1, control2: c2)
        return path
    }
}

// MARK: - Tally

/// The week as chalk tally marks: four upright strokes and a fifth across, a mark for each
/// session done, then faint marks for the ones still planned. Draws in once on appear, and
/// a newly logged session draws its stroke in.
struct ChalkTally: View {
    let done: Int
    let target: Int
    var color: Color = .ink
    var ghost: Color = .line
    var height: CGFloat = 44
    var lineWidth: CGFloat = 4.5
    /// Draw the strokes in on appear. Off for widgets, which don't animate.
    var animated: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    private var total: Int { max(done, target) }

    var body: some View {
        let groups = stride(from: 0, to: max(total, 1), by: 5).map { $0 }
        HStack(alignment: .bottom, spacing: height * 0.42) {
            ForEach(groups, id: \.self) { first in
                group(first: first, count: min(5, total - first))
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of \(target) sessions done")
        .onAppear {
            guard animated, !reduceMotion else { shown = done; return }
            shown = 0
            withAnimation(.easeOut(duration: 0.55).delay(0.15)) { shown = done }
        }
        .onChange(of: done) { _, value in
            if reduceMotion || !animated { shown = value } else {
                withAnimation(.easeOut(duration: 0.5)) { shown = value }
            }
        }
    }

    private func group(first: Int, count: Int) -> some View {
        let upright = min(count, 4)
        let width = height * 0.18 * CGFloat(max(upright, 1)) + height * 0.1
        return ZStack {
            ForEach(0..<count, id: \.self) { i in
                let index = first + i
                let isDone = index < done
                stroke(i: i, upright: upright, seed: UInt64(index + 1) * 7919)
                    .trim(from: 0, to: isDone ? (index < shown || !animated ? 1 : 0) : 1)
                    .stroke(isDone ? color : ghost,
                            style: StrokeStyle(lineWidth: isDone ? lineWidth : lineWidth * 0.7, lineCap: .round, lineJoin: .round))
                    .opacity(isDone ? 0.94 : 0.55)
            }
        }
        .frame(width: width, height: height)
    }

    private func stroke(i: Int, upright: Int, seed: UInt64) -> ChalkStroke {
        if i < 4 {
            let step = 1.0 / Double(max(upright, 1))
            let x = step * (Double(i) + 0.5)
            return ChalkStroke(start: CGPoint(x: x, y: 0.04), end: CGPoint(x: x + 0.02, y: 0.96), seed: seed)
        }
        return ChalkStroke(start: CGPoint(x: -0.12, y: 0.78), end: CGPoint(x: 1.12, y: 0.22), seed: seed, bow: 0.05)
    }
}

// MARK: - Chalk tick

/// A tick drawn in two chalk strokes. Bounces in when `on` turns true.
struct ChalkTick: View {
    var on: Bool
    var color: Color = .ink
    var size: CGFloat = 22
    var lineWidth: CGFloat = 3

    var body: some View {
        ZStack {
            ChalkStroke(start: CGPoint(x: 0.12, y: 0.55), end: CGPoint(x: 0.4, y: 0.82), seed: 3, bow: 0.02)
                .trim(from: 0, to: on ? 1 : 0)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            ChalkStroke(start: CGPoint(x: 0.4, y: 0.82), end: CGPoint(x: 0.9, y: 0.18), seed: 5, bow: 0.04)
                .trim(from: 0, to: on ? 1 : 0)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .animation(.easeOut(duration: 0.18).delay(on ? 0.1 : 0), value: on)
        }
        .frame(width: size, height: size)
        .animation(.easeOut(duration: 0.12), value: on)
        .accessibilityHidden(true)
    }
}

// MARK: - Grain

/// A tile of fine noise, made once and repeated over a surface so flat fills read as
/// paper or stone. Static: it never moves.
enum Grain {
    nonisolated(unsafe) private static var cached: CGImage?

    static var image: CGImage? {
        if let cached { return cached }
        let side = 128
        var bytes = [UInt8](repeating: 0, count: side * side * 2)
        var rng = ChalkRandom(seed: 42)
        for i in 0..<(side * side) {
            let light = rng.next() > 0.5                            // white or black speck
            let alpha = UInt8(min(255, pow(rng.next(), 2.2) * 255))   // mostly faint
            bytes[i * 2] = light ? alpha : 0                          // premultiplied
            bytes[i * 2 + 1] = alpha
        }
        let made = bytes.withUnsafeMutableBytes { buffer -> CGImage? in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 2, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            return context.makeImage()
        }
        cached = made
        return made
    }
}

struct GrainLayer: View {
    var opacity: Double

    var body: some View {
        if let image = Grain.image {
            Image(decorative: image, scale: 2)
                .resizable(resizingMode: .tile)
                .opacity(opacity)
                .blendMode(.overlay)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
