import Foundation
import ChalkKit

/// Consistency measures from the store, through ChalkKit's rules.
@MainActor
struct Stats {
    let store: Store
    var calendar: Calendar { store.calendar }

    /// An imported workout that counts on its own toward consistency.
    struct Imported {
        let id: UUID
        let name: String
        let sport: String
        let family: String
        let startAt: Date
        let minutes: Int
        /// Uploaded from Health and not merged by the server yet.
        let provisional: Bool
    }

    /// Activities that count on their own, plus Health workouts the server hasn't merged
    /// yet when they don't overlap something already counted. Offline, this is what counts.
    func imported(from start: Date = .distantPast, to end: Date = .distantFuture) -> [Imported] {
        let activities = store.all(Activity.self).filter { $0.deletedAt == nil && $0.startAt >= start && $0.startAt < end }
        let logs = store.workoutLogs().filter { $0.endedAt != nil }
        var out = activities.filter(\.countsOnItsOwn).map {
            Imported(id: $0.id, name: $0.name, sport: $0.sport, family: $0.sportFamily, startAt: $0.startAt, minutes: $0.minutes, provisional: false)
        }
        let pending = store.all(ActivitySource.self).filter {
            $0.deletedAt == nil && $0.activityId == nil && $0.startAt >= start && $0.startAt < end
        }
        for s in pending {
            let overlaps = activities.contains { Self.closeInTime($0.startAt, $0.endAt, s.startAt, s.endAt) }
                || logs.contains { Self.closeInTime($0.startedAt, $0.endedAt ?? $0.startedAt, s.startAt, s.endAt) }
            if !overlaps {
                out.append(Imported(id: s.id, name: Sports.label(s.sport), sport: s.sport, family: Sports.family(s.sport),
                                    startAt: s.startAt, minutes: s.movingSeconds / 60, provisional: true))
            }
        }
        return out.sorted { $0.startAt < $1.startAt }
    }

    /// The server's rule: starts within 5 minutes, or overlaps by 70% of the shorter.
    static func closeInTime(_ aStart: Date, _ aEnd: Date, _ bStart: Date, _ bEnd: Date) -> Bool {
        if abs(aStart.timeIntervalSince(bStart)) <= 300 { return true }
        let overlap = min(aEnd, bEnd).timeIntervalSince(max(aStart, bStart))
        let shorter = min(aEnd.timeIntervalSince(aStart), bEnd.timeIntervalSince(bStart))
        return shorter > 0 && overlap / shorter >= 0.7
    }

    /// Everything the streak reads, fetched once rather than once a day.
    struct History {
        /// Scheduled entries by day, the 12 minute version left out.
        var entries: [Date: [ScheduledSession]] = [:]
        /// Days with a workout or a counted import between 4 am and midnight.
        var did: Set<Date> = []
        /// Days followed by a workout or import between midnight and 4 am (`Consistency.credit`).
        var late: Set<Date> = []
        /// Imported sessions per day, one per sport family.
        var importedByDay: [Date: Int] = [:]
        /// Entries the engine took off with an active rest event (R4).
        var rested: Set<UUID> = []
        var first: Date
    }

    func history(now: Date) -> History {
        let logs = store.workoutLogs().filter { $0.endedAt != nil }
        let imports = imported()
        // Tracking starts with the first plan or the first workout, whichever is earlier.
        let first = calendar.startOfDay(for: (store.all(Plan.self).map(\.startDate) + logs.map(\.startedAt)).min() ?? now)
        var h = History(first: first)
        let end = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: now)) ?? now
        let minimum = Set(store.all(PlannedSession.self).filter { $0.kind == .minimum }.map(\.id))
        for entry in store.scheduled(from: first, to: end) where !minimum.contains(entry.plannedSessionId) {
            h.entries[calendar.startOfDay(for: entry.date), default: []].append(entry)
        }
        for start in logs.map(\.startedAt) + imports.map(\.startAt) {
            let day = calendar.startOfDay(for: start)
            if calendar.component(.hour, from: start) < Consistency.dayEndHour {
                if let before = calendar.date(byAdding: .day, value: -1, to: day) { h.late.insert(before) }
            } else {
                h.did.insert(day)
            }
        }
        var families: [Date: Set<String>] = [:]
        for item in imports { families[calendar.startOfDay(for: item.startAt), default: []].insert(item.family) }
        h.importedByDay = families.mapValues(\.count)
        h.rested = Set(store.activeEvents().filter { $0.kind == .rest }.map(\.scheduledSessionId))
        return h
    }

    /// A day's state, leaving workouts started before 4 am to `Consistency.credit`.
    func dayState(_ day: Date, now: Date, history h: History) -> Consistency.DayState {
        let start = calendar.startOfDay(for: day)
        let entries = h.entries[start] ?? []
        if h.did.contains(start) || entries.contains(where: { $0.status.counts }) { return .met }
        let open = entries.filter { $0.status == .planned || $0.status == .inProgress }
        if start == Consistency.trainingDay(of: now, calendar: calendar) {
            return open.isEmpty && entries.allSatisfy({ $0.status == .dropped }) ? .rest : .open
        }
        if entries.contains(where: { $0.status == .missed || $0.status == .planned }) { return .missed }
        return .rest
    }

    /// The streak with the 4 am day end and the earned freeze, back to the first plan.
    func streakRun(now: Date = .now) -> Consistency.Streak {
        streakToday(now: now).streak
    }

    /// The streak, plus today's state with small-hours workouts counted.
    func streakToday(now: Date = .now) -> (streak: Consistency.Streak, today: Consistency.DayState, days: Int) {
        let h = history(now: now)
        var days: [Date] = []
        var day = Consistency.trainingDay(of: now, calendar: calendar)
        while day >= h.first, days.count < 400 {
            days.append(day)
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        let states = Consistency.credit(days.map { dayState($0, now: now, history: h) }, late: days.map { h.late.contains($0) })
        let earns = freezeDays(in: days, history: h)
        let run = Consistency.run(zip(days, states).reversed().map { Consistency.StreakDay($1, earnsFreeze: earns.contains($0)) })
        return (run, states.first ?? .open, days.count)
    }

    /// Days a week reached its session target, which earns a freeze.
    private func freezeDays(in days: [Date], history h: History) -> Set<Date> {
        var out: Set<Date> = []
        for weekStart in Set(days.map { WeekMath.weekStart(for: $0, calendar: calendar) }) {
            let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
            let entries = week.flatMap { h.entries[$0] ?? [] }
            let planned = Set(entries.map(\.plannedSessionId))
            let rested = Set(entries.filter { h.rested.contains($0.id) }.map(\.plannedSessionId))
            let perDay = week.map { d in (h.entries[d] ?? []).filter { $0.status.counts }.count + (h.importedByDay[d] ?? 0) }
            if let i = Consistency.targetReached(target: planned.count - rested.count, sessionsByDay: perDay) { out.insert(week[i]) }
        }
        return out
    }

    /// Days in a row on plan, back to the start of the first plan.
    func streak(now: Date = .now) -> Int {
        streakRun(now: now).current
    }

    func week(containing date: Date) -> Consistency.WeekScore {
        let start = WeekMath.weekStart(for: date, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? date
        let scheduled = store.scheduled(from: start, to: end)
            .filter { store.plannedSession($0.plannedSessionId)?.kind != .minimum }
        let planned = Set(scheduled.map(\.plannedSessionId))
        let done = Set(scheduled.filter { $0.status.counts }.map(\.plannedSessionId))
        let rested = Set(scheduled.filter { s in
            store.events(for: s.id).contains { $0.isActive && $0.kind == .rest }
        }.map(\.plannedSessionId))
        let logs = store.workoutLogs().filter { $0.endedAt != nil && $0.startedAt >= start && $0.startedAt < end }
        let other = imported(from: start, to: end)
        let days = Set(logs.map { calendar.startOfDay(for: $0.startedAt) } + other.map { calendar.startOfDay(for: $0.startAt) })
        return Consistency.week(planned: planned.count, engineRested: rested.count, done: done.count,
                                imported: Consistency.importedSessions(other.map { (StableId.dayKey($0.startAt, calendar: calendar), $0.family) }),
                                minimum: scheduled.filter { $0.status == .minimum }.count,
                                minutes: logs.reduce(0) { $0 + $1.minutes } + other.reduce(0) { $0 + $1.minutes },
                                trainingDays: days.count)
    }
}

/// "Four", "Two" for counts in titles.
enum Words {
    static func number(_ n: Int) -> String {
        let words = ["None", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
        return words.indices.contains(n) ? words[n] : "\(n)"
    }
}
