import Foundation
import Observation
import ChalkKit

/// Everything a live session needs: which step you are on, the sets not yet
/// ticked, the rest timer, swaps, and the hangboard timer. Writes go straight to
/// SwiftData through Store, so a killed app resumes where it stopped.
@Observable
@MainActor
final class LiveSessionModel: Identifiable {
    let id: UUID
    @ObservationIgnored let store: Store
    let log: WorkoutLog
    let planned: PlannedSession
    /// The steps as planned (after adaptation), before today's own changes.
    @ObservationIgnored private let baseSteps: [SessionStep]
    /// What you are doing: the plan with moves added, swapped or skipped today.
    private(set) var steps: [SessionStep]

    var index = 0 { didSet { if index != oldValue { publishActivity() } } }
    /// Bumped after every write so views re-read logged sets.
    private(set) var revision = 0 { didSet { publishActivity() } }

    // Rest timer
    private(set) var restEndsAt: Date? { didSet { if restEndsAt != oldValue { publishActivity() } } }
    private(set) var restLength: TimeInterval = 0
    private(set) var restFinished = 0
    /// The set just ticked that beat every earlier one, shown once as "Best yet".
    private(set) var bestYet: BestYet?

    struct BestYet: Equatable, Identifiable {
        let id = UUID()
        let stepId: UUID
        let text: String
    }

    // Exercise state
    // Not tracked: drafts are created lazily while a view reads them. Every real
    // change bumps `revision`, which is what views observe.
    @ObservationIgnored private var swaps: [UUID: UUID] = [:]
    @ObservationIgnored private var drafts: [UUID: [SetDraft]] = [:]

    // Hangboard state
    private(set) var hangStartedAt: Date?
    private(set) var hangBlockId: UUID?
    var hangLoad: [UUID: Double] = [:]
    private var hangTask: Task<Void, Never>?
    private var restTask: Task<Void, Never>?

    init(store: Store, log: WorkoutLog, planned: PlannedSession, steps: [SessionStep]) {
        self.id = log.id
        self.store = store
        self.log = log
        self.planned = planned
        self.baseSteps = steps
        self.steps = store.overlay(steps, for: log)
        restoreSwaps()
        index = firstUntouchedIndex()
        LiveActivityRouter.register(self)
        publishActivity()
        WidgetPublisher.publish(store: store)
    }

    var current: SessionStep? { steps.indices.contains(index) ? steps[index] : nil }
    var isLastStep: Bool { index >= steps.count - 1 }

    func go(to newIndex: Int) {
        index = min(max(0, newIndex), max(0, steps.count - 1))
    }

    // MARK: Progress

    func isTouched(_ step: SessionStep) -> Bool {
        _ = revision
        switch step.kind {
        case .exercise: return !loggedSets(step).isEmpty
        case .climb(let block):
            // Climbs from before schema 6 carry no block; they count for any climbing step.
            return store.climbs(in: log).contains { $0.plannedBlockId == block.id || $0.plannedBlockId == nil }
        case .hang: return !store.hangs(in: log).isEmpty
        case .swim(let blocks):
            let ids = Set(blocks.map(\.id))
            return store.swims(in: log).contains { blocks.isEmpty || $0.plannedBlockId.map(ids.contains) == true }
        }
    }

    /// A swim after a lift never makes the session partial (DECISIONS.md, Swimming 3).
    /// A swim-only workout is complete once every planned set is logged.
    var isComplete: Bool {
        let counted = steps.filter { !$0.isSwim }
        if counted.isEmpty { return !steps.isEmpty && steps.allSatisfy(isSwimDone) }
        return counted.allSatisfy(isTouched)
    }

    /// Every planned set in a pool step logged; an unplanned swim once anything is.
    func isSwimDone(_ step: SessionStep) -> Bool {
        guard case .swim(let blocks) = step.kind else { return isTouched(step) }
        if blocks.isEmpty { return isTouched(step) }
        return blocks.allSatisfy { swim(for: $0) != nil }
    }

    private func firstUntouchedIndex() -> Int {
        steps.firstIndex { !isTouched($0) } ?? 0
    }

    // MARK: Exercises

    /// The exercise actually being done on this step, after any swap.
    func exercise(for step: SessionStep) -> Exercise? {
        guard case .exercise(_, let current) = step.kind else { return nil }
        if let swapped = swaps[step.id], let exercise = store.exercise(swapped) { return exercise }
        return current
    }

    /// The exercise the plan wrote, before any swap, automatic or by hand.
    func original(for step: SessionStep) -> Exercise? {
        guard case .exercise(_, let current) = step.kind else { return nil }
        return step.substitutedFrom ?? current
    }

    func isSwapped(_ step: SessionStep) -> Bool {
        guard let original = original(for: step), let current = exercise(for: step) else { return false }
        return original.id != current.id
    }

    /// True when the swap was made by the shoulder rules rather than by hand.
    func isAutoSwapped(_ step: SessionStep) -> Bool {
        step.substitutedFrom != nil && swaps[step.id] == nil
    }

    func substitutes(for step: SessionStep) -> [Exercise] {
        guard let original = original(for: step) else { return [] }
        return original.substitutionIds.compactMap(store.exercise)
    }

    /// Swaps to a substitute, or back to the original when `exerciseId` is nil.
    /// Sets already logged for the step keep the exercise they were logged as.
    func swap(_ step: SessionStep, to exerciseId: UUID?) {
        let target = exerciseId ?? original(for: step)?.id
        swaps[step.id] = target
        drafts[step.id] = nil
        // Stored against what the step shows unswapped, which may be an automatic substitute.
        var shown: UUID?
        if case .exercise(_, let exercise) = step.kind { shown = exercise.id }
        store.recordSwap(stepId: step.id, to: target == shown ? nil : target, in: log)
        revision += 1
    }

    private func restoreSwaps() {
        let recorded = store.swaps(in: log)
        for step in steps {
            if let exercise = recorded[step.id] {
                swaps[step.id] = exercise
            } else if let substituted = store.sets(in: log).first(where: { $0.plannedExerciseId == step.id && $0.substitutedForExerciseId != nil }) {
                swaps[step.id] = substituted.exerciseId
            }
        }
    }

    // MARK: Changing today

    /// Adds moves to today's workout and goes to the first of them.
    func addMoves(_ exercises: [Exercise]) {
        guard !exercises.isEmpty else { return }
        let added = store.addItems(exercises, to: log)
        refreshSteps()
        if let first = added.first, let i = steps.firstIndex(where: { $0.id == first.id }) { go(to: i) }
    }

    /// True when the step can come out of today's workout: nothing logged on it yet.
    func canSkip(_ step: SessionStep) -> Bool { !isTouched(step) }

    /// Takes a step out of today's workout. The plan keeps it.
    func skip(_ step: SessionStep) {
        guard canSkip(step), let at = steps.firstIndex(where: { $0.id == step.id }) else { return }
        store.skip(stepId: step.id, in: log)
        drafts[step.id] = nil
        swaps[step.id] = nil
        refreshSteps()
        index = min(at, max(0, steps.count - 1))
    }

    func isAdded(_ step: SessionStep) -> Bool { !baseSteps.contains { $0.id == step.id } }

    private func refreshSteps() {
        steps = store.overlay(baseSteps, for: log)
        index = min(index, max(0, steps.count - 1))
        revision += 1
    }

    func loggedSets(_ step: SessionStep) -> [SetLog] {
        _ = revision
        return store.sets(in: log).filter { $0.plannedExerciseId == step.id }
    }

    func prescription(_ step: SessionStep) -> Prescription? {
        guard case .exercise(let planned, _) = step.kind, let exercise = exercise(for: step) else { return nil }
        return Prescription(sets: planned.sets, repMin: planned.repMin, repMax: planned.repMax,
                            rpeTarget: planned.rpeTarget, increment: exercise.defaultIncrement,
                            startingWeight: planned.targetLoadLb, progression: planned.progression)
    }

    func suggestion(_ step: SessionStep) -> LoadSuggestion? {
        guard let exercise = exercise(for: step), let p = prescription(step) else { return nil }
        let history = store.history(of: exercise.id, excluding: log.id)
        let suggested = Progression.suggest(history: history, prescription: p)
        // B2: a deload week keeps last week's weight; fewer sets and easier effort do the work.
        if step.phase == .deload, let last = history.first?.working.map(\.weight).max() {
            return LoadSuggestion(weight: last, reps: p.repMin, reason: .repeatLoad)
        }
        return suggested
    }

    func lastTime(_ step: SessionStep) -> SessionSets? {
        guard let exercise = exercise(for: step) else { return nil }
        return store.history(of: exercise.id, excluding: log.id, limit: 1).first
    }

    /// Pending sets for a step, created from the suggestion the first time asked.
    func pending(_ step: SessionStep) -> [SetDraft] {
        _ = revision
        if let existing = drafts[step.id] { return existing }
        guard case .exercise(let planned, _) = step.kind else { return [] }
        let count = max(0, step.targetSets - loggedSets(step).count)
        let s = suggestion(step)
        let draft = SetDraft(weight: s?.weight ?? planned.targetLoadLb ?? 0, reps: s?.reps ?? planned.repMin, rpe: step.targetRPE)
        let list = Array(repeating: draft, count: count)
        drafts[step.id] = list
        return list
    }

    func updateDraft(_ step: SessionStep, at i: Int, to value: SetDraft) {
        var list = pending(step)
        guard list.indices.contains(i) else { return }
        list[i] = value
        // A changed weight carries to the sets after it, which is nearly always what you want.
        for j in list.indices where j > i { list[j].weight = value.weight }
        drafts[step.id] = list
        revision += 1
    }

    func tick(_ step: SessionStep, draftAt i: Int, now: Date = .now) {
        guard case .exercise(let planned, _) = step.kind, let exercise = exercise(for: step), let original = original(for: step) else { return }
        var list = pending(step)
        guard list.indices.contains(i) else { return }
        let draft = list.remove(at: i)
        drafts[step.id] = list
        // Against everything before, this workout's earlier sets included, so only the
        // set that moves the record forward is called one.
        let earlier = store.allSets(of: exercise.id, excluding: log.id) + store.sets(in: log).filter { $0.exerciseId == exercise.id }.map(\.asLogged)
        if Records.isRepRecord(LoggedSet(reps: draft.reps, weight: draft.weight), history: earlier) {
            bestYet = BestYet(stepId: step.id, text: "Best yet: \(recordText(draft, exercise)).")
        } else if bestYet?.stepId == step.id {
            bestYet = nil
        }
        let set = SetLog(workoutLogId: log.id, exerciseId: exercise.id, order: nextOrder(), reps: draft.reps,
                         weightLb: draft.weight, rpe: draft.rpe, plannedExerciseId: planned.id,
                         substitutedForExerciseId: exercise.id == original.id ? nil : original.id, loggedAt: now)
        store.context.insert(set)
        store.save()
        revision += 1
        startRest(seconds: planned.restSeconds, now: now)
    }

    /// Unticks a logged set: it goes back to the top of the pending list.
    func untick(_ step: SessionStep, _ set: SetLog) {
        var list = pending(step)
        list.insert(SetDraft(weight: set.weightLb, reps: set.reps, rpe: set.rpe), at: 0)
        drafts[step.id] = list
        store.softDelete(set)
        revision += 1
    }

    func update(_ set: SetLog, to value: SetDraft) {
        set.weightLb = value.weight
        set.reps = value.reps
        set.rpe = value.rpe
        set.updatedAt = .now
        store.save()
        revision += 1
    }

    func addSet(_ step: SessionStep) {
        var list = pending(step)
        let template = list.last
            ?? loggedSets(step).last.map { SetDraft(weight: $0.weightLb, reps: $0.reps, rpe: $0.rpe) }
            ?? SetDraft(weight: 0, reps: 8, rpe: nil)
        list.append(template)
        drafts[step.id] = list
        revision += 1
    }

    func removeDraft(_ step: SessionStep, at i: Int) {
        var list = pending(step)
        guard list.indices.contains(i) else { return }
        list.remove(at: i)
        drafts[step.id] = list
        revision += 1
    }

    private func recordText(_ set: SetDraft, _ exercise: Exercise) -> String {
        if exercise.measure == .seconds {
            return set.weight > 0 ? "\(set.reps) s at \(Format.load(set.weight, bodyweight: exercise.isBodyweight))" : "\(set.reps) s"
        }
        if set.weight == 0 { return "\(set.reps) reps" }
        return "\(set.reps) × \(Format.load(set.weight, bodyweight: exercise.isBodyweight))"
    }

    /// True when this set would beat every earlier set of the exercise on weight and reps together.
    func isRecord(_ step: SessionStep, _ value: SetDraft) -> Bool {
        guard let exercise = exercise(for: step) else { return false }
        let history = store.allSets(of: exercise.id, excluding: log.id)
        return Records.isRepRecord(LoggedSet(reps: value.reps, weight: value.weight), history: history)
    }

    private func nextOrder() -> Int {
        (store.sets(in: log).map(\.order).max() ?? -1) + 1
    }

    // MARK: Rest timer

    func startRest(seconds: Int, now: Date = .now) {
        guard seconds > 0 else { return }
        let end = now.addingTimeInterval(TimeInterval(seconds))
        // Length first: setting the end publishes the Live Activity, which reads both.
        restLength = TimeInterval(seconds)
        restEndsAt = end
        restTask?.cancel()
        restTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.restEndsAt == end else { return }
            self.restFinished += 1
            self.restEndsAt = nil
        }
    }

    func skipRest() {
        restTask?.cancel()
        restEndsAt = nil
    }

    func addRest(_ seconds: Int) {
        guard let end = restEndsAt else { return }
        let remaining = Int(end.timeIntervalSinceNow) + seconds
        startRest(seconds: max(1, remaining))
    }

    // MARK: Climbing

    func climbs() -> [ClimbLog] {
        _ = revision
        return store.climbs(in: log)
    }

    func logClimb(discipline: ClimbDiscipline, grade: String, attempts: Int, sent: Bool, block: PlannedBlock? = nil, now: Date = .now) {
        let order = (store.climbs(in: log).map(\.order).max() ?? -1) + 1
        let climb = ClimbLog(workoutLogId: log.id, order: order, discipline: discipline, grade: grade,
                             attempts: attempts, sent: sent, loggedAt: now)
        climb.plannedBlockId = block?.id
        store.context.insert(climb)
        store.save()
        revision += 1
        // Self-paced circuits: the last problem of a round starts the rest between rounds.
        if let block, block.type == .circuit, block.circuitStyle == .rounds {
            let circuit = block.circuit
            let position = circuit.position(logged: climbs(in: block).count)
            if position.roundDone && !position.finished { startRest(seconds: circuit.roundRestSeconds, now: now) }
        }
    }

    /// Climbs logged in one block of this workout.
    func climbs(in block: PlannedBlock) -> [ClimbLog] {
        _ = revision
        return store.climbs(in: log).filter { $0.plannedBlockId == block.id }
    }

    // MARK: Circuit clock (on the minute and timed circuits)

    private(set) var circuitStartedAt: Date?
    private(set) var circuitBlockId: UUID?

    func startCircuit(_ block: PlannedBlock, now: Date = .now) {
        skipRest()
        circuitStartedAt = now
        circuitBlockId = block.id
    }

    func stopCircuit() {
        circuitStartedAt = nil
        circuitBlockId = nil
    }

    func delete(_ climb: ClimbLog) {
        store.softDelete(climb)
        revision += 1
    }

    // MARK: Hangboard

    func hangs() -> [HangLog] {
        _ = revision
        return store.hangs(in: log)
    }

    func hangProtocol(_ block: PlannedBlock) -> HangProtocol {
        HangProtocol(hangSeconds: block.hangSeconds ?? 7, restSeconds: block.restSeconds ?? 3, reps: block.reps ?? 6)
    }

    /// Load for the next set: what you chose, else progression from the last
    /// session on this edge and grip, else the plan.
    func load(for block: PlannedBlock) -> Double {
        if let chosen = hangLoad[block.id] { return chosen }
        if let last = store.lastHang(edgeMm: block.edgeMm ?? 20, grip: block.grip, excluding: log.id) {
            return HangProtocol.nextLoad(current: last.loadLb, completedEverything: last.repsDone >= last.repsPlanned)
        }
        return block.loadLb ?? 0
    }

    func lastHangSummary(_ block: PlannedBlock) -> String? {
        guard let last = store.lastHang(edgeMm: block.edgeMm ?? 20, grip: block.grip, excluding: log.id) else { return nil }
        let load = Format.load(last.loadLb, bodyweight: true)
        let done = last.repsDone >= last.repsPlanned
        return done
            ? "Last time: \(load), every rep done. Up 5 lb today."
            : "Last time: \(load), \(last.repsDone) of \(last.repsPlanned) reps. Same load today."
    }

    var isHanging: Bool { hangStartedAt != nil }

    func startHang(_ block: PlannedBlock, now: Date = .now) {
        skipRest()
        hangLoad[block.id] = load(for: block)
        hangStartedAt = now
        hangBlockId = block.id
        let total = hangProtocol(block).totalSeconds
        hangTask?.cancel()
        hangTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(total))
            guard !Task.isCancelled, let self, self.hangBlockId == block.id else { return }
            self.finishHang(block, at: now.addingTimeInterval(TimeInterval(total)))
        }
    }

    /// Ends the set now. Completed reps are what the timer says you finished.
    func stopHang(_ block: PlannedBlock, now: Date = .now) {
        hangTask?.cancel()
        finishHang(block, at: now)
    }

    func cancelHang() {
        hangTask?.cancel()
        hangStartedAt = nil
        hangBlockId = nil
    }

    private func finishHang(_ block: PlannedBlock, at end: Date) {
        guard let started = hangStartedAt else { return }
        let proto = hangProtocol(block)
        let done = proto.phase(atElapsed: end.timeIntervalSince(started)).completedReps(of: proto.reps)
        hangStartedAt = nil
        hangBlockId = nil
        guard done > 0 else { return }
        let order = (store.hangs(in: log).map(\.order).max() ?? -1) + 1
        store.context.insert(HangLog(workoutLogId: log.id, order: order, edgeMm: block.edgeMm ?? 20, grip: block.grip,
                                     loadLb: load(for: block), hangSeconds: proto.hangSeconds, restSeconds: proto.restSeconds,
                                     repsPlanned: proto.reps, repsDone: done, loggedAt: end))
        store.save()
        revision += 1
        if hangs().count < (block.sets ?? 1) {
            startRest(seconds: block.setRestSeconds ?? 180, now: end)
        }
    }

    func delete(_ hang: HangLog) {
        store.softDelete(hang)
        revision += 1
    }

    // MARK: Swims

    func swims() -> [SwimLog] {
        _ = revision
        return store.swims(in: log)
    }

    /// The set logged against a planned swim block, if any.
    func swim(for block: PlannedBlock) -> SwimLog? {
        swims().last { $0.plannedBlockId == block.id }
    }

    func logSwimAsPlanned(_ block: PlannedBlock) {
        store.logSwimAsPlanned(block, in: log)
        revision += 1
    }

    /// Saves the editor's set: changes the logged one, or adds one against the block (or none).
    func saveSwim(_ draft: SwimDraft, block: PlannedBlock?, existing: SwimLog?) {
        if let existing {
            store.update(existing, with: draft)
        } else {
            store.addSwim(draft, block: block, in: log)
        }
        revision += 1
    }

    /// How a logged drill felt; nil clears it.
    func setFeel(_ feel: Int?, on swim: SwimLog) {
        store.setFeel(feel, on: swim)
        revision += 1
    }

    func delete(_ swim: SwimLog) {
        store.softDelete(swim)
        revision += 1
    }

    var css: Double? {
        _ = revision
        return store.css(in: log)
    }

    // MARK: Finish

    func finish(sessionRPE: Int?, notes: String, shoulderPain: Int?) {
        hangTask?.cancel()
        restTask?.cancel()
        let now = Date.now
        store.finish(log, complete: isComplete, sessionRPE: sessionRPE, notes: notes, now: now)
        updateShoulder(pain: shoulderPain, now: now)
        // G1, G2: did any move earn a harder version, or stall?
        store.evaluateLadders(after: log, now: now)
        SessionLiveActivity.end(logId: log.id, finished: true, summary: summaryState(now: now))
        // The day counts now: today's nudges and the morning-after notice go.
        Task { [store] in await Reminders.dayChanged(store: store, now: now) }
    }

    /// What the Live Activity shows once the workout is saved: the streak, the time and
    /// what was logged, with no timer or buttons left running.
    private func summaryState(now: Date) -> SessionActivityAttributes.ContentState {
        let minutes = max(1, Int(now.timeIntervalSince(log.startedAt) / 60))
        let streak = StreakStatus.make(store: store, now: now).count
        let sets = store.sets(in: log).filter { !$0.isWarmup }.count
        let climbs = store.climbs(in: log).count
        let metres = store.swims(in: log).reduce(0) { $0 + $1.metres }
        var parts = ["Done in \(Format.minutes(minutes))"]
        if sets > 0 { parts.append(sets == 1 ? "1 set" : "\(sets) sets") }
        if climbs > 0 { parts.append(climbs == 1 ? "1 climb" : "\(climbs) climbs") }
        if metres > 0 { parts.append("\(metres) m") }
        return .init(title: streak > 0 ? "\(StreakStatus.daysText(streak)) in a row" : planned.name,
                     progress: parts.joined(separator: ", "),
                     step: steps.count, stepCount: steps.count, finishedMinutes: minutes)
    }

    /// This workout's records, one line each: the best rep record per move against every
    /// earlier workout, and a send harder than any before it.
    func records() -> [String] {
        var lines: [String] = []
        let sets = store.sets(in: log).filter { !$0.isWarmup }
        var seen = Set<UUID>()
        for set in sets where !seen.contains(set.exerciseId) {
            seen.insert(set.exerciseId)
            guard let exercise = store.exercise(set.exerciseId),
                  exercise.defaultIncrement > 0 || exercise.isBodyweight else { continue }
            let history = store.allSets(of: exercise.id, excluding: log.id)
            let best = sets.filter { $0.exerciseId == exercise.id }
                .filter { Records.isRepRecord($0.asLogged, history: history) }
                .max { Records.estimatedOneRepMax(weight: $0.weightLb, reps: $0.reps)
                    < Records.estimatedOneRepMax(weight: $1.weightLb, reps: $1.reps) }
            if let best {
                lines.append("\(exercise.name): \(recordText(SetDraft(weight: best.weightLb, reps: best.reps, rpe: nil), exercise))")
            }
        }
        let climbs = store.climbs(in: log)
        let earlier = store.all(ClimbLog.self).filter { $0.deletedAt == nil && $0.workoutLogId != log.id }
        for system in GradeSystem.allCases {
            guard let top = climbs.filter({ $0.sent && $0.gradeSystemRaw == system.rawValue }).max(by: { $0.gradeIndex < $1.gradeIndex }),
                  let previous = Records.hardestSend(earlier.filter { $0.gradeSystemRaw == system.rawValue }.map { ($0.gradeIndex, $0.sent) }),
                  top.gradeIndex > previous else { continue }
            lines.append("Hardest \(system == .vScale ? "boulder" : "route") yet: \(top.gradeLabel)")
        }
        return lines
    }

    /// S2 and S4: the check-in, then prehab progression from this session's shoulder work.
    private func updateShoulder(pain: Int?, now: Date) {
        if let pain {
            store.context.insert(ShoulderCheckIn(date: now, pain: pain, workoutLogId: log.id))
        }
        guard let track = store.prehabTrack() else { return store.save() }
        var state = Prehab.State(stage: track.currentStageIndex, cleanInARow: track.cleanSessionsInARow)
        if let pain {
            let result = Prehab.afterCheckIn(pain: pain, state: state, on: now, calendar: store.calendar)
            state = result.state
            if let until = result.autoUntil { store.settings().shoulderAutoUntil = until }
        }
        let shoulderSteps = steps.filter { $0.block.type == .shoulderAccessory }
        if !shoulderSteps.isEmpty, (pain ?? 0) < Prehab.painThreshold {
            let hitAll = shoulderSteps.allSatisfy { loggedSets($0).count >= $0.targetSets }
            let stageCount = store.prehabStages(of: track).count
            state = Prehab.afterSession(hitAllTargets: hitAll, pain: pain, state: state, stageCount: stageCount)
        }
        track.currentStageIndex = state.stage
        track.cleanSessionsInARow = state.cleanInARow
        track.updatedAt = now
        store.save()
    }

    /// True once any set, climb or hang is logged. Before that, cancelling loses nothing.
    /// Lifting sets are what "Save as a session" carries over; climbs, hangs and swims are not.
    var hasLiftSets: Bool {
        _ = revision
        return !store.sets(in: log).isEmpty
    }

    var hasLogged: Bool {
        _ = revision
        return !store.sets(in: log).isEmpty || !store.climbs(in: log).isEmpty || !store.hangs(in: log).isEmpty
            || !store.swims(in: log).isEmpty
    }

    /// Removes the workout and everything logged in it; a scheduled session goes back to planned.
    func discard() {
        hangTask?.cancel()
        restTask?.cancel()
        store.delete(log, now: .now)
        SessionLiveActivity.end(logId: log.id, finished: false)
        Task { [store] in await Reminders.dayChanged(store: store) }
    }

    // MARK: Live Activity

    /// What the Lock Screen and Dynamic Island show for the current step.
    var activityState: SessionActivityAttributes.ContentState {
        let step = current
        var title = planned.name
        var progress = ""
        var next: String?
        var plates: String?
        var shown: SetDraft?
        var doneCount = 0
        var stepDone = true
        if let step {
            switch step.kind {
            case .exercise:
                title = exercise(for: step)?.name ?? step.title
                let done = loggedSets(step).count
                let upcoming = pending(step)
                let total = done + upcoming.count
                doneCount = done
                stepDone = upcoming.isEmpty
                progress = total == 0 ? "" : done >= total ? "All \(total) sets done" : "Set \(done + 1) of \(total)"
                if let set = upcoming.first, let exercise = exercise(for: step) {
                    next = describe(set, exercise)
                    plates = plateLine(set, exercise)
                    shown = set
                } else {
                    next = nextMoveLine
                }
            case .climb:
                title = step.title
                let n = climbs().count
                progress = n == 1 ? "1 climb logged" : "\(n) climbs logged"
            case .hang:
                title = step.title
                let n = hangs().count
                progress = n == 1 ? "1 hang set logged" : "\(n) hang sets logged"
            case .swim(let blocks):
                title = step.title
                if blocks.isEmpty {
                    let metres = swims().reduce(0) { $0 + $1.metres }
                    progress = metres == 0 ? "Nothing logged yet" : "\(SwimText.metres(metres)) logged"
                } else {
                    let done = blocks.filter { swim(for: $0) != nil }.count
                    doneCount = done
                    stepDone = done == blocks.count
                    progress = stepDone ? "All \(blocks.count) sets done" : "Set \(done + 1) of \(blocks.count)"
                    if let set = blocks.first(where: { swim(for: $0) == nil })?.swimSet { next = "Pool: \(set.summary)" }
                }
            }
        }
        return .init(title: title, progress: progress, step: min(index + 1, steps.count), stepCount: steps.count,
                     restStartedAt: restEndsAt.map { $0.addingTimeInterval(-restLength) }, restEndsAt: restEndsAt,
                     next: next, plates: plates,
                     stepId: step?.id.uuidString,
                     setWeight: shown?.weight, setReps: shown?.reps, setRPE: shown?.rpe,
                     doneCount: doneCount,
                     canAdvance: step != nil && stepDone && !isLastStep)
    }

    // MARK: Live Activity buttons

    /// "Done" on the Live Activity: logs the set it showed. Ignored when this step's
    /// sets have changed since the activity was drawn (ticked in the app meanwhile).
    func logFromActivity(stepId: UUID, weight: Double, reps: Int, rpe: Double?, doneCount: Int) {
        guard let i = steps.firstIndex(where: { $0.id == stepId }) else { return publishActivity() }
        let step = steps[i]
        index = i
        guard loggedSets(step).count == doneCount, !pending(step).isEmpty else { return publishActivity() }
        updateDraft(step, at: 0, to: SetDraft(weight: weight, reps: reps, rpe: rpe))
        tick(step, draftAt: 0)
    }

    /// "Next move" on the Live Activity: moves on once the step has nothing pending.
    func advanceFromActivity(stepId: UUID) {
        guard let i = steps.firstIndex(where: { $0.id == stepId }) else { return publishActivity() }
        let step = steps[i]
        if case .exercise = step.kind, !pending(step).isEmpty { index = i; return publishActivity() }
        go(to: i + 1)
        publishActivity()
    }

    /// Re-sends the current state, for a button that turned out to be stale.
    func refreshActivity() { publishActivity() }

    /// "Next: Romanian deadlift, 8 × 95 lb" for the step after this one, when it is a move.
    private var nextMoveLine: String? {
        let after = index + 1
        guard steps.indices.contains(after) else { return nil }
        let step = steps[after]
        if case .swim(let blocks) = step.kind, let set = blocks.first?.swimSet { return "Next: pool, \(set.summary)" }
        guard case .exercise = step.kind, let exercise = exercise(for: step) else { return "Next: \(step.title)" }
        guard let set = pending(step).first else { return "Next: \(exercise.name)" }
        return "Next: \(exercise.name), \(describe(set, exercise))"
    }

    /// "8 × 105 lb", "8 reps, bodyweight", "45 s".
    private func describe(_ set: SetDraft, _ exercise: Exercise) -> String {
        if exercise.measure == .seconds {
            return set.weight > 0 ? "\(set.reps) s at \(Format.load(set.weight, bodyweight: exercise.isBodyweight))" : "\(set.reps) s"
        }
        if exercise.isBodyweight && set.weight == 0 { return "\(set.reps) reps, bodyweight" }
        if set.weight == 0 { return "\(set.reps) reps" }
        return "\(set.reps) × \(Format.load(set.weight, bodyweight: exercise.isBodyweight))"
    }

    /// "25 + 5 a side" or "Just the bar" for a bar lift, "25 + 10 on the belt" for a
    /// weighted pull-up or dip; nil for anything else.
    private func plateLine(_ set: SetDraft, _ exercise: Exercise) -> String? {
        if set.weight > 0, exercise.loadTool == .belt {
            return PlateMath.stack(set.weight).map(Format.weight).joined(separator: " + ") + " on the belt"
        }
        guard set.weight > 0, case .bar(_, let bar) = exercise.loadTool else { return nil }
        let load = PlateMath.load(set.weight, bar: bar)
        if load.underBar { return nil }
        return load.perSide.isEmpty ? "Just the bar" : "\(load.perSide.map(Format.weight).joined(separator: " + ")) a side"
    }

    private func publishActivity() {
        guard log.isOpen else { return }
        SessionLiveActivity.show(logId: log.id, sessionName: planned.name, startedAt: log.startedAt, state: activityState)
    }
}
