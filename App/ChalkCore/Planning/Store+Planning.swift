import Foundation
import SwiftData
import ChalkKit

// Changes the in-app builder makes to the plan. Every change bumps `updatedAt` and saves,
// so the sync engine sends it; nothing synced is ever hard-deleted. The schedule of the
// current week follows split changes here, never in a view.

extension Store {
    // MARK: Generic

    /// Marks a record changed and saves.
    func touch(_ record: some Syncable, now: Date = .now) {
        record.updatedAt = now
        save()
    }

    private func tombstone(_ record: some Syncable, now: Date) {
        record.deletedAt = now
        record.updatedAt = now
    }

    // MARK: New plan from a draft

    /// Turns a draft into a new active plan starting this week. The previous plan is kept
    /// (inactive) as history; its upcoming planned entries come off this week's schedule.
    /// The prehab track is untouched.
    @discardableResult
    func apply(_ draft: WeekDraft, author: String = "user", now: Date = .now) throws -> Plan {
        let library = Dictionary(exercises().map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        let names = draft.sessions.flatMap { $0.blocks.flatMap { $0.exercises.map(\.name) } }
        let missing = Array(Set(names.filter { library[$0] == nil })).sorted()
        guard missing.isEmpty else { throw PlanningError.unknownExercises(missing) }

        for old in all(Plan.self) where old.isActive && old.deletedAt == nil {
            old.isActive = false
            old.updatedAt = now
        }

        let plan = Plan(name: draft.planName, goal: draft.goal,
                        startDate: WeekMath.weekStart(for: now, calendar: calendar), author: author)
        context.insert(plan)
        let week = PlanWeek(planId: plan.id, index: 0, focus: draft.focus)
        context.insert(week)

        var created: Set<UUID> = []
        for s in draft.sessions {
            let session = PlannedSession(weekId: week.id, dayOffset: s.dayOffset, order: s.dayOffset ?? 99,
                                         name: s.name, detail: s.detail, kind: s.kind, intensity: s.intensity,
                                         priority: s.priority, estimatedMinutes: s.estimatedMinutes,
                                         stressesShoulder: s.stressesShoulder, stressesFingers: s.stressesFingers,
                                         place: s.place)
            context.insert(session)
            created.insert(session.id)
            for (bi, b) in s.blocks.enumerated() {
                let block = PlannedBlock(sessionId: session.id, order: bi, type: b.type, notes: b.notes)
                block.targetGrade = b.targetGrade
                block.targetMinutes = b.targetMinutes
                block.edgeMm = b.edgeMm
                block.gripRaw = b.grip?.rawValue
                block.loadLb = b.loadLb
                block.hangSeconds = b.hangSeconds
                block.restSeconds = b.restSeconds
                block.reps = b.reps
                block.sets = b.sets
                block.setRestSeconds = b.setRestSeconds
                context.insert(block)
                for (ei, e) in b.exercises.enumerated() {
                    guard let exercise = library[e.name] else { continue }
                    context.insert(PlannedExercise(blockId: block.id, order: ei, exerciseId: exercise.id, sets: e.sets,
                                                   repMin: e.repMin, repMax: max(e.repMin, e.repMax), rpeTarget: e.rpeTarget,
                                                   restSeconds: e.restSeconds, progression: e.progression))
                }
            }
        }
        save()
        followSchedule(changed: created, now: now)
        return plan
    }

    // MARK: Plan and split

    /// The week the editor works on: this week's template week of the active plan.
    func editableWeek(now: Date = .now) -> PlanWeek? {
        templateWeek(for: now)
    }

    /// Training sessions of a week (not the minimum workout), by day.
    func trainingSessions(inWeek weekId: UUID) -> [PlannedSession] {
        sessions(inWeek: weekId).filter { $0.kind != .minimum }
            .sorted { ($0.dayOffset ?? 9, $0.order) < ($1.dayOffset ?? 9, $1.order) }
    }

    /// Puts a session on a day (or takes it off the week with nil). Whatever was on that
    /// day swaps to the session's old day. This week's schedule follows.
    func assign(_ session: PlannedSession, to day: Int?, now: Date = .now) {
        guard session.dayOffset != day else { return }
        var changed: Set<UUID> = [session.id]
        let oldDay = session.dayOffset
        if let day {
            for other in trainingSessions(inWeek: session.weekId) where other.id != session.id && other.dayOffset == day {
                other.dayOffset = oldDay
                other.order = oldDay ?? 99
                other.updatedAt = now
                changed.insert(other.id)
            }
        }
        session.dayOffset = day
        session.order = day ?? 99
        session.updatedAt = now
        save()
        followSchedule(changed: changed, now: now)
    }

    /// Makes a rest day of a day: the sessions on it come off the week but stay in the plan.
    func clear(day: Int, inWeek weekId: UUID, now: Date = .now) {
        let onDay = trainingSessions(inWeek: weekId).filter { $0.dayOffset == day }
        guard !onDay.isEmpty else { return }
        for s in onDay {
            s.dayOffset = nil
            s.order = 99
            s.updatedAt = now
        }
        save()
        followSchedule(changed: Set(onDay.map(\.id)), now: now)
    }

    /// A new, empty training session, on a day if one is given.
    @discardableResult
    func addSession(toWeek weekId: UUID, day: Int?, now: Date = .now) -> PlannedSession {
        let session = PlannedSession(weekId: weekId, dayOffset: nil, order: 99, name: Self.newSessionName, kind: .lift,
                                     intensity: .moderate, priority: 2, estimatedMinutes: 45, place: "Commercial gym")
        context.insert(session)
        save()
        if let day { assign(session, to: day, now: now) }
        return session
    }

    /// The name `addSession` gives a session before you've made it yours.
    static let newSessionName = "New session"

    /// A session added and left as it came: the default name, no detail, nothing in it,
    /// and never trained. Adding one opens its editor straight away, so backing out used
    /// to leave these on the plan (docs/FIELD_NOTES.md, 30 November).
    func isUntouched(_ session: PlannedSession) -> Bool {
        guard session.deletedAt == nil, session.kind != .minimum,
              session.name.trimmingCharacters(in: .whitespaces) == Self.newSessionName,
              session.detail.trimmingCharacters(in: .whitespaces).isEmpty,
              blocks(of: session).isEmpty else { return false }
        let id = session.id
        let logs = (try? context.fetchCount(FetchDescriptor<WorkoutLog>(predicate: #Predicate { $0.plannedSessionId == id }))) ?? 0
        return logs == 0
    }

    /// Removes untouched sessions of the active plan. `olderThan` leaves alone one that
    /// may still be open in an editor on another screen or device.
    @discardableResult
    func pruneUntouchedSessions(olderThan age: TimeInterval = 0, now: Date = .now) -> Int {
        guard let plan = activePlan() else { return 0 }
        let stale = weeks(of: plan).flatMap { sessions(inWeek: $0.id) }
            .filter { now.timeIntervalSince($0.updatedAt) >= age && isUntouched($0) }
        for session in stale { delete(session, now: now) }
        return stale.count
    }

    /// Soft-deletes a session with its blocks and planned exercises. This week's
    /// upcoming entry for it comes off.
    func delete(_ session: PlannedSession, now: Date = .now) {
        for block in blocks(of: session) { deleteContents(of: block, now: now); tombstone(block, now: now) }
        tombstone(session, now: now)
        save()
        followSchedule(changed: [session.id], now: now)
    }

    // MARK: Blocks

    @discardableResult
    func addBlock(to session: PlannedSession, type: BlockType, now: Date = .now) -> PlannedBlock {
        let order = (blocks(of: session).map(\.order).max() ?? -1) + 1
        let block = PlannedBlock(sessionId: session.id, order: order, type: type)
        switch type {
        case .limitBoulder: block.targetGrade = "V5"; block.targetMinutes = 45
        case .volume, .board: block.targetGrade = "V3"; block.targetMinutes = 20
        case .routes: block.targetGrade = "5.10c"; block.targetMinutes = 45
        case .hangboard:
            block.edgeMm = 20
            block.gripRaw = Grip.halfCrimp.rawValue
            block.loadLb = 0
            block.hangSeconds = 7
            block.restSeconds = 3
            block.reps = 6
            block.sets = 4
            block.setRestSeconds = 180
        case .circuit:
            // A 4x4 to start from: four rounds of four problems, about four minutes between.
            block.circuitRaw = CircuitStyle.rounds.rawValue
            block.targetGrade = "V3"
            block.sets = 4
            block.reps = 4
            block.hangSeconds = 60
            block.setRestSeconds = 240
        case .openClimb: block.targetMinutes = 60
        case .swim:
            // An easy 200 to start from; the swim library writes the real sets (SWIMMING.md).
            block.swimSet = SwimSet(role: .main, reps: 1, distanceM: 200, effort: .easy)
        default: break
        }
        context.insert(block)
        session.updatedAt = now
        save()
        return block
    }

    func delete(_ block: PlannedBlock, now: Date = .now) {
        deleteContents(of: block, now: now)
        tombstone(block, now: now)
        save()
    }

    private func deleteContents(of block: PlannedBlock, now: Date) {
        for planned in plannedExercises(of: block) { tombstone(planned, now: now) }
    }

    /// Writes `order` from the array's order, touching only records that moved.
    func reorder(_ blocks: [PlannedBlock], now: Date = .now) {
        for (i, block) in blocks.enumerated() where block.order != i {
            block.order = i
            block.updatedAt = now
        }
        save()
    }

    // MARK: Planned exercises

    @discardableResult
    func add(_ exercise: Exercise, to block: PlannedBlock, now: Date = .now) -> PlannedExercise {
        let order = (plannedExercises(of: block).map(\.order).max() ?? -1) + 1
        let p = prescription(for: exercise)
        let planned = PlannedExercise(blockId: block.id, order: order, exerciseId: exercise.id,
                                      sets: p.sets, repMin: p.repMin, repMax: p.repMax, rpeTarget: p.rpeTarget,
                                      restSeconds: p.restSeconds, progression: p.progression)
        context.insert(planned)
        block.updatedAt = now
        save()
        return planned
    }

    func delete(_ planned: PlannedExercise, now: Date = .now) {
        tombstone(planned, now: now)
        save()
    }

    func reorder(_ planned: [PlannedExercise], now: Date = .now) {
        for (i, p) in planned.enumerated() where p.order != i {
            p.order = i
            p.updatedAt = now
        }
        save()
    }

    // MARK: Schedule follow-up

    /// Brings this week's schedule in line after sessions were added, moved, deleted or
    /// written by a new plan. Only upcoming planned entries of the changed sessions are
    /// touched; done, missed, in-progress and past entries stay as they are.
    func followSchedule(changed: Set<UUID>, now: Date = .now) {
        guard !changed.isEmpty else { return }
        let start = WeekMath.weekStart(for: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 7, to: start) else { return }
        let week = templateWeek(for: now)

        func wantedDay(_ session: PlannedSession) -> Date? {
            guard session.deletedAt == nil, session.weekId == week?.id, let offset = session.dayOffset else { return nil }
            return calendar.date(byAdding: .day, value: offset, to: start)
        }

        // 1. Entries for a session that moved off their day, or was deleted, come off.
        for entry in scheduled(from: max(start, today), to: end)
        where entry.status == .planned && changed.contains(entry.plannedSessionId) {
            let session = plannedSession(entry.plannedSessionId)
            if session.flatMap(wantedDay) != entry.date { tombstone(entry, now: now) }
        }

        // 2. A session moved back to a day it was on earlier this week gets that entry
        //    back. Entries keep a stable id per session and day, so making a new one is
        //    not possible once the first was removed.
        let live = scheduled(from: start, to: end)
        for id in changed {
            guard let session = plannedSession(id), let day = wantedDay(session), day >= today else { continue }
            if live.contains(where: { $0.plannedSessionId == id && $0.date == day }) { continue }
            let stable = StableId.scheduled(plannedSessionId: id.uuidString, day: StableId.dayKey(day, calendar: calendar))
            if let old = scheduledSession(stable), old.deletedAt != nil {
                old.deletedAt = nil
                old.statusRaw = SessionStatus.planned.rawValue
                old.updatedAt = now
            }
        }
        save()

        // 3. New entries for the rest, then undo the ones that should not exist: a day
        //    already gone, or a session already done or under way this week.
        let before = Set(scheduled(from: start, to: end).map(\.id))
        let after = ensureWeekScheduled(containing: now)
        for entry in after where !before.contains(entry.id) && changed.contains(entry.plannedSessionId) {
            let alreadyDone = after.contains {
                $0.id != entry.id && $0.plannedSessionId == entry.plannedSessionId
                    && ($0.status.counts || $0.status == .inProgress)
            }
            if entry.date < today || alreadyDone { tombstone(entry, now: now) }
        }
        save()
    }
}
