import SwiftUI

/// Chip's moods. The same names and order as ChalkKit's `Pressure.Mood`; kept here because the
/// widgets share only App/Shared and never link ChalkKit.
enum ChipMood: String, CaseIterable, Codable, Sendable, Comparable {
    case proud, ready, waiting, worried, crumbling, wrecked, asleep

    /// Better to worse, in the order above.
    static func < (a: ChipMood, b: ChipMood) -> Bool {
        (allCases.firstIndex(of: a) ?? 0) < (allCases.firstIndex(of: b) ?? 0)
    }

    /// For VoiceOver.
    var spoken: String {
        switch self {
        case .proud: "Chip is proud"
        case .ready: "Chip is ready"
        case .waiting: "Chip is waiting"
        case .worried: "Chip is worried"
        case .crumbling: "Chip is crumbling"
        case .wrecked: "Chip is a pile of dust"
        case .asleep: "Chip is asleep"
        }
    }
}

/// Chip, a block of chalk: the streak's mascot (Phase 11, Track B). It stands tall when the
/// day counts, cracks through an unanswered evening and turns to dust when a day is missed.
///
/// Drawn in shapes so the app, the widgets and the Mac share it with no image files. The
/// drawing is on a 104 by 102 grid (the concept sheet, mock/mascots.html) scaled to the frame.
/// It stays behind this one view, so a rendered character can replace it later.
struct ChipView: View {
    let mood: ChipMood
    var size: CGFloat = 96
    /// Small idle motion in the app. Widgets and Reduce Motion get the still pose.
    var animated = true
    /// Outlines only, in one colour, for the Lock Screen and tinted Home Screens.
    var mono = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if animated && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                    canvas(t: context.date.timeIntervalSinceReferenceDate)
                }
            } else {
                canvas(t: 0)
            }
        }
        .frame(width: size, height: size * ChipDrawing.height / ChipDrawing.width)
        .accessibilityElement()
        .accessibilityLabel(mood.spoken)
        .accessibilityAddTraits(.isImage)
    }

    private func canvas(t: Double) -> some View {
        Canvas { context, canvasSize in
            var c = context
            let scale = canvasSize.width / ChipDrawing.width
            c.scaleBy(x: scale, y: scale)
            c.translateBy(x: -ChipDrawing.originX, y: -ChipDrawing.originY)
            ChipDrawing(context: c, t: t, mono: mono).draw(mood)
        }
    }
}

/// The drawing itself, a port of the concept sheet's SVG.
private struct ChipDrawing {
    static let originX: CGFloat = 8
    static let originY: CGFloat = 8
    static let width: CGFloat = 104
    static let height: CGFloat = 102

    var context: GraphicsContext
    var t: Double
    var mono = false

    // Features sit on the chalk, so they stay dark in both modes; the outline follows the page.
    // One colour drops the fills and draws every line in white, which the system tints.
    var ink: Color { mono ? .white : Color(hex: 0x17191C) }
    var outline: Color { mono ? .white : Color.ink }
    var chalk: Color { mono ? .clear : Color(hex: 0xF7F3EA) }
    var shade: Color { mono ? .clear : Color(hex: 0xE4DCCB) }
    var dust: Color { mono ? .white.opacity(0.6) : Color(hex: 0xCFC6B4) }
    var amber: Color { mono ? .white : Color(hex: 0xE9A23B) }
    var tearBlue: Color { mono ? .white : Color(hex: 0x5B8DEF) }
    var tongue: Color { mono ? .clear : Color(hex: 0xE5482B) }
    var eyeWhite: Color { mono ? .clear : .white }
    var groundLine: Color { mono ? .white.opacity(0.5) : Color.line }
    var faceText: Color { mono ? .white : Color.mute }
    var dial: Color { mono ? .clear : Color.surface }

    /// The same drawing in another context (moved or rotated).
    private func with(_ c: GraphicsContext) -> ChipDrawing {
        var d = self
        d.context = c
        return d
    }

    private func wave(_ speed: Double, _ amount: Double, phase: Double = 0) -> CGFloat {
        CGFloat(sin(t * speed + phase) * amount)
    }

    func draw(_ mood: ChipMood) {
        ground()
        switch mood {
        case .proud:
            var c = context
            c.translateBy(x: 0, y: wave(3, 1.2))
            let d = with(c)
            d.arm(40, 58, 26, 38, fist: true)
            d.arm(80, 58, 94, 38, fist: true)
            d.body(y: 20, h: 78)
            d.eyes(52, 68, 46, .happy)
            d.mouth(60, 58, .grin)
            let pulse = 1 + wave(4, 0.18)
            sparkle(20, 26, 5 * pulse)
            sparkle(100, 20, 6 * (2 - pulse))
            sparkle(104, 62, 4 * pulse)
            dots([(30, 100, 2), (92, 98, 1.6)])
        case .ready:
            var c = context
            c.translateBy(x: 0, y: wave(2, 0.8))
            let d = with(c)
            d.arm(40, 70, 30, 84)
            d.arm(80, 66, 94, 54 + wave(3, 1.5), fist: true)
            d.body()
            d.eyes(52, 68, 50, .dot)
            d.mouth(60, 61, .smile)
        case .waiting:
            arm(40, 70, 32, 86)
            arm(80, 70, 88, 86)
            body()
            eyes(52 + wave(0.8, 1.2), 68 + wave(0.8, 1.2), 50, .side)
            mouth(61, 61, .flat)
            clock(100, 28, hand: t)
        case .worried:
            var c = context
            c.translateBy(x: wave(9, 0.35), y: 0)
            let d = with(c)
            d.arm(40, 70, 32, 86)
            d.arm(80, 70, 88, 86)
            d.body()
            d.crack([(82, 36), (75, 44), (79, 49), (72, 57)])
            d.brows(52, 68, 52)
            d.eyes(52, 68, 52, .dot)
            d.mouth(60, 63, .wavy)
            d.sweat(30, 40 + wave(1.5, 1.5))
        case .crumbling:
            crumbling()
        case .wrecked:
            wrecked()
        case .asleep:
            body(x: 22, y: 70 + wave(1.2, 0.6), w: 74, h: 34)
            eyes(44, 58, 86, .closed)
            mouth(51, 92, .smile)
            zzz(80, 58)
        }
    }

    // MARK: Parts

    private func stroke(_ path: Path, _ color: Color, _ width: CGFloat) {
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private func ground() {
        stroke(Path { p in p.move(to: CGPoint(x: 14, y: 104)); p.addLine(to: CGPoint(x: 106, y: 104)) }, groundLine, 2)
    }

    func body(x: CGFloat = 38, y: CGFloat = 26, w: CGFloat = 44, h: CGFloat = 72) {
        let shape = Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: 8)
        context.fill(shape, with: .color(chalk))
        context.fill(Path(roundedRect: CGRect(x: x + w - 12, y: y + 3, width: 9, height: h - 6), cornerRadius: 4), with: .color(shade))
        stroke(shape, outline, 3)
    }

    func arm(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, fist: Bool = false) {
        stroke(Path { p in p.move(to: CGPoint(x: x1, y: y1)); p.addLine(to: CGPoint(x: x2, y: y2)) }, outline, 3)
        if fist {
            context.fill(circle(x2, y2, 3.4), with: .color(chalk))
            stroke(circle(x2, y2, 3.4), outline, 2.4)
        }
    }

    func crack(_ points: [(CGFloat, CGFloat)], width: CGFloat = 2) {
        stroke(Path { p in
            p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        }, outline, width)
    }

    enum Eye { case dot, side, happy, closed, wide, sad }

    func eyes(_ x1: CGFloat, _ x2: CGFloat, _ y: CGFloat, _ kind: Eye) {
        eye(x1, y, kind)
        eye(x2, y, kind)
    }

    private func eye(_ x: CGFloat, _ y: CGFloat, _ kind: Eye) {
        switch kind {
        case .dot, .side:
            let dx: CGFloat = kind == .side ? 2 : 0
            context.fill(circle(x + dx, y, 3.4), with: .color(ink))
            context.fill(circle(x + dx + 1.2, y - 1.2, 1), with: .color(eyeWhite))
        case .happy:
            stroke(Path { p in
                p.move(to: CGPoint(x: x - 4.5, y: y + 1.5))
                p.addQuadCurve(to: CGPoint(x: x + 4.5, y: y + 1.5), control: CGPoint(x: x, y: y - 5))
            }, ink, 2.6)
        case .closed:
            stroke(Path { p in
                p.move(to: CGPoint(x: x - 4.5, y: y))
                p.addQuadCurve(to: CGPoint(x: x + 4.5, y: y), control: CGPoint(x: x, y: y + 3.5))
            }, ink, 2.4)
        case .wide:
            context.fill(circle(x, y, 5), with: .color(eyeWhite))
            stroke(circle(x, y, 5), ink, 2)
            context.fill(circle(x, y + 0.5, 2.2), with: .color(ink))
        case .sad:
            context.fill(circle(x, y + 1, 3), with: .color(ink))
        }
    }

    func brows(_ x1: CGFloat, _ x2: CGFloat, _ y: CGFloat) {
        stroke(Path { p in
            p.move(to: CGPoint(x: x1 - 5, y: y - 7)); p.addLine(to: CGPoint(x: x1 + 3, y: y - 10))
            p.move(to: CGPoint(x: x2 - 3, y: y - 10)); p.addLine(to: CGPoint(x: x2 + 5, y: y - 7))
        }, ink, 2.4)
    }

    enum Mouth { case smile, grin, flat, wavy, o, frown }

    func mouth(_ x: CGFloat, _ y: CGFloat, _ kind: Mouth) {
        switch kind {
        case .smile:
            stroke(Path { p in
                p.move(to: CGPoint(x: x - 6, y: y)); p.addQuadCurve(to: CGPoint(x: x + 6, y: y), control: CGPoint(x: x, y: y + 6))
            }, ink, 2.6)
        case .grin:
            context.fill(Path { p in
                p.move(to: CGPoint(x: x - 8, y: y - 1))
                p.addQuadCurve(to: CGPoint(x: x + 8, y: y - 1), control: CGPoint(x: x, y: y + 11))
                p.closeSubpath()
            }, with: .color(ink))
            stroke(Path { p in
                p.move(to: CGPoint(x: x - 4, y: y + 4.5)); p.addQuadCurve(to: CGPoint(x: x + 4, y: y + 4.5), control: CGPoint(x: x, y: y + 7))
            }, tongue, 2.4)
        case .flat:
            stroke(Path { p in p.move(to: CGPoint(x: x - 5, y: y + 2)); p.addLine(to: CGPoint(x: x + 5, y: y + 2)) }, ink, 2.6)
        case .wavy:
            stroke(Path { p in
                p.move(to: CGPoint(x: x - 7, y: y + 2))
                p.addQuadCurve(to: CGPoint(x: x, y: y + 2), control: CGPoint(x: x - 3.5, y: y - 1))
                p.addQuadCurve(to: CGPoint(x: x + 7, y: y + 2), control: CGPoint(x: x + 3.5, y: y + 5))
            }, ink, 2.6)
        case .o:
            context.fill(Path(ellipseIn: CGRect(x: x - 3.2, y: y - 2, width: 6.4, height: 8)), with: .color(ink))
        case .frown:
            stroke(Path { p in
                p.move(to: CGPoint(x: x - 6, y: y + 4)); p.addQuadCurve(to: CGPoint(x: x + 6, y: y + 4), control: CGPoint(x: x, y: y - 2))
            }, ink, 2.6)
        }
    }

    private func sparkle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        context.fill(Path { p in
            p.move(to: CGPoint(x: x, y: y - r))
            p.addQuadCurve(to: CGPoint(x: x + r, y: y), control: CGPoint(x: x, y: y))
            p.addQuadCurve(to: CGPoint(x: x, y: y + r), control: CGPoint(x: x, y: y))
            p.addQuadCurve(to: CGPoint(x: x - r, y: y), control: CGPoint(x: x, y: y))
            p.addQuadCurve(to: CGPoint(x: x, y: y - r), control: CGPoint(x: x, y: y))
        }, with: .color(amber))
    }

    private func clock(_ x: CGFloat, _ y: CGFloat, hand: Double) {
        context.fill(circle(x, y, 9), with: .color(dial))
        stroke(circle(x, y, 9), outline, 2.2)
        let angle = hand * 0.6
        stroke(Path { p in
            p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x, y: y - 5.5))
            p.move(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x + 4.5 * CGFloat(sin(angle + 2)), y: y - 4.5 * CGFloat(cos(angle + 2))))
        }, outline, 2.2)
    }

    func sweat(_ x: CGFloat, _ y: CGFloat) {
        context.fill(Path { p in
            p.move(to: CGPoint(x: x, y: y - 6))
            p.addQuadCurve(to: CGPoint(x: x, y: y + 3), control: CGPoint(x: x + 5, y: y + 1))
            p.addQuadCurve(to: CGPoint(x: x, y: y - 6), control: CGPoint(x: x - 5, y: y + 1))
        }, with: .color(tearBlue))
    }

    private func tear(_ x: CGFloat, _ y: CGFloat) {
        context.fill(Path { p in
            p.move(to: CGPoint(x: x, y: y))
            p.addQuadCurve(to: CGPoint(x: x, y: y + 8), control: CGPoint(x: x + 3.5, y: y + 6))
            p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 3.5, y: y + 6))
        }, with: .color(tearBlue))
    }

    private func dots(_ points: [(CGFloat, CGFloat, CGFloat)]) {
        for (x, y, r) in points { context.fill(circle(x, y, r), with: .color(dust)) }
    }

    private func zzz(_ x: CGFloat, _ y: CGFloat) {
        let drift = CGFloat((t * 3).truncatingRemainder(dividingBy: 4))
        for i in 0..<3 {
            let text = Text("z").font(.system(size: 10 + CGFloat(i) * 3, weight: .bold)).foregroundStyle(faceText)
            context.draw(text, at: CGPoint(x: x + CGFloat(i) * 9, y: y - CGFloat(i) * 11 - drift), anchor: .bottomLeading)
        }
    }

    private func chunk(_ points: [(CGFloat, CGFloat)], width: CGFloat = 2) {
        let path = Path { p in
            p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            p.closeSubpath()
        }
        context.fill(path, with: .color(chalk))
        stroke(path, outline, width)
    }

    private func crumbling() {
        var c = context
        c.translateBy(x: 60, y: 102)
        c.rotate(by: .degrees(-5 + Double(wave(6, 0.6))))
        c.translateBy(x: -60, y: -102)
        let d = with(c)
        let broken = Path { p in
            p.move(to: CGPoint(x: 46, y: 32))
            p.addLine(to: CGPoint(x: 66, y: 32)); p.addLine(to: CGPoint(x: 72, y: 38)); p.addLine(to: CGPoint(x: 76, y: 34))
            p.addLine(to: CGPoint(x: 82, y: 40)); p.addLine(to: CGPoint(x: 82, y: 96))
            p.addQuadCurve(to: CGPoint(x: 76, y: 102), control: CGPoint(x: 82, y: 102))
            p.addLine(to: CGPoint(x: 44, y: 102))
            p.addQuadCurve(to: CGPoint(x: 38, y: 96), control: CGPoint(x: 38, y: 102))
            p.addLine(to: CGPoint(x: 38, y: 40))
            p.addQuadCurve(to: CGPoint(x: 46, y: 32), control: CGPoint(x: 38, y: 32))
            p.closeSubpath()
        }
        c.fill(broken, with: .color(chalk))
        c.stroke(broken, with: .color(outline), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        d.crack([(40, 60), (50, 64), (47, 72), (58, 78)])
        d.crack([(82, 50), (72, 58), (76, 66), (68, 74), (74, 84)])
        d.crack([(60, 102), (62, 92), (56, 86)])
        d.brows(52, 68, 52)
        d.eyes(52, 68, 52, .wide)
        d.mouth(60, 66, .o)
        chunk([(88, 66), (96, 62), (98, 70), (90, 72)])
        chunk([(92, 86), (99, 84), (100, 91), (94, 92)])
        // Dust keeps falling.
        let fall = CGFloat((t * 10).truncatingRemainder(dividingBy: 14))
        dots([(26, 101, 2.4), (34, 98, 1.6), (86, 100, 2.2), (98, 101, 1.8), (104, 96, 1.4)])
        dots([(90, 76 + fall, 1.4), (96, 80 + fall * 0.8, 1.2)].filter { $0.1 < 103 })
    }

    private func wrecked() {
        let pile = Path { p in
            p.move(to: CGPoint(x: 20, y: 104))
            p.addQuadCurve(to: CGPoint(x: 42, y: 78), control: CGPoint(x: 26, y: 82))
            p.addQuadCurve(to: CGPoint(x: 62, y: 70), control: CGPoint(x: 50, y: 66))
            p.addQuadCurve(to: CGPoint(x: 82, y: 80), control: CGPoint(x: 76, y: 66))
            p.addQuadCurve(to: CGPoint(x: 100, y: 104), control: CGPoint(x: 96, y: 84))
        }
        var filled = pile
        filled.closeSubpath()
        context.fill(filled, with: .color(chalk))
        stroke(pile, outline, 3)
        ground()
        dots([(30, 96, 2), (46, 98, 1.6), (78, 97, 2), (90, 99, 1.6), (58, 100, 1.4)])
        chunk([(96, 99), (103, 97), (102, 103)])
        brows(52, 68, 88)
        eyes(52, 68, 88, .sad)
        tear(50, 93 + CGFloat((t * 4).truncatingRemainder(dividingBy: 4)))
        mouth(60, 95, .frown)
    }
}

#if DEBUG
#Preview("Chip, every mood") {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: 16) {
            ForEach(ChipMood.allCases, id: \.self) { mood in
                VStack {
                    ChipView(mood: mood, size: 100)
                    Text(mood.rawValue).font(.caption)
                }
            }
        }
        .padding()
    }
}
#endif
