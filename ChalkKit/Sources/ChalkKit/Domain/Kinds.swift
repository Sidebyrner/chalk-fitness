import Foundation

// The vocabulary shared by the app, the engine and (later) the server.
// Raw values are what get stored and synced, so never rename a case's raw value.

public enum SessionKind: String, Codable, Sendable, CaseIterable {
    case lift, climb, prehab, minimum
    /// A day you only swim (docs/SWIMMING.md). A swim after a lift is a `swim` block in
    /// the lifting session, not a session of its own.
    case swim

    public var label: String {
        switch self {
        case .lift: "Lift"
        case .climb: "Climb"
        case .prehab: "Prehab"
        case .minimum: "Minimum"
        case .swim: "Swim"
        }
    }
}

public enum Intensity: String, Codable, Sendable, CaseIterable {
    case hard, moderate, easy
}

public enum BlockType: String, Codable, Sendable, CaseIterable {
    case warmup, mainLift, accessory, shoulderAccessory
    case limitBoulder, volume, routes, hangboard, board, campus
    /// A structured climbing circuit: 4x4s, on-the-minute, ARC, intervals (Circuit).
    case circuit
    /// Climb what you like and log it as you go.
    case openClimb
    /// One swim set (`SwimSet`): role, stroke, repeats × distance, rest, effort, gear.
    case swim
    case cooldown

    /// Logged climb by climb rather than set by set.
    public var isClimbing: Bool {
        switch self {
        case .limitBoulder, .volume, .routes, .board, .circuit, .openClimb: true
        default: false
        }
    }

    public var label: String {
        switch self {
        case .warmup: "Warm-up"
        case .mainLift: "Main lift"
        case .accessory: "Accessory"
        case .shoulderAccessory: "Shoulder accessory"
        case .limitBoulder: "Limit boulders"
        case .volume: "Volume"
        case .routes: "Routes"
        case .hangboard: "Hangboard"
        case .board: "Spray wall"
        case .campus: "Campus"
        case .circuit: "Circuit"
        case .openClimb: "Open climbing"
        case .swim: "Swim"
        case .cooldown: "Cool-down"
        }
    }
}

public enum ExerciseCategory: String, Codable, Sendable, CaseIterable {
    case lift, climbStrength, prehab, mobility
}

public enum ShoulderRisk: String, Codable, Sendable, CaseIterable {
    case none, caution, avoid
}

/// Whether an exercise's sets are counted in reps or held for seconds.
public enum Measure: String, Codable, Sendable {
    case reps, seconds
}

public enum SessionStatus: String, Codable, Sendable, CaseIterable {
    case planned, inProgress, done, partial, minimum, skipped, missed, dropped

    /// Counts as showing up for consistency.
    public var counts: Bool {
        switch self {
        case .done, .partial, .minimum: true
        default: false
        }
    }
}

public enum SessionOrigin: String, Codable, Sendable {
    case plan, claude, user, engine
}

public enum EntryMode: String, Codable, Sendable {
    case live, quick
}

public enum ClimbDiscipline: String, Codable, Sendable, CaseIterable {
    case boulder, topRope, lead, sprayWall

    public var label: String {
        switch self {
        case .boulder: "Boulder"
        case .topRope: "Top rope"
        case .lead: "Lead"
        case .sprayWall: "Spray wall"
        }
    }

    public var gradeSystem: GradeSystem {
        switch self {
        case .boulder, .sprayWall: .vScale
        case .topRope, .lead: .yds
        }
    }
}

public enum SendStyle: String, Codable, Sendable {
    case flash, onsight, redpoint, none

    public var label: String {
        switch self {
        case .flash: "Flash"
        case .onsight: "Onsight"
        case .redpoint: "Sent"
        case .none: "Not sent"
        }
    }

    /// Style for a climb from what the logger knows: sent or not, and on which go.
    public static func from(sent: Bool, attempts: Int) -> SendStyle {
        guard sent else { return .none }
        return attempts <= 1 ? .flash : .redpoint
    }
}

public enum Grip: String, Codable, Sendable, CaseIterable {
    case halfCrimp, openHand, threeFingerDrag, fullCrimp, sloper, jug

    public var label: String {
        switch self {
        case .halfCrimp: "half crimp"
        case .openHand: "open hand"
        case .threeFingerDrag: "three-finger drag"
        case .fullCrimp: "full crimp"
        case .sloper: "sloper"
        case .jug: "jug"
        }
    }
}

public enum ProgressionType: String, Codable, Sendable {
    /// Reps chase the top of the range, then the load goes up (P1).
    case doubleProgression
    /// Reps hold at the target and the load goes up; beating the reps means a bigger step (P5).
    case overload
    case linear, rpeAutoregulated, hangLoadStep, prehabStage, none
}
