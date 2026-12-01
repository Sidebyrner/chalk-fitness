import Foundation
import SwiftData
import ChalkKit

// SwiftData schema, version 4 (Phase 7): version 3 with a movement pattern on exercises
// and per-workout changes (moves added, swapped or skipped during a workout). Lightweight
// from version 3; earlier versions stay as they shipped.

enum ChalkSchemaV4: VersionedSchema {
    static let versionIdentifier = Schema.Version(4, 0, 0)

    static var models: [any PersistentModel.Type] {
        [ChalkSchemaV1.AppSettings.self, Exercise.self,
         ChalkSchemaV1.Plan.self, ChalkSchemaV1.PlanWeek.self, ChalkSchemaV1.PlannedSession.self,
         ChalkSchemaV1.PlannedBlock.self, ChalkSchemaV1.PlannedExercise.self,
         ChalkSchemaV1.PrehabTrack.self, ChalkSchemaV1.PrehabStage.self,
         ChalkSchemaV1.ScheduledSession.self, ChalkSchemaV1.AdaptationEvent.self,
         ChalkSchemaV1.WorkoutLog.self, ChalkSchemaV1.SetLog.self, ChalkSchemaV1.ClimbLog.self, ChalkSchemaV1.HangLog.self,
         ChalkSchemaV1.ShoulderCheckIn.self, ChalkSchemaV1.RecoverySnapshot.self,
         ChalkSchemaV3.Activity.self, ChalkSchemaV3.ActivitySource.self,
         WorkoutLogItem.self]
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

    /// A change to one workout, never to the plan: a move added, a planned move swapped
    /// for another, or a planned move skipped. Live logging merges these with the plan's
    /// steps; a workout started from nothing is made only of these.
    @Model final class WorkoutLogItem {
        @Attribute(.unique) var id: UUID
        var workoutLogId: UUID
        /// "add", "swap" or "skip".
        var kindRaw: String
        var order: Int
        /// The move added or swapped in; nil for a skip.
        var exerciseId: UUID?
        /// The planned step a swap or skip applies to.
        var replacesStepId: UUID?
        var sets: Int
        var repMin: Int
        var repMax: Int
        var rpeTarget: Double?
        var restSeconds: Int
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), workoutLogId: UUID, kind: Kind, order: Int, exerciseId: UUID?, replacesStepId: UUID? = nil,
             sets: Int = 0, repMin: Int = 0, repMax: Int = 0, rpeTarget: Double? = nil, restSeconds: Int = 90) {
            self.id = id
            self.workoutLogId = workoutLogId
            self.kindRaw = kind.rawValue
            self.order = order
            self.exerciseId = exerciseId
            self.replacesStepId = replacesStepId
            self.sets = sets
            self.repMin = repMin
            self.repMax = repMax
            self.rpeTarget = rpeTarget
            self.restSeconds = restSeconds
            self.updatedAt = .now
        }

        enum Kind: String { case add, swap, skip }
        var kind: Kind { Kind(rawValue: kindRaw) ?? .add }
    }
}
