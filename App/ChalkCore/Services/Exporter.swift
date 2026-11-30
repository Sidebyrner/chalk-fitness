import Foundation
import SwiftData

/// Full JSON export of every record, tombstones included, so nothing is lost
/// before a migration (DATA_MODEL.md section 11). CSV arrives in Phase 2.
@MainActor
struct Exporter {
    let store: Store

    func jsonFile(now: Date = .now) throws -> URL {
        let data = try JSONSerialization.data(withJSONObject: bundle(now: now), options: [.prettyPrinted, .sortedKeys])
        let stamp = now.formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("chalk-export-\(stamp).json")
        try data.write(to: url, options: .atomic)
        return url
    }

    func bundle(now: Date) -> [String: Any] {
        [
            "exportedAt": iso(now),
            "schemaVersion": "1.0.0",
            "exercises": store.all(Exercise.self).map { e in
                base(e.id, e.updatedAt, e.rev, e.deletedAt).merging([
                    "name": e.name, "category": e.categoryRaw, "equipment": e.equipment,
                    "muscleGroups": e.muscleGroups, "shoulderRisk": e.shoulderRiskRaw,
                    "substitutionIds": e.substitutionIds.map(\.uuidString), "cautionNote": e.cautionNote,
                    "measure": e.measureRaw, "defaultIncrement": e.defaultIncrement, "cue": e.cue
                ]) { $1 }
            },
            "plans": store.all(Plan.self).map { p in
                base(p.id, p.updatedAt, p.rev, p.deletedAt).merging([
                    "name": p.name, "goal": p.goal, "startDate": iso(p.startDate), "isActive": p.isActive,
                    "author": p.authorRaw, "notes": p.notes
                ]) { $1 }
            },
            "planWeeks": store.all(PlanWeek.self).map { w in
                base(w.id, w.updatedAt, w.rev, w.deletedAt).merging([
                    "planId": w.planId.uuidString, "index": w.index, "focus": w.focus, "isDeload": w.isDeload
                ]) { $1 }
            },
            "plannedSessions": store.all(PlannedSession.self).map { s in
                base(s.id, s.updatedAt, s.rev, s.deletedAt).merging([
                    "weekId": s.weekId.uuidString, "dayOffset": s.dayOffset as Any, "order": s.order, "name": s.name,
                    "detail": s.detail, "kind": s.kindRaw, "intensity": s.intensityRaw, "priority": s.priority,
                    "estimatedMinutes": s.estimatedMinutes, "stressesShoulder": s.stressesShoulder,
                    "stressesFingers": s.stressesFingers, "place": s.place, "notes": s.notes
                ]) { $1 }
            },
            "plannedBlocks": store.all(PlannedBlock.self).map { b in
                base(b.id, b.updatedAt, b.rev, b.deletedAt).merging([
                    "sessionId": b.sessionId.uuidString, "order": b.order, "type": b.typeRaw, "notes": b.notes,
                    "targetGrade": b.targetGrade as Any, "targetMinutes": b.targetMinutes as Any,
                    "edgeMm": b.edgeMm as Any, "grip": b.gripRaw as Any, "loadLb": b.loadLb as Any,
                    "hangSeconds": b.hangSeconds as Any, "restSeconds": b.restSeconds as Any, "reps": b.reps as Any,
                    "sets": b.sets as Any, "setRestSeconds": b.setRestSeconds as Any
                ]) { $1 }
            },
            "plannedExercises": store.all(PlannedExercise.self).map { x in
                base(x.id, x.updatedAt, x.rev, x.deletedAt).merging([
                    "blockId": x.blockId.uuidString, "order": x.order, "exerciseId": x.exerciseId.uuidString,
                    "sets": x.sets, "repMin": x.repMin, "repMax": x.repMax, "targetLoadLb": x.targetLoadLb as Any,
                    "rpeTarget": x.rpeTarget as Any, "restSeconds": x.restSeconds, "progression": x.progressionRaw
                ]) { $1 }
            },
            "prehabTracks": store.all(PrehabTrack.self).map { t in
                base(t.id, t.updatedAt, t.rev, t.deletedAt).merging([
                    "name": t.name, "currentStageIndex": t.currentStageIndex, "cleanSessionsInARow": t.cleanSessionsInARow
                ]) { $1 }
            },
            "prehabStages": store.all(PrehabStage.self).map { s in
                base(s.id, s.updatedAt, s.rev, s.deletedAt).merging([
                    "trackId": s.trackId.uuidString, "index": s.index, "name": s.name,
                    "advanceAfterCleanSessions": s.advanceAfterCleanSessions,
                    "items": s.items.map { ["exerciseId": $0.exerciseId.uuidString, "sets": $0.sets, "amount": $0.amount, "loadLb": $0.loadLb as Any] }
                ]) { $1 }
            },
            "scheduledSessions": store.all(ScheduledSession.self).map { s in
                base(s.id, s.updatedAt, s.rev, s.deletedAt).merging([
                    "plannedSessionId": s.plannedSessionId.uuidString, "date": iso(s.date),
                    "startAt": s.startAt.map(iso) as Any, "endAt": s.endAt.map(iso) as Any,
                    "plannerEventId": s.plannerEventId as Any, "status": s.statusRaw, "origin": s.originRaw
                ]) { $1 }
            },
            "workoutLogs": store.all(WorkoutLog.self).map { w in
                base(w.id, w.updatedAt, w.rev, w.deletedAt).merging([
                    "scheduledSessionId": w.scheduledSessionId?.uuidString as Any,
                    "plannedSessionId": w.plannedSessionId?.uuidString as Any, "name": w.name, "kind": w.kindRaw,
                    "startedAt": iso(w.startedAt), "endedAt": w.endedAt.map(iso) as Any,
                    "sessionRPE": w.sessionRPE as Any, "notes": w.notes, "isMinimum": w.isMinimum, "entryMode": w.entryModeRaw
                ]) { $1 }
            },
            "setLogs": store.all(SetLog.self).map { s in
                base(s.id, s.updatedAt, s.rev, s.deletedAt).merging([
                    "workoutLogId": s.workoutLogId.uuidString, "exerciseId": s.exerciseId.uuidString, "order": s.order,
                    "reps": s.reps, "weightLb": s.weightLb, "rpe": s.rpe as Any, "isWarmup": s.isWarmup,
                    "plannedExerciseId": s.plannedExerciseId?.uuidString as Any,
                    "substitutedForExerciseId": s.substitutedForExerciseId?.uuidString as Any, "loggedAt": iso(s.loggedAt)
                ]) { $1 }
            },
            "climbLogs": store.all(ClimbLog.self).map { c in
                base(c.id, c.updatedAt, c.rev, c.deletedAt).merging([
                    "workoutLogId": c.workoutLogId.uuidString, "order": c.order, "discipline": c.disciplineRaw,
                    "gradeSystem": c.gradeSystemRaw, "gradeLabel": c.gradeLabel, "gradeIndex": c.gradeIndex,
                    "attempts": c.attempts, "sent": c.sent, "sendStyle": c.sendStyleRaw, "angle": c.angle as Any,
                    "name": c.name, "loggedAt": iso(c.loggedAt)
                ]) { $1 }
            },
            "hangLogs": store.all(HangLog.self).map { h in
                base(h.id, h.updatedAt, h.rev, h.deletedAt).merging([
                    "workoutLogId": h.workoutLogId.uuidString, "order": h.order, "edgeMm": h.edgeMm, "grip": h.gripRaw,
                    "loadLb": h.loadLb, "hangSeconds": h.hangSeconds, "restSeconds": h.restSeconds,
                    "repsPlanned": h.repsPlanned, "repsDone": h.repsDone, "loggedAt": iso(h.loggedAt)
                ]) { $1 }
            },
            "shoulderCheckIns": store.all(ShoulderCheckIn.self).map { s in
                base(s.id, s.updatedAt, s.rev, s.deletedAt).merging([
                    "date": iso(s.date), "pain": s.pain, "note": s.note, "workoutLogId": s.workoutLogId?.uuidString as Any
                ]) { $1 }
            }
        ]
    }

    private func base(_ id: UUID, _ updatedAt: Date, _ rev: Int?, _ deletedAt: Date?) -> [String: Any] {
        ["id": id.uuidString, "updatedAt": iso(updatedAt), "rev": rev as Any, "deletedAt": deletedAt.map(iso) as Any]
    }

    private func iso(_ date: Date) -> String {
        date.formatted(.iso8601)
    }
}
