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
    /// What today's streak is worked out from: the run so far and today as `Pressure` sees it.
    struct Basis {
        var run: Consistency.Streak
        /// Midnight at the start of the training day, which runs until 4 am the next morning.
        var trainingDay: Date
        var day: Pressure.Day
        var session: String?
        var startAt: Date?
        var frozeYesterday: Bool
    }

    @MainActor
    static func basis(store: Store, now: Date) -> Basis {
        let calendar = store.calendar
        let (run, today, days) = Stats(store: store).streakToday(now: now)
        let trainingDay = Consistency.trainingDay(of: now, calendar: calendar)
        let entries = store.scheduled(on: trainingDay).filter { store.plannedSession($0.plannedSessionId)?.kind != .minimum }
        let next = entries.first { $0.status == .planned || $0.status == .inProgress }
        var gentle = isGentle(store: store, day: trainingDay, now: now)
        #if DEBUG
        // Screenshot runs: `-ChalkQAGentle YES` treats today as a pain or red day.
        if UserDefaults.standard.bool(forKey: "ChalkQAGentle") { gentle = true }
        #endif
        let day = Pressure.Day(answered: today == .met, rest: today == .rest, start: minute(of: next?.startAt, in: trainingDay),
                               gentle: gentle, lostYesterday: run.lost > 0)
        return Basis(run: run, trainingDay: trainingDay, day: day,
                     session: next.flatMap { store.plannedSession($0.plannedSessionId) }?.name,
                     startAt: next?.startAt, frozeYesterday: run.frozeYesterday(days: days))
    }

    /// Minutes after midnight on the training day, for `Pressure.Day.start`.
    static func minute(of time: Date?, in trainingDay: Date) -> Int? {
        time.map { (Int($0.timeIntervalSince(trainingDay) / 60) % (24 * 60) + 24 * 60) % (24 * 60) }
    }

    @MainActor
    static func make(store: Store, now: Date) -> StreakStatus {
        let b = basis(store: store, now: now)
        let minute = max(0, Int(now.timeIntervalSince(b.trainingDay) / 60))
        var mood = ChipMood(rawValue: Pressure.mood(at: minute, day: b.day).rawValue) ?? .ready
        #if DEBUG
        // Screenshot runs: `-ChalkQAMood crumbling` shows that mood.
        if let raw = UserDefaults.standard.string(forKey: "ChalkQAMood"), let forced = ChipMood(rawValue: raw) { mood = forced }
        #endif
        let run = b.run
        return StreakStatus(
            count: run.current, longest: run.longest, freezeHeld: run.freezeHeld, frozeYesterday: b.frozeYesterday,
            lost: run.lost, answered: b.day.answered, gentle: b.day.gentle, mood: mood,
            line: line(mood: mood, count: run.current, lost: run.lost, gentle: b.day.gentle, frozeYesterday: b.frozeYesterday,
                       session: b.session, start: b.startAt, now: now),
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

    // MARK: Notifications

    /// Today's nudges, in Chip's voice and with the count. On a pain or red day every level
    /// asks only for the 12 minute version or rest.
    static func nudge(level: Int, mood: ChipMood, count: Int, gentle: Bool,
                      session: String?, start: Date?, at: Date) -> (title: String, body: String) {
        if gentle {
            return ("An easy day counts",
                    "Today the 12 minute version is enough, or make it a rest day. The streak holds either way.")
        }
        let shown: ChipMood = switch level {
        case 1: max(mood, .waiting)
        case 2: max(mood, .worried)
        default: max(mood, .crumbling)
        }
        return (shown.spoken, line(mood: shown, count: count, lost: 0, gentle: false, frozeYesterday: false,
                                   session: session, start: start, now: at))
    }

    /// Nudges for days the app has not run on yet: no count and no guilt, since the streak,
    /// pain and recovery that day are not known.
    static func neutralNudge(level: Int, session: String) -> (title: String, body: String) {
        switch level {
        case 1: ("Chip", "\(session) today. Twelve minutes counts too.")
        case 2: ("Chip", "Still time for \(session), or the 12 minute version.")
        default: ("Chip", "Twelve minutes before 4 am keeps the streak.")
        }
    }

    /// The morning after a missed day. Nothing when there was no streak to lose.
    /// After a pain or red day it is plain, with no guilt.
    static func lostNotice(count: Int, freezeHeld: Bool, gentle: Bool) -> (title: String, body: String)? {
        if freezeHeld { return ("Chip", "Your freeze covered yesterday. That was the only one.") }
        guard count > 0 else { return nil }
        if gentle { return ("Chip", "The streak starts again today. Twelve minutes is enough to begin.") }
        return (ChipMood.wrecked.spoken, "You left me. \(daysText(count)), gone. Start again today.")
    }

    static func daysText(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }
}
