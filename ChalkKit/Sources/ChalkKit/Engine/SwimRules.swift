import Foundation

/// The swim rules W1 to W8 (ADAPTATION.md section 14). They run after the host session's
/// recovery rules and change only the swim. Pure: same inputs, same swim.
public enum SwimRules {
    /// What the recovery rules did to the session the swim belongs to.
    public enum Host: Sendable, Equatable {
        case asWritten
        /// R2, R5, or R3 on an easy session.
        case scaled
        /// R3 made the session the minimum workout.
        case minimum
        /// R4 made the day rest.
        case rest

        public init(_ action: RecoveryRules.Action) {
            switch action {
            case .none, .swap: self = .asWritten
            case .scale: self = .scaled
            case .minimum: self = .minimum
            case .rest: self = .rest
            }
        }
    }

    public struct Context: Sendable {
        public var sets: [SwimSet]
        public var host: Host
        /// The band acted on, after R5. Nil with no reading (R6): the swim stands.
        public var band: Band?
        public var recoveryScore: Int?
        public var sleepHours: Double?
        /// The host session stresses the shoulder or has hangboard or limit work.
        public var hostLoadsUpperBody: Bool
        /// A pain check-in of 3 or more in the last 7 days (S2).
        public var shoulderFlag: Bool
        public var phase: SwimPhase
        /// Days since the last check-in of 3 or more; nil if there has never been one.
        public var daysSinceShoulderPain: Int?
        /// The plan's deload week (B1, B4).
        public var deload: Bool
        public var thresholds: Thresholds

        public init(sets: [SwimSet], host: Host = .asWritten, band: Band? = .green, recoveryScore: Int? = nil,
                    sleepHours: Double? = nil, hostLoadsUpperBody: Bool = false, shoulderFlag: Bool = false,
                    phase: SwimPhase = .settle, daysSinceShoulderPain: Int? = nil, deload: Bool = false,
                    thresholds: Thresholds = Thresholds()) {
            self.sets = sets
            self.host = host
            self.band = band
            self.recoveryScore = recoveryScore
            self.sleepHours = sleepHours
            self.hostLoadsUpperBody = hostLoadsUpperBody
            self.shoulderFlag = shoulderFlag
            self.phase = phase
            self.daysSinceShoulderPain = daysSinceShoulderPain
            self.deload = deload
            self.thresholds = thresholds
        }
    }

    public struct Result: Sendable, Equatable {
        /// The rules that changed something, in the order they ran. Empty means W1: as written.
        public var rules: [String]
        public var sets: [SwimSet]
        /// W3: the short swim stands in, offered rather than required.
        public var shortSwimOffered: Bool
        /// W3 on a rest day: no swim.
        public var dropped: Bool
        /// One line per rule: what changed, then why, with the number.
        public var messages: [String]
    }

    /// W7: paddles come in at phase 4, and only this many days after a check-in of 3 or more.
    public static let paddleCleanDays = 56
    public static let deloadFactor = 0.6

    public static func apply(_ c: Context) -> Result {
        // W3
        switch c.host {
        case .rest:
            return Result(rules: ["W3"], sets: [], shortSwimOffered: false, dropped: true,
                          messages: ["No swim today. The day is rest after a second low recovery in a row."])
        case .minimum:
            let why = c.recoveryScore.map { " Recovery is \($0)%." } ?? ""
            return Result(rules: ["W3"], sets: SwimTemplates.shortSwim, shortSwimOffered: true, dropped: false,
                          messages: ["The short swim instead, 400 m easy, if you want it.\(why)"])
        case .asWritten, .scaled:
            break
        }

        let original = c.sets
        var sets = c.sets
        var rules: [String] = []
        var messages: [String] = []

        func record(_ rule: String, _ before: [SwimSet], _ message: String) {
            guard before != sets else { return }
            rules.append(rule)
            messages.append(message)
        }

        // W6
        if c.shoulderFlag {
            let before = sets
            var swapped: [String] = []
            sets = sets.filter { $0.role != .test }.map { set in
                var s = withoutShoulderGear(set)
                if let swap = shoulderSwap(s) {
                    let line = "\(swap.inlineName) instead of \(s.drill.flatMap(SwimDrill.named)?.inlineName ?? "kick with the board")"
                    if !swapped.contains(line) { swapped.append(line) }
                    s.stroke = .drill
                    s.drill = swap.id
                    s.gear.removeAll { $0 == .kickboard }
                }
                if s.role == .main { s.reps = max(1, s.reps / 2) }
                if s.role == .main || s.role == .kick || s.effort.isHard { s.effort = .easy }
                return s
            }
            let swaps = swapped.isEmpty ? "" : ", and " + swapped.joined(separator: " and ")
            record("W6", before, "Shoulder flagged: easy swimming, half the main set, no paddles or pull buoy\(swaps). Stop the swim if the shoulder hurts.")
        }

        // W7
        let tooEarly = c.phase.rawValue < SwimPhase.distanceAndSpeed.rawValue
        let tooSoon = c.daysSinceShoulderPain.map { $0 < paddleCleanDays } ?? false
        if tooEarly || tooSoon {
            let before = sets
            sets = sets.map { var s = $0; s.gear.removeAll { $0 == .paddles }; return s }
            let why = tooEarly
                ? "they come in from phase 4."
                : "a shoulder check-in of 3 or more was \(c.daysSinceShoulderPain ?? 0) days ago, and they wait \(paddleCleanDays)."
            record("W7", before, "Same set without paddles: \(why)")
        }

        // W4
        let shortSleep = c.sleepHours.map { $0 < c.thresholds.shortSleepHours } ?? false
        if shortSleep {
            let before = sets
            sets = sets.map(steadied)
            let hours = c.sleepHours.map { String(format: "%.1f", $0) } ?? ""
            record("W4", before, "Hard sets swum steady, same distance. You slept \(hours) hours.")
        }

        // W5
        if c.hostLoadsUpperBody {
            let before = sets
            sets = sets.map { steadied(withoutShoulderGear($0)) }
            record("W5", before, "Easy on the shoulders after an upper-body session: no paddles or pull buoy, hard sets swum steady.")
        }

        // W2
        if c.band == .yellow || c.band == .red {
            let before = sets
            sets = sets.map { set in
                var s = steadied(set)
                s.gear.removeAll { $0 == .paddles }
                if s.role == .main || s.role == .kick { s.reps = max(1, s.reps - s.reps / 4) }
                return s
            }
            let why = c.recoveryScore.map { " Recovery is \($0)%." } ?? ""
            record("W2", before, "Eased back a little: \(mainLine(sets, was: original)).\(why)")
        }

        // W8
        if c.deload {
            let before = sets
            sets = sets.filter { $0.role != .test }.map { set in
                var s = set
                if s.role == .main || s.role == .kick { s.reps = max(1, Int((Double(s.reps) * deloadFactor).rounded(.up))) }
                return s
            }
            record("W8", before, "Deload week: \(mainLine(sets, was: before)), and no tests.")
        }

        return Result(rules: rules, sets: sets, shortSwimOffered: false, dropped: false, messages: messages)
    }

    /// W6: the drill to swim instead of a set that loads the shoulder, or nil. A high-load drill,
    /// or one on the kickboard (arms held overhead), becomes the first drill down its easier
    /// line that is low-load and off the board: single arm → doggy paddle, board kick →
    /// snorkel kick. A plain kick set on the board becomes the snorkel kick.
    public static func shoulderSwap(_ set: SwimSet) -> SwimDrill? {
        let safe: (SwimDrill) -> Bool = { $0.shoulderLoad == .low && !$0.gear.contains(.kickboard) }
        guard let id = set.drill, let drill = SwimDrill.named(id) else {
            return set.gear.contains(.kickboard) ? SwimDrill.named(fallbackKick) : nil
        }
        guard !safe(drill), drill.shoulderLoad == .high || drill.gear.contains(.kickboard) else { return nil }
        var next = drill.easier.flatMap(SwimDrill.named)
        var seen: Set<String> = [drill.id]
        while let candidate = next, seen.insert(candidate.id).inserted {
            if safe(candidate) { return candidate }
            next = candidate.easier.flatMap(SwimDrill.named)
        }
        return SwimDrill.named(fallbackKick)
    }

    /// Arms by your sides: the kick for a shoulder that needs care (SWIMMING.md section 8).
    static let fallbackKick = "snorkel-kick"

    /// Paddles and pull buoy off; a pull set becomes freestyle.
    static func withoutShoulderGear(_ set: SwimSet) -> SwimSet {
        var s = set
        s.gear.removeAll(where: \.loadsShoulder)
        if s.stroke == .pull { s.stroke = .free }
        return s
    }

    /// CSS and fast sets become steady; a test becomes a steady swim of the same distance.
    static func steadied(_ set: SwimSet) -> SwimSet {
        var s = set
        guard s.effort.isHard else { return s }
        s.effort = .steady
        if s.role == .test { s.role = .main }
        return s
    }

    /// "main set 6 × 100 freestyle steady, not 8 × 100 freestyle at CSS".
    public static func mainLine(_ sets: [SwimSet], was before: [SwimSet]) -> String {
        guard let now = sets.first(where: { $0.role == .main }) else { return "main set changed" }
        guard let then = before.first(where: { $0.role == .main }), then != now else { return "main set \(now.summary)" }
        return "main set \(now.summary), not \(then.summary)"
    }
}
