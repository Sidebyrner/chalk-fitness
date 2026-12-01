import Foundation

/// The shape of a move, which picks its animated figure and its default prescription.
/// Stored on the exercise; when missing it is inferred from the name.
public enum MovementPattern: String, Codable, Sendable, CaseIterable {
    case squat, hinge, lunge
    case horizontalPush, pushUp, verticalPush
    case horizontalPull, verticalPull, hang, campus
    case carry, curl, tricepsExtension, lateralRaise
    case externalRotation, pullApart
    case trunkFlexion, antiRotation, plank, stretch

    public var label: String {
        switch self {
        case .squat: "Squat"
        case .hinge: "Hinge"
        case .lunge: "Lunge"
        case .horizontalPush: "Lying press"
        case .pushUp: "Push-up"
        case .verticalPush: "Overhead press"
        case .horizontalPull: "Row"
        case .verticalPull: "Pull-up or pulldown"
        case .hang: "Hang"
        case .campus: "Campus"
        case .carry: "Carry"
        case .curl: "Curl"
        case .tricepsExtension: "Triceps extension"
        case .lateralRaise: "Raise"
        case .externalRotation: "External rotation"
        case .pullApart: "Pull-apart"
        case .trunkFlexion: "Knee or leg raise"
        case .antiRotation: "Anti-rotation"
        case .plank: "Plank or hold"
        case .stretch: "Stretch"
        }
    }

    /// Where the move works, for the library's filter chips.
    public var area: BodyArea {
        switch self {
        case .squat, .hinge, .lunge: .legs
        case .horizontalPush, .pushUp, .verticalPush, .tricepsExtension: .push
        case .horizontalPull, .verticalPull, .curl: .pull
        case .hang, .campus: .climbing
        case .lateralRaise, .externalRotation, .pullApart: .shoulders
        case .trunkFlexion, .antiRotation, .plank, .carry: .core
        case .stretch: .mobility
        }
    }

    /// Big multi-joint moves that lead a session.
    public var isCompound: Bool {
        switch self {
        case .squat, .hinge, .horizontalPush, .verticalPush, .verticalPull: true
        default: false
        }
    }

    /// Best guess from a move's name, then its muscles and category. Specific phrases
    /// come first, so "hanging knee raise" is a knee raise, not a hang.
    public static func infer(name: String, muscles: [String] = [], category: ExerciseCategory = .lift) -> MovementPattern {
        let n = name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { n.contains($0) } }

        if has("external rotation") { return .externalRotation }
        // Mobility drills whose names mention a squat or a lunge position but are not loaded.
        if has("dorsiflexion", "ankle rock", "90/90", "hip switch", "greatest stretch") { return .stretch }
        if has("knee raise", "leg raise", "toes to bar", "crunch", "sit-up", "ab wheel") { return .trunkFlexion }
        if has("pallof", "anti-rotation", "woodchop", "chop") { return .antiRotation }
        if has("carry", "farmer", "suitcase") { return .carry }
        if has("campus") { return .campus }
        if has("push-up", "push up", "pushup") { return .pushUp }
        if has("scapular pull", "dead hang", "hangboard", "max hang", "repeater", "hang") { return .hang }
        if has("pull-apart", "pull apart", "face pull", "reverse fly", "rear delt") { return .pullApart }
        if has("split squat", "lunge", "step-up", "step up", "cossack") { return .lunge }
        if has("squat") { return .squat }
        if has("deadlift", "romanian", "rdl", "good morning", "hip thrust", "glute bridge", "swing", "hinge", "back extension") { return .hinge }
        if has("overhead", "shoulder press", "landmine", "military", "arnold", "push press") { return .verticalPush }
        if has("bench", "chest press", "floor press", "incline", "decline", "dip", "fly") { return .horizontalPush }
        if has("pull-up", "pullup", "chin-up", "chinup", "chin up", "pulldown", "pull-down") { return .verticalPull }
        if has("row") { return .horizontalPull }
        if has("press") { return .horizontalPush }
        if has("pushdown", "skull", "triceps", "tricep", "kickback") { return .tricepsExtension }
        if has("curl") { return .curl }
        if has("raise") { return .lateralRaise }
        if has("plank", "hollow", "l-sit", "hold") { return .plank }
        if has("stretch", "opener", "mobility", "cars", "openers") { return .stretch }

        switch category {
        case .mobility: return .stretch
        case .prehab: return .pullApart
        case .climbStrength: return .hang
        case .lift: break
        }
        let m = Set(muscles.map { $0.lowercased() })
        if !m.isDisjoint(with: ["quads"]) { return .squat }
        if !m.isDisjoint(with: ["hamstrings", "glutes"]) { return .hinge }
        if !m.isDisjoint(with: ["chest"]) { return .horizontalPush }
        if !m.isDisjoint(with: ["lats"]) { return .verticalPull }
        if !m.isDisjoint(with: ["upper back"]) { return .horizontalPull }
        if !m.isDisjoint(with: ["biceps"]) { return .curl }
        if !m.isDisjoint(with: ["triceps"]) { return .tricepsExtension }
        if !m.isDisjoint(with: ["shoulders", "rear delts"]) { return .lateralRaise }
        if !m.isDisjoint(with: ["abs", "obliques"]) { return .trunkFlexion }
        return .squat
    }
}

/// Filter chips in the moves library.
public enum BodyArea: String, Codable, Sendable, CaseIterable {
    case legs, push, pull, shoulders, core, climbing, mobility

    public var label: String {
        switch self {
        case .legs: "Legs"
        case .push: "Push"
        case .pull: "Pull"
        case .shoulders: "Shoulders"
        case .core: "Core"
        case .climbing: "Climbing"
        case .mobility: "Mobility"
        }
    }
}
