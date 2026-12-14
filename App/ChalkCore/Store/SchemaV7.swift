import Foundation
import SwiftData
import ChalkKit

// SwiftData schema, version 7: swimming (docs/SWIMMING.md). Planned blocks gain the swim
// set fields; swims are logged as SwimLogs. Lightweight from 6: new optional fields and
// one new model.

enum ChalkSchemaV7: VersionedSchema {
    static let versionIdentifier = Schema.Version(7, 0, 0)

    static var models: [any PersistentModel.Type] {
        [ChalkSchemaV1.AppSettings.self, ChalkSchemaV5.Exercise.self,
         ChalkSchemaV5.Plan.self, ChalkSchemaV5.PlanWeek.self, ChalkSchemaV1.PlannedSession.self,
         PlannedBlock.self, ChalkSchemaV1.PlannedExercise.self,
         ChalkSchemaV1.PrehabTrack.self, ChalkSchemaV1.PrehabStage.self,
         ChalkSchemaV1.ScheduledSession.self, ChalkSchemaV1.AdaptationEvent.self,
         ChalkSchemaV1.WorkoutLog.self, ChalkSchemaV1.SetLog.self, ChalkSchemaV6.ClimbLog.self, ChalkSchemaV1.HangLog.self,
         ChalkSchemaV1.ShoulderCheckIn.self, ChalkSchemaV1.RecoverySnapshot.self,
         ChalkSchemaV3.Activity.self, ChalkSchemaV3.ActivitySource.self,
         ChalkSchemaV4.WorkoutLogItem.self, ChalkSchemaV5.ProgressionStep.self,
         SwimLog.self]
    }

    @Model final class PlannedBlock {
        @Attribute(.unique) var id: UUID
        var sessionId: UUID
        var order: Int
        var typeRaw: String
        var notes: String
        // Climbing blocks
        var targetGrade: String?
        var targetMinutes: Int?
        // Hangboard blocks
        var edgeMm: Int?
        var gripRaw: String?
        var loadLb: Double?
        var hangSeconds: Int?
        var restSeconds: Int?
        var reps: Int?
        var sets: Int?
        var setRestSeconds: Int?
        /// Circuit blocks: rounds, on the minute or timed (CircuitStyle). Nil elsewhere.
        var circuitRaw: String?
        // Swim blocks (schema 7): one swim set. Repeats in `reps`, rest after each in
        // `restSeconds`, an optional send-off in `hangSeconds`.
        var swimRoleRaw: String?
        var swimStrokeRaw: String?
        var swimDistanceM: Int?
        var swimEffortRaw: String?
        var swimGearRaw: [String]?
        var swimDrill: String?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), sessionId: UUID, order: Int, type: BlockType, notes: String = "") {
            self.id = id
            self.sessionId = sessionId
            self.order = order
            self.typeRaw = type.rawValue
            self.notes = notes
            self.updatedAt = .now
        }

        var type: BlockType { BlockType(rawValue: typeRaw) ?? .accessory }
        var grip: Grip { gripRaw.flatMap(Grip.init(rawValue:)) ?? .halfCrimp }
        var circuitStyle: CircuitStyle { circuitRaw.flatMap(CircuitStyle.init(rawValue:)) ?? .rounds }
        /// The circuit's numbers, from the shared block fields (ADAPTATION.md section 13).
        var circuit: Circuit {
            Circuit(style: circuitStyle, rounds: sets ?? 4, perRound: reps ?? 4, workSeconds: hangSeconds ?? 60,
                    restSeconds: restSeconds ?? 0, roundRestSeconds: setRestSeconds ?? 240)
        }

        /// The swim set this block holds; nil unless it is a swim block.
        var swimSet: SwimSet? {
            get {
                guard type == .swim else { return nil }
                return SwimSet(role: swimRoleRaw.flatMap(SwimRole.init(rawValue:)) ?? .main,
                               stroke: swimStrokeRaw.flatMap(SwimStroke.init(rawValue:)) ?? .free,
                               reps: reps ?? 1, distanceM: swimDistanceM ?? 0, restSeconds: restSeconds ?? 0,
                               effort: swimEffortRaw.flatMap(SwimEffort.init(rawValue:)) ?? .easy,
                               gear: (swimGearRaw ?? []).compactMap(SwimGear.init(rawValue:)), drill: swimDrill)
            }
            set {
                guard let set = newValue else { return }
                swimRoleRaw = set.role.rawValue
                swimStrokeRaw = set.stroke.rawValue
                reps = set.reps
                swimDistanceM = set.distanceM
                restSeconds = set.restSeconds
                swimEffortRaw = set.effort.rawValue
                swimGearRaw = set.gear.map(\.rawValue)
                swimDrill = set.drill
            }
        }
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
