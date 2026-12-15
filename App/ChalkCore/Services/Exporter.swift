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
                    "sets": b.sets as Any, "setRestSeconds": b.setRestSeconds as Any, "circuit": b.circuitRaw as Any,
                    "swimRole": b.swimRoleRaw as Any, "swimStroke": b.swimStrokeRaw as Any, "swimDistanceM": b.swimDistanceM as Any,
                    "swimEffort": b.swimEffortRaw as Any, "swimGear": b.swimGearRaw as Any, "swimDrill": b.swimDrill as Any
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
            "swimLogs": store.all(SwimLog.self).map { s in
                base(s.id, s.updatedAt, s.rev, s.deletedAt).merging([
                    "workoutLogId": s.workoutLogId.uuidString, "plannedBlockId": s.plannedBlockId?.uuidString as Any,
                    "order": s.order, "stroke": s.strokeRaw, "reps": s.reps, "distanceM": s.distanceM,
                    "seconds": s.seconds as Any, "restSeconds": s.restSeconds as Any, "rpe": s.rpe as Any,
                    "strokesPer25": s.strokesPer25 as Any, "continuous": s.continuous, "note": s.note,
                    "drill": s.drill as Any, "feel": s.feel as Any, "loggedAt": iso(s.loggedAt)
                ]) { $1 }
            },
            "adaptationEvents": store.all(AdaptationEvent.self).map { e in
                base(e.id, e.updatedAt, e.rev, e.deletedAt).merging([
                    "scheduledSessionId": e.scheduledSessionId.uuidString, "createdAt": iso(e.createdAt), "kind": e.kindRaw,
                    "ruleId": e.ruleId, "inputs": e.inputsJSON, "before": e.beforeJSON, "after": e.afterJSON,
                    "message": e.message, "undoneAt": e.undoneAt.map(iso) as Any
                ]) { $1 }
            },
            "recoverySnapshots": store.all(RecoverySnapshot.self).map { r in
                base(r.id, r.updatedAt, r.rev, r.deletedAt).merging([
                    "date": iso(r.date), "source": r.sourceRaw, "score": r.score, "band": r.bandRaw,
                    "hrvMs": r.hrvMs as Any, "restingHR": r.restingHR as Any, "sleepSeconds": r.sleepSeconds as Any
                ]) { $1 }
            },
            "shoulderCheckIns": store.all(ShoulderCheckIn.self).map { s in
                base(s.id, s.updatedAt, s.rev, s.deletedAt).merging([
                    "date": iso(s.date), "pain": s.pain, "note": s.note, "workoutLogId": s.workoutLogId?.uuidString as Any
                ]) { $1 }
            }
        ]
    }

    // MARK: CSV

    /// One CSV per kind of log, deleted rows left out, ready for a spreadsheet.
    func csvFiles(now: Date = .now) throws -> [URL] {
        let stamp = now.formatted(.iso8601.year().month().day())
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chalk-csv-\(stamp)", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let logs = store.all(WorkoutLog.self, sortBy: [SortDescriptor(\.startedAt)]).filter { $0.deletedAt == nil }
        let live = Set(logs.map(\.id))
        let names = Dictionary(uniqueKeysWithValues: store.all(Exercise.self).map { ($0.id, $0.name) })
        let byLog = Dictionary(uniqueKeysWithValues: logs.map { ($0.id, $0) })
        func day(_ id: UUID) -> String { byLog[id].map { iso($0.startedAt) } ?? "" }

        let files: [(String, [String], [[String]])] = [
            ("workouts", ["id", "started_at", "ended_at", "minutes", "name", "kind", "minimum", "entry", "session_rpe", "notes"],
             logs.map { [ $0.id.uuidString, iso($0.startedAt), $0.endedAt.map(iso) ?? "", "\($0.minutes)", $0.name, $0.kindRaw,
                          $0.isMinimum ? "yes" : "no", $0.entryModeRaw, $0.sessionRPE.map(String.init) ?? "", $0.notes ] }),
            ("sets", ["workout_id", "workout_started_at", "exercise", "order", "reps", "weight_lb", "rpe", "warmup", "swapped_from"],
             store.all(SetLog.self, sortBy: [SortDescriptor(\.loggedAt)]).filter { $0.deletedAt == nil && live.contains($0.workoutLogId) }.map {
                 [ $0.workoutLogId.uuidString, day($0.workoutLogId), names[$0.exerciseId] ?? "", "\($0.order)", "\($0.reps)",
                   Format.weight($0.weightLb), $0.rpe.map(Format.rpe) ?? "", $0.isWarmup ? "yes" : "no",
                   $0.substitutedForExerciseId.flatMap { names[$0] } ?? "" ] }),
            ("climbs", ["workout_id", "workout_started_at", "discipline", "grade", "grade_index", "attempts", "sent", "style"],
             store.all(ClimbLog.self, sortBy: [SortDescriptor(\.loggedAt)]).filter { $0.deletedAt == nil && live.contains($0.workoutLogId) }.map {
                 [ $0.workoutLogId.uuidString, day($0.workoutLogId), $0.disciplineRaw, $0.gradeLabel, "\($0.gradeIndex)",
                   "\($0.attempts)", $0.sent ? "yes" : "no", $0.sendStyleRaw ] }),
            ("hangs", ["workout_id", "workout_started_at", "edge_mm", "grip", "load_lb", "hang_s", "rest_s", "reps_planned", "reps_done"],
             store.all(HangLog.self, sortBy: [SortDescriptor(\.loggedAt)]).filter { $0.deletedAt == nil && live.contains($0.workoutLogId) }.map {
                 [ $0.workoutLogId.uuidString, day($0.workoutLogId), "\($0.edgeMm)", $0.gripRaw, Format.weight($0.loadLb),
                   "\($0.hangSeconds)", "\($0.restSeconds)", "\($0.repsPlanned)", "\($0.repsDone)" ] }),
            ("swims", ["workout_id", "workout_started_at", "stroke", "reps", "distance_m", "metres", "seconds", "rest_s", "rpe",
                       "strokes_per_25", "continuous", "note", "drill", "feel"],
             store.all(SwimLog.self, sortBy: [SortDescriptor(\.loggedAt)]).filter { $0.deletedAt == nil && live.contains($0.workoutLogId) }.map {
                 [ $0.workoutLogId.uuidString, day($0.workoutLogId), $0.strokeRaw, "\($0.reps)", "\($0.distanceM)", "\($0.metres)",
                   $0.seconds.map(String.init) ?? "", $0.restSeconds.map(String.init) ?? "", $0.rpe.map(Format.rpe) ?? "",
                   $0.strokesPer25.map(String.init) ?? "", $0.continuous ? "yes" : "no", $0.note,
                   $0.drill ?? "", $0.feel.map(String.init) ?? "" ] }),
            ("recovery", ["date", "source", "score", "band", "sleep_hours", "hrv_ms", "resting_hr"],
             store.all(RecoverySnapshot.self, sortBy: [SortDescriptor(\.date)]).filter { $0.deletedAt == nil }.map {
                 [ iso($0.date), $0.sourceRaw, "\($0.score)", $0.bandRaw, $0.sleepSeconds.map { String(format: "%.2f", $0 / 3600) } ?? "",
                   $0.hrvMs.map { String(format: "%.1f", $0) } ?? "", $0.restingHR.map { String(format: "%.1f", $0) } ?? "" ] }),
            ("shoulder", ["date", "pain", "note", "workout_id"],
             store.all(ShoulderCheckIn.self, sortBy: [SortDescriptor(\.date)]).filter { $0.deletedAt == nil }.map {
                 [ iso($0.date), "\($0.pain)", $0.note, $0.workoutLogId?.uuidString ?? "" ] }),
            ("changes", ["created_at", "rule", "kind", "message", "undone_at"],
             store.all(AdaptationEvent.self, sortBy: [SortDescriptor(\.createdAt)]).filter { $0.deletedAt == nil }.map {
                 [ iso($0.createdAt), $0.ruleId, $0.kindRaw, $0.message, $0.undoneAt.map(iso) ?? "" ] })
        ]

        return try files.map { name, header, rows in
            let text = ([header] + rows).map { $0.map(Self.csvField).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
            let url = folder.appendingPathComponent("\(name).csv")
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        }
    }

    /// RFC 4180: quote fields holding a comma, quote or line break, doubling quotes.
    static func csvField(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private func base(_ id: UUID, _ updatedAt: Date, _ rev: Int?, _ deletedAt: Date?) -> [String: Any] {
        ["id": id.uuidString, "updatedAt": iso(updatedAt), "rev": rev as Any, "deletedAt": deletedAt.map(iso) as Any]
    }

    private func iso(_ date: Date) -> String {
        date.formatted(.iso8601)
    }
}
