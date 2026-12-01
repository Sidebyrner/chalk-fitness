import Foundation

/// The animated figure for each movement pattern, as data. A pose is joint angles, not
/// points, so limb lengths stay the same in every frame; it is placed by one anchor (a
/// planted foot, a hand on a bar, or the hip), so feet stay on the floor and hands on
/// the bar while the rest moves. Coordinates are a unit square, y up, the floor at
/// `MoveAnimation.ground`. The app draws it; nothing here knows about SwiftUI.
public struct FigurePoint: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }

    func distance(to p: FigurePoint) -> Double { hypot(p.x - x, p.y - y) }
    static func + (a: FigurePoint, b: FigurePoint) -> FigurePoint { .init(a.x + b.x, a.y + b.y) }
    static func - (a: FigurePoint, b: FigurePoint) -> FigurePoint { .init(a.x - b.x, a.y - b.y) }
}

public struct Pose: Sendable, Equatable {
    public enum Anchor: Sendable, Equatable {
        /// The near foot stays here.
        case foot(FigurePoint)
        /// The near hand stays here (hanging, push-ups).
        case hand(FigurePoint)
        /// The hip stays here.
        case hip(FigurePoint)
        /// The hip stays at this x, and the body sits so the lower foot touches the floor (walking).
        case ground(Double)
    }

    public var anchor: Anchor
    /// Degrees from vertical; positive leans toward the way the figure faces (+x).
    public var torso: Double
    /// Limb angles in degrees from pointing straight down; positive swings toward +x
    /// (forward in side view, outward on the figure's right in front view). Absolute, not
    /// relative to the torso. The "2" limbs are the far arm and leg (side view) or the
    /// left arm and leg, mirrored (front view).
    public var upperArm: Double
    public var forearm: Double
    public var upperArm2: Double
    public var forearm2: Double
    public var thigh: Double
    public var shin: Double
    public var thigh2: Double
    public var shin2: Double
    /// Front view only: a limb pointing at the viewer draws shorter.
    public var upperArmScale: Double
    public var forearmScale: Double

    public init(anchor: Anchor, torso: Double = 0,
                arm: (Double, Double) = (0, 0), arm2: (Double, Double)? = nil,
                leg: (Double, Double) = (0, 0), leg2: (Double, Double)? = nil,
                upperArmScale: Double = 1, forearmScale: Double = 1) {
        self.anchor = anchor
        self.torso = torso
        upperArm = arm.0; forearm = arm.1
        upperArm2 = arm2?.0 ?? arm.0 - 6; forearm2 = arm2?.1 ?? arm.1 - 6
        thigh = leg.0; shin = leg.1
        thigh2 = leg2?.0 ?? leg.0 - 4; shin2 = leg2?.1 ?? leg.1 - 4
        self.upperArmScale = upperArmScale
        self.forearmScale = forearmScale
    }

    public static func == (a: Pose, b: Pose) -> Bool {
        a.anchor == b.anchor && a.torso == b.torso && a.upperArm == b.upperArm && a.forearm == b.forearm
            && a.upperArm2 == b.upperArm2 && a.forearm2 == b.forearm2 && a.thigh == b.thigh && a.shin == b.shin
            && a.thigh2 == b.thigh2 && a.shin2 == b.shin2 && a.upperArmScale == b.upperArmScale && a.forearmScale == b.forearmScale
    }
}

/// Where every joint is, ready to draw.
public struct FigureJoints: Sendable, Equatable {
    public var head: FigurePoint
    public var neck: FigurePoint
    public var shoulder: FigurePoint, elbow: FigurePoint, hand: FigurePoint
    public var shoulder2: FigurePoint, elbow2: FigurePoint, hand2: FigurePoint
    public var hip: FigurePoint, knee: FigurePoint, foot: FigurePoint
    public var hip2: FigurePoint, knee2: FigurePoint, foot2: FigurePoint

    public var all: [FigurePoint] { [head, neck, shoulder, elbow, hand, shoulder2, elbow2, hand2, hip, knee, foot, hip2, knee2, foot2] }
}

public struct MoveAnimation: Sendable {
    public enum View: Sendable { case side, front }

    public enum Prop: Sendable, Equatable {
        /// Plates at the hands (side view shows one plate).
        case barbell
        case dumbbells
        case kettlebell
        /// A cable from a fixed pulley to the near hand.
        case cable(anchor: FigurePoint)
        /// A band between the hands.
        case band
        /// A pull-up bar or hangboard edge at this height.
        case bar(y: Double)
        /// A flat bench, its top at `y`, from `x0` to `x1`.
        case bench(x0: Double, x1: Double, y: Double)
        /// A campus board standing at `x`.
        case rungs(x: Double)
    }

    public static let ground = 0.06
    public static let headRadius = 0.05
    static let neckLength = 0.055
    static let torsoLength = 0.25
    static let upperArmLength = 0.13
    static let forearmLength = 0.12
    static let thighLength = 0.18
    static let shinLength = 0.18
    /// Half the shoulder and hip width in front view.
    static let shoulderHalf = 0.065
    static let hipHalf = 0.04

    public var view: View
    public var keyframes: [Pose]
    public var props: [Prop]
    /// One rep, there and back.
    public var seconds: Double

    // MARK: Solving

    private static func dir(_ degrees: Double) -> FigurePoint {
        let r = degrees * .pi / 180
        return .init(sin(r), -cos(r))
    }

    private static func scaled(_ p: FigurePoint, _ k: Double) -> FigurePoint { .init(p.x * k, p.y * k) }

    /// Joint positions for a pose.
    public func joints(_ p: Pose) -> FigureJoints {
        let s = Self.self
        let hip = FigurePoint(0, 0)
        let up = FigurePoint(sin(p.torso * .pi / 180), cos(p.torso * .pi / 180))
        let neck = hip + s.scaled(up, s.torsoLength)
        let head = neck + s.scaled(up, s.neckLength + s.headRadius)
        let mirror = view == .front
        func limb(from root: FigurePoint, _ a: Double, _ b: Double, _ la: Double, _ lb: Double, left: Bool,
                  scaleA: Double = 1, scaleB: Double = 1) -> (FigurePoint, FigurePoint) {
            var da = s.dir(a), db = s.dir(b)
            if left { da.x = -da.x; db.x = -db.x }
            let mid = root + s.scaled(da, la * scaleA)
            return (mid, mid + s.scaled(db, lb * scaleB))
        }
        let sh1 = mirror ? neck + .init(s.shoulderHalf, 0) : neck
        let sh2 = mirror ? neck - .init(s.shoulderHalf, 0) : neck
        let hp1 = mirror ? hip + .init(s.hipHalf, 0) : hip
        let hp2 = mirror ? hip - .init(s.hipHalf, 0) : hip
        let (e1, h1) = limb(from: sh1, p.upperArm, p.forearm, s.upperArmLength, s.forearmLength, left: false,
                            scaleA: p.upperArmScale, scaleB: p.forearmScale)
        let (e2, h2) = limb(from: sh2, p.upperArm2, p.forearm2, s.upperArmLength, s.forearmLength, left: mirror,
                            scaleA: p.upperArmScale, scaleB: p.forearmScale)
        let (k1, f1) = limb(from: hp1, p.thigh, p.shin, s.thighLength, s.shinLength, left: false)
        let (k2, f2) = limb(from: hp2, p.thigh2, p.shin2, s.thighLength, s.shinLength, left: mirror)
        var j = FigureJoints(head: head, neck: neck, shoulder: sh1, elbow: e1, hand: h1, shoulder2: sh2, elbow2: e2, hand2: h2,
                             hip: hp1, knee: k1, foot: f1, hip2: hp2, knee2: k2, foot2: f2)
        let offset: FigurePoint
        switch p.anchor {
        case .foot(let at): offset = at - f1
        case .hand(let at): offset = at - h1
        case .hip(let at): offset = at - hip
        case .ground(let x): offset = .init(x, s.ground - min(f1.y, f2.y))
        }
        j.head = j.head + offset; j.neck = j.neck + offset
        j.shoulder = j.shoulder + offset; j.elbow = j.elbow + offset; j.hand = j.hand + offset
        j.shoulder2 = j.shoulder2 + offset; j.elbow2 = j.elbow2 + offset; j.hand2 = j.hand2 + offset
        j.hip = j.hip + offset; j.knee = j.knee + offset; j.foot = j.foot + offset
        j.hip2 = j.hip2 + offset; j.knee2 = j.knee2 + offset; j.foot2 = j.foot2 + offset
        return j
    }

    // MARK: Framing

    /// The box the whole rep stays inside, figure and props, sampled across the loop and
    /// padded a little, so a view can frame the move instead of the whole unit square.
    /// Always square and never smaller than `minSide`, so small moves keep their scale.
    public func bounds(minSide: Double = 0.5) -> (minX: Double, minY: Double, maxX: Double, maxY: Double) {
        var lo = FigurePoint(.infinity, .infinity), hi = FigurePoint(-.infinity, -.infinity)
        func take(_ p: FigurePoint, _ r: Double = 0) {
            lo = .init(min(lo.x, p.x - r), min(lo.y, p.y - r))
            hi = .init(max(hi.x, p.x + r), max(hi.y, p.y + r))
        }
        let samples = keyframes.count > 1 ? 24 : 1
        for i in 0..<samples {
            let j = joints(pose(at: Double(i) / Double(samples)))
            for p in j.all { take(p, 0.025) }
            take(j.head, Self.headRadius)
            for prop in props {
                switch prop {
                case .barbell:
                    if view == .front { take(j.hand + .init(0.17, 0), 0.05); take(j.hand2 - .init(0.17, 0), 0.05) }
                    else { take(j.hand, 0.062) }
                case .dumbbells: take(j.hand, 0.045); take(j.hand2, 0.045)
                case .kettlebell: take(j.hand - .init(0, 0.05), 0.045)
                default: break
                }
            }
        }
        for prop in props {
            switch prop {
            case .cable(let a): take(a, 0.025)
            case .bar(let y): take(.init(lo.x, y), 0.02); take(.init(hi.x, y), 0.02)
            case .bench(let x0, let x1, let y): take(.init(x0, y)); take(.init(x1, y))
            case .rungs(let x): take(.init(x, 0.4)); take(.init(x, 0.98))
            default: break
            }
        }
        take(.init(lo.x, Self.ground), 0.01)
        let pad = 0.05
        let w = hi.x - lo.x + pad * 2, h = hi.y - lo.y + pad * 2
        let side = max(minSide, w, h)
        let cx = (lo.x + hi.x) / 2, cy = (lo.y + hi.y) / 2
        return (cx - side / 2, cy - side / 2, cx + side / 2, cy + side / 2)
    }

    // MARK: Timing

    /// The pose `t` of the way through a rep (0 to 1, wrapping): out through the keyframes
    /// and back, easing in and out of each, with a short pause at either end.
    public func pose(at t: Double) -> Pose {
        guard keyframes.count > 1 else { return keyframes[0] }
        let path = keyframes + keyframes.dropFirst().dropLast().reversed()
        let segments = path.count
        let wrapped = t - floor(t)
        let position = wrapped * Double(segments)
        let index = min(segments - 1, Int(position))
        var local = position - Double(index)
        local = min(1, max(0, (local - 0.12) / 0.76))
        local = local * local * (3 - 2 * local)
        return Self.blend(path[index], path[(index + 1) % segments], local)
    }

    private static func blend(_ a: Pose, _ b: Pose, _ u: Double) -> Pose {
        func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * u }
        func mix(_ x: FigurePoint, _ y: FigurePoint) -> FigurePoint { .init(mix(x.x, y.x), mix(x.y, y.y)) }
        var p = a
        switch (a.anchor, b.anchor) {
        case let (.foot(x), .foot(y)): p.anchor = .foot(mix(x, y))
        case let (.hand(x), .hand(y)): p.anchor = .hand(mix(x, y))
        case let (.hip(x), .hip(y)): p.anchor = .hip(mix(x, y))
        case let (.ground(x), .ground(y)): p.anchor = .ground(mix(x, y))
        default: p.anchor = u < 0.5 ? a.anchor : b.anchor
        }
        p.torso = mix(a.torso, b.torso)
        p.upperArm = mix(a.upperArm, b.upperArm); p.forearm = mix(a.forearm, b.forearm)
        p.upperArm2 = mix(a.upperArm2, b.upperArm2); p.forearm2 = mix(a.forearm2, b.forearm2)
        p.thigh = mix(a.thigh, b.thigh); p.shin = mix(a.shin, b.shin)
        p.thigh2 = mix(a.thigh2, b.thigh2); p.shin2 = mix(a.shin2, b.shin2)
        p.upperArmScale = mix(a.upperArmScale, b.upperArmScale); p.forearmScale = mix(a.forearmScale, b.forearmScale)
        return p
    }

    // MARK: The figures

    public static func `for`(_ pattern: MovementPattern) -> MoveAnimation {
        let foot = Pose.Anchor.foot(.init(0.5, ground))
        let bar = 0.92
        switch pattern {
        case .squat:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, torso: 5, arm: (-35, 170)),
                Pose(anchor: foot, torso: 38, arm: (-5, 205), leg: (85, -30)),
            ], props: [.barbell], seconds: 3.2)
        case .hinge:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, arm: (0, 0)),
                Pose(anchor: foot, torso: 70, arm: (0, 0), leg: (18, -2)),
            ], props: [.barbell], seconds: 3.2)
        case .lunge:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, leg: (15, -10), leg2: (-20, -20)),
                Pose(anchor: foot, torso: 4, leg: (80, -15), leg2: (-10, -95)),
            ], props: [.dumbbells], seconds: 3.0)
        case .horizontalPush:
            let hip = Pose.Anchor.hip(.init(0.3, 0.37))
            return .init(view: .side, keyframes: [
                Pose(anchor: hip, torso: 90, arm: (180, 180), leg: (-45, 0), leg2: (-40, 4)),
                Pose(anchor: hip, torso: 90, arm: (-70, 175), leg: (-45, 0), leg2: (-40, 4)),
            ], props: [.bench(x0: 0.2, x1: 0.72, y: 0.33), .barbell], seconds: 3.0)
        case .pushUp:
            let hand = Pose.Anchor.hand(.init(0.7, ground))
            return .init(view: .side, keyframes: [
                Pose(anchor: hand, torso: 67, arm: (0, 0), leg: (-67, -67), leg2: (-67, -67)),
                Pose(anchor: hand, torso: 72, arm: (-55, 25), leg: (-72, -72), leg2: (-72, -72)),
            ], props: [], seconds: 2.6)
        case .verticalPush:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, arm: (25, 165)),
                Pose(anchor: foot, arm: (178, 179)),
            ], props: [.barbell], seconds: 2.8)
        case .horizontalPull:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, torso: 60, arm: (0, 0), leg: (20, -5)),
                Pose(anchor: foot, torso: 60, arm: (-60, 5), leg: (20, -5)),
            ], props: [.dumbbells], seconds: 2.6)
        case .verticalPull:
            // A lower bar than a dead hang: at the top the head clears it.
            let low = 0.84
            let hand = Pose.Anchor.hand(.init(0.5, low))
            return .init(view: .side, keyframes: [
                Pose(anchor: hand, arm: (178, 179), leg: (15, -60)),
                Pose(anchor: hand, torso: -5, arm: (-10, 172), leg: (20, -65)),
            ], props: [.bar(y: low)], seconds: 3.0)
        case .hang:
            let hand = Pose.Anchor.hand(.init(0.5, bar))
            return .init(view: .side, keyframes: [
                Pose(anchor: hand, arm: (180, 180), leg: (5, -10)),
                Pose(anchor: hand, torso: -4, arm: (174, 180), leg: (10, -15)),
            ], props: [.bar(y: bar)], seconds: 4.0)
        case .campus:
            return .init(view: .side, keyframes: [
                Pose(anchor: .hip(.init(0.42, 0.42)), torso: 5, arm: (160, 165), arm2: (120, 150), leg: (20, -20), leg2: (10, -30)),
                Pose(anchor: .hip(.init(0.42, 0.47)), torso: 5, arm: (120, 150), arm2: (165, 170), leg: (10, -30), leg2: (20, -20)),
            ], props: [.rungs(x: 0.55)], seconds: 2.2)
        case .carry:
            return .init(view: .side, keyframes: [
                Pose(anchor: .ground(0.48), arm: (2, 2), arm2: (-8, -8), leg: (20, -5), leg2: (-15, -15)),
                Pose(anchor: .ground(0.48), arm: (-4, -4), arm2: (4, 4), leg: (-15, -15), leg2: (20, -5)),
            ], props: [.kettlebell], seconds: 1.3)
        case .curl:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, arm: (0, 0)),
                Pose(anchor: foot, arm: (8, 150)),
            ], props: [.dumbbells], seconds: 2.4)
        case .tricepsExtension:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, torso: 10, arm: (5, 120)),
                Pose(anchor: foot, torso: 10, arm: (5, 5)),
            ], props: [.cable(anchor: .init(0.78, 0.92))], seconds: 2.4)
        case .lateralRaise:
            return .init(view: .front, keyframes: [
                Pose(anchor: foot, arm: (8, 8), arm2: (8, 8), leg: (4, 4), leg2: (4, 4)),
                Pose(anchor: foot, arm: (85, 88), arm2: (85, 88), leg: (4, 4), leg2: (4, 4)),
            ], props: [.dumbbells], seconds: 2.6)
        case .externalRotation:
            return .init(view: .front, keyframes: [
                Pose(anchor: foot, arm: (6, 90), arm2: (6, 90), leg: (4, 4), leg2: (4, 4), forearmScale: 0.15),
                Pose(anchor: foot, arm: (6, 90), arm2: (6, 90), leg: (4, 4), leg2: (4, 4), forearmScale: 1),
            ], props: [.band], seconds: 2.6)
        case .pullApart:
            return .init(view: .front, keyframes: [
                Pose(anchor: foot, arm: (90, 90), arm2: (90, 90), leg: (4, 4), leg2: (4, 4), upperArmScale: 0.2, forearmScale: 0.2),
                Pose(anchor: foot, arm: (90, 90), arm2: (90, 90), leg: (4, 4), leg2: (4, 4)),
            ], props: [.band], seconds: 2.4)
        case .trunkFlexion:
            let hand = Pose.Anchor.hand(.init(0.5, bar))
            return .init(view: .side, keyframes: [
                Pose(anchor: hand, arm: (180, 180), leg: (0, 0)),
                Pose(anchor: hand, torso: -5, arm: (178, 180), leg: (100, 10)),
            ], props: [.bar(y: bar)], seconds: 2.8)
        case .antiRotation:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, arm: (25, 160), leg: (15, -15), leg2: (-10, -10)),
                Pose(anchor: foot, arm: (90, 90), leg: (15, -15), leg2: (-10, -10)),
            ], props: [.cable(anchor: .init(0.08, 0.62))], seconds: 3.0)
        case .plank:
            return .init(view: .side, keyframes: [
                Pose(anchor: .hip(.init(0.4, 0.14)), torso: 76, arm: (0, 90), leg: (-76, -76), leg2: (-76, -76)),
                Pose(anchor: .hip(.init(0.4, 0.146)), torso: 76, arm: (0, 90), leg: (-76, -76), leg2: (-76, -76)),
            ], props: [], seconds: 3.0)
        case .stretch:
            let front = Pose.Anchor.foot(.init(0.58, ground))
            return .init(view: .side, keyframes: [
                Pose(anchor: front, arm: (0, 0), leg: (85, 0), leg2: (-10, -95)),
                Pose(anchor: front, torso: -5, arm: (170, 175), leg: (75, -5), leg2: (-25, -100)),
            ], props: [], seconds: 4.0)
        }
    }
}
