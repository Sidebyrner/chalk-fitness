import Foundation

// Swimming (docs/SWIMMING.md). Raw values are what get stored and synced from schema 7,
// so never rename a case's raw value.

/// What a swim set is for. One planned swim block is one set.
public enum SwimRole: String, Codable, Sendable, CaseIterable {
    case warmup, drill, main, kick, cooldown, test

    public var label: String {
        switch self {
        case .warmup: "Warm-up"
        case .drill: "Drills"
        case .main: "Main set"
        case .kick: "Kick"
        case .cooldown: "Cool-down"
        case .test: "Test"
        }
    }
}

public enum SwimStroke: String, Codable, Sendable, CaseIterable {
    /// `pull` is freestyle with the pull buoy; `kick` is legs only; `choice` is any stroke.
    case free, back, breast, kick, pull, drill, choice

    public var label: String {
        switch self {
        case .free: "freestyle"
        case .back: "backstroke"
        case .breast: "breaststroke"
        case .kick: "kick"
        case .pull: "pull"
        case .drill: "drill"
        case .choice: "any stroke"
        }
    }
}

/// How hard a set is swum (SWIMMING.md section 2).
public enum SwimEffort: String, Codable, Sendable, CaseIterable {
    /// About 3 of 10: you could talk.
    case easy
    /// About 5 of 10: comfortable but working.
    case steady
    /// About 7 of 10: the pace you could hold for around 1500 m.
    case css
    /// About 9 of 10: short and quick, full recovery.
    case fast
    /// As fast as you can hold evenly for the distance.
    case test

    public var label: String {
        switch self {
        case .easy: "easy"
        case .steady: "steady"
        case .css: "at CSS"
        case .fast: "fast"
        case .test: "for time"
        }
    }

    /// CSS, fast and test sets: the ones the swim rules ease first.
    public var isHard: Bool { self == .css || self == .fast || self == .test }
}

public enum SwimGear: String, Codable, Sendable, CaseIterable {
    case kickboard, pullBuoy, snorkel, paddles

    public var label: String {
        switch self {
        case .kickboard: "kickboard"
        case .pullBuoy: "pull buoy"
        case .snorkel: "snorkel"
        case .paddles: "paddles"
        }
    }

    /// Gear that loads the shoulder: off on hard upper-body days and under a shoulder flag.
    public var loadsShoulder: Bool { self == .paddles || self == .pullBuoy }
}

/// One swim set: `reps` × `distanceM`, with `restSeconds` after each repeat.
public struct SwimSet: Codable, Sendable, Equatable {
    public var role: SwimRole
    public var stroke: SwimStroke
    public var reps: Int
    public var distanceM: Int
    public var restSeconds: Int
    public var effort: SwimEffort
    public var gear: [SwimGear]
    /// A `SwimDrill` id, for drill sets.
    public var drill: String?

    public init(role: SwimRole, stroke: SwimStroke = .free, reps: Int = 1, distanceM: Int, restSeconds: Int = 0,
                effort: SwimEffort = .easy, gear: [SwimGear] = [], drill: String? = nil) {
        self.role = role
        self.stroke = stroke
        self.reps = max(1, reps)
        self.distanceM = max(0, distanceM)
        self.restSeconds = max(0, restSeconds)
        self.effort = effort
        self.gear = gear
        self.drill = drill
    }

    public var metres: Int { reps * distanceM }

    /// "6 × 50 drill (catch-up), 20 s rest" or "400 freestyle steady". The same wording as
    /// `swim_line` in `server/scripts/routines.py`, which writes it into plan notes.
    public var summary: String {
        let amount = reps > 1 ? "\(reps) × \(distanceM)" : "\(distanceM)"
        var text = "\(amount) \(stroke.label)"
        if stroke != .drill {
            text += " \(effort.label)"
        } else if let drill {
            text += " (\(SwimDrill.named(drill)?.inlineName ?? drill))"
        }
        if !gear.isEmpty { text += " with " + gear.map(\.label).joined(separator: " and ") }
        if reps > 1, restSeconds > 0 { text += ", \(restSeconds) s rest" }
        return text
    }
}

/// The five phases of the 26 week progression (SWIMMING.md section 7). A swimmer moves on
/// by passing the exit test, so the phase is stored; `guide(week:)` is the calendar default.
public enum SwimPhase: Int, Codable, Sendable, CaseIterable {
    case settle = 1, aerobicBase, threshold, distanceAndSpeed, consolidate

    public var label: String {
        switch self {
        case .settle: "Settle"
        case .aerobicBase: "Aerobic base"
        case .threshold: "Threshold"
        case .distanceAndSpeed: "Distance and speed"
        case .consolidate: "Consolidate"
        }
    }

    /// The phase the calendar suggests for a 1-based week of the progression.
    public static func guide(week: Int) -> SwimPhase {
        switch week {
        case ...4: .settle
        case 5...10: .aerobicBase
        case 11...16: .threshold
        case 17...22: .distanceAndSpeed
        default: .consolidate
        }
    }
}

public enum SwimTemplates {
    /// About 12 minutes, 400 m: the swim version of the minimum workout. Always counts.
    public static let shortSwim: [SwimSet] = [
        SwimSet(role: .warmup, stroke: .free, distanceM: 100, effort: .easy),
        SwimSet(role: .drill, stroke: .drill, reps: 4, distanceM: 25, restSeconds: 15, drill: "catch-up"),
        SwimSet(role: .main, stroke: .free, reps: 4, distanceM: 25, restSeconds: 15, effort: .steady),
        SwimSet(role: .cooldown, stroke: .free, distanceM: 100, effort: .easy),
    ]
}
