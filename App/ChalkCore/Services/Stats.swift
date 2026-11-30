import Foundation
import ChalkKit

/// Consistency measures from the store, through ChalkKit's rules.
@MainActor
struct Stats {
    let store: Store
    var calendar: Calendar { store.calendar }

    func dayState(_ day: Date, now: Date) -> Consistency.DayState {
        let start = calendar.startOfDay(for: day)
        let entries = store.scheduled(on: start).filter { store.plannedSession($0.plannedSessionId)?.kind != .minimum }
        let logged = store.workoutLogs().contains { $0.endedAt != nil && calendar.isDate($0.startedAt, inSameDayAs: start) }
        if logged || entries.contains(where: { $0.status.counts }) { return .met }
        let open = entries.filter { $0.status == .planned || $0.status == .inProgress }
        if calendar.isDate(start, inSameDayAs: now) { return open.isEmpty && entries.allSatisfy({ $0.status == .dropped }) ? .rest : .open }
        if entries.contains(where: { $0.status == .missed || $0.status == .planned }) { return .missed }
        return .rest
    }

    /// Days in a row on plan, back to the start of the first plan.
    func streak(now: Date = .now) -> Int {
        // Tracking starts with the first plan or the first workout, whichever is earlier.
        let first = (store.all(Plan.self).map(\.startDate) + store.workoutLogs().map(\.startedAt)).min() ?? now
        var states: [Consistency.DayState] = []
        var day = calendar.startOfDay(for: now)
        while day >= calendar.startOfDay(for: first), states.count < 400 {
            states.append(dayState(day, now: now))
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
        return Consistency.week(planned: planned.count, engineRested: rested.count, done: done.count,
                                minimum: scheduled.filter { $0.status == .minimum }.count,
                                minutes: logs.reduce(0) { $0 + $1.minutes },
                                trainingDays: Set(logs.map { calendar.startOfDay(for: $0.startedAt) }).count)
    }
}

/// "Four", "Two" for counts in titles.
enum Words {
    static func number(_ n: Int) -> String {
        let words = ["None", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
        return words.indices.contains(n) ? words[n] : "\(n)"
    }
}
