import Foundation
import SwiftData
import ChalkKit

// The engine never rewrites the plan. It writes AdaptationEvents, and the
// session you actually do is the planned session with its active events applied.
// This file reads those events and builds that effective session.

enum EventKind: String, Codable {
    // Recovery (section 4)
    case scale, swap, minimum, rest
    // Missed sessions (section 5)
    case move, merge, attach, drop
    // Blocks (section 11): a week turned into a deload by B4. Hangs on the week, not a session.
    case phase
    // Swims (section 14): the pool as W1 to W8 leave it. One per session per day.
    case swim

    var isRecovery: Bool {
        switch self {
        case .scale, .swap, .minimum, .rest: true
        default: false
        }
    }
}

/// Payloads stored in `afterJSON`.
struct MergePayload: Codable {
    var add: [UUID]
    var remove: [UUID]
    var fromName: String
}

struct AttachPayload: Codable {
    var blockId: UUID
    var fromName: String
}

struct SwapPayload: Codable {
    var other: UUID
}

struct MovePayload: Codable {
    var from: UUID
}

/// The pool as the swim rules leave it: each planned swim block's set, nil where a rule
/// took it out. With `shortSwim` the short swim stands in; with `dropped` there is no swim.
struct SwimPayload: Codable, Equatable {
    struct Change: Codable, Equatable {
        var blockId: UUID
        var set: SwimSet?
    }
    var blocks: [Change]
    var shortSwim: Bool
    var dropped: Bool
    var rules: [String]
}

extension AdaptationEvent {
    var kind: EventKind { EventKind(rawValue: kindRaw) ?? .scale }
    var isActive: Bool { undoneAt == nil && deletedAt == nil }

    func payload<T: Decodable>(_ type: T.Type) -> T? {
        try? JSONDecoder().decode(T.self, from: Data(afterJSON.utf8))
    }

    /// The event this one was created alongside, if any (an attach made by a scale).
    var parentId: UUID? {
        (try? JSONDecoder().decode([String: String].self, from: Data(inputsJSON.utf8)))?["parent"].flatMap(UUID.init)
    }
}

enum JSON {
    static func string<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }
}

extension Store {
    // MARK: Events

    func events(for scheduledId: UUID) -> [AdaptationEvent] {
        let d = FetchDescriptor<AdaptationEvent>(
            predicate: #Predicate { $0.scheduledSessionId == scheduledId },
            sortBy: [SortDescriptor(\.createdAt)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    func activeEvents() -> [AdaptationEvent] {
        all(AdaptationEvent.self, sortBy: [SortDescriptor(\.createdAt)]).filter(\.isActive)
    }

    func events(createdFrom start: Date, to end: Date) -> [AdaptationEvent] {
        let d = FetchDescriptor<AdaptationEvent>(
            predicate: #Predicate { $0.createdAt >= start && $0.createdAt < end },
            sortBy: [SortDescriptor(\.createdAt)])
        return ((try? context.fetch(d)) ?? []).filter { $0.deletedAt == nil }
    }

    func plannedExercise(_ id: UUID) -> PlannedExercise? {
        var d = FetchDescriptor<PlannedExercise>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try? context.fetch(d).first
    }

    func block(_ id: UUID) -> PlannedBlock? {
        var d = FetchDescriptor<PlannedBlock>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try? context.fetch(d).first
    }

    // MARK: Effective steps

    /// The steps of a scheduled session as they stand today.
    func effectiveSteps(for scheduled: ScheduledSession, now: Date = .now) -> [SessionStep] {
        guard let planned = plannedSession(scheduled.plannedSessionId) else { return [] }
        if planned.kind == .minimum { return minimumSteps(now: now) }
        var steps = applyPhase(steps(for: planned), on: scheduled.date)
        let events = events(for: scheduled.id).filter(\.isActive)

        for event in events {
            switch event.kind {
            case .scale:
                guard let scaling = event.payload(Scaling.self) else { continue }
                steps = steps.filter { scaling.keeps($0.block.type) }
                steps = steps.map { step in
                    var step = step
                    switch step.kind {
                    case .exercise:
                        let adjusted = scaling.adjust(sets: step.targetSets, rpe: step.targetRPE, block: step.block.type)
                        step.targetSets = adjusted.sets
                        step.targetRPE = adjusted.rpe
                    case .climb(let block) where scaling.limitToVolume && block.type == .limitBoulder:
                        step.eased = true
                        step.targetGrade = block.targetGrade.map { Grades.step($0, by: -Scaling.volumeGradeDrop, in: .vScale) }
                        step.note = "Eased from limit bouldering. Climb smooth, well under your max."
                    default:
                        break
                    }
                    return step
                }
            case .merge:
                guard let merge = event.payload(MergePayload.self) else { continue }
                steps.removeAll { merge.remove.contains($0.id) }
                for id in merge.add {
                    guard let pe = plannedExercise(id), let ex = exercise(pe.exerciseId), let b = block(pe.blockId) else { continue }
                    var step = SessionStep(id: pe.id, block: b, kind: .exercise(pe, ex))
                    step.note = "From \(merge.fromName)"
                    let insertAt = steps.lastIndex { $0.block.type == .mainLift }.map { $0 + 1 } ?? 0
                    steps.insert(step, at: insertAt)
                }
            case .attach:
                guard let attach = event.payload(AttachPayload.self), let b = block(attach.blockId) else { continue }
                var added: [SessionStep] = []
                if b.type == .hangboard {
                    added = [SessionStep(id: b.id, block: b, kind: .hang(b))]
                } else {
                    added = plannedExercises(of: b).compactMap { pe in
                        exercise(pe.exerciseId).map { SessionStep(id: pe.id, block: b, kind: .exercise(pe, $0)) }
                    }
                }
                for i in added.indices { added[i].note = "Moved from \(attach.fromName)" }
                // Hangs go first while fingers are fresh; prehab goes last.
                if b.type == .hangboard {
                    let at = steps.firstIndex { $0.block.type != .warmup } ?? steps.count
                    steps.insert(contentsOf: added, at: at)
                } else {
                    steps.append(contentsOf: added)
                }
            case .swim:
                guard let swim = event.payload(SwimPayload.self) else { continue }
                steps = applySwim(swim, to: steps, message: event.message)
            default:
                break
            }
        }
        return substituteRisky(steps, now: now)
    }

    /// W1 to W8 on the pool step: each set as the rules left it. The blocks are copies,
    /// never inserted, with the planned ids, so "Done as planned" logs today's numbers
    /// against the planned set.
    func applySwim(_ swim: SwimPayload, to steps: [SessionStep], message: String? = nil) -> [SessionStep] {
        if swim.dropped || swim.shortSwim { return steps.filter { !$0.isSwim } }
        return steps.compactMap { step in
            guard case .swim(let blocks) = step.kind else { return step }
            let pool: [PlannedBlock] = blocks.compactMap { block in
                guard let change = swim.blocks.first(where: { $0.blockId == block.id }) else { return block }
                guard let set = change.set else { return nil }
                guard set != block.swimSet else { return block }
                let copy = PlannedBlock(id: block.id, sessionId: block.sessionId, order: block.order, type: .swim, notes: block.notes)
                copy.swimSet = set
                copy.hangSeconds = block.hangSeconds
                return copy
            }
            guard let first = pool.first else { return nil }
            var changed = SessionStep(id: step.id, block: first, kind: .swim(pool))
            changed.note = step.note
            changed.change = message
            return changed
        }
    }

    /// W3: the short swim, built from the template and never inserted. Stable ids from the
    /// event let a resumed workout find its logged sets.
    func shortSwimStep(for event: AdaptationEvent) -> SessionStep? {
        let blocks: [PlannedBlock] = SwimTemplates.shortSwim.enumerated().map { i, set in
            let block = PlannedBlock(id: stableId(event.id, i), sessionId: event.id, order: 100 + i, type: .swim)
            block.swimSet = set
            return block
        }
        guard let first = blocks.first else { return nil }
        var step = SessionStep(id: first.id, block: first, kind: .swim(blocks))
        step.note = "The short swim, if you want it"
        step.change = event.message
        return step
    }

    /// Today's W3 short swim, when the rules offered one in place of the planned pool.
    func shortSwimEvent(on day: Date) -> AdaptationEvent? {
        let ids = Set(scheduled(on: calendar.startOfDay(for: day)).map(\.id))
        return activeEvents().last { $0.kind == .swim && ids.contains($0.scheduledSessionId)
            && calendar.isDate($0.createdAt, inSameDayAs: day) && $0.payload(SwimPayload.self)?.shortSwim == true }
    }

    /// S2 and S3: risky exercises swap to their first substitute while the
    /// shoulder is flagged, and `avoid` exercises always do.
    func substituteRisky(_ steps: [SessionStep], now: Date) -> [SessionStep] {
        let auto = (settings().shoulderAutoUntil ?? .distantPast) > now
        return steps.map { step in
            guard case .exercise(let planned, let original) = step.kind,
                  original.shoulderRisk == .avoid || (auto && original.shoulderRisk == .caution),
                  let sub = original.substitutionIds.first.flatMap(exercise) else { return step }
            var step = step
            step.kind = .exercise(planned, sub)
            step.substitutedFrom = original
            return step
        }
    }

    /// The minimum workout: its own steps, with the shoulder block replaced by
    /// the current prehab stage, so the 12 minutes always carry the progression.
    func minimumSteps(now: Date = .now) -> [SessionStep] {
        let swim = shortSwimEvent(on: now).flatMap(shortSwimStep)
        return baseMinimumSteps(now: now) + (swim.map { [$0] } ?? [])
    }

    private func baseMinimumSteps(now: Date) -> [SessionStep] {
        guard let minimum = minimumSession() else { return [] }
        let base = steps(for: minimum)
        guard let stage = currentPrehabStage(), let shoulderBlock = base.first(where: { $0.block.type == .shoulderAccessory })?.block else {
            return base
        }
        let prehab: [SessionStep] = stage.items.enumerated().compactMap { i, item in
            guard let ex = exercise(item.exerciseId) else { return nil }
            // Not inserted: a stable id lets a resumed workout find its logged sets.
            let pe = PlannedExercise(id: stableId(stage.id, i), blockId: shoulderBlock.id, order: i, exerciseId: ex.id,
                                     sets: item.sets, repMin: item.amount, repMax: item.amount, targetLoadLb: item.loadLb,
                                     restSeconds: 30, progression: .prehabStage)
            var step = SessionStep(id: pe.id, block: shoulderBlock, kind: .exercise(pe, ex))
            step.note = "Prehab, stage \(stage.index + 1): \(stage.name.lowercased())"
            return step
        }
        return prehab + base.filter { $0.block.type != .shoulderAccessory }
    }

    func currentPrehabStage() -> PrehabStage? {
        guard let track = prehabTrack() else { return nil }
        return prehabStages(of: track).first { $0.index == track.currentStageIndex }
    }

    /// Steps for a workout being resumed or reviewed.
    func steps(forLog log: WorkoutLog) -> [SessionStep] {
        if log.isMinimum { return minimumSteps(now: log.startedAt) }
        if let id = log.scheduledSessionId, let scheduled = scheduledSession(id), scheduled.plannedSessionId == log.plannedSessionId {
            return effectiveSteps(for: scheduled)
        }
        guard let id = log.plannedSessionId, let planned = plannedSession(id) else {
            // A climbing workout started from nothing is open climbing.
            switch log.kind {
            case .climb: return openClimbingSteps(for: log)
            case .swim: return openSwimSteps(for: log)
            default: return []
            }
        }
        return substituteRisky(applyPhase(steps(for: planned), on: log.startedAt), now: .now)
    }

    private func stableId(_ base: UUID, _ index: Int) -> UUID {
        var bytes = base.uuid
        bytes.15 = bytes.15 &+ UInt8(truncatingIfNeeded: index + 1)
        return UUID(uuid: bytes)
    }

    // MARK: Week sessions for the engine

    func weekSession(_ scheduled: ScheduledSession) -> WeekSession? {
        guard let planned = plannedSession(scheduled.plannedSessionId) else { return nil }
        let types = Set(blocks(of: planned).map(\.type))
        let start = WeekMath.weekStart(for: scheduled.date, calendar: calendar)
        let day = calendar.dateComponents([.day], from: start, to: scheduled.date).day ?? 0
        return WeekSession(id: scheduled.id, day: day, kind: planned.kind, intensity: planned.intensity,
                           priority: planned.priority, stressesShoulder: planned.stressesShoulder,
                           stressesFingers: planned.stressesFingers, hasMaxHangs: types.contains(.hangboard),
                           hasLimitBouldering: types.contains(.limitBoulder), status: scheduled.status,
                           minutes: planned.estimatedMinutes)
    }

    // MARK: Recovery

    /// The best reading for a day: Whoop over a typed-in score over an estimate.
    func recovery(on day: Date) -> RecoverySnapshot? {
        let start = calendar.startOfDay(for: day)
        let d = FetchDescriptor<RecoverySnapshot>(predicate: #Predicate { $0.date == start })
        return ((try? context.fetch(d)) ?? [])
            .filter { $0.deletedAt == nil }
            .max { ($0.source?.preference ?? 0) < ($1.source?.preference ?? 0) }
    }

    func reading(on day: Date) -> RecoveryReading? {
        recovery(on: day).map { snap in
            RecoveryReading(score: snap.score, sleepHours: snap.sleepSeconds.map { $0 / 3600 }, source: snap.source ?? .estimate)
        }
    }

    func thresholds() -> Thresholds {
        let s = settings()
        return Thresholds(greenMin: s.recoveryGreenMin, redMax: s.recoveryRedMax, shortSleepHours: s.shortSleepHours)
    }

    /// Writes or replaces the reading from one source for a day.
    func saveRecovery(score: Int, sleepHours: Double?, source: RecoverySource, on day: Date,
                      hrv: Double? = nil, restingHR: Double? = nil) {
        let start = calendar.startOfDay(for: day)
        let raw = source.rawValue
        let d = FetchDescriptor<RecoverySnapshot>(predicate: #Predicate { $0.date == start && $0.sourceRaw == raw })
        let band = thresholds().band(score)
        let snap = (try? context.fetch(d).first) ?? {
            let s = RecoverySnapshot(date: start, source: raw, score: score, band: band.rawValue)
            context.insert(s)
            return s
        }()
        snap.score = score
        snap.bandRaw = band.rawValue
        snap.sleepSeconds = sleepHours.map { $0 * 3600 }
        snap.hrvMs = hrv
        snap.restingHR = restingHR
        snap.deletedAt = nil
        snap.updatedAt = .now
        save()
    }
}

extension RecoverySnapshot {
    var source: RecoverySource? { RecoverySource(rawValue: sourceRaw) }
    var band: Band? { Band(rawValue: bandRaw) }
}
