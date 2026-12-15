import Foundation
import ChalkKit

/// Today's streak for the screens: the count, Chip's mood and Chip's line.
///
/// The mood comes from `Pressure` (ChalkKit) and the line is the mascot voice of DESIGN.md §6:
/// pressure and guilt with the way out named, except on a pain or red day, when it asks only
/// for the 12 minute version or rest, and on rest days, when it sleeps.
struct StreakStatus: Equatable {
    var count: Int
    var longest: Int
    var freezeHeld: Bool
    var frozeYesterday: Bool
    /// The streak yesterday ended, or 0.
    var lost: Int
    var answered: Bool
    var gentle: Bool
    var mood: ChipMood
    /// Chip speaking.
    var line: String
    /// The facts under the line, in the coach's voice.
    var detail: String
}

extension StreakStatus {
    @MainActor
    static func make(store: Store, now: Date) -> StreakStatus {
        let calendar = store.calendar
        let (run, today, days) = Stats(store: store).streakToday(now: now)
        let trainingDay = Consistency.trainingDay(of: now, calendar: calendar)
        let minute = max(0, Int(now.timeIntervalSince(trainingDay) / 60))

        let entries = store.scheduled(on: trainingDay).filter { store.plannedSession($0.plannedSessionId)?.kind != .minimum }
        let next = entries.first { $0.status == .planned || $0.status == .inProgress }
        let session = next.flatMap { store.plannedSession($0.plannedSessionId) }
        let start = next?.startAt.map { Int($0.timeIntervalSince(trainingDay) / 60) % (24 * 60) }

        let day = Pressure.Day(answered: today == .met, rest: today == .rest, start: start,
                               gentle: isGentle(store: store, day: trainingDay, now: now), lostYesterday: run.lost > 0)
        var mood = ChipMood(rawValue: Pressure.mood(at: minute, day: day).rawValue) ?? .ready
        #if DEBUG
        // Screenshot runs: `-ChalkQAMood crumbling` shows that mood.
        if let raw = UserDefaults.standard.string(forKey: "ChalkQAMood"), let forced = ChipMood(rawValue: raw) { mood = forced }
        #endif
        let frozeYesterday = run.frozeYesterday(days: days)

        return StreakStatus(
            count: run.current, longest: run.longest, freezeHeld: run.freezeHeld, frozeYesterday: frozeYesterday,
            lost: run.lost, answered: day.answered, gentle: day.gentle, mood: mood,
            line: line(mood: mood, count: run.current, lost: run.lost, gentle: day.gentle, frozeYesterday: frozeYesterday,
                       session: session?.name, start: next?.startAt, now: now),
            detail: detail(count: run.current, longest: run.longest, freezeHeld: run.freezeHeld))
    }

    /// A pain check-in of 3/10 or more in the last day, or a red recovery reading today.
    @MainActor
    static func isGentle(store: Store, day: Date, now: Date) -> Bool {
        let since = now.addingTimeInterval(-24 * 3600)
        let pain = store.all(ShoulderCheckIn.self).contains {
            $0.deletedAt == nil && $0.date >= since && $0.date <= now && $0.pain >= Prehab.painThreshold
        }
        let red = store.reading(on: day).map { store.thresholds().band($0.score) == .red } ?? false
        return pain || red
    }

    static func line(mood: ChipMood, count: Int, lost: Int, gentle: Bool, frozeYesterday: Bool,
                     session: String?, start: Date?, now: Date) -> String {
        if gentle, mood != .proud, mood != .asleep {
            return "Today the 12 minute version is enough, or rest. The streak holds either way."
        }
        let name = session ?? "Today's session"
        switch mood {
        case .proud:
            return "Chalked up. \(daysText(count))."
        case .ready:
            if frozeYesterday { return "Your freeze covered yesterday. That was the only one." }
            if let start { return "\(name) at \(start.formatted(date: .omitted, time: .shortened)). I'll be here." }
            return session.map { "\($0) today. I'll be here." } ?? "I'll be here."
        case .waiting:
            return "It's \(now.formatted(date: .omitted, time: .shortened)). \(name) is still waiting, and so am I."
        case .worried:
            if count > 1 { return "\(Words.number(count)) days in a row, and tonight is where it ends unless you move." }
            if count == 1 { return "One day so far, and tonight is where it ends unless you move." }
            return "Nothing yet today. Twelve minutes still counts."
        case .crumbling:
            if count > 1 { return "I'm crumbling. Twelve minutes before 4 am keeps all \(count) days." }
            if count == 1 { return "I'm crumbling. Twelve minutes before 4 am keeps the streak." }
            return "I'm crumbling. Twelve minutes before 4 am starts a streak."
        case .wrecked:
            return lost > 0 ? "You left me. \(daysText(lost)), gone. Start again today." : "Start again today."
        case .asleep:
            return "Rest day. I'm sleeping too."
        }
    }

    static func detail(count: Int, longest: Int, freezeHeld: Bool) -> String {
        var parts = [freezeHeld ? "A freeze is ready for one missed day" : "Reach this week's target to earn a freeze"]
        let mark = Consistency.nextMilestone(after: count)
        parts.append("\(mark - count) more to reach \(mark)")
        if longest > count { parts.append("best \(longest)") }
        return parts.joined(separator: ", ") + "."
    }

    static func daysText(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }
}
