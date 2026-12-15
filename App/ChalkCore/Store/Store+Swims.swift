import Foundation
import SwiftData
import ChalkKit

// Swims (Phase 10, docs/SWIMMING.md). The phone stays in the locker and the watch keeps
// the time, so a swim set is logged with one tap, after it, rather than timed live.

extension Store {
    /// A swim with no plan behind it: a workout of kind swim, logged set by set.
    func startSwim(now: Date) -> WorkoutLog {
        let log = WorkoutLog(name: "Swim", kind: .swim, startedAt: now, entryMode: .live)
        context.insert(log)
        save()
        return log
    }

    /// The one step of an unplanned swim. The block is built from the workout's id, never
    /// inserted, and has no swim set of its own: every set is added as you go.
    func openSwimSteps(for log: WorkoutLog) -> [SessionStep] {
        let block = PlannedBlock(id: log.id, sessionId: log.id, order: 0, type: .swim,
                                 notes: "Swim what you like. Add each set, or just the distance, when you finish it.")
        return [SessionStep(id: block.id, block: block, kind: .swim([]))]
    }

    /// Writes the set as the plan wrote it: one tap at the pool.
    @discardableResult
    func logSwimAsPlanned(_ block: PlannedBlock, in log: WorkoutLog, now: Date = .now) -> SwimLog? {
        guard let set = block.swimSet else { return nil }
        let swim = SwimLog(workoutLogId: log.id, plannedBlockId: block.id, order: nextSwimOrder(in: log),
                           stroke: set.stroke, reps: set.reps, distanceM: set.distanceM,
                           continuous: set.stroke == .drill ? false : nil, loggedAt: now)
        swim.restSeconds = set.restSeconds > 0 ? set.restSeconds : nil
        swim.drill = set.stroke == .drill ? set.drill : nil
        context.insert(swim)
        save()
        return swim
    }

    /// Adds a swim from the editor, against a planned set or on its own.
    @discardableResult
    func addSwim(_ draft: SwimDraft, block: PlannedBlock?, in log: WorkoutLog, now: Date = .now) -> SwimLog {
        let swim = SwimLog(workoutLogId: log.id, plannedBlockId: block?.id, order: nextSwimOrder(in: log),
                           stroke: draft.stroke, reps: draft.reps, distanceM: draft.distanceM, loggedAt: now)
        swim.restSeconds = block?.swimSet.flatMap { $0.restSeconds > 0 ? $0.restSeconds : nil }
        draft.apply(to: swim)
        context.insert(swim)
        save()
        return swim
    }

    func update(_ swim: SwimLog, with draft: SwimDraft) {
        draft.apply(to: swim)
        save()
    }

    /// How a drill felt, from the pool step's one-tap row (1 to 5); nil clears it.
    func setFeel(_ feel: Int?, on swim: SwimLog) {
        guard swim.drill != nil, feel.map({ SwimDrill.feelLabel($0) != nil }) ?? true else { return }
        swim.feel = feel
        swim.updatedAt = .now
        save()
    }

    /// Every logged set of a drill, from workouts not deleted, for its detail screen.
    func drillHistory(_ drill: SwimDrill) -> DrillHistory {
        let id: String? = drill.id
        let d = FetchDescriptor<SwimLog>(predicate: #Predicate { $0.drill == id && $0.deletedAt == nil })
        let swims = (try? context.fetch(d)) ?? []
        let logs = Dictionary(uniqueKeysWithValues: workoutLogs().map { ($0.id, $0) })
        let entries = swims.compactMap { swim -> DrillHistory.Entry? in
            guard let log = logs[swim.workoutLogId] else { return nil }
            return DrillHistory.Entry(workoutId: log.id, date: log.startedAt, reps: swim.reps,
                                      distanceM: swim.distanceM, feel: swim.feel)
        }
        return DrillHistory(drill: drill, entries: entries)
    }

    /// How many workouts each drill was swum in, for the library's rows.
    func drillCounts() -> [String: Int] {
        let d = FetchDescriptor<SwimLog>(predicate: #Predicate { $0.drill != nil && $0.deletedAt == nil })
        let live = Set(workoutLogs().map(\.id))
        var seen: [String: Set<UUID>] = [:]
        for swim in (try? context.fetch(d)) ?? [] where live.contains(swim.workoutLogId) {
            if let drill = swim.drill { seen[drill, default: []].insert(swim.workoutLogId) }
        }
        return seen.mapValues(\.count)
    }

    /// A drill set added to a plan session's pool: four 25s with 15 seconds' rest, the
    /// shape the plan uses for a first go at a drill.
    @discardableResult
    func addDrill(_ drill: SwimDrill, to session: PlannedSession, now: Date = .now) -> PlannedBlock {
        addSwimSet(SwimSet(role: .drill, stroke: .drill, reps: 4, distanceM: 25, restSeconds: 15,
                           gear: drill.gear, drill: drill.id), to: session, now: now)
    }

    private func nextSwimOrder(in log: WorkoutLog) -> Int {
        (swims(in: log).map(\.order).max() ?? -1) + 1
    }

    /// CSS from a 400 and a 200 logged against test sets in this workout, when both are
    /// timed and valid (SWIMMING.md section 2).
    func css(in log: WorkoutLog) -> Double? {
        let tests = swims(in: log).filter { swim in
            swim.seconds != nil && swim.reps == 1 && swim.plannedBlockId.flatMap(block)?.swimSet?.role == .test
        }
        guard let t400 = tests.last(where: { $0.distanceM == 400 })?.seconds,
              let t200 = tests.last(where: { $0.distanceM == 200 })?.seconds else { return nil }
        return SwimPace.css(seconds400: Double(t400), seconds200: Double(t200))
    }
}

/// A swim set being entered or changed. Shared by the pool step, quick entry and History.
struct SwimDraft: Equatable {
    var stroke: SwimStroke = .free
    var reps = 1
    var distanceM = 100
    var seconds: Int?
    var rpe: Double?
    var strokesPer25: Int?
    var continuous = true
    var note = ""
    /// A `SwimDrill` id, kept only while the stroke is drill.
    var drill: String?
    /// How the drill felt, 1 to 5.
    var feel: Int?

    init() {}

    init(_ set: SwimSet) {
        stroke = set.stroke
        reps = set.reps
        distanceM = set.distanceM
        continuous = set.reps <= 1
        drill = set.drill
    }

    init(_ swim: SwimLog) {
        stroke = swim.stroke
        reps = swim.reps
        distanceM = swim.distanceM
        seconds = swim.seconds
        rpe = swim.rpe
        strokesPer25 = swim.strokesPer25
        continuous = swim.continuous
        note = swim.note
        drill = swim.drill
        feel = swim.feel
    }

    func apply(to swim: SwimLog) {
        swim.strokeRaw = stroke.rawValue
        swim.reps = max(1, reps)
        swim.distanceM = max(0, distanceM)
        swim.seconds = seconds
        swim.rpe = rpe
        swim.strokesPer25 = strokesPer25
        // A drill is never the continuous swim the 1500 m goal counts.
        swim.continuous = reps <= 1 && continuous && stroke != .drill
        swim.note = note
        swim.drill = stroke == .drill ? drill : nil
        swim.feel = swim.drill == nil ? nil : feel
        swim.updatedAt = .now
    }
}

extension SwimLog {
    /// "6 × 50 freestyle, 4:10, RPE 6", "800 freestyle, without stopping" or
    /// "4 × 25 catch-up, felt smooth".
    var line: String {
        var parts = ["\(reps > 1 ? "\(reps) × \(distanceM)" : "\(distanceM)") \(what)"]
        if let feel = feel.flatMap(SwimDrill.feelLabel) { parts.append("felt \(feel.lowercased())") }
        if let seconds { parts.append(SwimPace.format(Double(seconds))) }
        if let rpe { parts.append("RPE \(Format.rpe(rpe))") }
        if reps <= 1, continuous { parts.append("without stopping") }
        return parts.joined(separator: ", ")
    }

    /// The stroke, or the drill's name for a drill set: "freestyle", "catch-up".
    var what: String {
        guard stroke == .drill, let drill else { return stroke.label }
        return SwimDrill.named(drill)?.inlineName ?? drill
    }

    /// Pace per 100 m for a timed single swim of 100 m or more.
    var pacePer100: Double? {
        guard reps <= 1, distanceM >= 100, let seconds else { return nil }
        return SwimPace.per100(distanceM: Double(distanceM), seconds: Double(seconds))
    }
}

enum SwimText {
    /// "1,000 m".
    static func metres(_ m: Int) -> String { "\(m.formatted(.number.grouping(.automatic)))\u{00A0}m" }

    /// "8:40" from seconds, or nil.
    static func time(_ seconds: Int?) -> String? { seconds.map { SwimPace.format(Double($0)) } }

    /// Reads "8:40", "8.40" or "520" (seconds). Nil for anything else or zero.
    static func parseTime(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(whereSeparator: { $0 == ":" || $0 == "." }).map(String.init)
        if parts.count == 1, let s = Int(parts[0]), s > 0 { return s }
        if parts.count == 2, let m = Int(parts[0]), let s = Int(parts[1]), s < 60, m * 60 + s > 0 { return m * 60 + s }
        return nil
    }
}

/// Where the 26 week progression stands (SWIMMING.md section 7). The phase is the calendar
/// default: Claude moves the written swims on at each passed exit test, and the app only
/// needs the phase for the paddle gate (W7).
enum SwimPlan {
    /// Monday of week 1.
    static let start = DateComponents(year: 2026, month: 12, day: 14)

    /// The 1-based week of the progression; 1 before it starts.
    static func week(on date: Date, calendar: Calendar) -> Int {
        guard let first = calendar.date(from: start) else { return 1 }
        let days = calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: date)).day ?? 0
        return max(1, days / 7 + 1)
    }

    static func phase(on date: Date, calendar: Calendar) -> SwimPhase {
        SwimPhase.guide(week: week(on: date, calendar: calendar))
    }
}
