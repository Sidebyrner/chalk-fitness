import SwiftUI
import ChalkKit

/// The animated figure for a move: one pattern's `MoveAnimation`, looping at its tempo.
/// Tap to pause. With Reduce Motion on it shows the start and end of the rep side by
/// side instead. The near limbs are ink, the far ones muted, weights in the accent.
/// Each rep follows the move's tempo, holds included. Given muscles, the parts of the
/// body they belong to glow, brightest at the hardest point of the rep.
struct MoveFigure: View {
    let pattern: MovementPattern
    /// The exercise's name, for the few moves drawn differently from their pattern.
    var name: String? = nil
    /// The exercise's muscle names. Nil draws no glow; empty uses the pattern's usual ones.
    var muscles: [String]? = nil
    var animated = true
    /// Thicker lines for small sizes, where the detail-view weight reads as hairlines.
    var stroke: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var paused = false

    var body: some View {
        let animation = name.map { MoveAnimation.for(pattern, named: $0) } ?? MoveAnimation.for(pattern)
        let box = animation.bounds()
        let regions = muscles.map { MuscleRegion.regions(muscles: $0, pattern: pattern) } ?? []
        let first = animation.keyframes[0], last = animation.keyframes.last ?? first
        Group {
            if !animated {
                FigureCanvas(animation: animation, pose: last, box: box, stroke: stroke, regions: regions, effort: 1)
            } else if reduceMotion {
                HStack(spacing: 0) {
                    FigureCanvas(animation: animation, pose: first, box: box, stroke: stroke, regions: regions, effort: 0)
                    FigureCanvas(animation: animation, pose: last, box: box, stroke: stroke, regions: regions, effort: 1)
                }
            } else {
                // 30 frames a second is smooth for a stick figure and half the work of 60.
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate / animation.seconds
                    FigureCanvas(animation: animation, pose: animation.pose(at: t), box: box, stroke: stroke,
                                 regions: regions, effort: animation.effort(at: t))
                }
                .contentShape(Rectangle())
                .onTapGesture { paused.toggle() }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(paused ? "Plays the movement" : "Pauses the movement")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(regions.isEmpty ? "\(pattern.label) movement" : "\(pattern.label) movement, working the \(Self.names(regions))")
    }
}

extension MoveFigure {
    static func names(_ regions: Set<MuscleRegion>) -> String {
        MuscleRegion.allCases.filter(regions.contains).map { r -> String in
            switch r {
            case .upperBack: "upper back"
            case .lowerBack: "lower back"
            default: r.rawValue
            }
        }.formatted(.list(type: .and))
    }
}

/// One frame of a figure, its move's box (`MoveAnimation.bounds`) fitted to the view.
/// The body has volume: limbs taper from the joint nearer the trunk, the torso has a
/// chest and hips, and the feet stand on the floor. A soft shadow sits under whatever
/// touches the floor and fades as the body lifts away from it. Near limbs are cut out
/// from what is behind them by a thin gap, so an arm in front of the body still reads.
struct FigureCanvas: View {
    let animation: MoveAnimation
    let pose: Pose
    let box: (minX: Double, minY: Double, maxX: Double, maxY: Double)
    var stroke: Double = 1
    /// Parts of the body that glow, and how strongly (0 to 1) through the rep.
    var regions: Set<MuscleRegion> = []
    var effort: Double = 1

    var body: some View {
        Canvas { ctx, size in
            let view = min(size.width, size.height)
            let side = view / (box.maxX - box.minX)
            let origin = CGPoint(x: (size.width - view) / 2, y: (size.height - view) / 2)
            // Small sizes thicken the body a little, less than they thicken the props' lines.
            let bulk = 1 + (stroke - 1) * 0.35
            func pt(_ p: FigurePoint) -> CGPoint {
                CGPoint(x: origin.x + (p.x - box.minX) * side, y: origin.y + (box.maxY - p.y) * side)
            }
            func line(_ points: [FigurePoint], _ color: Color, _ width: Double) {
                var path = Path()
                path.addLines(points.map(pt))
                ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width * side * stroke, lineCap: .round, lineJoin: .round))
            }
            func circle(_ p: FigurePoint, _ r: Double) -> Path {
                let c = pt(p), rr = r * side
                return Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2))
            }
            func dot(_ p: FigurePoint, _ r: Double, _ color: Color) {
                ctx.fill(circle(p, r), with: .color(color))
            }
            func rect(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ color: Color, corner: Double = 0.01) {
                let a = pt(.init(x0, y1)), b = pt(.init(x1, y0))
                ctx.fill(Path(roundedRect: CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y), cornerRadius: corner * side),
                         with: .color(color))
            }
            /// A limb segment: round at both ends, `ra` wide at `a`, `rb` at `b`.
            func capsule(_ a: FigurePoint, _ b: FigurePoint, _ ra: Double, _ rb: Double) -> [Path] {
                let ra = ra * bulk, rb = rb * bulk
                let dx = b.x - a.x, dy = b.y - a.y, len = max(hypot(dx, dy), 1e-6)
                let n = FigurePoint(-dy / len, dx / len)
                var body = Path()
                body.addLines([pt(a + n * ra), pt(b + n * rb), pt(b - n * rb), pt(a - n * ra)])
                body.closeSubpath()
                return [body, circle(a, ra), circle(b, rb)]
            }
            func fill(_ shapes: [Path], _ color: Color, in c: inout GraphicsContext) {
                for p in shapes { c.fill(p, with: .color(color)) }
            }
            /// Clears a thin gap around shapes, in whatever was drawn before them.
            func cut(_ shapes: [Path], in c: inout GraphicsContext) {
                var eraser = c
                eraser.blendMode = .destinationOut
                for p in shapes {
                    eraser.fill(p, with: .color(.black))
                    eraser.stroke(p, with: .color(.black), lineWidth: 0.014 * side * bulk)
                }
            }
            /// A smooth closed outline through points (Catmull-Rom).
            func smooth(_ points: [FigurePoint]) -> Path {
                var path = Path()
                let n = points.count
                path.move(to: pt(points[0]))
                for i in 0..<n {
                    let p0 = points[(i - 1 + n) % n], p1 = points[i], p2 = points[(i + 1) % n], p3 = points[(i + 2) % n]
                    let c1 = p1 + (p2 - p0) * (1.0 / 6), c2 = p2 - (p3 - p1) * (1.0 / 6)
                    path.addCurve(to: pt(p2), control1: pt(c1), control2: pt(c2))
                }
                path.closeSubpath()
                return path
            }

            let j = animation.joints(pose)
            let front = animation.view == .front
            let near = Color.ink, far = Color.mute, weight = Color.accent
            let ground = MoveAnimation.ground

            // The torso: a profile with chest, waist and seat from the side; shoulders
            // wider than the waist from the front.
            let base = front ? FigurePoint((j.hip.x + j.hip2.x) / 2, (j.hip.y + j.hip2.y) / 2) : j.hip
            // The spine: a curve from the hips through its middle to the neck, straight
            // unless the back is rounded or arched. `f` runs 0 at the hips to 1 at the neck.
            let control = j.spineMid * 2 - (base + j.neck) * 0.5
            func along(_ f: Double) -> FigurePoint {
                let a = 1 - f
                return base * (a * a) + control * (2 * a * f) + j.neck * (f * f)
            }
            /// The way the chest faces at `f` along the spine.
            func facing(_ f: Double) -> FigurePoint {
                let d = (control - base) * (2 * (1 - f)) + (j.neck - control) * (2 * f)
                let len = max(hypot(d.x, d.y), 1e-6)
                let up = d * (1 / len)
                return animation.faceUp ? FigurePoint(-up.y, up.x) : FigurePoint(up.y, -up.x)
            }
            let torso: Path = {
                // (along the spine, toward the front, toward the back), in figure units.
                let stations: [(Double, Double, Double)] = front
                    ? [(-0.05, 0.050, 0.050), (0.06, 0.062, 0.062), (0.42, 0.052, 0.052), (0.74, 0.070, 0.070),
                       (0.92, 0.084, 0.084), (1.02, 0.046, 0.046), (1.07, 0.018, 0.018)]
                    : [(-0.06, 0.032, 0.036), (0.08, 0.044, 0.058), (0.42, 0.039, 0.040), (0.72, 0.056, 0.046),
                       (0.93, 0.044, 0.041), (1.06, 0.018, 0.020)]
                let frontSide = stations.map { along($0.0) + facing($0.0) * ($0.1 * bulk) }
                let backSide = stations.reversed().map { along($0.0) - facing($0.0) * ($0.2 * bulk) }
                return smooth(frontSide + backSide)
            }()
            let neckToHead = j.head - j.neck
            let head = capsule(j.neck, j.neck + neckToHead * 0.6, 0.019, 0.019) + [circle(j.head, MoveAnimation.headRadius * 0.94)]

            func leg(_ hip: FigurePoint, _ knee: FigurePoint, _ ankle: FigurePoint, _ heel: FigurePoint, _ toe: FigurePoint) -> [Path] {
                capsule(hip, knee, 0.036, 0.024) + capsule(knee, ankle, 0.026, 0.016)
                    + capsule(heel, toe, 0.013, 0.009) + capsule(ankle, heel, 0.016, 0.013)
            }
            func arm(_ shoulder: FigurePoint, _ elbow: FigurePoint, _ hand: FigurePoint, from: Double = 0) -> [Path] {
                capsule(shoulder + (elbow - shoulder) * from, elbow, 0.024, 0.018) + capsule(elbow, hand, 0.018, 0.013)
                    + [circle(hand, 0.016 * bulk)]
            }
            // Muscle patches. A limb's front is the side that faces forward when it hangs
            // at the figure's side; the front view shows every patch across the whole part.
            let turn: Double = animation.faceUp ? -1 : 1
            func frontOf(_ a: FigurePoint, _ b: FigurePoint) -> FigurePoint {
                let d = b - a, len = max(hypot(d.x, d.y), 1e-6)
                return FigurePoint(-d.y * turn / len, d.x * turn / len)
            }
            /// A soft lens along a limb from `from` to `to` of the way from `a` to `b`, on
            /// its front (+1) or back (-1), or across it (0).
            func limbPatch(_ a: FigurePoint, _ b: FigurePoint, _ ra: Double, _ rb: Double,
                           _ sideOf: Double, _ from: Double, _ to: Double) -> Path {
                let n = frontOf(a, b)
                let ts = [from, (from + to) / 2, to]
                func at(_ t: Double) -> (FigurePoint, Double) { (a + (b - a) * t, (ra + (rb - ra) * t) * bulk) }
                let (outer, inner): (Double, Double) = sideOf == 0 ? (0.8, -0.8) : (0.85 * sideOf, -0.2 * sideOf)
                let edge = ts.map { t in let (c, r) = at(t); return c + n * (r * outer) }
                let back = ts.reversed().map { t in let (c, r) = at(t); return c + n * (r * inner) }
                return smooth(edge + back)
            }
            /// A patch on the torso between two fractions of the spine. From the side it
            /// sits on the front or back; face on, `sideOf` 0 is the middle and 1 both edges.
            func torsoPatch(_ from: Double, _ to: Double, _ sideOf: Double, inner: Double = 0.1, outer: Double = 0.85) -> [Path] {
                let stations: [(Double, Double, Double)] = front
                    ? [(0, 0.06), (0.42, 0.052), (0.74, 0.07), (0.92, 0.084), (1.02, 0.046)].map { ($0.0, $0.1, $0.1) }
                    : [(0.08, 0.044, 0.058), (0.42, 0.039, 0.040), (0.72, 0.056, 0.046), (0.93, 0.044, 0.041)]
                func width(_ f: Double, back: Bool) -> Double {
                    let w = { (s: (Double, Double, Double)) in back ? s.2 : s.1 }
                    guard f > stations[0].0 else { return w(stations[0]) }
                    for (s, t) in zip(stations, stations.dropFirst()) where f <= t.0 {
                        return w(s) + (w(t) - w(s)) * (f - s.0) / (t.0 - s.0)
                    }
                    return w(stations[stations.count - 1])
                }
                let fs = [from, (from + to) / 2, to]
                func lens(_ dir: Double, _ lo: Double, _ hi: Double) -> Path {
                    let back = dir < 0
                    let edge = fs.map { f in along(f) + facing(f) * (dir * width(f, back: back) * hi * bulk) }
                    let rim = fs.reversed().map { f in along(f) + facing(f) * (dir * width(f, back: back) * lo * bulk) }
                    return smooth(edge + rim)
                }
                if !front { return [lens(sideOf, inner, outer)] }
                // Face on, `facing` runs across the body, so +1 and -1 are the two sides.
                if sideOf == 0 { return [lens(1, -outer * 0.6, outer * 0.6)] }
                return [lens(1, inner, outer), lens(-1, inner, outer)]
            }
            func torsoGlow() -> [Path] {
                var out: [Path] = []
                for r in regions {
                    switch r {
                    case .chest: out += front ? torsoPatch(0.64, 0.9, 1, inner: 0.08, outer: 0.75) : torsoPatch(0.6, 0.92, 1)
                    case .abs: out += front ? torsoPatch(0.12, 0.6, 0) : torsoPatch(0.12, 0.58, 1)
                    case .upperBack: out += front ? torsoPatch(0.45, 0.85, 1, inner: 0.6, outer: 1.0) : torsoPatch(0.5, 0.92, -1)
                    case .lowerBack: out += front ? torsoPatch(0.1, 0.45, 0) : torsoPatch(0.1, 0.48, -1)
                    case .glutes: out += front ? [] : torsoPatch(-0.05, 0.22, -1, inner: 0.05, outer: 0.9)
                    default: break
                    }
                }
                return out
            }
            func legGlow(_ hip: FigurePoint, _ knee: FigurePoint, _ ankle: FigurePoint) -> [Path] {
                var out: [Path] = []
                let s: (Double) -> Double = { front ? 0 : $0 }
                for r in regions {
                    switch r {
                    case .quads: out.append(limbPatch(hip, knee, 0.036, 0.024, s(1), 0.12, 0.85))
                    case .hamstrings: out.append(limbPatch(hip, knee, 0.036, 0.024, s(-1), 0.15, 0.85))
                    case .glutes where front: out.append(limbPatch(hip, knee, 0.036, 0.024, 0, 0, 0.3))
                    case .calves: out.append(limbPatch(knee, ankle, 0.026, 0.016, s(-1), 0.1, 0.6))
                    default: break
                    }
                }
                return out
            }
            func armGlow(_ shoulder: FigurePoint, _ elbow: FigurePoint, _ hand: FigurePoint) -> [Path] {
                var out: [Path] = []
                let s: (Double) -> Double = { front ? 0 : $0 }
                for r in regions {
                    switch r {
                    case .shoulders: out.append(limbPatch(shoulder, elbow, 0.024, 0.018, 0, -0.08, 0.38))
                    case .biceps: out.append(limbPatch(shoulder, elbow, 0.024, 0.018, s(1), 0.3, 0.9))
                    case .triceps: out.append(limbPatch(shoulder, elbow, 0.024, 0.018, s(-1), 0.3, 0.9))
                    case .forearms: out.append(limbPatch(elbow, hand, 0.018, 0.013, 0, 0.1, 0.8))
                    default: break
                    }
                }
                return out
            }
            /// Paints patches only where the figure is already drawn, soft at the edges.
            func glow(_ shapes: [Path], in c: inout GraphicsContext) {
                guard !shapes.isEmpty else { return }
                var g = c
                g.blendMode = .sourceAtop
                g.opacity = 0.7 + 0.3 * min(max(effort, 0), 1)
                g.drawLayer { l in
                    l.addFilter(.blur(radius: 0.006 * side * bulk))
                    for p in shapes { l.fill(p, with: .color(.muscle)) }
                }
            }

            let nearLeg = leg(j.hip, j.knee, j.foot, j.heel, j.toe)
            let farLeg = leg(j.hip2, j.knee2, j.foot2, j.heel2, j.toe2)
            let nearArm = arm(j.shoulder, j.elbow, j.hand)
            let farArm = arm(j.shoulder2, j.elbow2, j.hand2)

            // The floor, a shadow under what touches it, and fixed props behind the figure.
            line([.init(box.minX + 0.03, ground), .init(box.maxX - 0.03, ground)], .line, 0.012)
            let contacts = [j.heel, j.toe, j.heel2, j.toe2, j.hand, j.hand2, j.knee, j.knee2, j.elbow, j.elbow2]
            let down = contacts.filter { $0.y - ground < 0.035 }
            let shadow: (x0: Double, x1: Double, strength: Double) = {
                if !down.isEmpty {
                    let xs = down.map(\.x)
                    return (xs.min()! - 0.035, xs.max()! + 0.035, 1)
                }
                let lowest = j.all.map(\.y).min() ?? ground
                let lift = lowest - ground
                return (base.x - 0.06, base.x + 0.06, max(0.25, 1 - lift * 3))
            }()
            do {
                let a = pt(.init(shadow.x0, ground)), b = pt(.init(shadow.x1, ground))
                let w = (b.x - a.x) / 2, h = 0.022 * side
                var c = ctx
                c.translateBy(x: (a.x + b.x) / 2, y: a.y)
                c.scaleBy(x: 1, y: h / w)
                c.fill(Path(ellipseIn: CGRect(x: -w, y: -w, width: w * 2, height: w * 2)),
                       with: .radialGradient(Gradient(colors: [Color.line.opacity(shadow.strength), Color.line.opacity(0)]),
                                             center: .zero, startRadius: 0, endRadius: w))
            }
            for prop in animation.props {
                switch prop {
                case .bar(let y):
                    line([.init(0.28, y), .init(0.72, y)], .mute, 0.018)
                case .bench(let x0, let x1, let y):
                    rect(x0, y - 0.035, x1, y, .line)
                    line([.init(x0 + 0.04, y - 0.035), .init(x0 + 0.04, ground)], .line, 0.012)
                    line([.init(x1 - 0.04, y - 0.035), .init(x1 - 0.04, ground)], .line, 0.012)
                case .rungs(let x):
                    line([.init(x, 0.4), .init(x, 0.98)], .line, 0.014)
                    for k in 0..<7 { line([.init(x - 0.03, 0.5 + Double(k) * 0.075), .init(x + 0.005, 0.5 + Double(k) * 0.075)], .mute, 0.012) }
                case .wall(let x):
                    rect(x - 0.02, ground, x, 0.48, .line)
                case .cable(let anchor):
                    dot(anchor, 0.022, .mute)
                    line([anchor, j.hand], .mute, 0.008)
                default: break
                }
            }

            // The figure, in its own layer so the gaps cut only the figure.
            ctx.drawLayer { fig in
                if front {
                    // Face on, nothing is behind anything else: one colour, and a gap only
                    // where an arm passes the body.
                    fill([torso] + head + farLeg + nearLeg, near, in: &fig)
                    glow(torsoGlow() + legGlow(j.hip, j.knee, j.foot) + legGlow(j.hip2, j.knee2, j.foot2), in: &fig)
                    cut(arm(j.shoulder2, j.elbow2, j.hand2, from: 0.35), in: &fig)
                    cut(arm(j.shoulder, j.elbow, j.hand, from: 0.35), in: &fig)
                    fig.drawLayer { a in
                        fill(farArm + nearArm, near, in: &a)
                        glow(armGlow(j.shoulder, j.elbow, j.hand) + armGlow(j.shoulder2, j.elbow2, j.hand2), in: &a)
                    }
                } else {
                    var back = fig
                    back.opacity = 0.8
                    back.drawLayer { b in
                        fill(farArm, far, in: &b)
                        fill(farLeg, far, in: &b)
                        glow(armGlow(j.shoulder2, j.elbow2, j.hand2) + legGlow(j.hip2, j.knee2, j.foot2), in: &b)
                    }
                    cut(leg(j.hip + (j.knee - j.hip) * 0.3, j.knee, j.foot, j.heel, j.toe), in: &fig)
                    // Each near part in its own layer, so its glow lands on it and not on
                    // what is behind it.
                    fig.drawLayer { b in
                        fill([torso] + head, near, in: &b)
                        glow(torsoGlow(), in: &b)
                    }
                    fig.drawLayer { l in
                        fill(nearLeg, near, in: &l)
                        glow(legGlow(j.hip, j.knee, j.foot), in: &l)
                    }
                    // The gap starts a little way down the upper arm, so the shoulder stays joined.
                    cut(arm(j.shoulder, j.elbow, j.hand, from: 0.35), in: &fig)
                    fig.drawLayer { a in
                        fill(nearArm, near, in: &a)
                        glow(armGlow(j.shoulder, j.elbow, j.hand), in: &a)
                    }
                }
            }

            // Weights at the hands, in front.
            for prop in animation.props {
                switch prop {
                case .barbell:
                    if front {
                        line([j.hand2 - 0.12, j.hand + 0.12], .mute, 0.014)
                        dot(j.hand2 - 0.12, 0.05, weight); dot(j.hand + 0.12, 0.05, weight)
                    } else {
                        dot(j.hand, 0.062, weight.opacity(0.9))
                        dot(j.hand, 0.016, .surface)
                    }
                case .dumbbells:
                    for h in [j.hand, j.hand2] { rect(h.x - 0.04, h.y - 0.018, h.x + 0.04, h.y + 0.018, weight, corner: 0.008) }
                case .kettlebell:
                    dot(.init(j.hand.x, j.hand.y - 0.05), 0.04, weight)
                    line([j.hand, .init(j.hand.x, j.hand.y - 0.02)], weight, 0.012)
                case .band:
                    line([j.hand2, j.hand], weight, 0.01)
                default: break
                }
            }
        }
    }
}

private extension FigurePoint {
    static func - (p: FigurePoint, dx: Double) -> FigurePoint { .init(p.x - dx, p.y) }
    static func + (p: FigurePoint, dx: Double) -> FigurePoint { .init(p.x + dx, p.y) }
    static func + (a: FigurePoint, b: FigurePoint) -> FigurePoint { .init(a.x + b.x, a.y + b.y) }
    static func - (a: FigurePoint, b: FigurePoint) -> FigurePoint { .init(a.x - b.x, a.y - b.y) }
    static func * (p: FigurePoint, k: Double) -> FigurePoint { .init(p.x * k, p.y * k) }
}

/// A move's figure in a small rounded tile, for lists.
struct MoveThumbnail: View {
    let pattern: MovementPattern
    var name: String? = nil
    /// The exercise's muscle names, which glow on the figure. Nil draws no glow.
    var muscles: [String]? = nil
    var size: CGFloat = 46

    var body: some View {
        MoveFigure(pattern: pattern, name: name, muscles: muscles, animated: false, stroke: 1.7)
            .padding(3)
            .frame(width: size, height: size)
            .background(Color.tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
    }
}
