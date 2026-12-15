import Foundation
import ChalkKit

/// Runs the adaptation engine against the store and writes what it decides as
/// AdaptationEvents, each with the rule, the numbers behind it and a message.
/// docs/ADAPTATION.md. Safe to run on every open: each rule acts once.
@MainActor
struct Adapter {
    let store: Store
    var calendar: Calendar { store.calendar }

    func run(now: Date = .now) {
        store.ensureWeekScheduled(containing: now)
        markMissed(now: now)
        applyBlock(now: now)
        applyRecovery(now: now)
        applySwim(now: now)
    }

    // MARK: Blocks (B4)

    /// Five red days in the last seven make this week a deload, once. Undoing it keeps
    /// the week as the block planned it; the rule doesn't fire again that week.
    func applyBlock(now: Date) {
        guard let state = store.blockState(on: now), state.position.phase != .deload,
              store.phaseEvent(forWeekOf: now) == nil else { return }
        let today = calendar.startOfDay(for: now)
        let bands: [Band?] = (0..<7).reversed().map { back in
            calendar.date(byAdding: .day, value: -back, to: today).flatMap { store.recovery(on: $0)?.band }
        }
        guard Periodization.needsDeload(lastSevenDays: bands) else { return }
        let red = bands.filter { $0 == .red }.count
        let weekKey = StableId.dayKey(state.weekStart, calendar: calendar)
        record(.phase, on: store.weekEventId(state.weekStart), rule: "B4",
               inputs: JSON.string(["rule": "B4", "redDays": "\(red)", "planned": state.position.phase.rawValue]),
               after: JSON.string(["phase": "deload", "weekStart": weekKey]),
               message: "This week is a deload. Recovery has been red on \(red) of the last 7 days. Half the sets, easier effort, same weights.",
               now: now)
        store.save()
    }

    // MARK: Missed sessions (M1 to M6)

    func markMissed(now: Date) {
        // The training day runs until 4 am, so yesterday's session isn't missed before then.
        let today = Consistency.trainingDay(of: now, calendar: calendar)
        let thisWeek = WeekMath.weekStart(for: now, calendar: calendar)
        let past = store.all(ScheduledSession.self, sortBy: [SortDescriptor(\.date)])
            .filter { $0.deletedAt == nil && $0.date < today && ($0.status == .planned || $0.status == .inProgress) }

        for scheduled in past {
            // An abandoned in-progress session with a workout logged counts as partial, not missed.
            if scheduled.status == .inProgress {
                scheduled.status = .partial
                continue
            }
            scheduled.status = .missed
            // M5: nothing carries into another week.
            guard scheduled.date >= thisWeek else { continue }
            reshuffle(scheduled, now: now)
        }
        store.save()
    }

    private func reshuffle(_ missed: ScheduledSession, now: Date) {
        guard let missedSession = store.weekSession(missed), let planned = store.plannedSession(missed.plannedSessionId) else { return }
        let weekStart = WeekMath.weekStart(for: now, calendar: calendar)
        let week = weekSessions(now: now)
        let todayOffset = WeekMath.dayOffset(of: now, calendar: calendar)
        let allowToday = calendar.component(.hour, from: now) < 21
        let outcome = MissedRules.reshuffle(missedSession, week: week, today: todayOffset, allowToday: allowToday)
        let fromDay = dayName(missed.date)
        let inputs = JSON.string(["rule": rule(outcome), "missedDay": fromDay])

        switch outcome {
        case .move(let day):
            guard let date = calendar.date(byAdding: .day, value: day, to: weekStart) else { return }
            let moved = ScheduledSession(plannedSessionId: planned.id, date: date, origin: .engine)
            store.context.insert(moved)
            record(.move, on: moved.id, rule: "M2", inputs: inputs, after: JSON.string(MovePayload(from: missed.id)),
                   message: "\(planned.name) moved from \(fromDay) to \(dayName(date)). \(dayName(date)) was free. It needs a time.", now: now)

        case .merge(let targetId):
            guard let target = store.scheduledSession(targetId), let targetPlanned = store.plannedSession(target.plannedSessionId) else { return }
            let mains = store.steps(for: planned).filter { $0.block.type == .mainLift }
            let addedMinutes = mains.reduce(0) { $0 + minutes(of: $1) }
            let removable = store.steps(for: targetPlanned).filter { $0.block.type == .accessory }.map { ($0.id, minutes(of: $0)) }
            let removed = MissedRules.shed(adding: addedMinutes, removable: removable)
            let payload = MergePayload(add: mains.map(\.id), remove: removed, fromName: fromDay)
            let names = mains.map(\.title).joined(separator: " and ")
            var message = "\(fromDay)'s \(names.lowercased()) fold into \(dayName(target.date))'s \(targetPlanned.name.lowercased())."
            if !removed.isEmpty { message += " It drops \(removed.count) accessor\(removed.count == 1 ? "y" : "ies") to stay near its length." }
            record(.merge, on: target.id, rule: "M3", inputs: inputs, after: JSON.string(payload), message: message, now: now)

        case .replace(let victimId):
            guard let victim = store.scheduledSession(victimId), let victimPlanned = store.plannedSession(victim.plannedSessionId) else { return }
            victim.status = .dropped
            record(.drop, on: victim.id, rule: "M4", inputs: inputs, after: "{}",
                   message: "\(victimPlanned.name) is off this week to make room for \(fromDay)'s \(planned.name.lowercased()).", now: now)
            let moved = ScheduledSession(plannedSessionId: planned.id, date: victim.date, origin: .engine)
            store.context.insert(moved)
            record(.move, on: moved.id, rule: "M4", inputs: inputs, after: JSON.string(MovePayload(from: missed.id)),
                   message: "\(planned.name) takes \(dayName(victim.date)), in place of \(victimPlanned.name.lowercased()).", now: now)
            attachPrehab(from: victimPlanned, name: dayName(victim.date), after: victim.date, now: now)

        case .drop:
            record(.drop, on: missed.id, rule: todayOffset >= 6 ? "M5" : "M4", inputs: inputs, after: "{}",
                   message: "\(planned.name) is off this week. No day left had room for it.", now: now)
            attachPrehab(from: planned, name: fromDay, after: now, now: now)
        }
    }

    /// M6: prehab is never dropped. A dropped session's shoulder block rides on the next session.
    private func attachPrehab(from planned: PlannedSession, name: String, after date: Date, now: Date) {
        guard let block = store.blocks(of: planned).first(where: { $0.type == .shoulderAccessory }) else { return }
        let today = calendar.startOfDay(for: now)
        let next = weekScheduled(now: now)
            .filter { $0.date >= max(today, calendar.startOfDay(for: date)) && $0.status == .planned }
            .first { store.plannedSession($0.plannedSessionId)?.kind != .minimum }
        guard let next else { return }
        record(.attach, on: next.id, rule: "M6", inputs: "{}", after: JSON.string(AttachPayload(blockId: block.id, fromName: name)),
               message: "\(name)'s shoulder work moves to \(dayName(next.date)).", now: now)
    }

    // MARK: Recovery (R1 to R6)

    func applyRecovery(now: Date) {
        let today = calendar.startOfDay(for: now)
        guard let scheduled = store.scheduled(on: today).first(where: { $0.status == .planned }),
              let planned = store.plannedSession(scheduled.plannedSessionId), planned.kind != .minimum else { return }
        // Once a recovery rule has acted on this session today, even if undone, it does not act again.
        if store.events(for: scheduled.id).contains(where: { $0.kind.isRecovery && calendar.isDate($0.createdAt, inSameDayAs: now) }) { return }
        guard let current = store.weekSession(scheduled) else { return }

        let reading = store.reading(on: today)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today).flatMap { store.reading(on: $0) }
        let thresholds = store.thresholds()
        let context = RecoveryRules.Context(today: current, week: weekSessions(now: now), reading: reading,
                                            yesterdayBand: yesterday.map { thresholds.band($0.score) }, thresholds: thresholds)
        guard let decision = RecoveryRules.decide(context), let reading else { return }

        let inputs = JSON.string([
            "rule": decision.rule, "score": "\(reading.score)", "band": decision.band?.rawValue ?? "",
            "sleepHours": reading.sleepHours.map { String(format: "%.1f", $0) } ?? "", "source": reading.source.rawValue
        ])
        let why = reason(reading, decision)

        switch decision.action {
        case .none:
            return
        case .scale(let scaling):
            let eventId = record(.scale, on: scheduled.id, rule: decision.rule, inputs: inputs, after: JSON.string(scaling),
                                 message: scaleMessage(planned, scaling, why: why), now: now)
            switch decision.hangs {
            case .attach(let targetId):
                if let target = store.scheduledSession(targetId), let block = store.blocks(of: planned).first(where: { $0.type == .hangboard }) {
                    record(.attach, on: target.id, rule: "R2a", inputs: JSON.string(["parent": eventId.uuidString]),
                           after: JSON.string(AttachPayload(blockId: block.id, fromName: dayName(today))),
                           message: "Max hangs move from \(dayName(today)) to \(dayName(target.date)).", now: now)
                }
            case .drop:
                appendToMessage(eventId, " Max hangs are off this week: no climbing day left has 48 hours of space.")
            case nil:
                break
            }
        case .swap(let otherId):
            guard let other = store.scheduledSession(otherId), let otherPlanned = store.plannedSession(other.plannedSessionId) else { return }
            let mine = scheduled.plannedSessionId
            scheduled.plannedSessionId = other.plannedSessionId
            other.plannedSessionId = mine
            scheduled.updatedAt = .now
            other.updatedAt = .now
            record(.swap, on: scheduled.id, rule: decision.rule, inputs: inputs, after: JSON.string(SwapPayload(other: other.id)),
                   message: "Today is \(otherPlanned.name.lowercased()) instead. \(why) \(planned.name) moves to \(dayName(other.date)).", now: now)
        case .minimum:
            record(.minimum, on: scheduled.id, rule: decision.rule, inputs: inputs, after: "{}",
                   message: "Today is the short one. \(why) Nothing easier is left this week to swap with.", now: now)
        case .rest:
            scheduled.status = .dropped
            record(.rest, on: scheduled.id, rule: decision.rule, inputs: inputs, after: "{}",
                   message: "Today is rest. \(why) That's two low mornings in a row, so \(planned.name.lowercased()) comes off this week's target.", now: now)
        }
        store.save()
    }

    // MARK: Swims (W1 to W8)

    /// Runs after the recovery rules and changes only today's pool. Unlike them it runs
    /// again when what it reads changes (a reading arrives, a check-in is logged), until
    /// you choose "Do it as planned".
    func applySwim(now: Date) {
        let today = calendar.startOfDay(for: now)
        let entries = store.scheduled(on: today)
        let isRest: (ScheduledSession) -> Bool = { s in
            s.status == .dropped && self.store.events(for: s.id).contains { $0.isActive && $0.kind == .rest }
        }
        guard let scheduled = entries.first(where: { $0.status == .planned }) ?? entries.first(where: isRest),
              let planned = store.plannedSession(scheduled.plannedSessionId), planned.kind != .minimum else { return }
        let todays = store.events(for: scheduled.id).filter { calendar.isDate($0.createdAt, inSameDayAs: now) }
        // "Do it as planned" ends it for the day.
        if todays.contains(where: { $0.undoneAt != nil && ($0.kind.isRecovery || $0.kind == .swim) }) { return }
        let blocks = store.blocks(of: planned).filter { $0.swimSet != nil }
        let existing = todays.first { $0.isActive && $0.kind == .swim }
        guard !blocks.isEmpty else {
            if let existing { existing.deletedAt = now; existing.updatedAt = now; store.save() }
            return
        }

        let active = todays.filter(\.isActive)
        let host: SwimRules.Host = active.contains { $0.kind == .rest } ? .rest
            : active.contains { $0.kind == .minimum } ? .minimum
            : active.contains { $0.kind == .scale } ? .scaled : .asWritten
        let reading = store.reading(on: today)
        let thresholds = store.thresholds()
        let shortSleep = reading?.sleepHours.map { $0 < thresholds.shortSleepHours } ?? false
        let band = reading.map { r -> Band in
            let band = thresholds.band(r.score)
            return shortSleep && band == .green ? .yellow : band
        }
        var context = SwimRules.Context(
            sets: blocks.compactMap(\.swimSet), host: host, band: band, recoveryScore: reading?.score,
            sleepHours: reading?.sleepHours, hostLoadsUpperBody: hostLoadsUpperBody(scheduled, now: now),
            shoulderFlag: (store.settings().shoulderAutoUntil ?? .distantPast) > now,
            phase: SwimPlan.phase(on: now, calendar: calendar), daysSinceShoulderPain: daysSinceShoulderPain(now: now),
            deload: store.blockState(on: now)?.position.phase == .deload, thresholds: thresholds)
        let result = SwimRules.apply(context)

        guard !result.rules.isEmpty else {
            if let existing { existing.deletedAt = now; existing.updatedAt = now; store.save() }
            return
        }
        // Each rule acts on one set at a time, so running a set alone says what became of it.
        let changes: [SwimPayload.Change] = blocks.map { block in
            context.sets = [block.swimSet].compactMap { $0 }
            return SwimPayload.Change(blockId: block.id, set: SwimRules.apply(context).sets.first)
        }
        let payload = SwimPayload(blocks: result.dropped || result.shortSwimOffered ? [] : changes,
                                  shortSwim: result.shortSwimOffered, dropped: result.dropped, rules: result.rules)
        let after = JSON.string(payload)
        if let existing {
            if existing.afterJSON == after { return }
            existing.deletedAt = now
            existing.updatedAt = now
        }
        var inputs = ["rule": result.rules.joined(separator: " "), "phase": "\(context.phase.rawValue)"]
        if let reading { inputs["score"] = "\(reading.score)" }
        if let band { inputs["band"] = band.rawValue }
        // Name the main set once: W2 and W8 already do; otherwise say it after the reasons.
        var message = result.messages.joined(separator: " ")
        if !result.dropped, !result.shortSwimOffered, !message.contains("main set"),
           let original = blocks.compactMap(\.swimSet).first(where: { $0.role == .main }),
           result.sets.contains(where: { $0.role == .main }), result.sets.first(where: { $0.role == .main }) != original {
            let line = SwimRules.mainLine(result.sets, was: blocks.compactMap(\.swimSet))
            message += " " + line.prefix(1).uppercased() + line.dropFirst() + "."
        }
        record(.swim, on: scheduled.id, rule: result.rules.joined(separator: " "), inputs: JSON.string(inputs),
               after: after, message: message, now: now)
        store.save()
    }

    /// W5: the session today, as adjusted, works the upper body hard: a flagged upper-body
    /// lift, hangboard, limit bouldering or campus. Back squat is flagged but not upper body.
    func hostLoadsUpperBody(_ scheduled: ScheduledSession, now: Date) -> Bool {
        let upper: Set<String> = ["shoulders", "chest", "lats", "back", "upper back", "triceps", "biceps", "traps", "rear delts"]
        return store.effectiveSteps(for: scheduled, now: now).contains { step in
            switch step.kind {
            case .exercise(_, let exercise):
                return exercise.shoulderRisk != .none && !upper.isDisjoint(with: exercise.muscleGroups.map { $0.lowercased() })
            case .hang: return true
            case .climb(let block): return block.type == .limitBoulder || block.type == .campus
            case .swim: return false
            }
        }
    }

    /// Days since the last shoulder check-in of 3 or more; nil if there has never been one.
    func daysSinceShoulderPain(now: Date) -> Int? {
        let last = store.all(ShoulderCheckIn.self, sortBy: [SortDescriptor(\.date, order: .reverse)])
            .first { $0.deletedAt == nil && $0.pain >= 3 }
        return last.flatMap {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: $0.date), to: calendar.startOfDay(for: now)).day
        }
    }

    // MARK: Undo

    /// Reverses an event. Recovery events on today's session are undone together
    /// by "Do it as planned".
    func undo(_ event: AdaptationEvent, now: Date = .now) {
        guard event.isActive else { return }
        switch event.kind {
        case .swap:
            if let payload = event.payload(SwapPayload.self), let mine = store.scheduledSession(event.scheduledSessionId),
               let other = store.scheduledSession(payload.other) {
                let id = mine.plannedSessionId
                mine.plannedSessionId = other.plannedSessionId
                other.plannedSessionId = id
            }
        case .rest:
            store.scheduledSession(event.scheduledSessionId)?.status = .planned
        case .move:
            if let moved = store.scheduledSession(event.scheduledSessionId), moved.status == .planned {
                moved.deletedAt = now
            }
        case .drop:
            if let s = store.scheduledSession(event.scheduledSessionId), s.status == .dropped { s.status = .planned }
        default:
            break
        }
        event.undoneAt = now
        event.updatedAt = now
        // Children made alongside it go too.
        for child in store.activeEvents() where child.parentId == event.id { undo(child, now: now) }
        store.save()
    }

    func doAsPlanned(_ scheduled: ScheduledSession, now: Date = .now) {
        for event in store.events(for: scheduled.id) where event.isActive && (event.kind.isRecovery || event.kind == .swim) {
            undo(event, now: now)
        }
    }

    // MARK: Helpers

    func weekScheduled(now: Date) -> [ScheduledSession] {
        let start = WeekMath.weekStart(for: now, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? now
        return store.scheduled(from: start, to: end)
    }

    func weekSessions(now: Date) -> [WeekSession] {
        weekScheduled(now: now).compactMap(store.weekSession)
    }

    @discardableResult
    private func record(_ kind: EventKind, on scheduledId: UUID, rule: String, inputs: String, after: String,
                        message: String, now: Date) -> UUID {
        let event = AdaptationEvent(scheduledSessionId: scheduledId, createdAt: now, kind: kind.rawValue, ruleId: rule,
                                    inputsJSON: inputs, afterJSON: after, message: message)
        store.context.insert(event)
        return event.id
    }

    private func appendToMessage(_ id: UUID, _ text: String) {
        store.activeEvents().first { $0.id == id }?.message += text
    }

    private func reason(_ r: RecoveryReading, _ d: RecoveryRules.Decision) -> String {
        var text = "Recovery is \(r.score)%"
        if let sleep = r.sleepHours, sleep < store.thresholds().shortSleepHours {
            text += " after \(Format.hoursMinutes(sleep)) of sleep"
        }
        if r.source == .estimate { text += " (estimated)" }
        return text + "."
    }

    private func scaleMessage(_ planned: PlannedSession, _ s: Scaling, why: String) -> String {
        var parts: [String] = []
        let steps = store.steps(for: planned)
        let rpes = Set(steps.filter { $0.block.type == .mainLift }.compactMap(\.targetRPE))
        if let top = rpes.max() {
            parts.append("Main lifts stop at RPE \(Format.rpe(top - s.rpeDrop)), not \(Format.rpe(top)).")
        }
        if steps.contains(where: { ($0.block.type == .accessory || $0.block.type == .shoulderAccessory) && $0.targetSets > 1 }) {
            parts.append("Each accessory loses a set.")
        }
        if s.limitToVolume, steps.contains(where: { $0.block.type == .limitBoulder }) {
            parts.append("Limit bouldering becomes volume, two grades under max.")
        }
        if s.capHighRPE { parts.append("Nothing at RPE 9 or above.") }
        return "Eased back a little. " + parts.joined(separator: " ") + " " + why
    }

    private func minutes(of step: SessionStep) -> Int {
        guard case .exercise(let planned, _) = step.kind else { return 0 }
        return max(1, planned.sets * (planned.restSeconds + 40) / 60)
    }

    private func rule(_ outcome: MissedRules.Outcome) -> String {
        switch outcome {
        case .move: "M2"
        case .merge: "M3"
        case .replace, .drop: "M4"
        }
    }

    func dayName(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide))
    }
}
