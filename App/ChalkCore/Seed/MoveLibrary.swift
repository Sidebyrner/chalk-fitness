import Foundation
import SwiftData
import ChalkKit

/// Phase 7 additions to the exercise library. Added on every launch where they are
/// missing, by name, so a new install, an existing phone and the Mac all end up with the
/// same moves. Each has a stable id (`exercise|<name>`), so two devices adding the same
/// move before they sync make one record, not two.
@MainActor
enum MoveLibrary {
    struct Move {
        let name: String
        let category: ExerciseCategory
        let pattern: MovementPattern
        var equipment = ""
        var muscles: [String] = []
        var measure: Measure = .reps
        var increment: Double = 5
        var risk: ShoulderRisk = .none
        var note = ""
        var substitutes: [String] = []
        var cue = ""
    }

    static let moves: [Move] = [
        // Legs and hinge
        Move(name: "Deadlift", category: .lift, pattern: .hinge, equipment: "Barbell", muscles: ["hamstrings", "glutes", "back"], increment: 10),
        Move(name: "Trap-bar deadlift", category: .lift, pattern: .hinge, equipment: "Trap bar", muscles: ["quads", "glutes", "hamstrings"], increment: 10),
        Move(name: "Hip thrust", category: .lift, pattern: .hinge, equipment: "Barbell, bench", muscles: ["glutes"], increment: 10),
        Move(name: "Kettlebell swing", category: .lift, pattern: .hinge, equipment: "Kettlebell", muscles: ["glutes", "hamstrings"], increment: 4),
        Move(name: "Goblet squat", category: .lift, pattern: .squat, equipment: "Kettlebell or dumbbell", muscles: ["quads", "glutes"]),
        Move(name: "Front squat", category: .lift, pattern: .squat, equipment: "Barbell", muscles: ["quads", "glutes"]),
        Move(name: "Leg press", category: .lift, pattern: .squat, equipment: "Machine", muscles: ["quads", "glutes"], increment: 10),
        Move(name: "Walking lunge", category: .lift, pattern: .lunge, equipment: "Dumbbells", muscles: ["quads", "glutes"], increment: 2.5),
        Move(name: "Reverse lunge", category: .lift, pattern: .lunge, equipment: "Dumbbells", muscles: ["quads", "glutes"], increment: 2.5),
        Move(name: "Step-up", category: .lift, pattern: .lunge, equipment: "Box, dumbbells", muscles: ["quads", "glutes"], increment: 2.5),

        // Push
        Move(name: "Bench press", category: .lift, pattern: .horizontalPush, equipment: "Barbell, bench", muscles: ["chest", "triceps"],
             risk: .caution, note: "A deep bench press loads the AC joint at the bottom. Try a floor press or neutral-grip dumbbells.",
             substitutes: ["Floor press", "Neutral-grip dumbbell press"]),
        Move(name: "Floor press", category: .lift, pattern: .horizontalPush, equipment: "Dumbbells or barbell", muscles: ["chest", "triceps"],
             cue: "Elbows stop on the floor, which keeps the shoulder out of the deep range."),
        Move(name: "Neutral-grip dumbbell press", category: .lift, pattern: .horizontalPush, equipment: "Bench, dumbbells", muscles: ["chest", "triceps"], increment: 2.5),
        Move(name: "Overhead triceps extension", category: .lift, pattern: .tricepsExtension, equipment: "Cable or dumbbell", muscles: ["triceps"], increment: 2.5),
        Move(name: "Skull crusher", category: .lift, pattern: .tricepsExtension, equipment: "EZ bar, bench", muscles: ["triceps"], increment: 2.5),

        // Pull
        Move(name: "Pull-up", category: .lift, pattern: .verticalPull, equipment: "Pull-up bar", muscles: ["lats", "biceps"], increment: 0),
        Move(name: "Chin-up", category: .lift, pattern: .verticalPull, equipment: "Pull-up bar", muscles: ["lats", "biceps"], increment: 0),
        Move(name: "Seated cable row", category: .lift, pattern: .horizontalPull, equipment: "Cable", muscles: ["upper back", "lats"]),
        Move(name: "One-arm dumbbell row", category: .lift, pattern: .horizontalPull, equipment: "Bench, dumbbell", muscles: ["upper back", "lats"], increment: 2.5),
        Move(name: "Inverted row", category: .lift, pattern: .horizontalPull, equipment: "Bar or rings", muscles: ["upper back"], increment: 0),
        Move(name: "Barbell curl", category: .lift, pattern: .curl, equipment: "Barbell", muscles: ["biceps"], increment: 5),
        Move(name: "Rear-delt fly", category: .lift, pattern: .pullApart, equipment: "Dumbbells", muscles: ["rear delts"], increment: 2.5),

        // Core and carries
        Move(name: "Plank", category: .lift, pattern: .plank, muscles: ["abs"], measure: .seconds, increment: 0),
        Move(name: "Side plank", category: .lift, pattern: .plank, muscles: ["obliques"], measure: .seconds, increment: 0),
        Move(name: "Hollow body hold", category: .lift, pattern: .plank, muscles: ["abs"], measure: .seconds, increment: 0),
        Move(name: "Ab wheel rollout", category: .lift, pattern: .plank, equipment: "Ab wheel", muscles: ["abs"], increment: 0),
        Move(name: "Dead bug", category: .lift, pattern: .antiRotation, muscles: ["abs"], increment: 0),
        Move(name: "Cable woodchop", category: .lift, pattern: .antiRotation, equipment: "Cable", muscles: ["obliques"], increment: 2.5),
        Move(name: "Farmer carry", category: .lift, pattern: .carry, equipment: "Dumbbells or kettlebells", muscles: ["grip", "traps"], measure: .seconds),
        Move(name: "Suitcase carry", category: .lift, pattern: .carry, equipment: "Dumbbell or kettlebell", muscles: ["obliques", "grip"], measure: .seconds),

        // Climbing strength
        Move(name: "Max hang", category: .climbStrength, pattern: .hang, equipment: "Hangboard", muscles: ["fingers"], measure: .seconds,
             cue: "For a single hang outside a hangboard block. A full hangboard protocol goes in a hangboard block."),
        Move(name: "Lock-off", category: .climbStrength, pattern: .verticalPull, equipment: "Pull-up bar", muscles: ["lats", "biceps"], measure: .seconds, increment: 0),
        Move(name: "Wrist curl", category: .lift, pattern: .curl, equipment: "Dumbbell", muscles: ["forearms"], increment: 2.5),
        Move(name: "Reverse wrist curl", category: .lift, pattern: .curl, equipment: "Dumbbell", muscles: ["forearms"], increment: 2.5),

        // Shoulder prehab
        Move(name: "Band external rotation", category: .prehab, pattern: .externalRotation, equipment: "Band", muscles: ["rotator cuff"], increment: 0),
        Move(name: "Y-T-W raise", category: .prehab, pattern: .lateralRaise, equipment: "Bench, light plates", muscles: ["lower traps", "rear delts"], increment: 0),
        Move(name: "Wall slide", category: .prehab, pattern: .verticalPush, muscles: ["serratus", "lower traps"], increment: 0),

        // Mobility
        Move(name: "Couch stretch", category: .mobility, pattern: .stretch, muscles: ["quads", "hip flexors"], measure: .seconds, increment: 0),
        Move(name: "Pigeon stretch", category: .mobility, pattern: .stretch, muscles: ["glutes", "hip flexors"], measure: .seconds, increment: 0),
        Move(name: "Cat-cow", category: .mobility, pattern: .stretch, muscles: ["back", "upper back"], increment: 0),
        Move(name: "Shoulder pass-through", category: .mobility, pattern: .pullApart, equipment: "Band or dowel", increment: 0),

        // Snowboard season. Same names and fields as NEW_MOVES in server/scripts/routines.py,
        // which writes them to the server first; the shared id keeps them one record.
        Move(name: "Ankle dorsiflexion rock", category: .mobility, pattern: .stretch, muscles: ["calves", "ankles"], increment: 0,
             cue: "Knee travels over the toes, heel stays down. Snowboard stance lives here."),
        Move(name: "90/90 hip switch", category: .mobility, pattern: .stretch, muscles: ["hips"], increment: 0,
             cue: "Sit tall and rotate both knees side to side without using your hands."),
        Move(name: "World's greatest stretch", category: .mobility, pattern: .stretch, muscles: ["hips", "thoracic spine"], increment: 0,
             cue: "Lunge, elbow to instep, then rotate and reach the same arm to the ceiling."),
        Move(name: "Lateral lunge", category: .lift, pattern: .lunge, equipment: "Dumbbell or kettlebell",
             muscles: ["adductors", "glutes", "quads"], increment: 2.5),
        Move(name: "Cossack squat", category: .lift, pattern: .lunge, equipment: "Bodyweight or kettlebell", muscles: ["adductors", "quads"],
             increment: 2.5, cue: "Shift side to side as deep as the hips allow, heel of the working leg down."),
        Move(name: "Wall sit", category: .lift, pattern: .squat, equipment: "Wall", muscles: ["quads"], measure: .seconds, increment: 0,
             cue: "Thighs near parallel. Builds the quad endurance a long run asks for."),
        Move(name: "Box jump", category: .lift, pattern: .squat, equipment: "Box", muscles: ["quads", "glutes"], increment: 0,
             cue: "Jump up, land soft and quiet, step down. Stop the set when the landings get loud."),
        Move(name: "Single-leg Romanian deadlift", category: .lift, pattern: .hinge, equipment: "Dumbbell or kettlebell",
             muscles: ["hamstrings", "glutes"], increment: 2.5),

        // Phase 8: the rungs above bodyweight moves.
        Move(name: "Weighted push-up", category: .lift, pattern: .pushUp, equipment: "Plate or vest", muscles: ["chest", "triceps"],
             increment: 5, cue: "A plate on the upper back, or a vest. Same straight line as a push-up."),
        Move(name: "Hanging leg raise", category: .lift, pattern: .trunkFlexion, equipment: "Pull-up bar", muscles: ["abs", "hip flexors"],
             increment: 0, cue: "Legs straight, lift to the bar's height without swinging."),
    ]

    /// Easier move, then the harder one it steps up to (rules G1, G2). Names, so moves
    /// from the first seed, the library and Claude can all be linked.
    static let ladders: [(String, String)] = [
        ("Push-up", "Weighted push-up"),
        ("Close-grip push-up", "Weighted push-up"),
        ("Pull-up", "Weighted pull-up"),
        ("Chin-up", "Weighted pull-up"),
        ("Inverted row", "One-arm dumbbell row"),
        ("Goblet squat", "Safety-bar squat"),
        ("Reverse lunge", "Bulgarian split squat"),
        ("Plank", "Ab wheel rollout"),
        ("Hanging knee raise", "Hanging leg raise"),
    ]

    static func id(for name: String) -> UUID { StableId.named("exercise|\(name.lowercased())") }

    /// Adds whatever is missing. Cheap enough to run on every launch.
    static func topUp(_ context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        var byName = Dictionary(existing.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        let ids = Set(existing.map(\.id))
        var added: [Exercise] = []
        for move in moves where byName[move.name.lowercased()] == nil && !ids.contains(id(for: move.name)) {
            let exercise = Exercise(id: id(for: move.name), name: move.name, category: move.category, equipment: move.equipment,
                                    muscleGroups: move.muscles, shoulderRisk: move.risk, cautionNote: move.note,
                                    measure: move.measure, defaultIncrement: move.increment, cue: move.cue)
            exercise.patternRaw = move.pattern.rawValue
            context.insert(exercise)
            byName[move.name.lowercased()] = exercise
            added.append(exercise)
        }
        // Substitutes are wired once every move exists.
        for exercise in added {
            guard let move = moves.first(where: { $0.name == exercise.name }), !move.substitutes.isEmpty else { continue }
            exercise.substitutionIds = move.substitutes.compactMap { byName[$0.lowercased()]?.id }
        }
        var changed = !added.isEmpty
        // Every move carries its pattern, so the server can group strength by movement.
        for exercise in byName.values where exercise.patternRaw == nil {
            exercise.patternRaw = exercise.pattern.rawValue
            exercise.updatedAt = .now
            changed = true
        }
        // Muscles: only filled where empty, so a list Claude or you wrote stays. Lets moves
        // added before they had muscles pick them up, and their figures glow.
        for move in moves where !move.muscles.isEmpty {
            guard let exercise = byName[move.name.lowercased()], exercise.muscleGroups.isEmpty else { continue }
            exercise.muscleGroups = move.muscles
            exercise.updatedAt = .now
            changed = true
        }
        // Rungs: only filled where empty, so a link Claude or you set stays.
        for (easier, harder) in ladders {
            guard let low = byName[easier.lowercased()], let high = byName[harder.lowercased()] else { continue }
            if low.harderId == nil { low.harderId = high.id; low.updatedAt = .now; changed = true }
            if high.easierId == nil { high.easierId = low.id; high.updatedAt = .now; changed = true }
        }
        if changed { try? context.save() }
    }
}
