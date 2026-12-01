import Foundation
import SwiftData
import ChalkKit

// Phase 8: training blocks. The plan's phase pattern says what each week is for; the
// effect is an overlay on the session's steps, like recovery scaling, so the plan itself
// never changes. A forced deload (B4) is an AdaptationEvent on the week, undoable.

/// Where today sits in the block, and why.
struct BlockState {
    var position: BlockPosition
    /// The B4 event that made this week a deload, when it did.
    var forcedBy: AdaptationEvent?
    /// The week's own phase, set on a template week, overrode the pattern.
    var fromWeek: Bool
    var focus: String?
    var weekStart: Date
}

extension Store {
    /// The id B4 events for a week hang on: weeks have no record of their own.
    func weekEventId(_ weekStart: Date) -> UUID {
        StableId.named("week|\(StableId.dayKey(weekStart, calendar: calendar))")
    }

    func phaseEvent(forWeekOf date: Date) -> AdaptationEvent? {
        let start = WeekMath.weekStart(for: date, calendar: calendar)
        return events(for: weekEventId(start)).last { $0.kind == .phase }
    }

    /// B1 to B4: the phase of the week containing `date`, from the active plan.
    func blockState(on date: Date) -> BlockState? {
        guard let plan = activePlan() else { return nil }
        let start = WeekMath.weekStart(for: date, calendar: calendar)
        var position = Periodization.position(on: date, blockStart: plan.blockStart ?? plan.startDate,
                                              pattern: plan.phases, calendar: calendar)
        var fromWeek = false
        if let week = templateWeek(for: date) {
            if let phase = week.phaseRaw.flatMap(Phase.init(rawValue:)) {
                position.phase = phase
                fromWeek = true
            } else if week.isDeload {
                position.phase = .deload
                fromWeek = true
            }
        }
        var forced: AdaptationEvent?
        if let event = phaseEvent(forWeekOf: date), event.isActive {
            position.phase = .deload
            forced = event
        }
        return BlockState(position: position, forcedBy: forced, fromWeek: fromWeek,
                          focus: plan.focusNote.flatMap { $0.isEmpty ? nil : $0 }, weekStart: start)
    }

    /// B2: the phase's effect on each exercise step. Steps keep what the phase changed so
    /// the live screen can say so; recovery scaling then works from the phase's numbers.
    func applyPhase(_ steps: [SessionStep], on date: Date) -> [SessionStep] {
        guard let phase = blockState(on: date)?.position.phase, phase != .build else { return steps }
        return steps.map { step in
            guard case .exercise(_, let exercise) = step.kind else { return step }
            var step = step
            let adjusted = Periodization.adjust(phase, sets: step.targetSets, rpe: step.targetRPE,
                                                block: step.block.type, area: exercise.pattern.area)
            step.phase = phase
            guard adjusted.sets != step.targetSets || adjusted.rpe != step.targetRPE else { return step }
            step.phaseFromSets = step.targetSets
            step.phaseFromRPE = step.targetRPE
            step.targetSets = adjusted.sets
            step.plannedSets = adjusted.sets
            step.targetRPE = adjusted.rpe
            step.plannedRPE = adjusted.rpe
            return step
        }
    }

    /// Workouts started in a deload week: logged, never used for progression (like P4).
    func deloadLogIds() -> Set<UUID> {
        guard let plan = activePlan() else { return [] }
        // Only weeks inside the block: workouts before it started were never under a phase.
        let blockStart = WeekMath.weekStart(for: plan.blockStart ?? plan.startDate, calendar: calendar)
        var cache: [Date: Bool] = [:]
        return Set(workoutLogs().filter { log in
            let week = WeekMath.weekStart(for: log.startedAt, calendar: calendar)
            guard week >= blockStart else { return false }
            if let hit = cache[week] { return hit }
            let isDeload = blockState(on: log.startedAt)?.position.phase == .deload
            cache[week] = isDeload
            return isDeload
        }.map(\.id))
    }
}

// MARK: - Harder versions (G1, G2)

extension Store {
    /// Sessions logged before a dismissed suggestion may come back.
    static let sessionsAfterDismiss = 3

    func progressionSteps() -> [ProgressionStep] {
        all(ProgressionStep.self, sortBy: [SortDescriptor(\.createdAt)]).filter { $0.deletedAt == nil }
    }

    /// The suggestion Today shows: the oldest one still waiting.
    func pendingStep() -> ProgressionStep? {
        progressionSteps().first { $0.status == .suggested }
    }

    /// The prescription a move is judged against: the active plan's, else its defaults.
    func judgingPrescription(for exercise: Exercise) -> Prescription {
        let d = prescription(for: exercise)
        let planned = activePlannedExercises().first { $0.exerciseId == exercise.id }
        return Prescription(sets: planned?.sets ?? d.sets, repMin: planned?.repMin ?? d.repMin, repMax: planned?.repMax ?? d.repMax,
                            rpeTarget: planned?.rpeTarget ?? d.rpeTarget, increment: exercise.defaultIncrement,
                            progression: planned?.progression ?? d.progression)
    }

    /// Every planned exercise in the active plan, routines included.
    func activePlannedExercises() -> [PlannedExercise] {
        guard let plan = activePlan() else { return [] }
        return weeks(of: plan).flatMap { sessions(inWeek: $0.id) }.flatMap { blocks(of: $0) }.flatMap { plannedExercises(of: $0) }
    }

    /// After a workout: G1 and G2 for each move logged in it. At most one new suggestion
    /// per move; a dismissed one waits for three more sessions of that move.
    func evaluateLadders(after log: WorkoutLog, now: Date = .now) {
        let moved = Set(sets(in: log).map(\.exerciseId))
        let steps = progressionSteps()
        for id in moved {
            guard let exercise = exercise(id), !steps.contains(where: { $0.exerciseId == id && $0.status == .suggested }) else { continue }
            let past = history(of: id, excluding: nil, limit: 8)
            if let dismissed = steps.last(where: { $0.exerciseId == id && $0.status == .dismissed }), let when = dismissed.decidedAt {
                let since = sets(of: id).filter { $0.loggedAt > when }
                guard Set(since.map(\.workoutLogId)).count >= Self.sessionsAfterDismiss else { continue }
            }
            guard let suggestion = Ladder.evaluate(history: past, prescription: judgingPrescription(for: exercise)) else { continue }
            switch suggestion {
            case .stepUp(let sessions, let setCount, let reps, let rpe):
                guard let harder = exercise.harderId.flatMap({ self.exercise($0) }) else { continue }
                let effort = rpe.map { " at RPE \(Format.rpe($0))" } ?? ""
                context.insert(ProgressionStep(exerciseId: id, toExerciseId: harder.id, kind: .up,
                    reason: "\(setCount) × \(reps)\(effort), \(sessions) sessions running. \(exercise.name) has room to get harder.",
                    createdAt: now))
            case .stalled(let short, let of):
                guard let other = exercise.substitutionIds.first.flatMap({ self.exercise($0) })
                        ?? exercise.easierId.flatMap({ self.exercise($0) }) else { continue }
                context.insert(ProgressionStep(exerciseId: id, toExerciseId: other.id, kind: other.id == exercise.easierId ? .down : .sideways,
                    reason: "\(short) of your last \(of) sessions of \(exercise.name) came up short. A different version often gets it moving.",
                    createdAt: now))
            }
        }
        save()
    }

    func sets(of exerciseId: UUID) -> [SetLog] {
        let d = FetchDescriptor<SetLog>(predicate: #Predicate { $0.exerciseId == exerciseId })
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    /// Switches the move in every session of the active plan, routines included. Reps and
    /// sets stay; the weight now climbs by P5 on the new move.
    func accept(_ step: ProgressionStep, now: Date = .now) {
        let changed = activePlannedExercises().filter { $0.exerciseId == step.exerciseId }
        for planned in changed {
            planned.exerciseId = step.toExerciseId
            planned.progressionRaw = ProgressionType.overload.rawValue
            planned.targetLoadLb = nil
            planned.updatedAt = now
        }
        step.changedPlannedExerciseIds = changed.map(\.id)
        step.status = .accepted
        step.decidedAt = now
        step.updatedAt = now
        save()
    }

    func dismiss(_ step: ProgressionStep, now: Date = .now) {
        step.status = .dismissed
        step.decidedAt = now
        step.updatedAt = now
        save()
    }

    /// Puts the old move back where the switch changed it.
    func undo(_ step: ProgressionStep, now: Date = .now) {
        guard step.status == .accepted else { return }
        for id in step.changedPlannedExerciseIds {
            guard let planned = plannedExercise(id), planned.exerciseId == step.toExerciseId else { continue }
            planned.exerciseId = step.exerciseId
            planned.updatedAt = now
        }
        step.status = .undone
        step.decidedAt = now
        step.updatedAt = now
        save()
    }
}
