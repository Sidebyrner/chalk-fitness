import Foundation

/// What a move gets when you add it without saying how much: sets, reps (or seconds),
/// effort, rest and how it progresses, plus the part of the session it belongs in.
/// Your last prescription for the same move wins over these (the app checks first).
public struct DefaultPrescription: Sendable, Equatable {
    /// Which block of a session the move goes in.
    public enum Role: String, Sendable {
        case main, accessory, shoulder, mobility
    }

    public var sets: Int
    /// Reps, or seconds for timed moves.
    public var repMin: Int
    public var repMax: Int
    public var rpeTarget: Double?
    public var restSeconds: Int
    public var progression: ProgressionType
    public var role: Role

    public init(sets: Int, repMin: Int, repMax: Int, rpeTarget: Double?, restSeconds: Int, progression: ProgressionType, role: Role) {
        self.sets = sets
        self.repMin = repMin
        self.repMax = repMax
        self.rpeTarget = rpeTarget
        self.restSeconds = restSeconds
        self.progression = progression
        self.role = role
    }

    /// Loaded lifts progress by P5 (reps hold, weight climbs); timed work, prehab and
    /// mobility keep their own rules. A move with no weight to add falls back to reps.
    public static func `for`(pattern: MovementPattern, category: ExerciseCategory, measure: Measure) -> DefaultPrescription {
        var d = base(pattern: pattern, category: category, measure: measure)
        if measure == .reps, category == .lift || category == .climbStrength, d.progression == .doubleProgression {
            d.progression = .overload
        }
        return d
    }

    static func base(pattern: MovementPattern, category: ExerciseCategory, measure: Measure) -> DefaultPrescription {
        if measure == .seconds {
            switch category {
            case .mobility:
                return .init(sets: 2, repMin: 30, repMax: 45, rpeTarget: nil, restSeconds: 30, progression: .none, role: .mobility)
            case .prehab:
                return .init(sets: 3, repMin: 20, repMax: 30, rpeTarget: nil, restSeconds: 45, progression: .doubleProgression, role: .shoulder)
            case .climbStrength, .lift:
                let role: Role = pattern == .carry ? .accessory : (pattern == .hang ? .main : .accessory)
                return .init(sets: 3, repMin: 20, repMax: 40, rpeTarget: nil, restSeconds: pattern == .carry ? 90 : 60,
                             progression: .doubleProgression, role: role)
            }
        }
        switch category {
        case .mobility:
            return .init(sets: 2, repMin: 8, repMax: 10, rpeTarget: nil, restSeconds: 30, progression: .none, role: .mobility)
        case .prehab:
            return .init(sets: 3, repMin: 12, repMax: 15, rpeTarget: nil, restSeconds: 60, progression: .doubleProgression, role: .shoulder)
        case .climbStrength:
            if pattern == .campus {
                return .init(sets: 3, repMin: 3, repMax: 5, rpeTarget: nil, restSeconds: 180, progression: .none, role: .main)
            }
            return .init(sets: 4, repMin: 3, repMax: 5, rpeTarget: 8, restSeconds: 180, progression: .doubleProgression, role: .main)
        case .lift:
            break
        }
        switch pattern {
        case .squat, .hinge, .horizontalPush, .verticalPush, .verticalPull:
            return .init(sets: 3, repMin: 5, repMax: 7, rpeTarget: 8, restSeconds: 150, progression: .doubleProgression, role: .main)
        case .horizontalPull, .lunge, .pushUp, .antiRotation, .trunkFlexion, .carry, .hang, .campus:
            return .init(sets: 3, repMin: 8, repMax: 12, rpeTarget: 8, restSeconds: 90, progression: .doubleProgression, role: .accessory)
        case .curl, .tricepsExtension, .lateralRaise:
            return .init(sets: 3, repMin: 10, repMax: 15, rpeTarget: nil, restSeconds: 60, progression: .doubleProgression, role: .accessory)
        case .externalRotation, .pullApart:
            return .init(sets: 3, repMin: 12, repMax: 15, rpeTarget: nil, restSeconds: 60, progression: .doubleProgression, role: .shoulder)
        case .plank:
            return .init(sets: 3, repMin: 20, repMax: 40, rpeTarget: nil, restSeconds: 60, progression: .doubleProgression, role: .accessory)
        case .stretch:
            return .init(sets: 2, repMin: 30, repMax: 45, rpeTarget: nil, restSeconds: 30, progression: .none, role: .mobility)
        }
    }
}
