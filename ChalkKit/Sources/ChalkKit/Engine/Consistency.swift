import Foundation

/// The four consistency measures (DATA_MODEL.md section 9). Derived, never stored.
public enum Consistency {
    public enum DayState: Sendable, Equatable {
        /// Something that counts was done.
        case met
        /// Nothing was planned, or the engine took the session off (R4).
        case rest
        /// A session was planned and not done.
        case missed
        /// Today, not decided yet.
        case open
    }

    /// Days in a row on plan, ending today. Rest days keep the streak and count
    /// toward it; a missed day ends it; today counts only once it is met.
    /// - Parameter states: one entry per day, most recent (today) first.
    public static func streak(_ states: [DayState]) -> Int {
        var count = 0
        for (i, state) in states.enumerated() {
            switch state {
            case .met, .rest: count += 1
            case .open where i == 0: continue
            case .open, .missed: return count
            }
        }
        return count
    }

    // MARK: The training day ends at 4 am

    /// A training day runs until 4 am the next morning (CLAUDE.md §6.5).
    public static let dayEndHour = 4

    /// The training day an instant belongs to: its calendar day, or the day before until 4 am.
    public static func trainingDay(of date: Date, calendar: Calendar) -> Date {
        calendar.startOfDay(for: calendar.date(byAdding: .hour, value: -dayEndHour, to: date) ?? date)
    }

    /// Counts workouts started after midnight and before 4 am. Such a workout counts for the
    /// day before when that day has nothing yet that counts; otherwise for its own day.
    /// - Parameters:
    ///   - states: each day's state without those workouts, most recent (today) first.
    ///   - late: per day, whether a workout started in the small hours after it.
    public static func credit(_ states: [DayState], late: [Bool]) -> [DayState] {
        var out = states
        // Oldest first, so a day filled by the night before passes its own small hours on.
        for i in out.indices.reversed() where i < late.count && late[i] {
            if out[i] == .missed || out[i] == .open {
                out[i] = .met
            } else if i > 0 {
                out[i - 1] = .met
            }
        }
        return out
    }

    // MARK: The streak, with one earned freeze

    public struct StreakDay: Sendable, Equatable {
        public var state: DayState
        /// The week's session target was reached on this day, which earns a freeze.
        public var earnsFreeze: Bool

        public init(_ state: DayState, earnsFreeze: Bool = false) {
            self.state = state
            self.earnsFreeze = earnsFreeze
        }
    }

    public struct Streak: Sendable, Equatable {
        public var current: Int
        public var longest: Int
        /// A freeze is waiting to cover the next missed day. Only one is held at a time.
        public var freezeHeld: Bool
        /// Days a freeze covered, as indices into the input (oldest first). They keep the
        /// streak without adding to it.
        public var frozen: [Int]
        /// The length of the streak yesterday ended, or 0 when yesterday ended nothing.
        public var lost: Int

        public init(current: Int, longest: Int, freezeHeld: Bool, frozen: [Int], lost: Int) {
            self.current = current
            self.longest = longest
            self.freezeHeld = freezeHeld
            self.frozen = frozen
            self.lost = lost
        }

        /// The freeze covered yesterday.
        public func frozeYesterday(days: Int) -> Bool { frozen.last == days - 2 }
    }

    /// The streak walked from the first day to today. Met and rest days add one; a missed day
    /// uses the freeze if one is held, and otherwise ends the streak. Reaching the week's target
    /// earns a freeze from the next day; holding one already earns nothing more.
    /// - Parameter days: oldest first; the last is today, which only counts once met.
    public static func run(_ days: [StreakDay]) -> Streak {
        var current = 0, longest = 0, held = false, frozen: [Int] = [], lost = 0
        for (i, day) in days.enumerated() {
            switch day.state {
            case .met, .rest:
                current += 1
            case .open where i == days.count - 1:
                break
            case .open, .missed:
                if held {
                    held = false
                    frozen.append(i)
                } else {
                    if i == days.count - 2 { lost = current }
                    current = 0
                }
            }
            longest = max(longest, current)
            if day.earnsFreeze { held = true }
        }
        return Streak(current: current, longest: longest, freezeHeld: held, frozen: frozen, lost: lost)
    }

    /// Which day of a week reached its session target: the first index where the running
    /// total of sessions meets it, or nil when it never does or there is no target.
    public static func targetReached(target: Int, sessionsByDay: [Int]) -> Int? {
        guard target > 0 else { return nil }
        var total = 0
        for (i, n) in sessionsByDay.enumerated() {
            total += n
            if total >= target { return i }
        }
        return nil
    }

    /// 7, 14, 30, 50 and 100 days, then every 100.
    public static let milestones = [7, 14, 30, 50, 100]

    public static func isMilestone(_ streak: Int) -> Bool {
        milestones.contains(streak) || (streak > 100 && streak % 100 == 0)
    }

    public static func nextMilestone(after streak: Int) -> Int {
        milestones.first { $0 > streak } ?? (streak / 100 + 1) * 100
    }

    public struct WeekScore: Sendable, Equatable {
        public var planned: Int
        /// Planned less sessions the engine took off.
        public var target: Int
        public var done: Int
        /// Imported activities that count on their own (not also logged in Chalk), one per
        /// day per sport family. They add to the week; they never fill a planned session.
        public var imported: Int
        public var minimum: Int
        public var minutes: Int
        public var trainingDays: Int

        /// Sessions per week (DATA_MODEL.md section 9): planned sessions done plus imported ones.
        public var sessions: Int { done + imported }
        /// The week reached its session target, counting other sports. Adherence stays plan-only.
        public var metTarget: Bool { target > 0 && sessions >= target }

        /// Against the adjusted plan.
        public var adherence: Double { target == 0 ? 0 : min(1, Double(done) / Double(target)) }
        /// Against the plan as written.
        public var rawAdherence: Double { planned == 0 ? 0 : min(1, Double(done) / Double(planned)) }
    }

    /// - Parameters:
    ///   - planned: distinct planned sessions in the week.
    ///   - engineRested: sessions R4 took off the target.
    ///   - done: planned sessions completed in any way that counts, including minimum.
    public static func week(planned: Int, engineRested: Int, done: Int, imported: Int = 0, minimum: Int,
                            minutes: Int, trainingDays: Int) -> WeekScore {
        WeekScore(planned: planned, target: max(0, planned - engineRested), done: done, imported: imported,
                  minimum: minimum, minutes: minutes, trainingDays: trainingDays)
    }

    /// Imported activities count once per local day per sport family.
    public static func importedSessions(_ items: [(day: String, family: String)]) -> Int {
        Set(items.map { "\($0.day)|\($0.family)" }).count
    }
}
