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
        /// The near foot stands here: its sole on this point, the ankle `ankleHeight` above.
        case foot(FigurePoint)
        /// The near hand stays here (hanging, push-ups).
        case hand(FigurePoint)
        /// The hip stays here.
        case hip(FigurePoint)
        /// The hip stays at this x, and the body sits so the lower foot stands on the floor (walking).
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
    /// Front view only: a thigh or shin pointing at or away from the viewer draws
    /// shorter (thigh, shin), for each leg.
    public var legScale: (Double, Double)
    public var legScale2: (Double, Double)
    /// Side view only: degrees the back bends between the hips and the neck. Positive
    /// rounds it (flexion, the "cat"); negative arches it (the "cow"). The head follows.
    public var spine: Double

    public init(anchor: Anchor, torso: Double = 0,
                arm: (Double, Double) = (0, 0), arm2: (Double, Double)? = nil,
                leg: (Double, Double) = (0, 0), leg2: (Double, Double)? = nil,
                upperArmScale: Double = 1, forearmScale: Double = 1,
                legScale: (Double, Double) = (1, 1), legScale2: (Double, Double)? = nil, spine: Double = 0) {
        self.anchor = anchor
        self.torso = torso
        upperArm = arm.0; forearm = arm.1
        upperArm2 = arm2?.0 ?? arm.0 - 6; forearm2 = arm2?.1 ?? arm.1 - 6
        thigh = leg.0; shin = leg.1
        thigh2 = leg2?.0 ?? leg.0 - 4; shin2 = leg2?.1 ?? leg.1 - 4
        self.upperArmScale = upperArmScale
        self.forearmScale = forearmScale
        self.legScale = legScale
        self.legScale2 = legScale2 ?? legScale
        self.spine = spine
    }

    public static func == (a: Pose, b: Pose) -> Bool {
        a.anchor == b.anchor && a.torso == b.torso && a.upperArm == b.upperArm && a.forearm == b.forearm
            && a.upperArm2 == b.upperArm2 && a.forearm2 == b.forearm2 && a.thigh == b.thigh && a.shin == b.shin
            && a.thigh2 == b.thigh2 && a.shin2 == b.shin2 && a.upperArmScale == b.upperArmScale && a.forearmScale == b.forearmScale
            && a.legScale == b.legScale && a.legScale2 == b.legScale2 && a.spine == b.spine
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
    /// The sole: `foot` is the ankle, and the foot runs from the heel to the toe. A foot
    /// near the floor keeps its toe down and lifts its heel as the ankle rises; a foot in
    /// the air hangs relaxed from the shin.
    public var heel: FigurePoint, toe: FigurePoint
    public var heel2: FigurePoint, toe2: FigurePoint
    /// Halfway along the spine from the hips to the neck. Off the straight line between
    /// them when the back is rounded or arched.
    public var spineMid: FigurePoint

    /// The middle of the near foot, where a loaded bar should stay over.
    public var midfoot: FigurePoint { .init((heel.x + toe.x) / 2, (heel.y + toe.y) / 2) }

    public var all: [FigurePoint] {
        [head, neck, shoulder, elbow, hand, shoulder2, elbow2, hand2, hip, knee, foot, hip2, knee2, foot2, heel, toe, heel2, toe2]
    }
}

/// How long each part of a rep takes, in seconds: out from the first keyframe to the
/// last, a hold there, back, and a hold at the start. Lowering slower than lifting, a
/// squeeze at the top or a pause at the bottom shows here.
public struct Tempo: Sendable, Equatable {
    public var out: Double
    public var holdEnd: Double
    public var back: Double
    public var holdStart: Double

    public init(out: Double, holdEnd: Double = 0, back: Double, holdStart: Double = 0) {
        self.out = out; self.holdEnd = holdEnd; self.back = back; self.holdStart = holdStart
    }

    public var total: Double { out + holdEnd + back + holdStart }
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
        /// A wall standing at `x`, behind the figure (couch stretch).
        case wall(x: Double)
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
    /// The ankle's height above the sole when the foot is flat.
    public static let ankleHeight = 0.022
    /// The foot's centre line sits this far above the floor (half its thickness).
    public static let soleHeight = 0.009
    /// Ankle to toe and ankle to heel along a flat foot.
    static let toeReach = 0.046
    static let heelReach = 0.014

    public var view: View
    public var keyframes: [Pose]
    public var props: [Prop]
    public var tempo: Tempo
    /// Lying on the back: the chest faces up, not toward the floor as it does when a
    /// standing figure leans all the way forward (push-ups, planks).
    public var faceUp: Bool
    /// One rep, there and back, holds included.
    public var seconds: Double { tempo.total }

    public init(view: View, keyframes: [Pose], props: [Prop], tempo: Tempo, faceUp: Bool = false) {
        self.view = view; self.keyframes = keyframes; self.props = props; self.tempo = tempo; self.faceUp = faceUp
    }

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
        func toward(_ degrees: Double) -> FigurePoint { .init(sin(degrees * .pi / 180), cos(degrees * .pi / 180)) }
        // A bent back is two halves turned apart by `spine`: the lower half back, the
        // upper half forward, for a rounded back. Straight, it is one line.
        let bend = view == .side ? p.spine / 2 : 0
        let spineMid = hip + s.scaled(toward(p.torso - bend), s.torsoLength / 2)
        let neck = spineMid + s.scaled(toward(p.torso + bend), s.torsoLength / 2)
        let head = neck + s.scaled(toward(p.torso + bend * 3), s.neckLength + s.headRadius)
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
        let (k1, f1) = limb(from: hp1, p.thigh, p.shin, s.thighLength, s.shinLength, left: false,
                            scaleA: p.legScale.0, scaleB: p.legScale.1)
        let (k2, f2) = limb(from: hp2, p.thigh2, p.shin2, s.thighLength, s.shinLength, left: mirror,
                            scaleA: p.legScale2.0, scaleB: p.legScale2.1)
        var j = FigureJoints(head: head, neck: neck, shoulder: sh1, elbow: e1, hand: h1, shoulder2: sh2, elbow2: e2, hand2: h2,
                             hip: hp1, knee: k1, foot: f1, hip2: hp2, knee2: k2, foot2: f2,
                             heel: f1, toe: f1, heel2: f2, toe2: f2, spineMid: spineMid)
        let offset: FigurePoint
        switch p.anchor {
        case .foot(let at): offset = at + .init(0, s.ankleHeight) - f1
        case .hand(let at): offset = at - h1
        case .hip(let at): offset = at - hip
        case .ground(let x): offset = .init(x, s.ground + s.ankleHeight - min(f1.y, f2.y))
        }
        j.head = j.head + offset; j.neck = j.neck + offset; j.spineMid = j.spineMid + offset
        j.shoulder = j.shoulder + offset; j.elbow = j.elbow + offset; j.hand = j.hand + offset
        j.shoulder2 = j.shoulder2 + offset; j.elbow2 = j.elbow2 + offset; j.hand2 = j.hand2 + offset
        j.hip = j.hip + offset; j.knee = j.knee + offset; j.foot = j.foot + offset
        j.hip2 = j.hip2 + offset; j.knee2 = j.knee2 + offset; j.foot2 = j.foot2 + offset
        (j.heel, j.toe) = foot(ankle: j.foot, knee: j.knee, outward: 1)
        (j.heel2, j.toe2) = foot(ankle: j.foot2, knee: j.knee2, outward: mirror ? -1 : 1)
        return j
    }

    /// Heel and toe for an ankle. Side view: within reach of the floor the toe stays down
    /// and the foot pivots on it, so the heel lifts as the ankle rises; out of reach it
    /// eases into hanging relaxed from the shin. Front view: a short, foreshortened foot
    /// turned a little outward.
    private func foot(ankle: FigurePoint, knee: FigurePoint, outward: Double) -> (FigurePoint, FigurePoint) {
        let s = Self.self
        let sole = s.ground + s.soleHeight
        if view == .front {
            let y = max(sole, ankle.y - (s.ankleHeight - s.soleHeight))
            return (.init(ankle.x - outward * 0.004, y), .init(ankle.x + outward * 0.016, y))
        }
        // The flat foot, relative to the toe: the ankle sits back and up, the heel back.
        let restAnkle = FigurePoint(-s.toeReach, s.ankleHeight - s.soleHeight)
        let reach = hypot(restAnkle.x, restAnkle.y)
        let restAngle = atan2(restAnkle.y, restAnkle.x)
        let heelFromToe = FigurePoint(-(s.toeReach + s.heelReach), 0)
        func rotate(_ p: FigurePoint, _ a: Double) -> FigurePoint {
            .init(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a))
        }
        // Angle (degrees from straight down, positive toward +x) the toe points from the ankle.
        func pointing(_ toe: FigurePoint) -> Double { atan2(toe.x - ankle.x, ankle.y - toe.y) * 180 / .pi }

        let rise = max(ankle.y - sole, 0)
        // An ankle at or below its standing height: the foot stays flat on the floor.
        if rise <= restAnkle.y {
            return (.init(ankle.x - s.heelReach, sole), .init(ankle.x + s.toeReach, sole))
        }
        let onFloor: Double = {
            let d = min(rise, reach)
            let toe = FigurePoint(ankle.x + (reach * reach - d * d).squareRoot(), ankle.y - d)
            return pointing(toe)
        }()
        // A relaxed foot in the air points down and forward, about 60 degrees past the shin.
        let shin = atan2(ankle.x - knee.x, knee.y - ankle.y) * 180 / .pi
        let hanging = shin + 60
        var u = min(1, max(0, (rise - reach) / 0.05))
        u = u * u * (3 - 2 * u)
        let angle = (onFloor + (hanging - onFloor) * u) * .pi / 180
        let toe = ankle + .init(sin(angle) * reach, -cos(angle) * reach)
        // Turn the flat foot so its ankle lands on this ankle, pivoting on the toe.
        let turn = atan2(ankle.y - toe.y, ankle.x - toe.x) - restAngle
        let heel = toe + rotate(heelFromToe, turn)
        return (heel, toe)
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
            case .wall(let x): take(.init(x - 0.02, Self.ground)); take(.init(x, 0.48))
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

    /// The pose `t` of the way through a rep (0 to 1, wrapping), following the tempo: out
    /// through the keyframes, hold, back, hold.
    public func pose(at t: Double) -> Pose {
        guard keyframes.count > 1 else { return keyframes[0] }
        let last = keyframes.count - 1
        var u = (t - floor(t)) * tempo.total
        // Eased once over the whole phase, then straight between keyframes, so a move
        // with in-between keyframes (to keep a bar path straight) doesn't stop at each one.
        func along(_ path: [Pose], _ f: Double) -> Pose {
            var e = min(max(f, 0), 1)
            e = e * e * (3 - 2 * e)
            let position = e * Double(last)
            let index = min(last - 1, Int(position))
            return Self.blend(path[index], path[index + 1], position - Double(index))
        }
        if u < tempo.out { return along(keyframes, u / tempo.out) }
        u -= tempo.out
        if u < tempo.holdEnd { return keyframes[last] }
        u -= tempo.holdEnd
        if u < tempo.back { return along(keyframes.reversed(), u / tempo.back) }
        return keyframes[0]
    }

    /// Where in the rep (0 to 1) the hold at the last keyframe is halfway through.
    public var endHold: Double { (tempo.out + tempo.holdEnd / 2) / tempo.total }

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
        p.legScale = (mix(a.legScale.0, b.legScale.0), mix(a.legScale.1, b.legScale.1))
        p.legScale2 = (mix(a.legScale2.0, b.legScale2.0), mix(a.legScale2.1, b.legScale2.1))
        p.spine = mix(a.spine, b.spine)
        return p
    }

    // MARK: The figures

    /// The figure for a named exercise: its pattern's, unless the move is one the
    /// pattern's figure would show wrongly.
    public static func `for`(_ pattern: MovementPattern, named name: String) -> MoveAnimation {
        let n = name.lowercased()
        guard pattern == .stretch else { return .for(pattern) }
        if n.contains("90/90") || n.contains("90-90") { return hipSwitch }
        if n.contains("cat-cow") || n.contains("cat cow") || n.contains("cat/cow") { return catCow }
        if n.contains("pigeon") { return pigeon }
        if n.contains("couch") { return couch }
        return .for(pattern)
    }

    /// Cat-cow, from the side: on hands and knees, the back arches with the head up, then
    /// rounds with the head down. Hands under the shoulders and knees under the hips stay
    /// on the floor: the torso's lean is solved for each bend so both reach it.
    public static let catCow: MoveAnimation = {
        let hands = Pose.Anchor.hand(.init(0.62, ground + 0.016))
        // Shoulders sit 0.062 above the hips when the arms and thighs are upright, so
        // cos(lean) * cos(bend / 2) = 0.062 / torsoLength.
        func pose(_ spine: Double) -> Pose {
            let lean = acos(0.062 / torsoLength / cos(spine / 2 * .pi / 180)) * 180 / .pi
            return Pose(anchor: hands, torso: lean, arm: (0, 0), arm2: (2, 2),
                        leg: (0, -90), leg2: (-3, -90), spine: spine)
        }
        return .init(view: .side, keyframes: [pose(-20), pose(24)], props: [],
                     tempo: .init(out: 1.6, holdEnd: 0.8, back: 1.6, holdStart: 0.8))
    }()

    /// Couch stretch, from the side: the back knee down at a wall with that shin running up
    /// it, the front foot planted. Leaning over the front knee, the hips drive forward and
    /// the chest comes up, which opens the front of the back hip. The back knee and front
    /// foot stay put: each keyframe was solved from them (the back thigh's angle sets the
    /// hip, the front leg reaches the planted foot).
    public static let couch: MoveAnimation = {
        func pose(_ hip: FigurePoint, torso: Double, arm: (Double, Double), leg: (Double, Double), back: Double) -> Pose {
            // The stretched back leg is the near one, so it reads in front and carries the glow.
            Pose(anchor: .hip(hip), torso: torso, arm: arm, arm2: (arm.0 - 4, arm.1 - 4),
                 leg: (back, 180), leg2: leg)
        }
        return .init(view: .side, keyframes: [
            pose(.init(0.3374, 0.2601), torso: 24, arm: (-11.5, 51.8), leg: (89.0, 13.7), back: -12),
            pose(.init(0.3732, 0.2484), torso: 10, arm: (15.3, 49.8), leg: (94.3, 2.3), back: -24),
            pose(.init(0.4058, 0.2296), torso: -2, arm: (42.8, 43.1), leg: (99.9, -7.4), back: -36),
        ], props: [.wall(x: 0.262)], tempo: .init(out: 2.0, holdEnd: 2.5, back: 1.8, holdStart: 0.8))
    }()

    /// Pigeon, from the side: the front shin folded under the body, the back leg long
    /// behind, sitting tall with the hands on the floor, then folding forward over the
    /// front leg.
    public static let pigeon: MoveAnimation = {
        let seat = Pose.Anchor.hip(.init(0.42, ground + 0.05))
        // The front shin runs across the body, so from the side it is short.
        let tall = Pose(anchor: seat, torso: -3, arm: (8, 8), arm2: (14, 14),
                        leg: (84, -90), leg2: (-87, -89), legScale: (1, 0.35), legScale2: (1, 1))
        let folded = Pose(anchor: seat, torso: 65, arm: (57, 57), arm2: (60, 60),
                          leg: (84, -90), leg2: (-87, -89), legScale: (1, 0.35), legScale2: (1, 1))
        return .init(view: .side, keyframes: [tall, folded], props: [],
                     tempo: .init(out: 2.0, holdEnd: 2.0, back: 1.8, holdStart: 1.0))
    }()

    /// The 90/90 hip switch, face on: seated, one thigh forward and one to the side, both
    /// knees bent square; the knees lift and swing over to the other side.
    public static let hipSwitch: MoveAnimation = {
        let seat = Pose.Anchor.hip(.init(0.5, ground + 0.04))
        // Knees to the figure's right (+x): the right thigh lies out to the side with its
        // shin running back, the left thigh points forward with its shin across the front.
        // The feet stay on the floor while the knees lift, pass straight up and come down
        // on the other side. Solved from where each knee and foot should be; the left side
        // mirrors the right, and the angles carry on round (up and over, not down through
        // the floor).
        func pose(_ torso: Double, _ leg: (Double, Double), _ leg2: (Double, Double),
                  _ scale: (Double, Double), _ scale2: (Double, Double)) -> Pose {
            Pose(anchor: seat, torso: torso, arm: (25, 15), arm2: (25, 15), leg: leg, leg2: leg2,
                 upperArmScale: 0.75, forearmScale: 0.6, legScale: scale, legScale2: scale2)
        }
        let right = pose(4, (83, 141), (-72, -96), (0.90, 0.36), (0.35, 0.78))
        let liftRight = pose(2, (120, 51), (-150, -60), (0.77, 0.53), (0.39, 0.74))
        let up = pose(0, (162, 7), (-198, 7), (0.64, 0.66), (0.64, 0.66))
        let liftLeft = pose(-2, (210, -60), (-240, 51), (0.39, 0.74), (0.77, 0.53))
        let left = pose(-4, (288, -96), (-277, 141), (0.35, 0.78), (0.90, 0.36))
        return .init(view: .front, keyframes: [right, liftRight, up, liftLeft, left], props: [],
                     tempo: .init(out: 1.8, holdEnd: 0.8, back: 1.8, holdStart: 0.8))
    }()

    public static func `for`(_ pattern: MovementPattern) -> MoveAnimation {
        let foot = Pose.Anchor.foot(.init(0.5, ground))
        let bar = 0.92
        switch pattern {
        case .squat:
            // Solved so the bar on the back stays over the middle of the foot.
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, torso: 14.6, arm: (9.3, 207.6), leg: (6, -2)),
                Pose(anchor: foot, torso: 24.7, arm: (-0.8, 197.5), leg: (26.5, -9.5)),
                Pose(anchor: foot, torso: 32.6, arm: (-8.7, 189.6), leg: (47, -17)),
                Pose(anchor: foot, torso: 36.3, arm: (-12.4, 185.9), leg: (67.5, -24.5)),
                Pose(anchor: foot, torso: 34.2, arm: (-10.3, 188), leg: (88, -32)),
            ], props: [.barbell], tempo: .init(out: 1.5, holdEnd: 0.2, back: 1.0, holdStart: 0.5))
        case .hinge:
            // Hips back, arms hanging just behind vertical, so the bar runs down the legs.
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, arm: (3.7, 3.7)),
                Pose(anchor: foot, torso: 27.5, arm: (-3.1, -3.1), leg: (24, 4)),
                Pose(anchor: foot, torso: 55, arm: (-6.9, -6.9), leg: (48, 8)),
            ], props: [.barbell], tempo: .init(out: 1.5, holdEnd: 0.1, back: 1.0, holdStart: 0.5))
        case .lunge:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, leg: (15, -10), leg2: (-20, -20)),
                Pose(anchor: foot, torso: 4, leg: (85, -15), leg2: (-5, -96)),
            ], props: [.dumbbells], tempo: .init(out: 1.3, holdEnd: 0.2, back: 0.9, holdStart: 0.4))
        case .horizontalPush:
            let hip = Pose.Anchor.hip(.init(0.3, 0.39))
            return .init(view: .side, keyframes: [
                Pose(anchor: hip, torso: 90, arm: (180, 180), leg: (-45, 0), leg2: (-40, 4)),
                Pose(anchor: hip, torso: 90, arm: (-70, 175), leg: (-45, 0), leg2: (-40, 4)),
            ], props: [.bench(x0: 0.2, x1: 0.72, y: 0.35), .barbell], tempo: .init(out: 1.4, holdEnd: 0.3, back: 0.9, holdStart: 0.4),
                         faceUp: true)
        case .pushUp:
            // Solved so the body pivots on the toes: they stay put while the chest lowers.
            let hand = Pose.Anchor.hand(.init(0.7, ground + 0.012))
            return .init(view: .side, keyframes: [
                Pose(anchor: hand, torso: 69.6, arm: (0, 0), arm2: (0, 0), leg: (-69.6, -69.6), leg2: (-69.6, -69.6)),
                Pose(anchor: hand, torso: 86.2, arm: (-89, 50.9), arm2: (-89, 50.9), leg: (-86.2, -86.2), leg2: (-86.2, -86.2)),
            ], props: [], tempo: .init(out: 1.1, holdEnd: 0.2, back: 0.8, holdStart: 0.4))
        case .verticalPush:
            // Head back as the bar passes, then through: the bar goes straight up over midfoot.
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, torso: -8, arm: (-7.6, 145.5)),
                Pose(anchor: foot, torso: -6, arm: (101.1, 225.4)),
                Pose(anchor: foot, torso: -2, arm: (133.8, 215.1)),
                Pose(anchor: foot, arm: (167.1, 186.2)),
            ], props: [.barbell], tempo: .init(out: 1.0, holdEnd: 0.4, back: 1.3, holdStart: 0.2))
        case .horizontalPull:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, torso: 60, arm: (0, 0), leg: (20, -5)),
                Pose(anchor: foot, torso: 60, arm: (-60, 5), leg: (20, -5)),
            ], props: [.dumbbells], tempo: .init(out: 0.9, holdEnd: 0.5, back: 1.2, holdStart: 0.2))
        case .verticalPull:
            // A lower bar than a dead hang: at the top the head clears it.
            let low = 0.84
            let hand = Pose.Anchor.hand(.init(0.5, low))
            return .init(view: .side, keyframes: [
                Pose(anchor: hand, arm: (178, 179), leg: (15, -60)),
                Pose(anchor: hand, torso: -5, arm: (-10, 172), leg: (20, -65)),
            ], props: [.bar(y: low)], tempo: .init(out: 1.0, holdEnd: 0.4, back: 1.4, holdStart: 0.3))
        case .hang:
            let hand = Pose.Anchor.hand(.init(0.5, bar))
            return .init(view: .side, keyframes: [
                Pose(anchor: hand, arm: (180, 180), leg: (10, -50)),
                Pose(anchor: hand, torso: -4, arm: (174, 180), leg: (14, -55)),
            ], props: [.bar(y: bar)], tempo: .init(out: 2.0, back: 2.0))
        case .campus:
            return .init(view: .side, keyframes: [
                Pose(anchor: .hip(.init(0.42, 0.42)), torso: 5, arm: (160, 165), arm2: (120, 150), leg: (20, -20), leg2: (10, -30)),
                Pose(anchor: .hip(.init(0.42, 0.47)), torso: 5, arm: (120, 150), arm2: (165, 170), leg: (10, -30), leg2: (20, -20)),
            ], props: [.rungs(x: 0.55)], tempo: .init(out: 0.45, holdEnd: 0.65, back: 0.45, holdStart: 0.65))
        case .carry:
            return .init(view: .side, keyframes: [
                Pose(anchor: .ground(0.48), arm: (2, 2), arm2: (-8, -8), leg: (20, -5), leg2: (-15, -15)),
                Pose(anchor: .ground(0.48), arm: (-4, -4), arm2: (4, 4), leg: (-15, -15), leg2: (20, -5)),
            ], props: [.kettlebell], tempo: .init(out: 0.65, back: 0.65))
        case .curl:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, arm: (0, 0)),
                Pose(anchor: foot, arm: (8, 150)),
            ], props: [.dumbbells], tempo: .init(out: 0.9, holdEnd: 0.4, back: 1.4, holdStart: 0.2))
        case .tricepsExtension:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, torso: 10, arm: (5, 120)),
                Pose(anchor: foot, torso: 10, arm: (5, 5)),
            ], props: [.cable(anchor: .init(0.78, 0.92))], tempo: .init(out: 0.9, holdEnd: 0.4, back: 1.2, holdStart: 0.2))
        case .lateralRaise:
            return .init(view: .front, keyframes: [
                Pose(anchor: foot, arm: (8, 8), arm2: (8, 8), leg: (4, 4), leg2: (4, 4)),
                Pose(anchor: foot, arm: (85, 88), arm2: (85, 88), leg: (4, 4), leg2: (4, 4)),
            ], props: [.dumbbells], tempo: .init(out: 1.0, holdEnd: 0.3, back: 1.4, holdStart: 0.2))
        case .externalRotation:
            return .init(view: .front, keyframes: [
                Pose(anchor: foot, arm: (6, 90), arm2: (6, 90), leg: (4, 4), leg2: (4, 4), forearmScale: 0.15),
                Pose(anchor: foot, arm: (6, 90), arm2: (6, 90), leg: (4, 4), leg2: (4, 4), forearmScale: 1),
            ], props: [.band], tempo: .init(out: 1.0, holdEnd: 0.3, back: 1.3, holdStart: 0.2))
        case .pullApart:
            return .init(view: .front, keyframes: [
                Pose(anchor: foot, arm: (90, 90), arm2: (90, 90), leg: (4, 4), leg2: (4, 4), upperArmScale: 0.2, forearmScale: 0.2),
                Pose(anchor: foot, arm: (90, 90), arm2: (90, 90), leg: (4, 4), leg2: (4, 4)),
            ], props: [.band], tempo: .init(out: 0.9, holdEnd: 0.4, back: 1.2, holdStart: 0.2))
        case .trunkFlexion:
            // A higher bar than a dead hang, so straight legs clear the floor.
            let high = 0.98
            let hand = Pose.Anchor.hand(.init(0.5, high))
            return .init(view: .side, keyframes: [
                Pose(anchor: hand, arm: (180, 180), leg: (0, 0)),
                Pose(anchor: hand, torso: -5, arm: (178, 180), leg: (100, 10)),
            ], props: [.bar(y: high)], tempo: .init(out: 1.0, holdEnd: 0.3, back: 1.4, holdStart: 0.3))
        case .antiRotation:
            return .init(view: .side, keyframes: [
                Pose(anchor: foot, arm: (25, 160), leg: (15, -15), leg2: (-10, -10)),
                Pose(anchor: foot, arm: (90, 90), leg: (15, -15), leg2: (-10, -10)),
            ], props: [.cable(anchor: .init(0.08, 0.62))], tempo: .init(out: 0.8, holdEnd: 1.0, back: 0.8, holdStart: 0.4))
        case .plank:
            return .init(view: .side, keyframes: [
                // A straight line from the shoulders to the toes, elbows under the shoulders.
                Pose(anchor: .hip(.init(0.4, 0.16)), torso: 80.4, arm: (0, 90), arm2: (0, 90), leg: (-80.4, -80.4), leg2: (-80.4, -80.4)),
                Pose(anchor: .hip(.init(0.4, 0.166)), torso: 80.4, arm: (0, 90), arm2: (0, 90), leg: (-80.4, -80.4), leg2: (-80.4, -80.4)),
            ], props: [], tempo: .init(out: 1.5, back: 1.5))
        case .stretch:
            let front = Pose.Anchor.foot(.init(0.58, ground))
            return .init(view: .side, keyframes: [
                Pose(anchor: front, arm: (0, 0), leg: (85, 0), leg2: (-10, -95)),
                Pose(anchor: front, torso: -5, arm: (170, 175), leg: (75, -5), leg2: (-25, -100)),
            ], props: [], tempo: .init(out: 1.8, holdEnd: 1.0, back: 1.6, holdStart: 0.6))
        }
    }
}
