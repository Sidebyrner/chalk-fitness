import Foundation
import SwiftData
import ChalkKit

// SwiftData schema, version 5 (Phase 8): training blocks on plans and weeks, harder and
// easier versions on exercises, and suggested steps between them. Lightweight from
// version 4; every new field is optional.

enum ChalkSchemaV5: VersionedSchema {
    static let versionIdentifier = Schema.Version(5, 0, 0)

    static var models: [any PersistentModel.Type] {
        [ChalkSchemaV1.AppSettings.self, Exercise.self,
         Plan.self, PlanWeek.self, ChalkSchemaV1.PlannedSession.self,
         ChalkSchemaV1.PlannedBlock.self, ChalkSchemaV1.PlannedExercise.self,
         ChalkSchemaV1.PrehabTrack.self, ChalkSchemaV1.PrehabStage.self,
         ChalkSchemaV1.ScheduledSession.self, ChalkSchemaV1.AdaptationEvent.self,
         ChalkSchemaV1.WorkoutLog.self, ChalkSchemaV1.SetLog.self, ChalkSchemaV1.ClimbLog.self, ChalkSchemaV1.HangLog.self,
         ChalkSchemaV1.ShoulderCheckIn.self, ChalkSchemaV1.RecoverySnapshot.self,
         ChalkSchemaV3.Activity.self, ChalkSchemaV3.ActivitySource.self,
         ChalkSchemaV4.WorkoutLogItem.self, ProgressionStep.self]
    }

    @Model final class Plan {
        @Attribute(.unique) var id: UUID
        var name: String
        var goal: String
        var startDate: Date
        var isActive: Bool
        var authorRaw: String
        var notes: String
        /// The block's phases, one per week, repeating ("build", "intensify", "deload",
        /// "maintain"). Nil means the default: build, build, intensify, deload.
        var phasesRaw: [String]?
        /// The Monday the pattern counts from. Nil means the plan's start.
        var blockStart: Date?
        /// What this block is for, in a line: "Preseason: legs and mobility."
        var focusNote: String?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), name: String, goal: String, startDate: Date, isActive: Bool = true, author: String = "seed", notes: String = "") {
            self.id = id
            self.name = name
            self.goal = goal
            self.startDate = startDate
            self.isActive = isActive
            self.authorRaw = author
            self.notes = notes
            self.updatedAt = .now
        }

        var phases: [Phase] {
            let parsed = (phasesRaw ?? []).compactMap(Phase.init(rawValue:))
            return parsed.isEmpty ? Periodization.defaultPattern : parsed
        }
    }

    @Model final class PlanWeek {
        @Attribute(.unique) var id: UUID
        var planId: UUID
        var index: Int
        var focus: String
        var isDeload: Bool
        /// Overrides the plan's pattern for this template week (multi-week plans).
        var phaseRaw: String?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), planId: UUID, index: Int, focus: String = "", isDeload: Bool = false) {
            self.id = id
            self.planId = planId
            self.index = index
            self.focus = focus
            self.isDeload = isDeload
            self.updatedAt = .now
        }
    }

    @Model final class Exercise {
        @Attribute(.unique) var id: UUID
        var name: String
        var categoryRaw: String
        var equipment: String
        var muscleGroups: [String]
        var shoulderRiskRaw: String
        /// Ordered: the first is the one suggested.
        var substitutionIds: [UUID]
        var cautionNote: String
        var measureRaw: String
        var defaultIncrement: Double
        var cue: String
        /// Movement pattern, which picks the animated figure. Nil means infer from the name.
        var patternRaw: String?
        /// The next rung up and down (G1, G2): weighted pull-up above pull-up, and so on.
        var harderId: UUID?
        var easierId: UUID?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), name: String, category: ExerciseCategory, equipment: String = "",
             muscleGroups: [String] = [], shoulderRisk: ShoulderRisk = .none, substitutionIds: [UUID] = [],
             cautionNote: String = "", measure: Measure = .reps, defaultIncrement: Double = 5, cue: String = "") {
            self.id = id
            self.name = name
            self.categoryRaw = category.rawValue
            self.equipment = equipment
            self.muscleGroups = muscleGroups
            self.shoulderRiskRaw = shoulderRisk.rawValue
            self.substitutionIds = substitutionIds
            self.cautionNote = cautionNote
            self.measureRaw = measure.rawValue
            self.defaultIncrement = defaultIncrement
            self.cue = cue
            self.updatedAt = .now
        }

        var category: ExerciseCategory { ExerciseCategory(rawValue: categoryRaw) ?? .lift }
        var shoulderRisk: ShoulderRisk { ShoulderRisk(rawValue: shoulderRiskRaw) ?? .none }
        var measure: Measure { Measure(rawValue: measureRaw) ?? .reps }
        /// The stored pattern, or the best guess from the name and muscles.
        var pattern: MovementPattern {
            patternRaw.flatMap(MovementPattern.init(rawValue:))
                ?? MovementPattern.infer(name: name, muscles: muscleGroups, category: category)
        }
    }

    /// A suggested change of move (G1 step up, G2 stalled), and what you did with it.
    /// Accepting swaps the move in the plan's sessions; the ids changed are kept for undo.
    @Model final class ProgressionStep {
        @Attribute(.unique) var id: UUID
        var exerciseId: UUID
        var toExerciseId: UUID
        /// "up", "sideways" or "down".
        var kindRaw: String
        var reason: String
        /// "suggested", "accepted", "dismissed" or "undone".
        var statusRaw: String
        var changedPlannedExerciseIds: [UUID]
        var createdAt: Date
        var decidedAt: Date?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), exerciseId: UUID, toExerciseId: UUID, kind: Kind, reason: String, createdAt: Date) {
            self.id = id
            self.exerciseId = exerciseId
            self.toExerciseId = toExerciseId
            self.kindRaw = kind.rawValue
            self.reason = reason
            self.statusRaw = Status.suggested.rawValue
            self.changedPlannedExerciseIds = []
            self.createdAt = createdAt
            self.updatedAt = createdAt
        }

        enum Kind: String { case up, sideways, down }
        enum Status: String { case suggested, accepted, dismissed, undone }
        var kind: Kind { Kind(rawValue: kindRaw) ?? .up }
        var status: Status {
            get { Status(rawValue: statusRaw) ?? .suggested }
            set { statusRaw = newValue.rawValue }
        }
    }
}
