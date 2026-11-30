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

    func dayState(_ day: Date, now: Date, importedDays: Set<Date>? = nil) -> Consistency.DayState {
        let start = calendar.startOfDay(for: day)
        let entries = store.scheduled(on: start).filter { store.plannedSession($0.plannedSessionId)?.kind != .minimum }
        let logged = store.workoutLogs().contains { $0.endedAt != nil && calendar.isDate($0.startedAt, inSameDayAs: start) }
        let otherSport = (importedDays ?? Set(imported().map { calendar.startOfDay(for: $0.startAt) })).contains(start)
        if logged || otherSport || entries.contains(where: { $0.status.counts }) { return .met }
        let open = entries.filter { $0.status == .planned || $0.status == .inProgress }
        if calendar.isDate(start, inSameDayAs: now) { return open.isEmpty && entries.allSatisfy({ $0.status == .dropped }) ? .rest : .open }
        if entries.contains(where: { $0.status == .missed || $0.status == .planned }) { return .missed }
        return .rest
    }

    /// Days in a row on plan, back to the start of the first plan.
    func streak(now: Date = .now) -> Int {
        // Tracking starts with the first plan or the first workout, whichever is earlier.
        let first = (store.all(Plan.self).map(\.startDate) + store.workoutLogs().map(\.startedAt)).min() ?? now
        let importedDays = Set(imported().map { calendar.startOfDay(for: $0.startAt) })
        var states: [Consistency.DayState] = []
        var day = calendar.startOfDay(for: now)
        while day >= calendar.startOfDay(for: first), states.count < 400 {
            states.append(dayState(day, now: now, importedDays: importedDays))
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return Consistency.streak(states)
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
