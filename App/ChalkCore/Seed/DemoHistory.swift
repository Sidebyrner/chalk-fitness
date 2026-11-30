#if DEBUG
import Foundation
import SwiftData
import ChalkKit

/// Eight weeks of made-up history for screenshots and manual testing: logs, Whoop-style
/// recovery and a few other sports. Debug builds
/// only, and only when asked for:
///
///   xcrun simctl spawn booted defaults write co.connor.chalk ChalkDemoHistory -bool YES
@MainActor
enum DemoHistory {
    /// Set once demo history is written. Sync refuses to run while it is set, so made-up
    /// logs never reach the server; deleting the app clears it along with the data.
    private static let presentKey = "ChalkDemoHistoryPresent"
    static var isPresent: Bool { UserDefaults.standard.bool(forKey: presentKey) }

    static func runIfRequested(_ context: ModelContext, now: Date = .now) {
        simulateMissedSweepIfRequested(context)
        guard UserDefaults.standard.bool(forKey: "ChalkDemoHistory") else { return }
        UserDefaults.standard.set(false, forKey: "ChalkDemoHistory")
        // Never on a device that syncs: its history is real.
        guard SyncSettings.url == nil else { return }
        let store = Store(context: context)
        guard store.workoutLogs().isEmpty else { return }
        UserDefaults.standard.set(true, forKey: presentKey)
        let calendar = store.calendar

        let thisWeek = WeekMath.weekStart(for: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let weeksBack = 8
        var n = 0
        for back in stride(from: weeksBack - 1, through: 0, by: -1) {
            guard let weekStart = calendar.date(byAdding: .day, value: -7 * back, to: thisWeek) else { continue }
            let progress = weeksBack - 1 - back
            // Recovery dips every third week, and fewer sessions get done in those weeks.
            let lowWeek = back % 3 == 1
            for entry in store.ensureWeekScheduled(containing: weekStart) where entry.date < today {
                n += 1
                guard let planned = store.plannedSession(entry.plannedSessionId) else { continue }
                if n % 5 == 3 || (lowWeek && n % 3 == 0) { entry.status = .missed; continue }
                let start = calendar.date(bySettingHour: 14, minute: 30, second: 0, of: entry.date) ?? entry.date
                let log = WorkoutLog(scheduledSessionId: entry.id, plannedSessionId: planned.id, name: planned.name,
                                     kind: planned.kind, startedAt: start, entryMode: .live)
                log.endedAt = start.addingTimeInterval(TimeInterval(planned.estimatedMinutes * 60))
                log.sessionRPE = 7
                context.insert(log)
                entry.status = .done
                fill(log, planned: planned, store: store, week: progress)
            }
            for d in 0..<7 {
                guard let day = calendar.date(byAdding: .day, value: d, to: weekStart), day <= today else { continue }
                let score = (lowWeek ? 42 : 70) + (d * 7 + back * 3) % 20 - 8
                let band = score >= 67 ? "green" : score <= 33 ? "red" : "yellow"
                let snap = RecoverySnapshot(id: StableId.named("demo|recovery|\(StableId.dayKey(day, calendar: calendar))"),
                                            date: day, source: "whoop", score: score, band: band)
                snap.sleepSeconds = Double(6 * 3600 + (d * 1700) % 7200)
                context.insert(snap)
            }
            // A Sunday run most weeks, and one day snowboarding.
            if back % 4 != 2, let sunday = calendar.date(byAdding: DateComponents(day: 6, hour: 10), to: weekStart), sunday < now {
                demoActivity(context, sport: "run", name: "Sunday run", start: sunday, minutes: 35 + back * 2, distanceM: 6500, sources: ["health", "strava"])
            }
            if back == 2, let saturday = calendar.date(byAdding: DateComponents(day: 5, hour: 9), to: weekStart) {
                demoActivity(context, sport: "snowboard", name: "Laps at the hill", start: saturday, minutes: 190, distanceM: nil, sources: ["strava", "whoop"])
            }
        }
        store.save()
    }

    private static func demoActivity(_ context: ModelContext, sport: String, name: String, start: Date, minutes: Int, distanceM: Double?, sources: [String]) {
        let a = Activity(id: StableId.named("demo|activity|\(start.timeIntervalSince1970)"), sport: sport, startAt: start,
                         endAt: start.addingTimeInterval(TimeInterval(minutes * 60)))
        a.sportFamily = Sports.family(sport)
        a.name = name
        a.distanceM = distanceM
        a.sources = sources
        a.strain = sources.contains("whoop") ? 12.4 : nil
        a.avgHR = 142
        a.maxHR = 174
        if sources.contains("whoop") {
            // A share of the time in each of Whoop's zones 0 to 5.
            a.hrZoneSeconds = [0.05, 0.2, 0.35, 0.25, 0.12, 0.03].map { Int($0 * Double(minutes * 60)) }
        }
        context.insert(a)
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
                                                reps: week % 2 == 0 ? p.repMin + 1 : p.repMax,
                                                weightLb: exercise.defaultIncrement == 0 ? 0 : base + Double(week / 2) * exercise.defaultIncrement,
                                                rpe: p.rpeTarget, plannedExerciseId: p.id,
                                                loggedAt: log.startedAt.addingTimeInterval(TimeInterval(order * 120))))
                    order += 1
                }
            case .climb(let block):
                let system: GradeSystem = block.type == .routes ? .yds : .vScale
                let discipline: ClimbDiscipline = block.type == .routes ? .topRope : .boulder
                let top = Grades.step(block.targetGrade ?? Grades.defaultLabel(system), by: week / 3 - 2, in: system)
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
