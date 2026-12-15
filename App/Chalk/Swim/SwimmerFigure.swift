import SwiftUI
import ChalkKit

/// The animated swimmer for a drill: `SwimFigure` looping at its pace, side on, in the
/// water. Tap to pause. With Reduce Motion on, or `animated` off, it holds the drill's key
/// moment. Near limbs in ink, far ones muted, gear in the accent, the water in the pool's blue.
struct SwimmerFigure: View {
    let drill: SwimDrill
    var animated = true
    /// Thicker lines for small sizes.
    var stroke: Double = 1
    /// Frame the head and arms only, square, for a small tile.
    var closeUp = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var paused = false

    var body: some View {
        let figure = SwimFigure.for(drill.id)
        let box = closeUp ? figure.closeUp() : figure.bounds()
        Group {
            if !animated || reduceMotion {
                SwimmerCanvas(joints: figure.joints(at: figure.keyTime), box: box, stroke: stroke,
                              fade: !closeUp, wave: figure.keyTime)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate / figure.seconds
                    SwimmerCanvas(joints: figure.joints(at: t), box: box, stroke: stroke, fade: !closeUp,
                                  wave: timeline.date.timeIntervalSinceReferenceDate / 2.4)
                }
                .contentShape(Rectangle())
                .onTapGesture { paused.toggle() }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(paused ? "Plays the drill" : "Pauses the drill")
            }
        }
        .aspectRatio((box.maxX - box.minX) / (box.maxY - box.minY), contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A swimmer doing \(drill.name)")
    }
}

/// One frame of the swimmer, its loop's box fitted to the view.
struct SwimmerCanvas: View {
    let joints: SwimJoints
    let box: (minX: Double, minY: Double, maxX: Double, maxY: Double)
    var stroke: Double = 1
    /// Fade the water out at the sides, so it doesn't end in a hard edge.
    var fade = true
    /// Where the surface's ripple is, in cycles.
    var wave: Double = 0

    var body: some View {
        Canvas { ctx, size in
            let j = joints
            let side = min(size.width / (box.maxX - box.minX), size.height / (box.maxY - box.minY))
            let origin = CGPoint(x: (size.width - (box.maxX - box.minX) * side) / 2,
                                 y: (size.height - (box.maxY - box.minY) * side) / 2)
            let bulk = 1 + (stroke - 1) * 0.35
            func pt(_ p: FigurePoint) -> CGPoint {
                CGPoint(x: origin.x + (p.x - box.minX) * side, y: origin.y + (box.maxY - p.y) * side)
            }
            func circle(_ p: FigurePoint, _ r: Double) -> Path {
                let c = pt(p), rr = r * side
                return Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2))
            }
            /// A limb segment: round at both ends, `ra` wide at `a`, `rb` at `b`.
            func capsule(_ a: FigurePoint, _ b: FigurePoint, _ ra: Double, _ rb: Double) -> [Path] {
                let ra = ra * bulk, rb = rb * bulk
                let dx = b.x - a.x, dy = b.y - a.y, len = max(hypot(dx, dy), 1e-6)
                let n = FigurePoint(-dy / len * ra, dx / len * ra), m = FigurePoint(-dy / len * rb, dx / len * rb)
                var body = Path()
                body.addLines([pt(a + n), pt(b + m), pt(b - m), pt(a - n)])
                body.closeSubpath()
                return [body, circle(a, ra), circle(b, rb)]
            }
            func fill(_ shapes: [Path], _ color: Color, in c: inout GraphicsContext) {
                for p in shapes { c.fill(p, with: .color(color)) }
            }
            /// Clears a thin gap around shapes, so a near limb reads in front of the body.
            func cut(_ shapes: [Path], in c: inout GraphicsContext) {
                var eraser = c
                eraser.blendMode = .destinationOut
                for p in shapes {
                    eraser.fill(p, with: .color(.black))
                    eraser.stroke(p, with: .color(.black), lineWidth: 0.012 * side * bulk)
                }
            }
            func unit(_ p: FigurePoint) -> FigurePoint {
                let len = max(hypot(p.x, p.y), 1e-6)
                return FigurePoint(p.x / len, p.y / len)
            }
            func arm(_ elbow: FigurePoint, _ hand: FigurePoint) -> [Path] {
                var shapes = capsule(j.neck, elbow, 0.024, 0.018) + capsule(elbow, hand, 0.018, 0.013)
                if j.fists {
                    shapes.append(circle(hand, 0.019 * bulk))
                } else {
                    // An open hand, fingers on along the forearm.
                    let along = unit(hand - elbow)
                    shapes += capsule(hand, hand + FigurePoint(along.x * 0.03, along.y * 0.03), 0.014, 0.009)
                }
                return shapes
            }
            func leg(_ knee: FigurePoint, _ ankle: FigurePoint, _ toe: FigurePoint) -> [Path] {
                capsule(j.hip, knee, 0.036, 0.024) + capsule(knee, ankle, 0.026, 0.016) + capsule(ankle, toe, 0.014, 0.009)
            }

            let near = Color.ink, far = Color.mute, gear = Color.accent

            // The pool around the swimmer: the wall and floor sit behind everything.
            if let wall = j.wall {
                let x0 = min(wall, wall + 0.03 * j.wallSide), x1 = max(wall, wall + 0.03 * j.wallSide)
                let top = pt(FigurePoint(x0, 0.03)), bottom = pt(FigurePoint(x1, j.floor ?? box.minY))
                ctx.fill(Path(CGRect(x: top.x, y: top.y, width: bottom.x - top.x, height: bottom.y - top.y)),
                         with: .color(far.opacity(0.3)))
            }
            if let floor = j.floor {
                var line = Path()
                line.move(to: pt(FigurePoint(box.minX, floor)))
                line.addLine(to: pt(FigurePoint(j.wall ?? box.maxX, floor)))
                ctx.stroke(line, with: .color(far.opacity(0.45)), lineWidth: 1.5 * stroke)
            }

            var body = ctx
            body.opacity = j.opacity

            // Far side first, muted: the far arm and leg.
            fill(arm(j.elbow2, j.hand2), far, in: &body)
            fill(leg(j.knee2, j.ankle2, j.toe2), far, in: &body)

            // The trunk: hips to shoulders, a little fuller at the chest.
            let torso = capsule(j.hip, j.spineMid, 0.04, 0.042) + capsule(j.spineMid, j.neck, 0.042, 0.046)
            let neckToHead = j.head - j.neck
            let head = capsule(j.neck, j.neck + FigurePoint(neckToHead.x * 0.6, neckToHead.y * 0.6), 0.019, 0.019)
                + [circle(j.head, MoveAnimation.headRadius * 0.94)]
            cut(torso + head, in: &body)
            fill(torso + head, near, in: &body)

            // Goggles: on the face, sliding toward the viewer as the head turns to breathe.
            if j.headTurn > -0.3 {
                let r = MoveAnimation.headRadius
                let forward = unit(neckToHead)
                let toward = 1 - max(j.headTurn, 0)
                let lens = j.head + FigurePoint(forward.x * r * 0.5 + j.front.x * r * 0.42 * toward,
                                                forward.y * r * 0.5 + j.front.y * r * 0.42 * toward)
                body.fill(circle(lens, r * 0.3), with: .color(.swim))
            }

            // Near leg, then near arm, each cut out from what's behind it.
            let nearLeg = leg(j.knee, j.ankle, j.toe)
            cut(nearLeg, in: &body)
            fill(nearLeg, near, in: &body)

            if j.board.count == 2 {
                let a = pt(j.board[0]), b = pt(j.board[1])
                let thick = 0.024 * side
                let rect = CGRect(x: a.x, y: a.y, width: b.x - a.x, height: thick)
                body.fill(Path(roundedRect: rect, cornerRadius: thick / 2), with: .color(gear))
            }

            let nearArm = arm(j.elbow, j.hand)
            cut(nearArm, in: &body)
            fill(nearArm, near, in: &body)

            if j.snorkel.count > 1 {
                var tube = Path()
                tube.addLines(j.snorkel.map(pt))
                body.stroke(tube, with: .color(gear), style: StrokeStyle(lineWidth: 0.012 * side * bulk, lineCap: .round, lineJoin: .round))
            }

            for (i, b) in j.bubbles.enumerated() {
                let r = (0.006 + 0.0025 * Double(i % 3)) * bulk
                body.stroke(circle(b, r), with: .color(Color.swim.opacity(0.8)), lineWidth: max(1, 0.004 * side))
            }

            // The water over everything below the surface: a light tint, so what's under reads
            // as under, and a gently moving surface line, both fading out at the sides.
            // The water stops at a wall instead of running past it.
            let left = j.wall.flatMap { j.wallSide < 0 ? $0 : nil } ?? box.minX
            let right = j.wall.flatMap { j.wallSide > 0 ? $0 : nil } ?? box.maxX
            let width = right - left
            var surface = Path()
            let steps = 48
            for k in 0...steps {
                let x = left + width * Double(k) / Double(steps)
                let y = 0.004 * sin(2 * .pi * (x / 0.18 - wave))
                k == 0 ? surface.move(to: pt(FigurePoint(x, y))) : surface.addLine(to: pt(FigurePoint(x, y)))
            }
            var pool = surface
            pool.addLine(to: pt(FigurePoint(right, j.floor ?? box.minY)))
            pool.addLine(to: pt(FigurePoint(left, j.floor ?? box.minY)))
            pool.closeSubpath()
            func across(_ opacity: Double) -> GraphicsContext.Shading {
                guard fade else { return .color(Color.swim.opacity(opacity)) }
                let clear = Color.swim.opacity(0), full = Color.swim.opacity(opacity)
                // Fade the open sides only; the water meets a wall at full strength.
                let start = left == box.minX ? clear : full, end = right == box.maxX ? clear : full
                return .linearGradient(Gradient(stops: [.init(color: start, location: 0), .init(color: full, location: 0.12),
                                                        .init(color: full, location: 0.88), .init(color: end, location: 1)]),
                                       startPoint: pt(FigurePoint(left, 0)), endPoint: pt(FigurePoint(right, 0)))
            }
            ctx.fill(pool, with: across(0.14))
            ctx.stroke(surface, with: across(0.75), lineWidth: 1.5 * stroke)
        }
    }
}

private extension FigurePoint {
    static func + (a: FigurePoint, b: FigurePoint) -> FigurePoint { .init(a.x + b.x, a.y + b.y) }
    static func - (a: FigurePoint, b: FigurePoint) -> FigurePoint { .init(a.x - b.x, a.y - b.y) }
}
