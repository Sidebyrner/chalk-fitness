import Foundation
import SwiftData
import ChalkKit

// SwiftData schema, version 1. See docs/DATA_MODEL.md.
//
// Conventions that keep Phase 1 data ready for Phase 3 sync:
// - every record has a client-made UUID `id`, `updatedAt`, `rev` (nil until the
//   server assigns one) and `deletedAt` (tombstone);
// - relationships are stored as ids, the same shape the server's SQLite uses;
// - enums are stored as their raw strings, with typed accessors.

enum ChalkSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [AppSettings.self, Exercise.self,
         Plan.self, PlanWeek.self, PlannedSession.self, PlannedBlock.self, PlannedExercise.self,
         PrehabTrack.self, PrehabStage.self,
         ScheduledSession.self, AdaptationEvent.self,
         WorkoutLog.self, SetLog.self, ClimbLog.self, HangLog.self, ShoulderCheckIn.self,
         RecoverySnapshot.self]
    }

    // MARK: Settings

    @Model final class AppSettings {
        @Attribute(.unique) var id: UUID = UUID()
        var weeklySessionTarget: Int = 5
        var recoveryGreenMin: Int = 67
        var recoveryRedMax: Int = 33
        var shortSleepHours: Double = 5
        var reminderLeadMinutes: Int = 30
        var shoulderModeRaw: String = "advisory"
        var shoulderAutoUntil: Date?
        var updatedAt: Date = Date.now
        var rev: Int?
        var deletedAt: Date?

        init() {}
    }

    // MARK: Library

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
    }

    // MARK: Plan

    @Model final class Plan {
        @Attribute(.unique) var id: UUID
        var name: String
        var goal: String
        var startDate: Date
        var isActive: Bool
        var authorRaw: String
        var notes: String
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
    }

    @Model final class PlanWeek {
        @Attribute(.unique) var id: UUID
        var planId: UUID
        var index: Int
        var focus: String
        var isDeload: Bool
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

    @Model final class PlannedSession {
        @Attribute(.unique) var id: UUID
        var weekId: UUID
        /// 0 Monday to 6 Sunday within its template week; nil for sessions that sit
        /// outside the week, such as the minimum workout.
        var dayOffset: Int?
        var order: Int
        var name: String
        var detail: String
        var kindRaw: String
        var intensityRaw: String
        var priority: Int
        var estimatedMinutes: Int
        var stressesShoulder: Bool
        var stressesFingers: Bool
        var place: String
        var notes: String
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), weekId: UUID, dayOffset: Int?, order: Int = 0, name: String, detail: String = "",
             kind: SessionKind, intensity: Intensity, priority: Int = 2, estimatedMinutes: Int,
             stressesShoulder: Bool = false, stressesFingers: Bool = false, place: String = "", notes: String = "") {
            self.id = id
            self.weekId = weekId
            self.dayOffset = dayOffset
            self.order = order
            self.name = name
            self.detail = detail
            self.kindRaw = kind.rawValue
            self.intensityRaw = intensity.rawValue
            self.priority = priority
            self.estimatedMinutes = estimatedMinutes
            self.stressesShoulder = stressesShoulder
            self.stressesFingers = stressesFingers
            self.place = place
            self.notes = notes
            self.updatedAt = .now
        }

        var kind: SessionKind { SessionKind(rawValue: kindRaw) ?? .lift }
        var intensity: Intensity { Intensity(rawValue: intensityRaw) ?? .moderate }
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
    }

    @Model final class PlannedExercise {
        @Attribute(.unique) var id: UUID
        var blockId: UUID
        var order: Int
        var exerciseId: UUID
        var sets: Int
        var repMin: Int
        var repMax: Int
        var targetLoadLb: Double?
        var rpeTarget: Double?
        var restSeconds: Int
        var progressionRaw: String
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), blockId: UUID, order: Int, exerciseId: UUID, sets: Int, repMin: Int, repMax: Int,
             targetLoadLb: Double? = nil, rpeTarget: Double? = nil, restSeconds: Int = 90,
             progression: ProgressionType = .doubleProgression) {
            self.id = id
            self.blockId = blockId
            self.order = order
            self.exerciseId = exerciseId
            self.sets = sets
            self.repMin = repMin
            self.repMax = repMax
            self.targetLoadLb = targetLoadLb
            self.rpeTarget = rpeTarget
            self.restSeconds = restSeconds
            self.progressionRaw = progression.rawValue
            self.updatedAt = .now
        }

        var progression: ProgressionType { ProgressionType(rawValue: progressionRaw) ?? .doubleProgression }
    }

    // MARK: Prehab

    struct PrehabItem: Codable, Hashable, Sendable {
        var exerciseId: UUID
        var sets: Int
        /// Reps or seconds, by the exercise's measure.
        var amount: Int
        var loadLb: Double?
    }

    @Model final class PrehabTrack {
        @Attribute(.unique) var id: UUID
        var name: String
        var currentStageIndex: Int
        var cleanSessionsInARow: Int
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), name: String, currentStageIndex: Int) {
            self.id = id
            self.name = name
            self.currentStageIndex = currentStageIndex
            self.cleanSessionsInARow = 0
            self.updatedAt = .now
        }
    }

    @Model final class PrehabStage {
        @Attribute(.unique) var id: UUID
        var trackId: UUID
        var index: Int
        var name: String
        var items: [PrehabItem]
        var advanceAfterCleanSessions: Int
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), trackId: UUID, index: Int, name: String, items: [PrehabItem], advanceAfterCleanSessions: Int = 2) {
            self.id = id
            self.trackId = trackId
            self.index = index
            self.name = name
            self.items = items
            self.advanceAfterCleanSessions = advanceAfterCleanSessions
            self.updatedAt = .now
        }
    }

    // MARK: Schedule

    @Model final class ScheduledSession {
        @Attribute(.unique) var id: UUID
        var plannedSessionId: UUID
        /// Start of the local day.
        var date: Date
        // Owned by Claude (through MCP) once sync exists.
        var startAt: Date?
        var endAt: Date?
        var plannerEventId: String?
        // Owned by the phone.
        var statusRaw: String
        var originRaw: String
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), plannedSessionId: UUID, date: Date, origin: SessionOrigin = .plan) {
            self.id = id
            self.plannedSessionId = plannedSessionId
            self.date = date
            self.statusRaw = SessionStatus.planned.rawValue
            self.originRaw = origin.rawValue
            self.updatedAt = .now
        }

        var status: SessionStatus {
            get { SessionStatus(rawValue: statusRaw) ?? .planned }
            set { statusRaw = newValue.rawValue; updatedAt = .now }
        }
    }

    /// An overlay on a scheduled session. Written by the engine from Phase 2.
    @Model final class AdaptationEvent {
        @Attribute(.unique) var id: UUID
        var scheduledSessionId: UUID
        var createdAt: Date
        var kindRaw: String
        var ruleId: String
        var inputsJSON: String
        var beforeJSON: String
        var afterJSON: String
        var message: String
        var undoneAt: Date?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), scheduledSessionId: UUID, createdAt: Date, kind: String, ruleId: String,
             inputsJSON: String = "{}", beforeJSON: String = "{}", afterJSON: String = "{}", message: String) {
            self.id = id
            self.scheduledSessionId = scheduledSessionId
            self.createdAt = createdAt
            self.kindRaw = kind
            self.ruleId = ruleId
            self.inputsJSON = inputsJSON
            self.beforeJSON = beforeJSON
            self.afterJSON = afterJSON
            self.message = message
            self.updatedAt = .now
        }
    }

    // MARK: Logs

    @Model final class WorkoutLog {
        @Attribute(.unique) var id: UUID
        var scheduledSessionId: UUID?
        var plannedSessionId: UUID?
        var name: String
        var kindRaw: String
        var startedAt: Date
        var endedAt: Date?
        var sessionRPE: Int?
        var notes: String
        var isMinimum: Bool
        var entryModeRaw: String
        var activityId: UUID?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), scheduledSessionId: UUID? = nil, plannedSessionId: UUID? = nil, name: String,
             kind: SessionKind, startedAt: Date, isMinimum: Bool = false, entryMode: EntryMode) {
            self.id = id
            self.scheduledSessionId = scheduledSessionId
            self.plannedSessionId = plannedSessionId
            self.name = name
            self.kindRaw = kind.rawValue
            self.startedAt = startedAt
            self.notes = ""
            self.isMinimum = isMinimum
            self.entryModeRaw = entryMode.rawValue
            self.updatedAt = .now
        }

        var kind: SessionKind { SessionKind(rawValue: kindRaw) ?? .lift }
        var entryMode: EntryMode { EntryMode(rawValue: entryModeRaw) ?? .live }
        var isOpen: Bool { endedAt == nil && deletedAt == nil }

        var minutes: Int {
            guard let endedAt else { return 0 }
            return max(0, Int(endedAt.timeIntervalSince(startedAt) / 60))
        }
    }

    @Model final class SetLog {
        @Attribute(.unique) var id: UUID
        var workoutLogId: UUID
        var exerciseId: UUID
        var order: Int
        var reps: Int
        var weightLb: Double
        var rpe: Double?
        var isWarmup: Bool
        var plannedExerciseId: UUID?
        var substitutedForExerciseId: UUID?
        var loggedAt: Date
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), workoutLogId: UUID, exerciseId: UUID, order: Int, reps: Int, weightLb: Double,
             rpe: Double? = nil, isWarmup: Bool = false, plannedExerciseId: UUID? = nil,
             substitutedForExerciseId: UUID? = nil, loggedAt: Date) {
            self.id = id
            self.workoutLogId = workoutLogId
            self.exerciseId = exerciseId
            self.order = order
            self.reps = reps
            self.weightLb = weightLb
            self.rpe = rpe
            self.isWarmup = isWarmup
            self.plannedExerciseId = plannedExerciseId
            self.substitutedForExerciseId = substitutedForExerciseId
            self.loggedAt = loggedAt
            self.updatedAt = .now
        }

        var asLogged: LoggedSet { LoggedSet(reps: reps, weight: weightLb, rpe: rpe, isWarmup: isWarmup) }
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

    @Model final class HangLog {
        @Attribute(.unique) var id: UUID
        var workoutLogId: UUID
        var order: Int
        var edgeMm: Int
        var gripRaw: String
        /// Negative when assisted.
        var loadLb: Double
        var hangSeconds: Int
        var restSeconds: Int
        var repsPlanned: Int
        var repsDone: Int
        var loggedAt: Date
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), workoutLogId: UUID, order: Int, edgeMm: Int, grip: Grip, loadLb: Double,
             hangSeconds: Int, restSeconds: Int, repsPlanned: Int, repsDone: Int, loggedAt: Date) {
            self.id = id
            self.workoutLogId = workoutLogId
            self.order = order
            self.edgeMm = edgeMm
            self.gripRaw = grip.rawValue
            self.loadLb = loadLb
            self.hangSeconds = hangSeconds
            self.restSeconds = restSeconds
            self.repsPlanned = repsPlanned
            self.repsDone = repsDone
            self.loggedAt = loggedAt
            self.updatedAt = .now
        }

        var grip: Grip { Grip(rawValue: gripRaw) ?? .halfCrimp }
    }

    @Model final class ShoulderCheckIn {
        @Attribute(.unique) var id: UUID
        var date: Date
        var pain: Int
        var note: String
        var workoutLogId: UUID?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), date: Date, pain: Int, note: String = "", workoutLogId: UUID? = nil) {
            self.id = id
            self.date = date
            self.pain = pain
            self.note = note
            self.workoutLogId = workoutLogId
            self.updatedAt = .now
        }
    }

    // MARK: Recovery (filled from Phase 2)

    @Model final class RecoverySnapshot {
        @Attribute(.unique) var id: UUID
        var date: Date
        var sourceRaw: String
        var score: Int
        var bandRaw: String
        var hrvMs: Double?
        var restingHR: Double?
        var sleepSeconds: Double?
        var sleepPerformance: Double?
        var priorDayStrain: Double?
        var updatedAt: Date
        var rev: Int?
        var deletedAt: Date?

        init(id: UUID = UUID(), date: Date, source: String, score: Int, band: String) {
            self.id = id
            self.date = date
            self.sourceRaw = source
            self.score = score
            self.bandRaw = band
            self.updatedAt = .now
        }
    }
}

enum ChalkMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [ChalkSchemaV1.self, ChalkSchemaV2.self, ChalkSchemaV3.self, ChalkSchemaV4.self, ChalkSchemaV5.self, ChalkSchemaV6.self, ChalkSchemaV7.self, ChalkSchemaV8.self] }
    /// Version 2 only adds the imported-activity models: a lightweight migration.
    /// Version 3 adds optional heart-rate fields to the activity models: also lightweight.
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: ChalkSchemaV1.self, toVersion: ChalkSchemaV2.self),
         .lightweight(fromVersion: ChalkSchemaV2.self, toVersion: ChalkSchemaV3.self),
         .lightweight(fromVersion: ChalkSchemaV3.self, toVersion: ChalkSchemaV4.self),
         .lightweight(fromVersion: ChalkSchemaV4.self, toVersion: ChalkSchemaV5.self),
         .lightweight(fromVersion: ChalkSchemaV5.self, toVersion: ChalkSchemaV6.self),
         .lightweight(fromVersion: ChalkSchemaV6.self, toVersion: ChalkSchemaV7.self),
         .lightweight(fromVersion: ChalkSchemaV7.self, toVersion: ChalkSchemaV8.self)]
    }
}

// The app always works with the current version through these names.
typealias AppSettings = ChalkSchemaV1.AppSettings
typealias Exercise = ChalkSchemaV5.Exercise
typealias ProgressionStep = ChalkSchemaV5.ProgressionStep
typealias WorkoutLogItem = ChalkSchemaV4.WorkoutLogItem
typealias Plan = ChalkSchemaV5.Plan
typealias PlanWeek = ChalkSchemaV5.PlanWeek
typealias PlannedSession = ChalkSchemaV1.PlannedSession
typealias PlannedBlock = ChalkSchemaV7.PlannedBlock
typealias PlannedExercise = ChalkSchemaV1.PlannedExercise
typealias PrehabItem = ChalkSchemaV1.PrehabItem
typealias PrehabTrack = ChalkSchemaV1.PrehabTrack
typealias PrehabStage = ChalkSchemaV1.PrehabStage
typealias ScheduledSession = ChalkSchemaV1.ScheduledSession
typealias AdaptationEvent = ChalkSchemaV1.AdaptationEvent
typealias WorkoutLog = ChalkSchemaV1.WorkoutLog
typealias SetLog = ChalkSchemaV1.SetLog
typealias ClimbLog = ChalkSchemaV6.ClimbLog
typealias SwimLog = ChalkSchemaV8.SwimLog
typealias HangLog = ChalkSchemaV1.HangLog
typealias ShoulderCheckIn = ChalkSchemaV1.ShoulderCheckIn
typealias RecoverySnapshot = ChalkSchemaV1.RecoverySnapshot
typealias Activity = ChalkSchemaV3.Activity
typealias ActivitySource = ChalkSchemaV3.ActivitySource
