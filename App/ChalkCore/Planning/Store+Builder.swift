import Foundation
import SwiftData
import ChalkKit

// What the one-screen session builder does to the plan: duplicate, move between blocks,
// undo a removal, keep a new session a draft until it has something in it, and fill in a
// session's kind, place, length and flags from what is in it. Like the rest of the plan
// builder, every change saves at once and syncs; nothing is hard-deleted.

/// Records a removal took off the plan, so Undo can put them back as they were.
struct Removal {
    var blocks: [PlannedBlock] = []
    var exercises: [PlannedExercise] = []
    /// What the banner says: "Squat removed".
    var label: String
    /// For a copy just made: Undo deletes it instead of putting anything back.
    var copy: PlannedSession? = nil
}

/// What a session's details would be if they followed its contents (`Store.derived`).
struct DerivedDetails: Equatable {
    var kind: SessionKind
    var place: String
    var minutes: Int
    var stressesShoulder: Bool
    var stressesFingers: Bool

    /// What `addSession` starts a session with, before anything is in it.
    static let blank = DerivedDetails(kind: .lift, place: "Commercial gym", minutes: 45,
                                      stressesShoulder: false, stressesFingers: false)
}

extension BlockType {
    /// Blocks edited the same way, so one can become another without losing what is in it:
    /// a list of moves, a climbing target, or one of a kind.
    var shapeMates: [BlockType] {
        switch self {
        case .warmup, .mainLift, .accessory, .shoulderAccessory, .campus, .cooldown:
            [.warmup, .mainLift, .accessory, .shoulderAccessory, .campus, .cooldown]
        case .limitBoulder, .volume, .routes, .board, .openClimb:
            [.limitBoulder, .volume, .board, .routes, .openClimb]
        case .hangboard, .circuit, .swim: [self]
        }
    }

    /// Loads the fingers, for the session's flag and the spacing rules.
    var loadsFingers: Bool {
        switch self {
        case .hangboard, .campus, .limitBoulder, .board: true
        default: false
        }
    }
}

@MainActor
extension Store {
    // MARK: Estimate and coverage

    /// The session as the estimate sees it, block by block in order.
    func estimateItems(for session: PlannedSession) -> [SessionEstimate.Item] {
        blocks(of: session).flatMap { estimateItems(for: $0) }
    }

    func estimateItems(for block: PlannedBlock) -> [SessionEstimate.Item] {
        switch block.type {
        case .hangboard:
            return [.hang(sets: block.sets ?? 4, reps: block.reps ?? 6, hangSeconds: block.hangSeconds ?? 7,
                          restSeconds: block.restSeconds ?? 3, setRestSeconds: block.setRestSeconds ?? 180)]
        case .circuit:
            return [.circuit(block.circuit)]
        case .swim:
            return block.swimSet.map { [.swim($0)] } ?? []
        case .openClimb:
            return [.climb(minutes: block.targetMinutes ?? 60)]
        case .limitBoulder, .volume, .routes, .board:
            return [.climb(minutes: block.targetMinutes ?? SessionEstimate.defaultClimbMinutes)]
        default:
            return plannedExercises(of: block).map { planned in
                let exercise = exercise(planned.exerciseId)
                return .move(sets: planned.sets, restSeconds: planned.restSeconds,
                             workSeconds: exercise?.measure == .seconds ? planned.repMax : nil,
                             pattern: exercise?.pattern)
            }
        }
    }

    func estimatedMinutes(for session: PlannedSession) -> Int {
        SessionEstimate.minutes(estimateItems(for: session))
    }

    // MARK: Details that follow the contents

    /// Kind, place, length and flags as the session's contents suggest; nil while empty.
    /// The kind is the one with the most time in it; mobility only when there's nothing else.
    func derived(for session: PlannedSession) -> DerivedDetails? {
        guard session.kind != .minimum else { return nil }
        let blocks = blocks(of: session)
        var seconds: [SessionKind: Int] = [:]
        var shoulder = false
        var fingers = false
        var hasAnything = false
        for block in blocks {
            let items = estimateItems(for: block)
            guard !items.isEmpty else { continue }
            hasAnything = true
            let time = items.reduce(0) { $0 + SessionEstimate.seconds($1) }
            let kind: SessionKind = switch block.type {
            case .swim: .swim
            case .warmup, .cooldown: .prehab
            case .shoulderAccessory: .prehab
            default: block.type.isClimbing || block.type == .hangboard || block.type == .campus ? .climb : .lift
            }
            seconds[kind, default: 0] += time
            if block.type.loadsFingers { fingers = true }
            if block.type == .mainLift || block.type == .accessory || block.type == .shoulderAccessory || block.type == .warmup {
                for planned in plannedExercises(of: block) where exercise(planned.exerciseId)?.shoulderRisk != ShoulderRisk.none {
                    shoulder = true
                }
            }
        }
        guard hasAnything else { return nil }
        let training = seconds.filter { $0.key != .prehab }
        let kind = training.max { ($0.value, $0.key.rawValue) < ($1.value, $1.key.rawValue) }?.key ?? .prehab
        let place = switch kind {
        case .climb: "Climbing gym"
        case .swim: "Pool"
        case .prehab: "Anywhere"
        default: "Commercial gym"
        }
        return DerivedDetails(kind: kind, place: place, minutes: max(5, estimatedMinutes(for: session)),
                              stressesShoulder: shoulder, stressesFingers: fingers)
    }

    /// Runs a change to a session's contents, then moves each detail that still matched
    /// what the contents suggested along with them. A detail you've set yourself stays.
    func editContents(of session: PlannedSession, now: Date = .now, _ change: () -> Void) {
        let before = derived(for: session) ?? .blank
        change()
        follow(session, before: before, now: now)
    }

    /// The rule behind `editContents`: a field follows while it equals what was derived
    /// before the edit (DECISIONS.md, Phase 11 builder notes in docs/tracks/builder.md).
    func follow(_ session: PlannedSession, before: DerivedDetails, now: Date = .now) {
        guard let after = derived(for: session) else { return }
        var changed = false
        if session.kind == before.kind, after.kind != session.kind {
            session.kindRaw = after.kind.rawValue; changed = true
        }
        if session.place == before.place, after.place != session.place {
            session.place = after.place; changed = true
        }
        if session.estimatedMinutes == before.minutes, after.minutes != session.estimatedMinutes {
            session.estimatedMinutes = after.minutes; changed = true
        }
        if session.stressesShoulder == before.stressesShoulder, after.stressesShoulder != session.stressesShoulder {
            session.stressesShoulder = after.stressesShoulder; changed = true
        }
        if session.stressesFingers == before.stressesFingers, after.stressesFingers != session.stressesFingers {
            session.stressesFingers = after.stressesFingers; changed = true
        }
        if changed {
            session.updatedAt = now
            save()
        }
    }

    // MARK: Drafts

    /// A new session that isn't on the plan yet. Nothing is saved or synced until
    /// `materialize` runs, so backing out of an empty one leaves nothing behind.
    func draftSession(inWeek weekId: UUID) -> PlannedSession {
        let b = DerivedDetails.blank
        return PlannedSession(weekId: weekId, dayOffset: nil, order: 99, name: "", kind: b.kind, intensity: .moderate,
                              priority: 2, estimatedMinutes: b.minutes, place: b.place)
    }

    /// Whether a session has been put on the plan.
    func isOnPlan(_ session: PlannedSession) -> Bool {
        session.modelContext != nil
    }

    /// Puts a draft on the plan, on `day` if one is given. Safe to call more than once.
    func materialize(_ draft: PlannedSession, day: Int?, now: Date = .now) {
        guard !isOnPlan(draft) else { return }
        if draft.name.trimmingCharacters(in: .whitespaces).isEmpty { draft.name = Self.newSessionName }
        draft.updatedAt = now
        context.insert(draft)
        save()
        if let day { assign(draft, to: day, now: now) }
    }

    // MARK: Duplicate

    /// A copy of a move's prescription, straight after it in the same block.
    @discardableResult
    func duplicate(_ planned: PlannedExercise, now: Date = .now) -> PlannedExercise {
        let siblings = plannedExercises(ofBlockId: planned.blockId)
        for other in siblings where other.order > planned.order {
            other.order += 1
            other.updatedAt = now
        }
        let copy = PlannedExercise(blockId: planned.blockId, order: planned.order + 1, exerciseId: planned.exerciseId,
                                   sets: planned.sets, repMin: planned.repMin, repMax: planned.repMax,
                                   targetLoadLb: planned.targetLoadLb, rpeTarget: planned.rpeTarget,
                                   restSeconds: planned.restSeconds, progression: planned.progression)
        copy.updatedAt = now
        context.insert(copy)
        save()
        return copy
    }

    /// A copy of a block and its moves, straight after it.
    @discardableResult
    func duplicate(_ block: PlannedBlock, now: Date = .now) -> PlannedBlock {
        guard let session = plannedSession(block.sessionId) else { return block }
        for other in blocks(of: session) where other.order > block.order {
            other.order += 1
            other.updatedAt = now
        }
        let copy = copyBlock(block, into: block.sessionId, order: block.order + 1, now: now)
        session.updatedAt = now
        save()
        return copy
    }

    /// A copy of a whole session, off the week: it can be put on a day, or kept as a
    /// routine to pick from later.
    @discardableResult
    func duplicate(_ session: PlannedSession, name: String? = nil, now: Date = .now) -> PlannedSession {
        let copy = PlannedSession(weekId: session.weekId, dayOffset: nil, order: 99, name: name ?? "\(session.name) copy",
                                  detail: session.detail, kind: session.kind, intensity: session.intensity,
                                  priority: session.priority, estimatedMinutes: session.estimatedMinutes,
                                  stressesShoulder: session.stressesShoulder, stressesFingers: session.stressesFingers,
                                  place: session.place, notes: session.notes)
        copy.updatedAt = now
        context.insert(copy)
        for block in blocks(of: session) {
            copyBlock(block, into: copy.id, order: block.order, now: now)
        }
        save()
        return copy
    }

    @discardableResult
    private func copyBlock(_ block: PlannedBlock, into sessionId: UUID, order: Int, now: Date) -> PlannedBlock {
        let copy = PlannedBlock(sessionId: sessionId, order: order, type: block.type, notes: block.notes)
        copy.targetGrade = block.targetGrade
        copy.targetMinutes = block.targetMinutes
        copy.edgeMm = block.edgeMm
        copy.gripRaw = block.gripRaw
        copy.loadLb = block.loadLb
        copy.hangSeconds = block.hangSeconds
        copy.restSeconds = block.restSeconds
        copy.reps = block.reps
        copy.sets = block.sets
        copy.setRestSeconds = block.setRestSeconds
        copy.circuitRaw = block.circuitRaw
        copy.swimRoleRaw = block.swimRoleRaw
        copy.swimStrokeRaw = block.swimStrokeRaw
        copy.swimDistanceM = block.swimDistanceM
        copy.swimEffortRaw = block.swimEffortRaw
        copy.swimGearRaw = block.swimGearRaw
        copy.swimDrill = block.swimDrill
        copy.updatedAt = now
        context.insert(copy)
        for planned in plannedExercises(of: block) {
            let p = PlannedExercise(blockId: copy.id, order: planned.order, exerciseId: planned.exerciseId,
                                    sets: planned.sets, repMin: planned.repMin, repMax: planned.repMax,
                                    targetLoadLb: planned.targetLoadLb, rpeTarget: planned.rpeTarget,
                                    restSeconds: planned.restSeconds, progression: planned.progression)
            p.updatedAt = now
            context.insert(p)
        }
        return copy
    }

    // MARK: Move between blocks

    /// Puts a move into `block` at `index` among its moves, closing the gap it left.
    func move(_ planned: PlannedExercise, to block: PlannedBlock, at index: Int, now: Date = .now) {
        let oldBlockId = planned.blockId
        var target = plannedExercises(of: block).filter { $0.id != planned.id }
        target.insert(planned, at: min(max(0, index), target.count))
        if oldBlockId != block.id {
            planned.blockId = block.id
            planned.updatedAt = now
            let rest = plannedExercises(ofBlockId: oldBlockId).filter { $0.id != planned.id }
            for (i, p) in rest.enumerated() where p.order != i {
                p.order = i
                p.updatedAt = now
            }
        }
        for (i, p) in target.enumerated() where p.order != i {
            p.order = i
            p.updatedAt = now
        }
        save()
    }

    func plannedExercises(ofBlockId blockId: UUID) -> [PlannedExercise] {
        let d = FetchDescriptor<PlannedExercise>(predicate: #Predicate { $0.blockId == blockId }, sortBy: [SortDescriptor(\.order)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    // MARK: Remove and undo

    /// Takes a move off its block; the removal can be undone. A block left empty by it
    /// goes too, unless it is a block that is meant to hold nothing but notes.
    func remove(_ planned: PlannedExercise, now: Date = .now) -> Removal {
        let name = exercise(planned.exerciseId)?.name ?? "Move"
        planned.deletedAt = now
        planned.updatedAt = now
        var removal = Removal(exercises: [planned], label: "\(name) removed")
        if let block = block(planned.blockId), plannedExercises(of: block).isEmpty, block.notes.isEmpty {
            block.deletedAt = now
            block.updatedAt = now
            removal.blocks = [block]
        }
        save()
        return removal
    }

    /// Takes a block and its moves off the session; the removal can be undone.
    func remove(_ block: PlannedBlock, now: Date = .now) -> Removal {
        let moves = plannedExercises(of: block)
        for p in moves {
            p.deletedAt = now
            p.updatedAt = now
        }
        block.deletedAt = now
        block.updatedAt = now
        save()
        return Removal(blocks: [block], exercises: moves, label: "\(block.type.label) removed")
    }

    /// Puts back what a removal took off. A record changed since stays as it is now.
    func restore(_ removal: Removal, now: Date = .now) {
        if let copy = removal.copy, copy.deletedAt == nil {
            delete(copy, now: now)
            return
        }
        for block in removal.blocks where block.deletedAt != nil {
            block.deletedAt = nil
            block.updatedAt = now
        }
        for p in removal.exercises where p.deletedAt != nil {
            p.deletedAt = nil
            p.updatedAt = now
        }
        save()
    }

    // MARK: Change a block's type

    /// Makes a block another type edited the same way (`shapeMates`). A climbing target
    /// moves to the new grade scale's default when the scale changes.
    func change(_ block: PlannedBlock, to type: BlockType, now: Date = .now) {
        guard type != block.type, block.type.shapeMates.contains(type) else { return }
        let wasRoutes = block.type == .routes
        block.typeRaw = type.rawValue
        if wasRoutes != (type == .routes), block.targetGrade != nil {
            block.targetGrade = type == .routes ? "5.10c" : "V3"
        }
        if type == .openClimb { block.targetGrade = nil }
        block.updatedAt = now
        save()
    }
}
