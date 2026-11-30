#if DEBUG
import Foundation
import SwiftData
import ChalkKit

/// Two weeks of made-up history for screenshots and manual testing. Debug builds
/// only, and only when asked for:
///
///   xcrun simctl spawn booted defaults write co.connor.chalk ChalkDemoHistory -bool YES
@MainActor
enum DemoHistory {
    static func runIfRequested(_ context: ModelContext, now: Date = .now) {
        simulateMissedSweepIfRequested(context)
        guard UserDefaults.standard.bool(forKey: "ChalkDemoHistory") else { return }
        UserDefaults.standard.set(false, forKey: "ChalkDemoHistory")
        let store = Store(context: context)
        guard store.workoutLogs().isEmpty else { return }
        let calendar = store.calendar

        // Last week and the days of this week before today.
        let thisWeek = WeekMath.weekStart(for: now, calendar: calendar)
        guard let lastWeek = calendar.date(byAdding: .day, value: -7, to: thisWeek) else { return }
        var entries = store.ensureWeekScheduled(containing: lastWeek)
        entries += store.ensureWeekScheduled(containing: now)
        let today = calendar.startOfDay(for: now)

        for (n, entry) in entries.enumerated() where entry.date < today {
            guard let planned = store.plannedSession(entry.plannedSessionId) else { continue }
            if n == 3 { entry.status = .missed; continue }
            let start = calendar.date(bySettingHour: 14, minute: 30, second: 0, of: entry.date) ?? entry.date
            let log = WorkoutLog(scheduledSessionId: entry.id, plannedSessionId: planned.id, name: planned.name,
                                 kind: planned.kind, startedAt: start, entryMode: .live)
            log.endedAt = start.addingTimeInterval(TimeInterval(planned.estimatedMinutes * 60))
            log.sessionRPE = 7
            context.insert(log)
            entry.status = .done
            fill(log, planned: planned, store: store, week: entry.date < thisWeek ? 0 : 1)
        }
        store.save()
    }

    /// Runs the missed-session rules as if it were a later day this week, so moves,
    /// merges and drops can be checked without waiting:
    ///
    ///   xcrun simctl spawn booted defaults write co.connor.chalk ChalkDebugSweepDay -int 4
    ///
    /// (0 Monday to 6 Sunday, at 10 am).
    private static func simulateMissedSweepIfRequested(_ context: ModelContext) {
        let key = "ChalkDebugSweepDay"
        guard UserDefaults.standard.object(forKey: key) != nil else { return }
        let day = UserDefaults.standard.integer(forKey: key)
        UserDefaults.standard.removeObject(forKey: key)
        let store = Store(context: context)
        let start = WeekMath.weekStart(for: .now, calendar: store.calendar)
        guard let date = store.calendar.date(byAdding: DateComponents(day: day, hour: 10), to: start) else { return }
        Adapter(store: store).markMissed(now: date)
    }

    private static func fill(_ log: WorkoutLog, planned: PlannedSession, store: Store, week: Int) {
        var order = 0
        for step in store.steps(for: planned) {
            switch step.kind {
            case .exercise(let p, let exercise):
                let base: Double = exercise.isBodyweight ? 20 : 40
                for _ in 0..<p.sets {
                    store.context.insert(SetLog(workoutLogId: log.id, exerciseId: exercise.id, order: order,
                                                reps: week == 0 ? p.repMin + 1 : p.repMax,
                                                weightLb: exercise.defaultIncrement == 0 ? 0 : base + Double(week) * 5,
                                                rpe: p.rpeTarget, plannedExerciseId: p.id,
                                                loggedAt: log.startedAt.addingTimeInterval(TimeInterval(order * 120))))
                    order += 1
                }
            case .climb(let block):
                let system: GradeSystem = block.type == .routes ? .yds : .vScale
                let discipline: ClimbDiscipline = block.type == .routes ? .topRope : .boulder
                let top = block.targetGrade ?? Grades.defaultLabel(system)
                for i in 0..<5 {
                    let grade = Grades.step(top, by: -(i % 3), in: system)
                    store.context.insert(ClimbLog(workoutLogId: log.id, order: order, discipline: discipline, grade: grade,
                                                  attempts: 1 + i % 3, sent: i != 0,
                                                  loggedAt: log.startedAt.addingTimeInterval(TimeInterval(order * 120))))
                    order += 1
                }
            case .hang(let block):
                for set in 0..<(block.sets ?? 1) {
                    store.context.insert(HangLog(workoutLogId: log.id, order: set, edgeMm: block.edgeMm ?? 20, grip: block.grip,
                                                 loadLb: 5, hangSeconds: block.hangSeconds ?? 7, restSeconds: block.restSeconds ?? 3,
                                                 repsPlanned: block.reps ?? 6, repsDone: block.reps ?? 6,
                                                 loggedAt: log.startedAt.addingTimeInterval(TimeInterval(set * 200))))
                }
            }
        }
    }
}
#endif
