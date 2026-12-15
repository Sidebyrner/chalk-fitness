import Foundation
import SwiftData

/// One record type that syncs. `encode` gives the fields the server stores (the same
/// names the JSON export uses); `apply` writes them back. `id`, `rev`, `updatedAt` and
/// `deletedAt` travel beside the fields.
protocol Syncable: PersistentModel {
    static var entity: String { get }
    var id: UUID { get }
    var rev: Int? { get set }
    var updatedAt: Date { get set }
    var deletedAt: Date? { get set }
    func encode() -> [String: Any]
    func apply(_ d: Fields)
    static func make(id: UUID) -> Self
}

/// Every syncing type, parents before children so a fresh server never sees a child first.
enum SyncTypes {
    static let all: [any Syncable.Type] = [
        AppSettings.self, Exercise.self, Plan.self, PlanWeek.self, PlannedSession.self, PlannedBlock.self,
        PlannedExercise.self, PrehabTrack.self, PrehabStage.self, ScheduledSession.self, AdaptationEvent.self,
        WorkoutLog.self, SetLog.self, ClimbLog.self, HangLog.self, ShoulderCheckIn.self, RecoverySnapshot.self,
        ActivitySource.self, Activity.self, WorkoutLogItem.self, ProgressionStep.self, SwimLog.self
    ]

    static func type(named entity: String) -> (any Syncable.Type)? {
        all.first { $0.entity == entity }
    }
}

// MARK: - Field helpers

enum Wire {
    nonisolated(unsafe) static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    nonisolated(unsafe) static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func string(_ date: Date) -> String { isoPlain.string(from: date) }
    static func date(_ s: String) -> Date? { isoPlain.date(from: s) ?? isoFractional.date(from: s) }

    static func any(_ value: Any?) -> Any { value ?? NSNull() }
    static func any(_ date: Date?) -> Any { date.map(string) ?? NSNull() }
    static func any(_ uuid: UUID?) -> Any { uuid?.uuidString ?? NSNull() }
}

/// Read-side wrapper over a decoded JSON object, tolerant of missing keys: a missing
/// key leaves the current value alone, an explicit null clears an optional.
struct Fields {
    let raw: [String: Any]

    func has(_ k: String) -> Bool { raw[k] != nil }
    func isNull(_ k: String) -> Bool { raw[k] is NSNull }

    func string(_ k: String) -> String? { raw[k] as? String }
    func int(_ k: String) -> Int? { (raw[k] as? NSNumber)?.intValue }
    func double(_ k: String) -> Double? { (raw[k] as? NSNumber)?.doubleValue }
    func bool(_ k: String) -> Bool? { (raw[k] as? NSNumber)?.boolValue }
    func date(_ k: String) -> Date? { string(k).flatMap(Wire.date) }
    func uuid(_ k: String) -> UUID? { string(k).flatMap(UUID.init(uuidString:)) }
    func uuids(_ k: String) -> [UUID]? { (raw[k] as? [String])?.compactMap(UUID.init(uuidString:)) }
    func strings(_ k: String) -> [String]? { raw[k] as? [String] }
    func ints(_ k: String) -> [Int]? { (raw[k] as? [NSNumber])?.map(\.intValue) }

    /// Sets a required value when present.
    func set<T>(_ k: String, _ read: (String) -> T?, _ write: (T) -> Void) {
        if let v = read(k) { write(v) }
    }

    /// Sets an optional value when present, clearing it on an explicit null.
    func setOptional<T>(_ k: String, _ read: (String) -> T?, _ write: (T?) -> Void) {
        if isNull(k) { write(nil) } else if let v = read(k) { write(v) }
    }
}

// MARK: - Settings and library

extension AppSettings: Syncable {
    static var entity: String { "settings" }
    static func make(id: UUID) -> AppSettings { let s = AppSettings(); s.id = id; return s }

    func encode() -> [String: Any] {
        ["weeklySessionTarget": weeklySessionTarget, "recoveryGreenMin": recoveryGreenMin, "recoveryRedMax": recoveryRedMax,
         "shortSleepHours": shortSleepHours, "reminderLeadMinutes": reminderLeadMinutes, "shoulderMode": shoulderModeRaw,
         "shoulderAutoUntil": Wire.any(shoulderAutoUntil)]
    }

    func apply(_ d: Fields) {
        d.set("weeklySessionTarget", d.int) { weeklySessionTarget = $0 }
        d.set("recoveryGreenMin", d.int) { recoveryGreenMin = $0 }
        d.set("recoveryRedMax", d.int) { recoveryRedMax = $0 }
        d.set("shortSleepHours", d.double) { shortSleepHours = $0 }
        d.set("reminderLeadMinutes", d.int) { reminderLeadMinutes = $0 }
        d.set("shoulderMode", d.string) { shoulderModeRaw = $0 }
        d.setOptional("shoulderAutoUntil", d.date) { shoulderAutoUntil = $0 }
    }
}

extension Exercise: Syncable {
    static var entity: String { "exercises" }
    static func make(id: UUID) -> Exercise { Exercise(id: id, name: "", category: .lift) }

    func encode() -> [String: Any] {
        ["name": name, "category": categoryRaw, "equipment": equipment, "muscleGroups": muscleGroups, "shoulderRisk": shoulderRiskRaw,
         "substitutionIds": substitutionIds.map(\.uuidString), "cautionNote": cautionNote, "measure": measureRaw,
         "defaultIncrement": defaultIncrement, "cue": cue, "pattern": Wire.any(patternRaw),
         "harderId": Wire.any(harderId), "easierId": Wire.any(easierId)]
    }

    func apply(_ d: Fields) {
        d.set("name", d.string) { name = $0 }
        d.set("category", d.string) { categoryRaw = $0 }
        d.set("equipment", d.string) { equipment = $0 }
        d.set("muscleGroups", d.strings) { muscleGroups = $0 }
        d.set("shoulderRisk", d.string) { shoulderRiskRaw = $0 }
        d.set("substitutionIds", d.uuids) { substitutionIds = $0 }
        d.set("cautionNote", d.string) { cautionNote = $0 }
        d.set("measure", d.string) { measureRaw = $0 }
        d.set("defaultIncrement", d.double) { defaultIncrement = $0 }
        d.set("cue", d.string) { cue = $0 }
        d.setOptional("pattern", d.string) { patternRaw = $0 }
        d.setOptional("harderId", d.uuid) { harderId = $0 }
        d.setOptional("easierId", d.uuid) { easierId = $0 }
    }
}

// MARK: - Plan

extension Plan: Syncable {
    static var entity: String { "plans" }
    static func make(id: UUID) -> Plan { Plan(id: id, name: "", goal: "", startDate: .now, isActive: false) }

    func encode() -> [String: Any] {
        ["name": name, "goal": goal, "startDate": Wire.string(startDate), "isActive": isActive, "author": authorRaw, "notes": notes,
         "phases": Wire.any(phasesRaw), "blockStart": Wire.any(blockStart), "focusNote": Wire.any(focusNote)]
    }

    func apply(_ d: Fields) {
        d.set("name", d.string) { name = $0 }
        d.set("goal", d.string) { goal = $0 }
        d.set("startDate", d.date) { startDate = $0 }
        d.set("isActive", d.bool) { isActive = $0 }
        d.set("author", d.string) { authorRaw = $0 }
        d.set("notes", d.string) { notes = $0 }
        d.setOptional("phases", d.strings) { phasesRaw = $0 }
        d.setOptional("blockStart", d.date) { blockStart = $0 }
        d.setOptional("focusNote", d.string) { focusNote = $0 }
    }
}

extension PlanWeek: Syncable {
    static var entity: String { "planWeeks" }
    static func make(id: UUID) -> PlanWeek { PlanWeek(id: id, planId: UUID(), index: 0) }

    func encode() -> [String: Any] {
        ["planId": planId.uuidString, "index": index, "focus": focus, "isDeload": isDeload, "phase": Wire.any(phaseRaw)]
    }

    func apply(_ d: Fields) {
        d.set("planId", d.uuid) { planId = $0 }
        d.set("index", d.int) { index = $0 }
        d.set("focus", d.string) { focus = $0 }
        d.set("isDeload", d.bool) { isDeload = $0 }
        d.setOptional("phase", d.string) { phaseRaw = $0 }
    }
}

extension PlannedSession: Syncable {
    static var entity: String { "plannedSessions" }
    static func make(id: UUID) -> PlannedSession {
        PlannedSession(id: id, weekId: UUID(), dayOffset: nil, name: "", kind: .lift, intensity: .moderate, estimatedMinutes: 60)
    }

    func encode() -> [String: Any] {
        ["weekId": weekId.uuidString, "dayOffset": Wire.any(dayOffset), "order": order, "name": name, "detail": detail,
         "kind": kindRaw, "intensity": intensityRaw, "priority": priority, "estimatedMinutes": estimatedMinutes,
         "stressesShoulder": stressesShoulder, "stressesFingers": stressesFingers, "place": place, "notes": notes]
    }

    func apply(_ d: Fields) {
        d.set("weekId", d.uuid) { weekId = $0 }
        d.setOptional("dayOffset", d.int) { dayOffset = $0 }
        d.set("order", d.int) { order = $0 }
        d.set("name", d.string) { name = $0 }
        d.set("detail", d.string) { detail = $0 }
        d.set("kind", d.string) { kindRaw = $0 }
        d.set("intensity", d.string) { intensityRaw = $0 }
        d.set("priority", d.int) { priority = $0 }
        d.set("estimatedMinutes", d.int) { estimatedMinutes = $0 }
        d.set("stressesShoulder", d.bool) { stressesShoulder = $0 }
        d.set("stressesFingers", d.bool) { stressesFingers = $0 }
        d.set("place", d.string) { place = $0 }
        d.set("notes", d.string) { notes = $0 }
    }
}

extension PlannedBlock: Syncable {
    static var entity: String { "plannedBlocks" }
    static func make(id: UUID) -> PlannedBlock { PlannedBlock(id: id, sessionId: UUID(), order: 0, type: .accessory) }

    func encode() -> [String: Any] {
        ["sessionId": sessionId.uuidString, "order": order, "type": typeRaw, "notes": notes,
         "targetGrade": Wire.any(targetGrade), "targetMinutes": Wire.any(targetMinutes), "edgeMm": Wire.any(edgeMm),
         "grip": Wire.any(gripRaw), "loadLb": Wire.any(loadLb), "hangSeconds": Wire.any(hangSeconds),
         "restSeconds": Wire.any(restSeconds), "reps": Wire.any(reps), "sets": Wire.any(sets), "setRestSeconds": Wire.any(setRestSeconds),
         "circuit": Wire.any(circuitRaw), "swimRole": Wire.any(swimRoleRaw), "swimStroke": Wire.any(swimStrokeRaw),
         "swimDistanceM": Wire.any(swimDistanceM), "swimEffort": Wire.any(swimEffortRaw), "swimGear": Wire.any(swimGearRaw),
         "swimDrill": Wire.any(swimDrill)]
    }

    func apply(_ d: Fields) {
        d.set("sessionId", d.uuid) { sessionId = $0 }
        d.set("order", d.int) { order = $0 }
        d.set("type", d.string) { typeRaw = $0 }
        d.set("notes", d.string) { notes = $0 }
        d.setOptional("targetGrade", d.string) { targetGrade = $0 }
        d.setOptional("targetMinutes", d.int) { targetMinutes = $0 }
        d.setOptional("edgeMm", d.int) { edgeMm = $0 }
        d.setOptional("grip", d.string) { gripRaw = $0 }
        d.setOptional("loadLb", d.double) { loadLb = $0 }
        d.setOptional("hangSeconds", d.int) { hangSeconds = $0 }
        d.setOptional("restSeconds", d.int) { restSeconds = $0 }
        d.setOptional("reps", d.int) { reps = $0 }
        d.setOptional("sets", d.int) { sets = $0 }
        d.setOptional("setRestSeconds", d.int) { setRestSeconds = $0 }
        d.setOptional("circuit", d.string) { circuitRaw = $0 }
        d.setOptional("swimRole", d.string) { swimRoleRaw = $0 }
        d.setOptional("swimStroke", d.string) { swimStrokeRaw = $0 }
        d.setOptional("swimDistanceM", d.int) { swimDistanceM = $0 }
        d.setOptional("swimEffort", d.string) { swimEffortRaw = $0 }
        d.setOptional("swimGear", d.strings) { swimGearRaw = $0 }
        d.setOptional("swimDrill", d.string) { swimDrill = $0 }
    }
}

extension PlannedExercise: Syncable {
    static var entity: String { "plannedExercises" }
    static func make(id: UUID) -> PlannedExercise {
        PlannedExercise(id: id, blockId: UUID(), order: 0, exerciseId: UUID(), sets: 1, repMin: 1, repMax: 1)
    }

    func encode() -> [String: Any] {
        ["blockId": blockId.uuidString, "order": order, "exerciseId": exerciseId.uuidString, "sets": sets, "repMin": repMin,
         "repMax": repMax, "targetLoadLb": Wire.any(targetLoadLb), "rpeTarget": Wire.any(rpeTarget), "restSeconds": restSeconds,
         "progression": progressionRaw]
    }

    func apply(_ d: Fields) {
        d.set("blockId", d.uuid) { blockId = $0 }
        d.set("order", d.int) { order = $0 }
        d.set("exerciseId", d.uuid) { exerciseId = $0 }
        d.set("sets", d.int) { sets = $0 }
        d.set("repMin", d.int) { repMin = $0 }
        d.set("repMax", d.int) { repMax = $0 }
        d.setOptional("targetLoadLb", d.double) { targetLoadLb = $0 }
        d.setOptional("rpeTarget", d.double) { rpeTarget = $0 }
        d.set("restSeconds", d.int) { restSeconds = $0 }
        d.set("progression", d.string) { progressionRaw = $0 }
    }
}

extension PrehabTrack: Syncable {
    static var entity: String { "prehabTracks" }
    static func make(id: UUID) -> PrehabTrack { PrehabTrack(id: id, name: "", currentStageIndex: 0) }

    func encode() -> [String: Any] {
        ["name": name, "currentStageIndex": currentStageIndex, "cleanSessionsInARow": cleanSessionsInARow]
    }

    func apply(_ d: Fields) {
        d.set("name", d.string) { name = $0 }
        d.set("currentStageIndex", d.int) { currentStageIndex = $0 }
        d.set("cleanSessionsInARow", d.int) { cleanSessionsInARow = $0 }
    }
}

extension PrehabStage: Syncable {
    static var entity: String { "prehabStages" }
    static func make(id: UUID) -> PrehabStage { PrehabStage(id: id, trackId: UUID(), index: 0, name: "", items: []) }

    func encode() -> [String: Any] {
        ["trackId": trackId.uuidString, "index": index, "name": name, "advanceAfterCleanSessions": advanceAfterCleanSessions,
         "items": items.map { ["exerciseId": $0.exerciseId.uuidString, "sets": $0.sets, "amount": $0.amount, "loadLb": Wire.any($0.loadLb)] }]
    }

    func apply(_ d: Fields) {
        d.set("trackId", d.uuid) { trackId = $0 }
        d.set("index", d.int) { index = $0 }
        d.set("name", d.string) { name = $0 }
        d.set("advanceAfterCleanSessions", d.int) { advanceAfterCleanSessions = $0 }
        if let list = d.raw["items"] as? [[String: Any]] {
            items = list.compactMap { item in
                let f = Fields(raw: item)
                guard let exerciseId = f.uuid("exerciseId") else { return nil }
                return PrehabItem(exerciseId: exerciseId, sets: f.int("sets") ?? 1, amount: f.int("amount") ?? 1, loadLb: f.double("loadLb"))
            }
        }
    }
}

// MARK: - Schedule

extension ScheduledSession: Syncable {
    static var entity: String { "scheduledSessions" }
    static func make(id: UUID) -> ScheduledSession { ScheduledSession(id: id, plannedSessionId: UUID(), date: .now) }

    func encode() -> [String: Any] {
        ["plannedSessionId": plannedSessionId.uuidString, "date": Wire.string(date), "startAt": Wire.any(startAt),
         "endAt": Wire.any(endAt), "plannerEventId": Wire.any(plannerEventId), "status": statusRaw, "origin": originRaw]
    }

    func apply(_ d: Fields) {
        d.set("plannedSessionId", d.uuid) { plannedSessionId = $0 }
        d.set("date", d.date) { date = $0 }
        d.setOptional("startAt", d.date) { startAt = $0 }
        d.setOptional("endAt", d.date) { endAt = $0 }
        d.setOptional("plannerEventId", d.string) { plannerEventId = $0 }
        d.set("status", d.string) { statusRaw = $0 }
        d.set("origin", d.string) { originRaw = $0 }
    }
}

extension AdaptationEvent: Syncable {
    static var entity: String { "adaptationEvents" }
    static func make(id: UUID) -> AdaptationEvent {
        AdaptationEvent(id: id, scheduledSessionId: UUID(), createdAt: .now, kind: "scale", ruleId: "", message: "")
    }

    func encode() -> [String: Any] {
        ["scheduledSessionId": scheduledSessionId.uuidString, "createdAt": Wire.string(createdAt), "kind": kindRaw,
         "ruleId": ruleId, "inputs": inputsJSON, "before": beforeJSON, "after": afterJSON, "message": message,
         "undoneAt": Wire.any(undoneAt)]
    }

    func apply(_ d: Fields) {
        d.set("scheduledSessionId", d.uuid) { scheduledSessionId = $0 }
        d.set("createdAt", d.date) { createdAt = $0 }
        d.set("kind", d.string) { kindRaw = $0 }
        d.set("ruleId", d.string) { ruleId = $0 }
        d.set("inputs", d.string) { inputsJSON = $0 }
        d.set("before", d.string) { beforeJSON = $0 }
        d.set("after", d.string) { afterJSON = $0 }
        d.set("message", d.string) { message = $0 }
        d.setOptional("undoneAt", d.date) { undoneAt = $0 }
    }
}

// MARK: - Logs

extension WorkoutLog: Syncable {
    static var entity: String { "workoutLogs" }
    static func make(id: UUID) -> WorkoutLog { WorkoutLog(id: id, name: "", kind: .lift, startedAt: .now, entryMode: .quick) }

    func encode() -> [String: Any] {
        ["scheduledSessionId": Wire.any(scheduledSessionId), "plannedSessionId": Wire.any(plannedSessionId), "name": name,
         "kind": kindRaw, "startedAt": Wire.string(startedAt), "endedAt": Wire.any(endedAt), "sessionRPE": Wire.any(sessionRPE),
         "notes": notes, "isMinimum": isMinimum, "entryMode": entryModeRaw]
    }

    func apply(_ d: Fields) {
        d.setOptional("scheduledSessionId", d.uuid) { scheduledSessionId = $0 }
        d.setOptional("plannedSessionId", d.uuid) { plannedSessionId = $0 }
        d.set("name", d.string) { name = $0 }
        d.set("kind", d.string) { kindRaw = $0 }
        d.set("startedAt", d.date) { startedAt = $0 }
        d.setOptional("endedAt", d.date) { endedAt = $0 }
        d.setOptional("sessionRPE", d.int) { sessionRPE = $0 }
        d.set("notes", d.string) { notes = $0 }
        d.set("isMinimum", d.bool) { isMinimum = $0 }
        d.set("entryMode", d.string) { entryModeRaw = $0 }
    }
}

extension SetLog: Syncable {
    static var entity: String { "setLogs" }
    static func make(id: UUID) -> SetLog {
        SetLog(id: id, workoutLogId: UUID(), exerciseId: UUID(), order: 0, reps: 0, weightLb: 0, loggedAt: .now)
    }

    func encode() -> [String: Any] {
        ["workoutLogId": workoutLogId.uuidString, "exerciseId": exerciseId.uuidString, "order": order, "reps": reps,
         "weightLb": weightLb, "rpe": Wire.any(rpe), "isWarmup": isWarmup, "plannedExerciseId": Wire.any(plannedExerciseId),
         "substitutedForExerciseId": Wire.any(substitutedForExerciseId), "loggedAt": Wire.string(loggedAt)]
    }

    func apply(_ d: Fields) {
        d.set("workoutLogId", d.uuid) { workoutLogId = $0 }
        d.set("exerciseId", d.uuid) { exerciseId = $0 }
        d.set("order", d.int) { order = $0 }
        d.set("reps", d.int) { reps = $0 }
        d.set("weightLb", d.double) { weightLb = $0 }
        d.setOptional("rpe", d.double) { rpe = $0 }
        d.set("isWarmup", d.bool) { isWarmup = $0 }
        d.setOptional("plannedExerciseId", d.uuid) { plannedExerciseId = $0 }
        d.setOptional("substitutedForExerciseId", d.uuid) { substitutedForExerciseId = $0 }
        d.set("loggedAt", d.date) { loggedAt = $0 }
    }
}

extension ClimbLog: Syncable {
    static var entity: String { "climbLogs" }
    static func make(id: UUID) -> ClimbLog {
        ClimbLog(id: id, workoutLogId: UUID(), order: 0, discipline: .boulder, grade: "V0", attempts: 1, sent: false, loggedAt: .now)
    }

    func encode() -> [String: Any] {
        ["workoutLogId": workoutLogId.uuidString, "order": order, "discipline": disciplineRaw, "gradeSystem": gradeSystemRaw,
         "gradeLabel": gradeLabel, "gradeIndex": gradeIndex, "attempts": attempts, "sent": sent, "sendStyle": sendStyleRaw,
         "angle": Wire.any(angle), "name": name, "loggedAt": Wire.string(loggedAt), "plannedBlockId": Wire.any(plannedBlockId)]
    }

    func apply(_ d: Fields) {
        d.set("workoutLogId", d.uuid) { workoutLogId = $0 }
        d.set("order", d.int) { order = $0 }
        d.set("discipline", d.string) { disciplineRaw = $0 }
        d.set("gradeSystem", d.string) { gradeSystemRaw = $0 }
        d.set("gradeLabel", d.string) { gradeLabel = $0 }
        d.set("gradeIndex", d.int) { gradeIndex = $0 }
        d.set("attempts", d.int) { attempts = $0 }
        d.set("sent", d.bool) { sent = $0 }
        d.set("sendStyle", d.string) { sendStyleRaw = $0 }
        d.setOptional("angle", d.int) { angle = $0 }
        d.set("name", d.string) { name = $0 }
        d.set("loggedAt", d.date) { loggedAt = $0 }
        d.setOptional("plannedBlockId", d.uuid) { plannedBlockId = $0 }
    }
}

extension HangLog: Syncable {
    static var entity: String { "hangLogs" }
    static func make(id: UUID) -> HangLog {
        HangLog(id: id, workoutLogId: UUID(), order: 0, edgeMm: 20, grip: .halfCrimp, loadLb: 0, hangSeconds: 7, restSeconds: 3,
                repsPlanned: 6, repsDone: 0, loggedAt: .now)
    }

    func encode() -> [String: Any] {
        ["workoutLogId": workoutLogId.uuidString, "order": order, "edgeMm": edgeMm, "grip": gripRaw, "loadLb": loadLb,
         "hangSeconds": hangSeconds, "restSeconds": restSeconds, "repsPlanned": repsPlanned, "repsDone": repsDone,
         "loggedAt": Wire.string(loggedAt)]
    }

    func apply(_ d: Fields) {
        d.set("workoutLogId", d.uuid) { workoutLogId = $0 }
        d.set("order", d.int) { order = $0 }
        d.set("edgeMm", d.int) { edgeMm = $0 }
        d.set("grip", d.string) { gripRaw = $0 }
        d.set("loadLb", d.double) { loadLb = $0 }
        d.set("hangSeconds", d.int) { hangSeconds = $0 }
        d.set("restSeconds", d.int) { restSeconds = $0 }
        d.set("repsPlanned", d.int) { repsPlanned = $0 }
        d.set("repsDone", d.int) { repsDone = $0 }
        d.set("loggedAt", d.date) { loggedAt = $0 }
    }
}

extension ShoulderCheckIn: Syncable {
    static var entity: String { "shoulderCheckIns" }
    static func make(id: UUID) -> ShoulderCheckIn { ShoulderCheckIn(id: id, date: .now, pain: 0) }

    func encode() -> [String: Any] {
        ["date": Wire.string(date), "pain": pain, "note": note, "workoutLogId": Wire.any(workoutLogId)]
    }

    func apply(_ d: Fields) {
        d.set("date", d.date) { date = $0 }
        d.set("pain", d.int) { pain = $0 }
        d.set("note", d.string) { note = $0 }
        d.setOptional("workoutLogId", d.uuid) { workoutLogId = $0 }
    }
}

extension RecoverySnapshot: Syncable {
    static var entity: String { "recoverySnapshots" }
    static func make(id: UUID) -> RecoverySnapshot { RecoverySnapshot(id: id, date: .now, source: "estimate", score: 0, band: "yellow") }

    func encode() -> [String: Any] {
        ["date": Wire.string(date), "source": sourceRaw, "score": score, "band": bandRaw, "hrvMs": Wire.any(hrvMs),
         "restingHR": Wire.any(restingHR), "sleepSeconds": Wire.any(sleepSeconds), "sleepPerformance": Wire.any(sleepPerformance),
         "priorDayStrain": Wire.any(priorDayStrain)]
    }

    func apply(_ d: Fields) {
        d.set("date", d.date) { date = $0 }
        d.set("source", d.string) { sourceRaw = $0 }
        d.set("score", d.int) { score = $0 }
        d.set("band", d.string) { bandRaw = $0 }
        d.setOptional("hrvMs", d.double) { hrvMs = $0 }
        d.setOptional("restingHR", d.double) { restingHR = $0 }
        d.setOptional("sleepSeconds", d.double) { sleepSeconds = $0 }
        d.setOptional("sleepPerformance", d.double) { sleepPerformance = $0 }
        d.setOptional("priorDayStrain", d.double) { priorDayStrain = $0 }
    }
}

// MARK: - Imported activities

extension Activity: Syncable {
    static var entity: String { "activities" }
    static func make(id: UUID) -> Activity { Activity(id: id, sport: "other", startAt: .now, endAt: .now) }

    func encode() -> [String: Any] {
        ["sport": sport, "sportFamily": sportFamily, "name": name, "startAt": Wire.string(startAt), "endAt": Wire.string(endAt),
         "movingSeconds": movingSeconds, "distanceM": Wire.any(distanceM), "elevationM": Wire.any(elevationM),
         "avgHR": Wire.any(avgHR), "maxHR": Wire.any(maxHR), "hrZoneSeconds": Wire.any(hrZoneSeconds),
         "strain": Wire.any(strain), "calories": Wire.any(calories), "sources": sources,
         "countsTowardConsistency": countsTowardConsistency, "workoutLogId": Wire.any(workoutLogId)]
    }

    func apply(_ d: Fields) {
        d.set("sport", d.string) { sport = $0 }
        d.set("sportFamily", d.string) { sportFamily = $0 }
        d.set("name", d.string) { name = $0 }
        d.set("startAt", d.date) { startAt = $0 }
        d.set("endAt", d.date) { endAt = $0 }
        d.set("movingSeconds", d.int) { movingSeconds = $0 }
        d.setOptional("distanceM", d.double) { distanceM = $0 }
        d.setOptional("elevationM", d.double) { elevationM = $0 }
        d.setOptional("avgHR", d.double) { avgHR = $0 }
        d.setOptional("maxHR", d.double) { maxHR = $0 }
        d.setOptional("hrZoneSeconds", d.ints) { hrZoneSeconds = $0 }
        d.setOptional("strain", d.double) { strain = $0 }
        d.setOptional("calories", d.double) { calories = $0 }
        d.set("sources", d.strings) { sources = $0 }
        d.set("countsTowardConsistency", d.bool) { countsTowardConsistency = $0 }
        d.setOptional("workoutLogId", d.uuid) { workoutLogId = $0 }
    }
}

extension ActivitySource: Syncable {
    static var entity: String { "activitySources" }
    static func make(id: UUID) -> ActivitySource { ActivitySource(id: id, source: "health", externalId: "", sport: "other", startAt: .now, endAt: .now) }

    func encode() -> [String: Any] {
        ["source": source, "externalId": externalId, "healthSourceBundleId": Wire.any(healthSourceBundleId), "sport": sport,
         "name": Wire.any(name), "startAt": Wire.string(startAt), "endAt": Wire.string(endAt), "movingSeconds": movingSeconds,
         "distanceM": Wire.any(distanceM), "elevationM": Wire.any(elevationM), "avgHR": Wire.any(avgHR),
         "maxHR": Wire.any(maxHR), "hrZoneSeconds": Wire.any(hrZoneSeconds), "strain": Wire.any(strain), "calories": Wire.any(calories), "activityId": Wire.any(activityId)]
    }

    func apply(_ d: Fields) {
        d.set("source", d.string) { source = $0 }
        d.set("externalId", d.string) { externalId = $0 }
        d.setOptional("healthSourceBundleId", d.string) { healthSourceBundleId = $0 }
        d.set("sport", d.string) { sport = $0 }
        d.setOptional("name", d.string) { name = $0 }
        d.set("startAt", d.date) { startAt = $0 }
        d.set("endAt", d.date) { endAt = $0 }
        d.set("movingSeconds", d.int) { movingSeconds = $0 }
        d.setOptional("distanceM", d.double) { distanceM = $0 }
        d.setOptional("elevationM", d.double) { elevationM = $0 }
        d.setOptional("avgHR", d.double) { avgHR = $0 }
        d.setOptional("maxHR", d.double) { maxHR = $0 }
        d.setOptional("hrZoneSeconds", d.ints) { hrZoneSeconds = $0 }
        d.setOptional("strain", d.double) { strain = $0 }
        d.setOptional("calories", d.double) { calories = $0 }
        d.setOptional("activityId", d.uuid) { activityId = $0 }
    }
}

// MARK: - Workout changes

extension WorkoutLogItem: Syncable {
    static var entity: String { "workoutLogItems" }
    static func make(id: UUID) -> WorkoutLogItem { WorkoutLogItem(id: id, workoutLogId: UUID(), kind: .add, order: 0, exerciseId: nil) }

    func encode() -> [String: Any] {
        ["workoutLogId": workoutLogId.uuidString, "kind": kindRaw, "order": order, "exerciseId": Wire.any(exerciseId),
         "replacesStepId": Wire.any(replacesStepId), "sets": sets, "repMin": repMin, "repMax": repMax,
         "rpeTarget": Wire.any(rpeTarget), "restSeconds": restSeconds]
    }

    func apply(_ d: Fields) {
        d.set("workoutLogId", d.uuid) { workoutLogId = $0 }
        d.set("kind", d.string) { kindRaw = $0 }
        d.set("order", d.int) { order = $0 }
        d.setOptional("exerciseId", d.uuid) { exerciseId = $0 }
        d.setOptional("replacesStepId", d.uuid) { replacesStepId = $0 }
        d.set("sets", d.int) { sets = $0 }
        d.set("repMin", d.int) { repMin = $0 }
        d.set("repMax", d.int) { repMax = $0 }
        d.setOptional("rpeTarget", d.double) { rpeTarget = $0 }
        d.set("restSeconds", d.int) { restSeconds = $0 }
    }
}

extension ProgressionStep: Syncable {
    static var entity: String { "progressionSteps" }
    static func make(id: UUID) -> ProgressionStep {
        ProgressionStep(id: id, exerciseId: UUID(), toExerciseId: UUID(), kind: .up, reason: "", createdAt: .now)
    }

    func encode() -> [String: Any] {
        ["exerciseId": exerciseId.uuidString, "toExerciseId": toExerciseId.uuidString, "kind": kindRaw, "reason": reason,
         "status": statusRaw, "changedPlannedExerciseIds": changedPlannedExerciseIds.map(\.uuidString),
         "createdAt": Wire.string(createdAt), "decidedAt": Wire.any(decidedAt)]
    }

    func apply(_ d: Fields) {
        d.set("exerciseId", d.uuid) { exerciseId = $0 }
        d.set("toExerciseId", d.uuid) { toExerciseId = $0 }
        d.set("kind", d.string) { kindRaw = $0 }
        d.set("reason", d.string) { reason = $0 }
        d.set("status", d.string) { statusRaw = $0 }
        d.set("changedPlannedExerciseIds", d.uuids) { changedPlannedExerciseIds = $0 }
        d.set("createdAt", d.date) { createdAt = $0 }
        d.setOptional("decidedAt", d.date) { decidedAt = $0 }
    }
}

// MARK: - Swims

extension SwimLog: Syncable {
    static var entity: String { "swimLogs" }
    static func make(id: UUID) -> SwimLog { SwimLog(id: id, workoutLogId: UUID(), order: 0, stroke: .free, reps: 1, distanceM: 0, loggedAt: .now) }

    func encode() -> [String: Any] {
        ["workoutLogId": workoutLogId.uuidString, "plannedBlockId": Wire.any(plannedBlockId), "order": order, "stroke": strokeRaw,
         "reps": reps, "distanceM": distanceM, "seconds": Wire.any(seconds), "restSeconds": Wire.any(restSeconds),
         "rpe": Wire.any(rpe), "strokesPer25": Wire.any(strokesPer25), "continuous": continuous, "note": note,
         "drill": Wire.any(drill), "feel": Wire.any(feel), "loggedAt": Wire.string(loggedAt)]
    }

    func apply(_ d: Fields) {
        d.set("workoutLogId", d.uuid) { workoutLogId = $0 }
        d.setOptional("plannedBlockId", d.uuid) { plannedBlockId = $0 }
        d.set("order", d.int) { order = $0 }
        d.set("stroke", d.string) { strokeRaw = $0 }
        d.set("reps", d.int) { reps = $0 }
        d.set("distanceM", d.int) { distanceM = $0 }
        d.setOptional("seconds", d.int) { seconds = $0 }
        d.setOptional("restSeconds", d.int) { restSeconds = $0 }
        d.setOptional("rpe", d.double) { rpe = $0 }
        d.setOptional("strokesPer25", d.int) { strokesPer25 = $0 }
        d.set("continuous", d.bool) { continuous = $0 }
        d.set("note", d.string) { note = $0 }
        d.setOptional("drill", d.string) { drill = $0 }
        d.setOptional("feel", d.int) { feel = $0 }
        d.set("loggedAt", d.date) { loggedAt = $0 }
    }
}
