import SwiftUI
import ChalkKit

/// The animated figure for a move: one pattern's `MoveAnimation`, looping at its tempo.
/// Tap to pause. With Reduce Motion on it shows the start and end of the rep side by
/// side instead. The near limbs are ink, the far ones muted, weights in the accent.
struct MoveFigure: View {
    let pattern: MovementPattern
    var animated = true
    /// Thicker lines for small sizes, where the detail-view weight reads as hairlines.
    var stroke: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var paused = false

    var body: some View {
        let animation = MoveAnimation.for(pattern)
        let box = animation.bounds()
        Group {
            if !animated {
                FigureCanvas(animation: animation, pose: animation.keyframes.last ?? animation.keyframes[0], box: box, stroke: stroke)
            } else if reduceMotion {
                HStack(spacing: 0) {
                    FigureCanvas(animation: animation, pose: animation.keyframes[0], box: box, stroke: stroke)
                    FigureCanvas(animation: animation, pose: animation.keyframes.last ?? animation.keyframes[0], box: box, stroke: stroke)
                }
            } else {
                // 30 frames a second is smooth for a stick figure and half the work of 60.
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate / animation.seconds
                    FigureCanvas(animation: animation, pose: animation.pose(at: t), box: box, stroke: stroke)
                }
                .contentShape(Rectangle())
                .onTapGesture { paused.toggle() }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(paused ? "Plays the movement" : "Pauses the movement")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pattern.label) movement")
    }
}

/// One frame of a figure, its move's box (`MoveAnimation.bounds`) fitted to the view.
struct FigureCanvas: View {
    let animation: MoveAnimation
    let pose: Pose
    let box: (minX: Double, minY: Double, maxX: Double, maxY: Double)
    var stroke: Double = 1

    var body: some View {
        Canvas { ctx, size in
            let view = min(size.width, size.height)
            let side = view / (box.maxX - box.minX)
            let origin = CGPoint(x: (size.width - view) / 2, y: (size.height - view) / 2)
            func pt(_ p: FigurePoint) -> CGPoint {
                CGPoint(x: origin.x + (p.x - box.minX) * side, y: origin.y + (box.maxY - p.y) * side)
            }
            func line(_ points: [FigurePoint], _ color: Color, _ width: Double) {
                var path = Path()
                path.addLines(points.map(pt))
                ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width * side * stroke, lineCap: .round, lineJoin: .round))
            }
            func dot(_ p: FigurePoint, _ r: Double, _ color: Color) {
                let c = pt(p), rr = r * side
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)), with: .color(color))
            }
            func rect(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ color: Color, corner: Double = 0.01) {
                let a = pt(.init(x0, y1)), b = pt(.init(x1, y0))
                ctx.fill(Path(roundedRect: CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y), cornerRadius: corner * side),
                         with: .color(color))
            }

            let j = animation.joints(pose)
            let limb = 0.034, far = Color.mute.opacity(0.75), near = Color.ink, weight = Color.accent

            // Floor and fixed props behind the figure.
            line([.init(box.minX + 0.03, MoveAnimation.ground), .init(box.maxX - 0.03, MoveAnimation.ground)], .line, 0.012)
            for prop in animation.props {
                switch prop {
                case .bar(let y):
                    line([.init(0.28, y), .init(0.72, y)], .mute, 0.018)
                case .bench(let x0, let x1, let y):
                    rect(x0, y - 0.035, x1, y, .line)
                    line([.init(x0 + 0.04, y - 0.035), .init(x0 + 0.04, MoveAnimation.ground)], .line, 0.012)
                    line([.init(x1 - 0.04, y - 0.035), .init(x1 - 0.04, MoveAnimation.ground)], .line, 0.012)
                case .rungs(let x):
                    line([.init(x, 0.4), .init(x, 0.98)], .line, 0.014)
                    for k in 0..<7 { line([.init(x - 0.03, 0.5 + Double(k) * 0.075), .init(x + 0.005, 0.5 + Double(k) * 0.075)], .mute, 0.012) }
                case .cable(let anchor):
                    dot(anchor, 0.022, .mute)
                    line([anchor, j.hand], .mute, 0.008)
                default: break
                }
            }

            // Far limbs, then torso and head, then near limbs.
            line([j.shoulder2, j.elbow2, j.hand2], far, limb)
            line([j.hip2, j.knee2, j.foot2], far, limb)
            if animation.view == .front {
                line([j.shoulder2, j.shoulder], near, limb)
                line([j.hip2, j.hip], near, limb)
            }
            line([.init((j.hip.x + j.hip2.x) / 2, (j.hip.y + j.hip2.y) / 2), j.neck], near, limb * 1.15)
            dot(j.head, MoveAnimation.headRadius, near)
            line([j.hip, j.knee, j.foot], near, limb)
            line([j.shoulder, j.elbow, j.hand], near, limb)

            // Weights at the hands, in front.
            for prop in animation.props {
                switch prop {
                case .barbell:
                    if animation.view == .front {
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
}

/// A move's figure in a small rounded tile, for lists.
struct MoveThumbnail: View {
    let pattern: MovementPattern
    var size: CGFloat = 46

    var body: some View {
        MoveFigure(pattern: pattern, animated: false, stroke: 1.7)
            .padding(3)
            .frame(width: size, height: size)
            .background(Color.tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
    }
}
