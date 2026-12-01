import Foundation
import SwiftData
import ChalkKit

// SwiftData schema, version 6: climbing circuits and open climbing. Planned blocks carry
// a circuit style; climbs record the block they were climbed in. Lightweight from 5.

enum ChalkSchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)

    static var models: [any PersistentModel.Type] {
        [ChalkSchemaV1.AppSettings.self, ChalkSchemaV5.Exercise.self,
         ChalkSchemaV5.Plan.self, ChalkSchemaV5.PlanWeek.self, ChalkSchemaV1.PlannedSession.self,
         PlannedBlock.self, ChalkSchemaV1.PlannedExercise.self,
         ChalkSchemaV1.PrehabTrack.self, ChalkSchemaV1.PrehabStage.self,
         ChalkSchemaV1.ScheduledSession.self, ChalkSchemaV1.AdaptationEvent.self,
         ChalkSchemaV1.WorkoutLog.self, ChalkSchemaV1.SetLog.self, ClimbLog.self, ChalkSchemaV1.HangLog.self,
         ChalkSchemaV1.ShoulderCheckIn.self, ChalkSchemaV1.RecoverySnapshot.self,
         ChalkSchemaV3.Activity.self, ChalkSchemaV3.ActivitySource.self,
         ChalkSchemaV4.WorkoutLogItem.self, ChalkSchemaV5.ProgressionStep.self]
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
    }

    @Model final class ClimbLog {
        @Attribute(.unique) var id: UUID
        var workoutLogId: UUID
        var order: Int
        var disciplineRaw: String
        var gradeSystemRaw: String
        var gradeLabel: String
        var gradeIndex: Int
        var attempts: Int
        var sent: Bool
        var sendStyleRaw: String
        var angle: Int?
        var name: String
        var loggedAt: Date
        /// The planned block it was climbed in, so a circuit knows its round. Nil before schema 6.
        var plannedBlockId: UUID?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), workoutLogId: UUID, order: Int, discipline: ClimbDiscipline, grade: String,
             attempts: Int, sent: Bool, name: String = "", angle: Int? = nil, loggedAt: Date) {
            self.id = id
            self.workoutLogId = workoutLogId
            self.order = order
            self.disciplineRaw = discipline.rawValue
            self.gradeSystemRaw = discipline.gradeSystem.rawValue
            self.gradeLabel = grade
            self.gradeIndex = Grades.index(of: grade, in: discipline.gradeSystem) ?? 0
            self.attempts = attempts
            self.sent = sent
            self.sendStyleRaw = SendStyle.from(sent: sent, attempts: attempts).rawValue
            self.angle = angle
            self.name = name
            self.loggedAt = loggedAt
            self.updatedAt = .now
        }

        var discipline: ClimbDiscipline { ClimbDiscipline(rawValue: disciplineRaw) ?? .boulder }
        var sendStyle: SendStyle { SendStyle(rawValue: sendStyleRaw) ?? .none }

        /// Keeps the derived fields in step after an edit.
        func update(discipline: ClimbDiscipline, grade: String, attempts: Int, sent: Bool) {
            disciplineRaw = discipline.rawValue
            gradeSystemRaw = discipline.gradeSystem.rawValue
            gradeLabel = grade
            gradeIndex = Grades.index(of: grade, in: discipline.gradeSystem) ?? 0
            self.attempts = attempts
            self.sent = sent
            sendStyleRaw = SendStyle.from(sent: sent, attempts: attempts).rawValue
            updatedAt = .now
        }
    }
}
