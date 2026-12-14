import Foundation
import SwiftData
import ChalkKit

/// The one place views go to read across records or to change them. Views never
/// build fetch descriptors or wire ids together themselves.
@MainActor
struct Store {
    let context: ModelContext
    var calendar: Calendar = WeekMath.calendar()

    // MARK: Generic

    func all<T: PersistentModel>(_ type: T.Type, sortBy: [SortDescriptor<T>] = []) -> [T] {
        (try? context.fetch(FetchDescriptor<T>(sortBy: sortBy))) ?? []
    }

    func save() {
        try? context.save()
    }

    // MARK: Library and plan

    func exercise(_ id: UUID) -> Exercise? {
        var d = FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try? context.fetch(d).first
    }

    func exercises() -> [Exercise] {
        all(Exercise.self, sortBy: [SortDescriptor(\.name)]).filter { $0.deletedAt == nil }
    }

    func plannedSession(_ id: UUID) -> PlannedSession? {
        var d = FetchDescriptor<PlannedSession>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try? context.fetch(d).first
    }

    func activePlan() -> Plan? {
        all(Plan.self, sortBy: [SortDescriptor(\.startDate, order: .reverse)]).first { $0.isActive && $0.deletedAt == nil }
    }

    func weeks(of plan: Plan) -> [PlanWeek] {
        let planId = plan.id
        let d = FetchDescriptor<PlanWeek>(predicate: #Predicate { $0.planId == planId }, sortBy: [SortDescriptor(\.index)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    func sessions(inWeek weekId: UUID) -> [PlannedSession] {
        let d = FetchDescriptor<PlannedSession>(predicate: #Predicate { $0.weekId == weekId }, sortBy: [SortDescriptor(\.order)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    func blocks(of session: PlannedSession) -> [PlannedBlock] {
        let sessionId = session.id
        let d = FetchDescriptor<PlannedBlock>(predicate: #Predicate { $0.sessionId == sessionId }, sortBy: [SortDescriptor(\.order)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    func plannedExercises(of block: PlannedBlock) -> [PlannedExercise] {
        let blockId = block.id
        let d = FetchDescriptor<PlannedExercise>(predicate: #Predicate { $0.blockId == blockId }, sortBy: [SortDescriptor(\.order)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    /// The template week of the active plan that applies to a date.
    func templateWeek(for date: Date) -> PlanWeek? {
        guard let plan = activePlan() else { return nil }
        let weeks = weeks(of: plan)
        guard !weeks.isEmpty else { return nil }
        let index = WeekMath.templateWeekIndex(planStart: plan.startDate, date: date, weekCount: weeks.count, calendar: calendar)
        return weeks[index]
    }

    /// The fallback session that is always one tap away. The active plan's own, when it
    /// has one (a plan from the builder does); otherwise the one an earlier plan left.
    func minimumSession() -> PlannedSession? {
        let minimums = all(PlannedSession.self).filter { $0.kind == .minimum && $0.deletedAt == nil }
        if let plan = activePlan() {
            let weekIds = Set(weeks(of: plan).map(\.id))
            if let own = minimums.first(where: { weekIds.contains($0.weekId) }) { return own }
        }
        return minimums.first
    }

    func prehabTrack() -> PrehabTrack? {
        all(PrehabTrack.self).first { $0.deletedAt == nil }
    }

    func prehabStages(of track: PrehabTrack) -> [PrehabStage] {
        let trackId = track.id
        let d = FetchDescriptor<PrehabStage>(predicate: #Predicate { $0.trackId == trackId }, sortBy: [SortDescriptor(\.index)])
        return (try? context.fetch(d)) ?? []
    }

    func settings() -> AppSettings {
        if let s = all(AppSettings.self).first { return s }
        let s = AppSettings()
        context.insert(s)
        return s
    }

    // MARK: Schedule

    /// Makes sure every session of the template week has a scheduled entry for the
    /// week containing `date`, and returns the week's entries in day order.
    @discardableResult
    func ensureWeekScheduled(containing date: Date) -> [ScheduledSession] {
        let start = WeekMath.weekStart(for: date, calendar: calendar)
        guard let end = calendar.date(byAdding: .day, value: 7, to: start) else { return [] }
        let existing = scheduled(from: start, to: end)

        if let week = templateWeek(for: date) {
            for session in sessions(inWeek: week.id) {
                guard let offset = session.dayOffset,
                      let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
                let sessionId = session.id
                // The same id the server gives this entry, so Claude scheduling it first is no duplicate.
                let id = StableId.scheduled(plannedSessionId: sessionId.uuidString, day: StableId.dayKey(day, calendar: calendar))
                // An entry with that id anywhere (moved, or removed by Claude) means it was already made.
                if scheduledSession(id) != nil || existing.contains(where: { $0.plannedSessionId == sessionId && $0.date == day }) { continue }
                context.insert(ScheduledSession(id: id, plannedSessionId: sessionId, date: day))
            }
            retireOtherPlansEntries(from: start, to: end, activePlanId: week.planId)
            save()
        }
        return scheduled(from: start, to: end)
    }

    /// After a plan change (usually Claude's), the old plan's upcoming entries that have not
    /// happened come off. Done, missed and past entries stay. Mirrors the server.
    private func retireOtherPlansEntries(from start: Date, to end: Date, activePlanId: UUID) {
        let today = calendar.startOfDay(for: .now)
        for entry in scheduled(from: max(start, today), to: end) where entry.status == .planned {
            guard let planned = plannedSession(entry.plannedSessionId), planned.kind != .minimum else { continue }
            let weekId = planned.weekId
            var d = FetchDescriptor<PlanWeek>(predicate: #Predicate { $0.id == weekId })
            d.fetchLimit = 1
            if let week = try? context.fetch(d).first, week.planId != activePlanId {
                entry.deletedAt = .now
                entry.updatedAt = .now
            }
        }
    }

    func scheduled(from start: Date, to end: Date) -> [ScheduledSession] {
        let d = FetchDescriptor<ScheduledSession>(
            predicate: #Predicate { $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\.date)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    func scheduled(on day: Date) -> [ScheduledSession] {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return scheduled(from: start, to: end)
    }

    func scheduledSession(_ id: UUID) -> ScheduledSession? {
        var d = FetchDescriptor<ScheduledSession>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try? context.fetch(d).first
    }

    // MARK: Logs

    func workoutLogs() -> [WorkoutLog] {
        all(WorkoutLog.self, sortBy: [SortDescriptor(\.startedAt, order: .reverse)]).filter { $0.deletedAt == nil }
    }

    func openWorkout() -> WorkoutLog? {
        workoutLogs().first { $0.isOpen }
    }

    func sets(in log: WorkoutLog) -> [SetLog] {
        let logId = log.id
        let d = FetchDescriptor<SetLog>(predicate: #Predicate { $0.workoutLogId == logId }, sortBy: [SortDescriptor(\.order)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    func climbs(in log: WorkoutLog) -> [ClimbLog] {
        let logId = log.id
        let d = FetchDescriptor<ClimbLog>(predicate: #Predicate { $0.workoutLogId == logId }, sortBy: [SortDescriptor(\.order)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    func swims(in log: WorkoutLog) -> [SwimLog] {
        let logId = log.id
        let d = FetchDescriptor<SwimLog>(predicate: #Predicate { $0.workoutLogId == logId }, sortBy: [SortDescriptor(\.order)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    func hangs(in log: WorkoutLog) -> [HangLog] {
        let logId = log.id
        let d = FetchDescriptor<HangLog>(predicate: #Predicate { $0.workoutLogId == logId }, sortBy: [SortDescriptor(\.order)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    /// Past sessions of one exercise, most recent first, for progression and
    /// "last time". Excludes the workout in progress. Sessions run under a
    /// recovery adjustment, and minimum workouts, are marked so P4 can skip them.
    func history(of exerciseId: UUID, excluding logId: UUID?, limit: Int = 6) -> [SessionSets] {
        let adjusted = adjustedLogIds()
        let d = FetchDescriptor<SetLog>(predicate: #Predicate { $0.exerciseId == exerciseId }, sortBy: [SortDescriptor(\.loggedAt, order: .reverse)])
        let sets = ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil && $0.workoutLogId != logId }
        var order: [UUID] = []
        var grouped: [UUID: [SetLog]] = [:]
        for set in sets {
            if grouped[set.workoutLogId] == nil { order.append(set.workoutLogId) }
            grouped[set.workoutLogId, default: []].append(set)
        }
        return order.prefix(limit).map { id in
            SessionSets(sets: (grouped[id] ?? []).sorted { $0.order < $1.order }.map(\.asLogged),
                        wasAdjusted: adjusted.contains(id))
        }
    }

    func adjustedLogIds() -> Set<UUID> {
        let scaledScheduled = Set(activeEvents().filter { $0.kind == .scale }.map(\.scheduledSessionId))
        return Set(workoutLogs().filter { log in
            log.isMinimum || (log.scheduledSessionId.map(scaledScheduled.contains) ?? false)
        }.map(\.id)).union(deloadLogIds())
    }

    func allSets(of exerciseId: UUID, excluding logId: UUID?) -> [LoggedSet] {
        let d = FetchDescriptor<SetLog>(predicate: #Predicate { $0.exerciseId == exerciseId })
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil && $0.workoutLogId != logId }.map(\.asLogged)
    }

    /// The most recent hang set on the same edge and grip, outside this workout.
    func lastHang(edgeMm: Int, grip: Grip, excluding logId: UUID?) -> HangLog? {
        let gripRaw = grip.rawValue
        var d = FetchDescriptor<HangLog>(
            predicate: #Predicate { $0.edgeMm == edgeMm && $0.gripRaw == gripRaw },
            sortBy: [SortDescriptor(\.loggedAt, order: .reverse)])
        d.fetchLimit = 20
        return ((try? context.fetch(d)) ?? []).first { $0.deletedAt == nil && $0.workoutLogId != logId }
    }

    func lastClimb(excluding logId: UUID?) -> ClimbLog? {
        var d = FetchDescriptor<ClimbLog>(sortBy: [SortDescriptor(\.loggedAt, order: .reverse)])
        d.fetchLimit = 10
        return ((try? context.fetch(d)) ?? []).first { $0.deletedAt == nil && $0.workoutLogId != logId }
    }

    // MARK: Changes

    /// Starts a live workout. A scheduled session moves to in progress.
    func startWorkout(planned: PlannedSession, scheduled: ScheduledSession?, isMinimum: Bool, now: Date) -> WorkoutLog {
        let log = WorkoutLog(scheduledSessionId: scheduled?.id, plannedSessionId: planned.id, name: planned.name,
                             kind: planned.kind, startedAt: now, isMinimum: isMinimum, entryMode: .live)
        context.insert(log)
        scheduled?.status = .inProgress
        save()
        return log
    }

    func finish(_ log: WorkoutLog, complete: Bool, sessionRPE: Int?, notes: String, now: Date) {
        log.endedAt = now
        log.sessionRPE = sessionRPE
        log.notes = notes
        log.updatedAt = .now
        if let id = log.scheduledSessionId, let scheduled = scheduledSession(id) {
            scheduled.status = log.isMinimum ? .minimum : (complete ? .done : .partial)
        }
        save()
    }

    /// Soft-deletes a workout and everything logged in it. A scheduled session it
    /// belonged to goes back to planned.
    func delete(_ log: WorkoutLog, now: Date) {
        log.deletedAt = now
        log.updatedAt = now
        for set in sets(in: log) { set.deletedAt = now; set.updatedAt = now }
        for climb in climbs(in: log) { climb.deletedAt = now; climb.updatedAt = now }
        for hang in hangs(in: log) { hang.deletedAt = now; hang.updatedAt = now }
        for swim in swims(in: log) { swim.deletedAt = now; swim.updatedAt = now }
        for item in items(in: log) { item.deletedAt = now; item.updatedAt = now }
        if let id = log.scheduledSessionId, let scheduled = scheduledSession(id) {
            scheduled.status = .planned
        }
        save()
    }

    func softDelete(_ set: SetLog) { set.deletedAt = .now; set.updatedAt = .now; save() }
    func softDelete(_ climb: ClimbLog) { climb.deletedAt = .now; climb.updatedAt = .now; save() }
    func softDelete(_ hang: HangLog) { hang.deletedAt = .now; hang.updatedAt = .now; save() }
    func softDelete(_ swim: SwimLog) { swim.deletedAt = .now; swim.updatedAt = .now; save() }
}

// MARK: - Session steps

/// One thing to do in a live session: an exercise, a climbing block or a
/// hangboard block. Live logging walks these in order.
struct SessionStep: Identifiable {
    enum Kind {
        case exercise(PlannedExercise, Exercise)
        case climb(PlannedBlock)
        case hang(PlannedBlock)
        /// The pool: a session's swim blocks in order, logged as one checklist. Empty for
        /// a swim with no plan behind it.
        case swim([PlannedBlock])
    }

    let id: UUID
    let block: PlannedBlock
    var kind: Kind

    // What today asks for, after any adaptation. Defaults to the plan.
    var targetSets: Int = 0
    var targetRPE: Double?
    var plannedSets: Int = 0
    var plannedRPE: Double?
    /// Climbing blocks: the grade to aim for today.
    var targetGrade: String?
    /// Shown under the title: "Eased from limit", "From Monday".
    var note: String?
    /// Set when a risky exercise was swapped automatically (S2, S3).
    var substitutedFrom: Exercise?
    /// A climbing block eased from limit to volume.
    var eased = false
    /// The pool: what the swim rules changed today, and why (W1 to W8).
    var change: String?
    /// The block phase this step ran under, and what it changed (Phase 8).
    var phase: Phase?
    var phaseFromSets: Int?
    var phaseFromRPE: Double?

    init(id: UUID, block: PlannedBlock, kind: Kind) {
        self.id = id
        self.block = block
        self.kind = kind
        if case .exercise(let planned, _) = kind {
            targetSets = planned.sets
            plannedSets = planned.sets
            targetRPE = planned.rpeTarget
            plannedRPE = planned.rpeTarget
        }
        targetGrade = block.targetGrade
    }

    var isAdjusted: Bool { targetSets != plannedSets || targetRPE != plannedRPE || eased }
    var phaseChanged: Bool { phaseFromSets != nil }

    var title: String {
        switch kind {
        case .exercise(_, let exercise): exercise.name
        case .climb(let block): eased ? "Volume" : block.type.label
        case .hang: "Hangboard"
        case .swim: "Pool"
        }
    }

    var isSwim: Bool {
        if case .swim = kind { return true }
        return false
    }
}

extension Store {
    func steps(for session: PlannedSession) -> [SessionStep] {
        let all = blocks(of: session)
        // Swim blocks next to each other make one pool step, where the first of them sits.
        var steps: [SessionStep] = []
        var pool: [PlannedBlock] = []
        func closePool() {
            guard let first = pool.first else { return }
            var step = SessionStep(id: first.id, block: first, kind: .swim(pool))
            if session.kind != .swim { step.note = "After the lifting" }
            steps.append(step)
            pool = []
        }
        for block in all {
            if block.type == .swim { pool.append(block); continue }
            closePool()
            steps += plainSteps(block)
        }
        closePool()
        return steps
    }

    private func plainSteps(_ block: PlannedBlock) -> [SessionStep] {
        [block].flatMap { block -> [SessionStep] in
            if block.type == .hangboard {
                return [SessionStep(id: block.id, block: block, kind: .hang(block))]
            }
            if block.type.isClimbing {
                return [SessionStep(id: block.id, block: block, kind: .climb(block))]
            }
            return plannedExercises(of: block).compactMap { planned in
                guard let exercise = exercise(planned.exerciseId) else { return nil }
                return SessionStep(id: planned.id, block: block, kind: .exercise(planned, exercise))
            }
        }
    }
}
