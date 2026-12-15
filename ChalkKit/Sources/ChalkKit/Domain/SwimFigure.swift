import Foundation

/// The swimmer for each drill, as data: a side-on figure in the water, looping the drill.
/// Uses `MoveAnimation`'s body proportions so it matches the move figures. The water's
/// surface is y = 0, y up; the head faces +x. The app draws it; nothing here knows about
/// SwiftUI.
///
/// A stroke is a cycle, not a rep there and back, so each arm follows a phase that only moves
/// forward: 0 is the hand reaching out in front, about 0.6 the hand finishing at the thigh, and
/// the rest the recovery back to the front. Holding a phase holds the arm: at 0 it waits out in
/// front (catch-up, kick on side), at 0.6 it rests by the side (single arm, 3-3-3).
public struct SwimFigure: Sendable {
    public enum Body: Sendable, Equatable {
        /// Face down, swimming.
        case prone
        /// On the back (backstroke kick).
        case supine
        /// Standing chest deep at the wall (bobs).
        case upright
        /// Pushing off the wall under the surface and gliding (push and glide).
        case glide
    }

    public enum Arms: Sendable, Equatable {
        case crawl(Recovery)
        /// Both arms together: a small pull in front of the shoulders, then forward.
        case breaststroke
        /// Both arms forward, the hands making small figure-eights.
        case scull
        /// Forearms resting on a kickboard.
        case board
        /// Both arms long past the head.
        case streamline
    }

    /// How a crawl arm comes back to the front.
    public enum Recovery: Sendable, Equatable {
        /// Elbow up, hand low and relaxed over the water.
        case relaxed
        /// The fingertips trail along the surface.
        case drag
        /// Back to the front under the water, close to the body.
        case underwater
    }

    /// Unwrapped arm phase against time, both in stroke cycles, straight between points.
    struct Track: Sendable {
        var points: [(t: Double, phase: Double)]

        /// One stroke a cycle, starting at `start`.
        static func steady(_ start: Double = 0, cycles: Double = 1) -> Track {
            Track(points: [(0, start), (cycles, start + cycles)])
        }

        static func hold(_ phase: Double, cycles: Double = 1) -> Track {
            Track(points: [(0, phase), (cycles, phase)])
        }

        func phase(at t: Double) -> Double {
            guard let first = points.first else { return 0 }
            if t <= first.t { return first.phase }
            for (a, b) in zip(points, points.dropFirst()) where t <= b.t {
                let span = b.t - a.t
                return span <= 0 ? b.phase : a.phase + (b.phase - a.phase) * (t - a.t) / span
            }
            return points[points.count - 1].phase
        }
    }

    public let id: String
    public let body: Body
    public let arms: Arms
    let near: Track
    let far: Track
    /// The loop, in stroke cycles.
    let cycles: Double
    /// Kick beats per stroke cycle (six, four, two or none), one entry per cycle when the
    /// rhythm changes through the loop, or one for all of it.
    let kicks: [Double]
    public let secondsPerCycle: Double
    public let fists: Bool
    public let snorkel: Bool
    public let kickboard: Bool
    /// Breath out under the water shows as bubbles.
    public let bubbles: Bool
    /// The head turns to breathe as the near arm recovers.
    let breathes: Bool
    /// The head turned toward the viewer all the time (on the side).
    let onSide: Bool
    /// Where in the loop (0 to 1) a still picture of the drill reads best.
    public let keyTime: Double
    /// Plain front crawl, standing in for a drill id this doesn't know.
    public let fallback: Bool

    public var seconds: Double { cycles * secondsPerCycle }

    init(id: String, body: Body = .prone, arms: Arms = .crawl(.relaxed), near: Track = .steady(),
         far: Track = .steady(0.5), cycles: Double = 1, kicks: [Double] = [6], secondsPerCycle: Double = 1.6,
         fists: Bool = false, snorkel: Bool = false, kickboard: Bool = false, bubbles: Bool = true,
         breathes: Bool = false, onSide: Bool = false, keyTime: Double = 0.3, fallback: Bool = false) {
        self.id = id; self.body = body; self.arms = arms; self.near = near; self.far = far
        self.cycles = cycles; self.kicks = kicks; self.secondsPerCycle = secondsPerCycle
        self.fists = fists; self.snorkel = snorkel; self.kickboard = kickboard
        self.bubbles = bubbles && !snorkel; self.breathes = breathes && !snorkel
        self.onSide = onSide; self.keyTime = keyTime; self.fallback = fallback
    }

    // MARK: The drills

    /// The figure for a drill id; plain front crawl for an id it doesn't know.
    public static func `for`(_ drill: String) -> SwimFigure {
        switch drill {
        case "kick-on-side":
            .init(id: drill, near: .hold(0), far: .hold(0.6), onSide: true)
        case "six-kick-switch":
            // Six kicks on one side, one stroke to the other side, six kicks, one stroke back.
            .init(id: drill,
                  near: Track(points: [(0, 0), (0.4, 0), (0.5, 0.6), (0.9, 0.6), (1, 1)]),
                  far: Track(points: [(0, 0.6), (0.4, 0.6), (0.5, 1), (0.9, 1), (1, 1.6)]),
                  cycles: 1, kicks: [14], secondsPerCycle: 3.2, onSide: true, keyTime: 0.2)
        case "catch-up":
            // Three-quarter catch-up: each arm waits in front until the other passes the head.
            .init(id: drill,
                  near: Track(points: [(0, 0), (0.6, 1), (1, 1)]),
                  far: Track(points: [(0, 5.0 / 6), (0.1, 1), (0.5, 1), (1, 11.0 / 6)]),
                  kicks: [4], secondsPerCycle: 2.2, breathes: true, keyTime: 0.48)
        case "fingertip-drag":
            .init(id: drill, arms: .crawl(.drag), breathes: true, keyTime: 0.5)
        case "snorkel-swim":
            .init(id: drill, snorkel: true, keyTime: 0.5)
        case "single-arm":
            .init(id: drill, far: .hold(0.6), kicks: [4], secondsPerCycle: 1.8, snorkel: true, keyTime: 0.2)
        case "fist-swim":
            .init(id: drill, fists: true, breathes: true, keyTime: 0.2)
        case "backstroke-kick":
            .init(id: drill, body: .supine, near: .hold(0.6), far: .hold(0.6), bubbles: false, keyTime: 0)
        case "breaststroke-arms":
            .init(id: drill, arms: .breaststroke, near: .steady(), far: .steady(), secondsPerCycle: 1.8, keyTime: 0.58)
        case "board-kick":
            .init(id: drill, arms: .board, near: .hold(0), far: .hold(0), kickboard: true, bubbles: false, keyTime: 0)
        case "front-scull":
            .init(id: drill, arms: .scull, near: .steady(), far: .steady(), kicks: [2], snorkel: true, keyTime: 0)
        case "doggy-paddle":
            .init(id: drill, arms: .crawl(.underwater), kicks: [4], secondsPerCycle: 1.4, snorkel: true, keyTime: 0.25)
        case "bobs":
            .init(id: drill, body: .upright, near: .hold(0), far: .hold(0), kicks: [0], secondsPerCycle: 3.2, keyTime: 0.5)
        case "streamline-glide":
            .init(id: drill, body: .glide, arms: .streamline, near: .hold(0), far: .hold(0), kicks: [0],
                  secondsPerCycle: 3.4, keyTime: 0.45)
        case "snorkel-kick":
            .init(id: drill, near: .hold(0.6), far: .hold(0.6), snorkel: true, keyTime: 0)
        case "zero-to-six":
            // A cycle of each rhythm in turn: no kick, two beats, four, then six.
            .init(id: drill, near: .steady(cycles: 4), far: .steady(0.5, cycles: 4), cycles: 4,
                  kicks: [0, 2, 4, 6], breathes: true, keyTime: 0.85)
        case "three-three-three":
            // Three strokes right, three left, then full stroke.
            .init(id: drill,
                  near: Track(points: [(0, 0.6), (3, 3.6), (6, 3.6), (7, 4.6), (7.5, 4.6)]),
                  far: Track(points: [(0, 0.6), (3, 0.6), (6, 3.6), (6.5, 3.6), (7.5, 4.6)]),
                  cycles: 7.5, kicks: [4], secondsPerCycle: 1.6, snorkel: true, keyTime: 0.04)
        default:
            .init(id: drill, breathes: true, keyTime: 0.5, fallback: true)
        }
    }

    // MARK: Arms

    /// Upper arm and forearm angles for a crawl arm at a phase, in the body's frame: degrees
    /// from straight down, positive toward the head (`Pose`'s convention).
    static func crawlArm(_ phase: Double, _ recovery: Recovery) -> (Double, Double) {
        let pull: [(Double, Double, Double)] = [
            (0, 80, 80), (0.12, 72, 40), (0.25, 55, 5), (0.40, 5, -15), (0.52, -55, -75), (0.60, -85, -100),
        ]
        let keys: [(Double, Double, Double)]
        switch recovery {
        case .relaxed:
            keys = pull + [(0.70, -140, -60), (0.80, -178, 50), (0.90, -232, 70), (1, -280, 80)]
        case .drag:
            keys = pull + [(0.70, -150, -45), (0.80, -182, 8), (0.90, -226, 30), (1, -280, 80)]
        case .underwater:
            keys = [(0, 80, 80), (0.15, 70, 25), (0.32, 40, -5), (0.48, -10, -40),
                    (0.62, 0, 30), (0.78, 30, 85), (0.90, 60, 95), (1, 80, 80)]
        }
        return interpolate(keys, phase)
    }

    static func breaststrokeArm(_ phase: Double) -> (Double, Double) {
        interpolate([(0, 82, 82), (0.30, 82, 82), (0.45, 68, 15), (0.58, 30, 35), (0.68, 40, 100),
                     (0.80, 78, 90), (1, 82, 82)], phase)
    }

    private static func interpolate(_ keys: [(Double, Double, Double)], _ phase: Double) -> (Double, Double) {
        let p = phase - phase.rounded(.down)
        for (a, b) in zip(keys, keys.dropFirst()) where p <= b.0 {
            let u = (p - a.0) / (b.0 - a.0)
            return (a.1 + (b.1 - a.1) * u, a.2 + (b.2 - a.2) * u)
        }
        let last = keys[keys.count - 1]
        return (last.1, last.2)
    }

    private func armAngles(_ phase: Double, t: Double, far: Bool) -> (Double, Double) {
        switch arms {
        case .crawl(let recovery): return Self.crawlArm(phase, recovery)
        case .breaststroke: return Self.breaststrokeArm(phase)
        case .scull:
            let wave = sin(2 * .pi * (t * 2 + (far ? 0.5 : 0)))
            return (80, 74 + 12 * wave)
        // Reaching forward and up from shoulders at the surface, forearms flat on the board.
        // In the body's frame, which leans head up by 8 degrees on the board.
        case .board: return (97, 84)
        case .streamline: return (90, 90)
        }
    }

    // MARK: Kick

    /// Leg cycles done by time `t` (in stroke cycles): each leg kicks down once a cycle of its
    /// own, so a six-beat kick is three leg cycles a stroke.
    func kickPhase(_ t: Double) -> Double {
        if kicks.count == 1 { return t * kicks[0] / 2 }
        var done = 0.0
        for (i, beats) in kicks.enumerated() {
            let start = Double(i)
            if t < start + 1 { return done + max(0, t - start) * beats / 2 }
            done += beats / 2
        }
        return done
    }

    // MARK: Solving

    private static func dir(_ degrees: Double) -> FigurePoint {
        let r = degrees * .pi / 180
        return .init(sin(r), -cos(r))
    }

    private static func toward(_ degrees: Double) -> FigurePoint {
        let r = degrees * .pi / 180
        return .init(sin(r), cos(r))
    }

    private static func scaled(_ p: FigurePoint, _ k: Double) -> FigurePoint { .init(p.x * k, p.y * k) }

    /// The middle joint of a two-part limb from `root` reaching `target`, bending to the side of
    /// `bend` (a direction). Out of reach, the limb points straight at the target.
    private static func reach(_ root: FigurePoint, _ target: FigurePoint, _ a: Double, _ b: Double,
                              bend: FigurePoint) -> (FigurePoint, FigurePoint) {
        let d = target - root
        let dist = max(hypot(d.x, d.y), 1e-6)
        let unit = scaled(d, 1 / dist)
        if dist >= a + b - 1e-6 {
            let mid = root + scaled(unit, a)
            return (mid, mid + scaled(unit, b))
        }
        let along = (a * a - b * b + dist * dist) / (2 * dist)
        let off = (max(a * a - along * along, 0)).squareRoot()
        var normal = FigurePoint(-unit.y, unit.x)
        if normal.x * bend.x + normal.y * bend.y < 0 { normal = scaled(normal, -1) }
        return (root + scaled(unit, along) + scaled(normal, off), target)
    }

    /// Where everything is `u` of the way through the loop (0 to 1, wrapping).
    public func joints(at u: Double) -> SwimJoints {
        let m = MoveAnimation.self
        let t = (u - u.rounded(.down)) * cycles
        let kick = kickPhase(t)
        let theta = 2 * Double.pi * kick

        switch body {
        case .upright: return standing(t)
        case .glide: return gliding(t)
        default: break
        }

        let supine = body == .supine
        // Degrees from upright toward +x; a prone swimmer's hips sit a touch low.
        var torso = supine ? 90.0 : 88.0
        if kickboard { torso = 82 }
        if case .breaststroke = arms {
            // The head and shoulders lift a little to breathe as the hands sweep in.
            let p = near.phase(at: t)
            let f = p - p.rounded(.down)
            torso -= 5 * max(0, sin(.pi * min(max((f - 0.45) / 0.35, 0), 1)))
        }
        // Limb angles are given in the body's frame, so they turn with it.
        let turn = torso - 90

        let hip = FigurePoint(0, 0)
        let forward = Self.toward(torso)
        let spineMid = hip + Self.scaled(forward, m.torsoLength / 2)
        let neck = hip + Self.scaled(forward, m.torsoLength)
        let head = neck + Self.scaled(forward, m.neckLength + m.headRadius)

        func arm(_ phase: Double, far: Bool) -> (FigurePoint, FigurePoint) {
            var (a, b) = armAngles(phase, t: t, far: far)
            if supine { (a, b) = (-88, -91) }
            if far { a -= 4; b -= 4 }
            let elbow = neck + Self.scaled(Self.dir(a - turn), m.upperArmLength)
            return (elbow, elbow + Self.scaled(Self.dir(b - turn), m.forearmLength))
        }
        let (e1, h1) = arm(near.phase(at: t), far: false)
        let (e2, h2) = arm(far.phase(at: t), far: true)

        // Flutter kick: the thigh swings from the hip, the knee bends a little behind it.
        // Face down, a bending knee lifts the heel; on the back it drops it.
        let lift: Double = supine ? -1 : 1
        func leg(_ phase: Double) -> (FigurePoint, FigurePoint, FigurePoint) {
            let strength = kickStrength(t)
            // Small: the feet stay just under the surface.
            let swing = 6 * strength * sin(phase)
            let bend = 3 + strength * (10 * (0.5 + 0.5 * sin(phase - 0.9)) - 3)
            // The legs trail a little below the hips, so the heels only just reach the surface.
            let thigh = -84 - swing * lift
            // On the back the knee bends less, so the heel stays near the surface.
            let shin = thigh - bend * (supine ? 0.5 : 1) * lift
            let knee = hip + Self.scaled(Self.dir(thigh - turn), m.thighLength)
            let ankle = knee + Self.scaled(Self.dir(shin - turn), m.shinLength)
            // Pointed toes, in line with the shin.
            let toe = ankle + Self.scaled(Self.dir(shin - turn - 6 * lift), m.toeReach)
            return (knee, ankle, toe)
        }
        let (k1, a1, t1) = leg(theta)
        let (k2, a2, t2) = leg(theta + .pi)

        // The front of the body: down when face down, up on the back.
        let front = supine ? FigurePoint(-forward.y, forward.x) : FigurePoint(forward.y, -forward.x)
        var j = SwimJoints(head: head, neck: neck, spineMid: spineMid, elbow: e1, hand: h1, elbow2: e2, hand2: h2,
                           hip: hip, knee: k1, ankle: a1, toe: t1, knee2: k2, ankle2: a2, toe2: t2,
                           front: front, faceUp: supine, fists: fists)
        j.headTurn = headTurn(t)

        if kickboard {
            let back = min(e1.x, h1.x) - 0.015, ahead = max(e1.x, h1.x) + 0.09
            let y = min(e1.y, h1.y) - 0.02
            j.board = [FigurePoint(back, y), FigurePoint(ahead, y)]
        }

        // Ride height: face down, the back of the neck at the surface; on the back, the face
        // just out; on the board, the board floating.
        var target: Double
        var at: Double
        if kickboard {
            target = 0.012; at = j.board[0].y
        } else if supine {
            target = -0.004; at = neck.y
        } else {
            target = -0.032; at = neck.y
        }
        target += 0.003 * sin(theta * 2)
        j.shift(by: FigurePoint(0, target - at))

        if snorkel { j.snorkel = Self.snorkel(j) }
        if bubbles, abs(j.headTurn) < 0.5 { j.bubbles = Self.bubbles(from: j.mouth, t: t, surface: 0) }
        return j
    }

    /// 1 while the legs kick, 0 while they rest, easing between over a fifth of a cycle when
    /// the rhythm starts or stops (zero to six).
    private func kickStrength(_ t: Double) -> Double {
        func on(_ i: Int) -> Double { kicks[(i % kicks.count + kicks.count) % kicks.count] > 0 ? 1 : 0 }
        guard kicks.count > 1 else { return on(0) }
        let i = min(max(Int(t), 0), kicks.count - 1)
        let into = t - Double(i)
        guard into < 0.2 else { return on(i) }
        let u = into / 0.2
        let e = u * u * (3 - 2 * u)
        return on(i - 1) + (on(i) - on(i - 1)) * e
    }

    /// 0 face down, 1 turned to the viewer, -1 turned away.
    private func headTurn(_ t: Double) -> Double {
        if case .scull = arms { return 0 }
        if onSide {
            // Six-kick switch rolls to the far side for the second hold.
            let f = t - t.rounded(.down)
            if near.points.count > 2 {
                if f < 0.4 { return 1 }
                if f < 0.5 { return 1 - 2 * (f - 0.4) / 0.1 }
                if f < 0.9 { return -1 }
                return -1 + 2 * (f - 0.9) / 0.1
            }
            return 1
        }
        guard breathes else { return 0 }
        let p = near.phase(at: t)
        let f = p - p.rounded(.down)
        // Every other stroke, to the near side, while the near arm recovers.
        guard f > 0.55, f < 0.95 else { return 0 }
        return sin(.pi * (f - 0.55) / 0.4)
    }

    private static func snorkel(_ j: SwimJoints) -> [FigurePoint] {
        let r = MoveAnimation.headRadius
        let forward = j.head - j.neck
        let len = max(hypot(forward.x, forward.y), 1e-6)
        let f = scaled(forward, 1 / len)
        // A centre-mount snorkel: from the mouth, up in front of the forehead, out of the water.
        let mouth = j.head + scaled(j.front, r * 0.9) + scaled(f, r * 0.2)
        let brow = j.head + scaled(f, r * 1.25)
        let top = FigurePoint(brow.x - 0.012, 0.07)
        return [mouth, FigurePoint(brow.x, mouth.y + (brow.y - mouth.y) * 0.4), brow, top]
    }

    /// Three bubbles rising from the mouth, stopping at the surface.
    private static func bubbles(from mouth: FigurePoint, t: Double, surface: Double) -> [FigurePoint] {
        (0..<3).compactMap { k in
            let f = (t * 2 + Double(k) / 3).truncatingRemainder(dividingBy: 1)
            let p = mouth + FigurePoint(-0.03 * f, 0.004 + 0.1 * f)
            return p.y < surface - 0.012 ? p : nil
        }
    }

    // MARK: Bobs

    /// Chest deep at the wall, hands on the edge: sink until the head is under, breathe out,
    /// rise, breathe in.
    private func standing(_ t: Double) -> SwimJoints {
        let m = MoveAnimation.self
        let f = t - t.rounded(.down)
        func ease(_ x: Double) -> Double { let c = min(max(x, 0), 1); return c * c * (3 - 2 * c) }
        let depth = f < 0.4 ? ease(f / 0.4) : f < 0.6 ? 1 : f < 0.85 ? 1 - ease((f - 0.6) / 0.25) : 0
        let floorY = -0.56
        let foot = FigurePoint(0, floorY + m.ankleHeight)
        let hip = FigurePoint(-0.03 - 0.05 * depth, floorY + m.ankleHeight + 0.355 - 0.235 * depth)
        let torso = 8 + 14 * depth
        let forward = Self.toward(torso)
        let spineMid = hip + Self.scaled(forward, m.torsoLength / 2)
        let neck = hip + Self.scaled(forward, m.torsoLength)
        let head = neck + Self.scaled(forward, m.neckLength + m.headRadius)
        let wallX = Self.bobsWall
        let grip = FigurePoint(wallX - 0.012, 0.004)
        let (e1, h1) = Self.reach(neck, grip, m.upperArmLength, m.forearmLength, bend: .init(0, -1))
        let (e2, h2) = Self.reach(neck, grip + FigurePoint(-0.006, -0.004), m.upperArmLength, m.forearmLength, bend: .init(0, -1))
        let (k1, a1) = Self.reach(hip, foot, m.thighLength, m.shinLength, bend: .init(1, 0))
        let (k2, a2) = Self.reach(hip + FigurePoint(-0.004, 0), foot + FigurePoint(-0.01, 0), m.thighLength, m.shinLength, bend: .init(1, 0))
        let toe1 = a1 + FigurePoint(m.toeReach, -m.ankleHeight + m.soleHeight)
        let toe2 = a2 + FigurePoint(m.toeReach, -m.ankleHeight + m.soleHeight)
        var j = SwimJoints(head: head, neck: neck, spineMid: spineMid, elbow: e1, hand: h1, elbow2: e2, hand2: h2,
                           hip: hip, knee: k1, ankle: a1, toe: toe1, knee2: k2, ankle2: a2, toe2: toe2,
                           front: FigurePoint(forward.y, -forward.x), faceUp: false, fists: false)
        j.floor = floorY
        j.wall = wallX
        if head.y + m.headRadius < -0.01 { j.bubbles = Self.bubbles(from: j.mouth, t: t * 3, surface: 0) }
        return j
    }

    static let bobsWall = 0.17

    // MARK: Push and glide

    /// Push off the wall under the surface, then glide in a streamline until slowing.
    private func gliding(_ t: Double) -> SwimJoints {
        let m = MoveAnimation.self
        let f = t - t.rounded(.down)
        func ease(_ x: Double) -> Double { let c = min(max(x, 0), 1); return 1 - pow(1 - c, 3) }
        let wallX = Self.glideWall
        let depth = -0.11
        // Feet on the wall, knees bent, then the legs straighten and the body slides away.
        let push = ease(f / 0.14)
        let glide = ease((f - 0.14) / 0.66)
        let hipX = wallX + 0.24 + 0.14 * push + 0.42 * glide
        let hip = FigurePoint(hipX, depth)
        let forward = FigurePoint(1, 0)
        let spineMid = hip + Self.scaled(forward, m.torsoLength / 2)
        let neck = hip + Self.scaled(forward, m.torsoLength)
        let head = neck + Self.scaled(forward, m.neckLength + m.headRadius)
        let e1 = neck + Self.scaled(Self.dir(91), m.upperArmLength)
        let h1 = e1 + Self.scaled(Self.dir(91), m.forearmLength)
        let e2 = neck + Self.scaled(Self.dir(88), m.upperArmLength)
        let h2 = e2 + Self.scaled(Self.dir(88), m.forearmLength)
        func leg(_ dy: Double) -> (FigurePoint, FigurePoint, FigurePoint) {
            let straight = m.thighLength + m.shinLength
            let footX = max(wallX + 0.012, hip.x - straight)
            let (knee, ankle) = Self.reach(hip, FigurePoint(footX, depth + dy), m.thighLength, m.shinLength, bend: .init(0, -1))
            let shin = ankle - knee
            let len = max(hypot(shin.x, shin.y), 1e-6)
            return (knee, ankle, ankle + Self.scaled(shin, m.toeReach / len))
        }
        let (k1, a1, t1) = leg(0)
        let (k2, a2, t2) = leg(0.006)
        var j = SwimJoints(head: head, neck: neck, spineMid: spineMid, elbow: e1, hand: h1, elbow2: e2, hand2: h2,
                           hip: hip, knee: k1, ankle: a1, toe: t1, knee2: k2, ankle2: a2, toe2: t2,
                           front: FigurePoint(0, -1), faceUp: false, fists: false)
        j.wall = wallX
        j.wallSide = -1
        // Fade out at the end of the glide and back in at the wall, so the loop doesn't jump.
        j.opacity = f > 0.86 ? max(0, 1 - (f - 0.86) / 0.1) : min(1, f / 0.04 + 0.2)
        if f > 0.1 { j.bubbles = Self.bubbles(from: j.mouth, t: t * 2, surface: 0) }
        return j
    }

    static let glideWall = -0.4

    // MARK: Framing

    /// A square around the head and arms at the key moment, for a small tile, where the
    /// whole long body would be a sliver.
    public func closeUp(side: Double = 0.62) -> (minX: Double, minY: Double, maxX: Double, maxY: Double) {
        let j = joints(at: keyTime)
        let cx = j.neck.x + 0.05
        let cy = min(max(j.neck.y + 0.02, -side / 2 + 0.06), side / 2 - 0.06)
        return (cx - side / 2, cy - side / 2, cx + side / 2, cy + side / 2)
    }

    /// The box the whole loop stays inside, padded, with the surface and any wall or floor.
    /// Not square: a swimmer is long.
    public func bounds() -> (minX: Double, minY: Double, maxX: Double, maxY: Double) {
        var lo = FigurePoint(.infinity, .infinity), hi = FigurePoint(-.infinity, -.infinity)
        func take(_ p: FigurePoint, _ r: Double = 0) {
            lo = .init(min(lo.x, p.x - r), min(lo.y, p.y - r))
            hi = .init(max(hi.x, p.x + r), max(hi.y, p.y + r))
        }
        let samples = 72
        for i in 0..<samples {
            let j = joints(at: Double(i) / Double(samples))
            for p in j.all { take(p, 0.03) }
            take(j.head, MoveAnimation.headRadius + 0.01)
            for p in j.snorkel { take(p, 0.012) }
            for p in j.board { take(p, 0.03) }
            if let floor = j.floor { take(.init(j.hip.x, floor), 0.02) }
            if let wall = j.wall { take(.init(wall, 0.03)); take(.init(wall + 0.03 * j.wallSide, 0.03)) }
        }
        take(.init(lo.x, 0.03))
        let pad = 0.03
        // At least half again as wide as tall, so the water reads as a pool around a standing
        // figure, not a tank.
        let height = hi.y - lo.y + pad * 2
        let width = max(hi.x - lo.x + pad * 2, height * 1.5)
        let cx = (lo.x + hi.x) / 2
        return (cx - width / 2, lo.y - pad, cx + width / 2, hi.y + pad)
    }
}

/// Where every part of the swimmer is, ready to draw. The "2" joints are the far arm and leg.
public struct SwimJoints: Sendable, Equatable {
    public var head: FigurePoint
    public var neck: FigurePoint
    public var spineMid: FigurePoint
    public var elbow: FigurePoint, hand: FigurePoint
    public var elbow2: FigurePoint, hand2: FigurePoint
    public var hip: FigurePoint, knee: FigurePoint, ankle: FigurePoint, toe: FigurePoint
    public var knee2: FigurePoint, ankle2: FigurePoint, toe2: FigurePoint
    /// The way the chest and face point.
    public var front: FigurePoint
    public var faceUp: Bool
    public var fists: Bool
    /// 0 face down, 1 turned toward the viewer to breathe, -1 turned away.
    public var headTurn: Double = 0
    /// The snorkel's tube, mouth to top, or empty.
    public var snorkel: [FigurePoint] = []
    /// The kickboard's back and front edges along its top, or empty.
    public var board: [FigurePoint] = []
    public var bubbles: [FigurePoint] = []
    /// The pool floor's height, when it shows.
    public var floor: Double? = nil
    /// The pool wall's face, when it shows, and which way the wall's thickness runs from it.
    public var wall: Double? = nil
    public var wallSide: Double = 1
    public var opacity: Double = 1

    public var shoulder: FigurePoint { neck }

    /// Where breath leaves: the front of the face, a little forward.
    public var mouth: FigurePoint {
        let f = head - neck
        let len = max(hypot(f.x, f.y), 1e-6)
        let r = MoveAnimation.headRadius
        return head + FigurePoint(front.x * r * 0.9 + f.x / len * r * 0.3, front.y * r * 0.9 + f.y / len * r * 0.3)
    }

    public var all: [FigurePoint] {
        [head, neck, spineMid, elbow, hand, elbow2, hand2, hip, knee, ankle, toe, knee2, ankle2, toe2]
    }

    mutating func shift(by d: FigurePoint) {
        head = head + d; neck = neck + d; spineMid = spineMid + d
        elbow = elbow + d; hand = hand + d; elbow2 = elbow2 + d; hand2 = hand2 + d
        hip = hip + d; knee = knee + d; ankle = ankle + d; toe = toe + d
        knee2 = knee2 + d; ankle2 = ankle2 + d; toe2 = toe2 + d
        board = board.map { $0 + d }
        snorkel = snorkel.map { $0 + d }
        bubbles = bubbles.map { $0 + d }
    }
}
