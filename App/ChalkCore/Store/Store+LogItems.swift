import Foundation
import SwiftData
import ChalkKit

// Changes made to one workout while doing it: a move added, swapped or skipped.
// They are stored per workout as WorkoutLogItems and never touch the plan, the same
// way adaptation events don't. An added move becomes a step backed by a PlannedExercise
// and PlannedBlock built from the item and never inserted, so live logging treats it
// like any planned exercise. Sets link to it by the item's id.

extension Store {
    func items(in log: WorkoutLog) -> [WorkoutLogItem] {
        let id = log.id
        let d = FetchDescriptor<WorkoutLogItem>(predicate: #Predicate { $0.workoutLogId == id },
                                                sortBy: [SortDescriptor(\.order)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    /// The workout as changed: skipped steps drop out, added moves join before the cool-down.
    func overlay(_ steps: [SessionStep], for log: WorkoutLog) -> [SessionStep] {
        let items = items(in: log)
        guard !items.isEmpty else { return steps }
        let skipped = Set(items.filter { $0.kind == .skip }.compactMap(\.replacesStepId))
        var result = steps.filter { !skipped.contains($0.id) }
        for item in items where item.kind == .add {
            guard let step = addedStep(item, log: log) else { continue }
            if step.block.type == .cooldown {
                result.append(step)
            } else {
                // Added moves go before the cool-down and the pool.
            result.insert(step, at: result.firstIndex { $0.block.type == .cooldown || $0.isSwim } ?? result.count)
            }
        }
        return result
    }

    /// The step for an added move. Not inserted: the item is the record.
    func addedStep(_ item: WorkoutLogItem, log: WorkoutLog) -> SessionStep? {
        guard let exerciseId = item.exerciseId, let exercise = exercise(exerciseId) else { return nil }
        let defaults = prescription(for: exercise)
        let block = PlannedBlock(id: item.id, sessionId: log.plannedSessionId ?? log.id, order: 0,
                                 type: Self.blockType(for: defaults.role))
        let planned = PlannedExercise(id: item.id, blockId: block.id, order: item.order, exerciseId: exercise.id,
                                      sets: item.sets, repMin: item.repMin, repMax: item.repMax,
                                      rpeTarget: item.rpeTarget, restSeconds: item.restSeconds,
                                      progression: defaults.progression)
        var step = SessionStep(id: item.id, block: block, kind: .exercise(planned, exercise))
        // In a workout built from nothing every move was added, so saying so adds nothing.
        if log.plannedSessionId != nil { step.note = "Added today" }
        return step
    }

    /// Adds moves to a workout in progress, each with its usual sets and reps.
    @discardableResult
    func addItems(_ exercises: [Exercise], to log: WorkoutLog, now: Date = .now) -> [WorkoutLogItem] {
        var order = (items(in: log).map(\.order).max() ?? -1) + 1
        let added = exercises.map { exercise in
            let p = prescription(for: exercise)
            let item = WorkoutLogItem(workoutLogId: log.id, kind: .add, order: order, exerciseId: exercise.id,
                                      sets: p.sets, repMin: p.repMin, repMax: p.repMax, rpeTarget: p.rpeTarget,
                                      restSeconds: p.restSeconds)
            order += 1
            item.updatedAt = now
            context.insert(item)
            return item
        }
        save()
        return added
    }

    /// Takes a step out of today's workout. An added move is removed; a planned one is skipped.
    func skip(stepId: UUID, in log: WorkoutLog, now: Date = .now) {
        let items = items(in: log)
        if let added = items.first(where: { $0.id == stepId && $0.kind == .add }) {
            added.deletedAt = now
            added.updatedAt = now
        } else if !items.contains(where: { $0.kind == .skip && $0.replacesStepId == stepId }) {
            let order = (items.map(\.order).max() ?? -1) + 1
            let item = WorkoutLogItem(workoutLogId: log.id, kind: .skip, order: order, exerciseId: nil, replacesStepId: stepId)
            item.updatedAt = now
            context.insert(item)
        }
        save()
    }

    /// Records a swap so a resumed workout keeps it. Nil clears it.
    func recordSwap(stepId: UUID, to exerciseId: UUID?, in log: WorkoutLog, now: Date = .now) {
        let items = items(in: log)
        let existing = items.first { $0.kind == .swap && $0.replacesStepId == stepId }
        if let exerciseId {
            let item = existing ?? {
                let order = (items.map(\.order).max() ?? -1) + 1
                let item = WorkoutLogItem(workoutLogId: log.id, kind: .swap, order: order, exerciseId: exerciseId, replacesStepId: stepId)
                context.insert(item)
                return item
            }()
            item.exerciseId = exerciseId
            item.updatedAt = now
        } else if let existing {
            existing.deletedAt = now
            existing.updatedAt = now
        }
        save()
    }

    /// Swaps recorded for a workout, by step.
    func swaps(in log: WorkoutLog) -> [UUID: UUID] {
        var result: [UUID: UUID] = [:]
        for item in items(in: log) where item.kind == .swap {
            if let step = item.replacesStepId, let exercise = item.exerciseId { result[step] = exercise }
        }
        return result
    }

    // MARK: Workouts from nothing

    /// A workout with no plan behind it. Its moves are all added items.
    func startUnplanned(name: String = "Workout", now: Date) -> WorkoutLog {
        let log = WorkoutLog(name: name, kind: .lift, startedAt: now, entryMode: .live)
        context.insert(log)
        save()
        return log
    }

    /// Open climbing: a climbing workout with no plan behind it, logged climb by climb.
    func startOpenClimbing(now: Date) -> WorkoutLog {
        let log = WorkoutLog(name: "Open climbing", kind: .climb, startedAt: now, entryMode: .live)
        context.insert(log)
        save()
        return log
    }

    /// The one step of an unplanned climbing workout: open climbing. The block is built
    /// from the workout's id, never inserted, so climbs keep pointing at it after a relaunch.
    func openClimbingSteps(for log: WorkoutLog) -> [SessionStep] {
        let block = PlannedBlock(id: log.id, sessionId: log.id, order: 0, type: .openClimb,
                                 notes: "Climb what you like. Log each climb as you finish it.")
        return [SessionStep(id: block.id, block: block, kind: .climb(block))]
    }

    /// The session a live workout walks: its planned session, or for an unplanned
    /// workout a stand-in carrying the workout's name, never inserted.
    func liveSession(for log: WorkoutLog) -> PlannedSession {
        if let id = log.plannedSessionId, let planned = plannedSession(id) { return planned }
        return PlannedSession(id: log.id, weekId: log.id, dayOffset: nil, name: log.name, kind: log.kind,
                              intensity: .moderate, estimatedMinutes: 45)
    }

    /// Sessions you can start any day: this week's training days, then the ones off the week.
    func startableSessions(now: Date = .now) -> [PlannedSession] {
        guard let week = editableWeek(now: now) else { return [] }
        return trainingSessions(inWeek: week.id)
    }

    // MARK: Save as a session

    /// Turns a finished workout into a session in the plan, off the week until you give it
    /// a day. Each move keeps the sets you did, the range of reps and your top weight.
    /// Climbs and hangs are not carried over.
    @discardableResult
    func saveAsSession(_ log: WorkoutLog, name: String, now: Date = .now) -> PlannedSession? {
        guard let week = editableWeek(now: now) else { return nil }
        var order: [UUID] = []
        var done: [UUID: [SetLog]] = [:]
        for set in sets(in: log).sorted(by: { $0.order < $1.order }) {
            if done[set.exerciseId] == nil { order.append(set.exerciseId) }
            done[set.exerciseId, default: []].append(set)
        }
        let exercises = order.compactMap { exercise($0) }
        guard !exercises.isEmpty else { return nil }
        let session = addSession(toWeek: week.id, day: nil, now: now)
        session.name = name
        session.kindRaw = log.kindRaw
        if log.minutes > 0 { session.estimatedMinutes = max(10, log.minutes) }
        for planned in addMoves(exercises, to: session, now: now) {
            let sets = done[planned.exerciseId] ?? []
            guard !sets.isEmpty else { continue }
            let reps = sets.map(\.reps)
            planned.sets = sets.count
            planned.repMin = reps.min() ?? planned.repMin
            planned.repMax = max(planned.repMin, reps.max() ?? planned.repMax)
            let top = sets.map(\.weightLb).max() ?? 0
            planned.targetLoadLb = top > 0 ? top : nil
            planned.updatedAt = now
        }
        session.updatedAt = now
        save()
        return session
    }
}
