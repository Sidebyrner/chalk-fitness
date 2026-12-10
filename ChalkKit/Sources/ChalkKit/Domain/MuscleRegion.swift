import Foundation

/// A part of the figure that can light up to show what a move works. Coarser than
/// anatomy: one patch of the drawn body each.
public enum MuscleRegion: String, Sendable, CaseIterable {
    case chest, abs, upperBack, lowerBack, glutes
    case quads, hamstrings, calves
    case shoulders, biceps, triceps, forearms

    /// Regions on the back of the body. The figure draws them on the side away from
    /// where it faces.
    public var isBack: Bool {
        switch self {
        case .upperBack, .lowerBack, .glutes, .hamstrings, .calves, .triceps: true
        default: false
        }
    }

    /// The regions for an exercise's muscle names ("quads", "upper back"). Names the
    /// figure has no patch for (adductors, thoracic spine) are left out. With no named
    /// muscle it can show, it falls back to what the pattern usually works.
    public static func regions(muscles: [String], pattern: MovementPattern) -> Set<MuscleRegion> {
        let named = Set(muscles.compactMap { region(named: $0) })
        return named.isEmpty ? defaults(for: pattern) : named
    }

    static func region(named name: String) -> MuscleRegion? {
        switch name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) {
        case "chest", "pecs", "pectorals": .chest
        case "abs", "core", "obliques", "abdominals": .abs
        case "lats", "upper back", "traps", "lower traps", "rhomboids", "rear delts": .upperBack
        case "back", "lower back", "erectors", "spinal erectors": .lowerBack
        case "glutes", "hips": .glutes
        case "quads", "quadriceps", "hip flexors": .quads
        case "hamstrings": .hamstrings
        case "calves", "ankles": .calves
        case "shoulders", "delts", "front delts", "side delts", "rotator cuff": .shoulders
        case "biceps": .biceps
        case "triceps": .triceps
        case "forearms", "grip", "fingers": .forearms
        default: nil
        }
    }

    /// What a pattern works when the exercise doesn't say.
    public static func defaults(for pattern: MovementPattern) -> Set<MuscleRegion> {
        switch pattern {
        case .squat, .lunge: [.quads, .glutes]
        case .hinge: [.hamstrings, .glutes]
        case .horizontalPush, .pushUp: [.chest, .triceps]
        case .verticalPush: [.shoulders, .triceps]
        case .horizontalPull: [.upperBack]
        case .verticalPull: [.upperBack, .biceps]
        case .hang, .campus, .carry: [.forearms]
        case .curl: [.biceps]
        case .tricepsExtension: [.triceps]
        case .lateralRaise, .externalRotation: [.shoulders]
        case .pullApart: [.upperBack]
        case .trunkFlexion, .antiRotation, .plank: [.abs]
        case .stretch: []
        }
    }
}

extension MoveAnimation {
    /// How far the rep is toward its last keyframe, 0 at the start and 1 through the
    /// hold there, eased the same way as the pose. The figure's muscle glow follows it.
    public func effort(at t: Double) -> Double {
        var u = (t - floor(t)) * tempo.total
        func eased(_ f: Double) -> Double {
            let e = min(max(f, 0), 1)
            return e * e * (3 - 2 * e)
        }
        if u < tempo.out { return eased(u / tempo.out) }
        u -= tempo.out
        if u < tempo.holdEnd { return 1 }
        u -= tempo.holdEnd
        if u < tempo.back { return 1 - eased(u / tempo.back) }
        return 0
    }
}
