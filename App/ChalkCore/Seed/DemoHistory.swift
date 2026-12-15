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
        addSwimsIfRequested(context, now: now)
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

    /// Swim blocks on today's session and a swim-only routine with tests, for checking the
    /// pool screens before the swim library is written (Phase 10, S5):
    ///
    ///   xcrun simctl spawn booted defaults write co.connor.chalk ChalkDemoSwim -bool YES
    private static func addSwimsIfRequested(_ context: ModelContext, now: Date) {
        guard UserDefaults.standard.bool(forKey: "ChalkDemoSwim") else { return }
        UserDefaults.standard.set(false, forKey: "ChalkDemoSwim")
        guard SyncSettings.url == nil else { return }
        UserDefaults.standard.set(true, forKey: presentKey)
        let store = Store(context: context)
        let today = store.calendar.startOfDay(for: now)
        let addSets = { (session: PlannedSession, sets: [SwimSet]) in
            for set in sets {
                store.addBlock(to: session, type: .swim).swimSet = set
            }
        }
        if let entry = store.ensureWeekScheduled(containing: now).first(where: { $0.date == today }),
           let planned = store.plannedSession(entry.plannedSessionId), planned.kind != .minimum {
            addSets(planned, [
                SwimSet(role: .warmup, reps: 1, distanceM: 200, effort: .easy),
                SwimSet(role: .drill, stroke: .drill, reps: 6, distanceM: 50, restSeconds: 20, effort: .easy, drill: "catch-up"),
                SwimSet(role: .main, stroke: .pull, reps: 8, distanceM: 100, restSeconds: 15, effort: .css, gear: [.pullBuoy]),
                SwimSet(role: .cooldown, stroke: .back, reps: 1, distanceM: 100, effort: .easy),
            ])
        }
        if let week = store.editableWeek(now: now) {
            let session = PlannedSession(weekId: week.id, dayOffset: nil, name: "Swim tests", detail: "a 400 and a 200 for CSS",
                                         kind: .swim, intensity: .hard, estimatedMinutes: 40, place: "Commercial gym")
            context.insert(session)
            addSets(session, [
                SwimSet(role: .warmup, reps: 1, distanceM: 300, effort: .easy),
                SwimSet(role: .test, reps: 1, distanceM: 400, effort: .test),
                SwimSet(role: .test, reps: 1, distanceM: 200, effort: .test),
                SwimSet(role: .cooldown, reps: 1, distanceM: 100, effort: .easy),
            ])
        }
        addPastSwims(store, now: now)
        store.save()
    }

    /// Eight weeks of swims for Trends: two a week, the continuous swim growing, a CSS test
    /// (a 400 and a 200) three weeks ago and last week, and a 100 m test with each.
    private static func addPastSwims(_ store: Store, now: Date) {
        let calendar = store.calendar
        let thisWeek = WeekMath.weekStart(for: now, calendar: calendar)
        let testBlocks = [400, 200, 100].map { distance -> PlannedBlock in
            let block = PlannedBlock(sessionId: UUID(), order: 0, type: .swim)
            block.swimSet = SwimSet(role: .test, distanceM: distance, effort: .test)
            store.context.insert(block)
            return block
        }
        for back in 1...8 {
            guard let monday = calendar.date(byAdding: .day, value: -7 * back, to: thisWeek) else { continue }
            for (i, dayOffset) in [1, 4].enumerated() {
                guard let start = calendar.date(byAdding: DateComponents(day: dayOffset, hour: 18), to: monday) else { continue }
                let log = WorkoutLog(name: "Swim", kind: .swim, startedAt: start, entryMode: .quick)
                log.endedAt = start.addingTimeInterval(35 * 60)
                store.context.insert(log)
                let week = 9 - back
                var order = 0
                func add(_ reps: Int, _ distance: Int, seconds: Int? = nil, block: PlannedBlock? = nil, continuous: Bool? = nil,
                         drill: String? = nil, feel: Int? = nil) {
                    let swim = SwimLog(workoutLogId: log.id, plannedBlockId: block?.id, order: order, stroke: drill == nil ? .free : .drill,
                                       reps: reps, distanceM: distance, loggedAt: start.addingTimeInterval(TimeInterval(order * 300)))
                    swim.seconds = seconds
                    swim.continuous = continuous ?? (reps <= 1)
                    swim.drill = drill
                    swim.feel = feel
                    store.context.insert(swim)
                    order += 1
                }
                add(1, 200)
                // The drill rotates; its feel climbs as the weeks go by, with the odd bad day.
                let drills = ["kick-on-side", "catch-up", "six-kick-switch", "front-scull"]
                add(6, 50, continuous: false, drill: drills[(back + i) % drills.count],
                    feel: min(5, max(1, 2 + week / 3 + (back == 3 ? -1 : 0))))
                if i == 1 && (back == 1 || back == 4) {
                    let gain = back == 1 ? 8 : 0
                    add(1, 400, seconds: 560 - gain, block: testBlocks[0])
                    add(1, 200, seconds: 268 - gain / 2, block: testBlocks[1])
                    add(1, 100, seconds: 122 - gain / 2, block: testBlocks[2])
                } else {
                    add(1, 150 + week * 75)
                    add(4, 100, continuous: false)
                }
                add(1, 100)
            }
        }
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
            case .swim:
                continue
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
