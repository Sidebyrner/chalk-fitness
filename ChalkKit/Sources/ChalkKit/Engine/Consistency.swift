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
