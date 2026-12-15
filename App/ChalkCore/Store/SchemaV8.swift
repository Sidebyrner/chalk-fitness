import Foundation
import SwiftData
import ChalkKit

// SwiftData schema, version 8: swim drills (Phase 11, docs/DECISIONS.md). A logged swim set
// records the drill it was and how it felt, so drill history doesn't depend on a planned
// block that may since have changed. Lightweight from 7: two new optional fields.

enum ChalkSchemaV8: VersionedSchema {
    static let versionIdentifier = Schema.Version(8, 0, 0)

    static var models: [any PersistentModel.Type] {
        [ChalkSchemaV1.AppSettings.self, ChalkSchemaV5.Exercise.self,
         ChalkSchemaV5.Plan.self, ChalkSchemaV5.PlanWeek.self, ChalkSchemaV1.PlannedSession.self,
         ChalkSchemaV7.PlannedBlock.self, ChalkSchemaV1.PlannedExercise.self,
         ChalkSchemaV1.PrehabTrack.self, ChalkSchemaV1.PrehabStage.self,
         ChalkSchemaV1.ScheduledSession.self, ChalkSchemaV1.AdaptationEvent.self,
         ChalkSchemaV1.WorkoutLog.self, ChalkSchemaV1.SetLog.self, ChalkSchemaV6.ClimbLog.self, ChalkSchemaV1.HangLog.self,
         ChalkSchemaV1.ShoulderCheckIn.self, ChalkSchemaV1.RecoverySnapshot.self,
         ChalkSchemaV3.Activity.self, ChalkSchemaV3.ActivitySource.self,
         ChalkSchemaV4.WorkoutLogItem.self, ChalkSchemaV5.ProgressionStep.self,
         SwimLog.self]
    }

    /// One swim set as it was done.
    @Model final class SwimLog {
        @Attribute(.unique) var id: UUID
        var workoutLogId: UUID
        /// The planned swim block it was swum for; nil for a swim logged from nothing.
        var plannedBlockId: UUID?
        var order: Int
        var strokeRaw: String
        var reps: Int
        /// Per repeat.
        var distanceM: Int
        /// The whole set's time, when known.
        var seconds: Int?
        var restSeconds: Int?
        var rpe: Double?
        var strokesPer25: Int?
        /// Swum without stopping: the longest-swim number counts these.
        var continuous: Bool
        var note: String
        /// Schema 8: the drill card id (`SwimDrill.id`) when this set was a drill.
        var drill: String?
        /// Schema 8: how the drill felt, 1 (it fell apart) to 5 (it clicked).
        var feel: Int?
        var loggedAt: Date
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), workoutLogId: UUID, plannedBlockId: UUID? = nil, order: Int, stroke: SwimStroke,
             reps: Int, distanceM: Int, continuous: Bool? = nil, loggedAt: Date) {
            self.id = id
            self.workoutLogId = workoutLogId
            self.plannedBlockId = plannedBlockId
            self.order = order
            self.strokeRaw = stroke.rawValue
            self.reps = max(1, reps)
            self.distanceM = max(0, distanceM)
            self.continuous = continuous ?? (reps <= 1)
            self.note = ""
            self.loggedAt = loggedAt
            self.updatedAt = .now
        }

        var stroke: SwimStroke { SwimStroke(rawValue: strokeRaw) ?? .free }
        var metres: Int { reps * distanceM }
    }
}
