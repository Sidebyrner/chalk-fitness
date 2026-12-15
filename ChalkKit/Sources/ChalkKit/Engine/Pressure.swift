import Foundation

/// How the streak leans on a training day that nothing has answered yet (Phase 11, DESIGN.md §6).
///
/// Times are minutes after the training day's midnight. The day ends at 4 am the next morning,
/// minute 1680 (`deadline`), so a 1 am session is minute 1500. Nothing here reads a clock.
public enum Pressure {
    /// The mascot's moods, from best to worst, plus sleep for rest days.
    public enum Mood: String, Sendable, CaseIterable, Comparable {
        /// Something that counts is done.
        case proud
        /// Before the session time.
        case ready
        /// The session time has passed.
        case waiting
        /// Evening, still nothing.
        case worried
        /// The last four hours before 4 am.
        case crumbling
        /// The day was missed; also the morning after.
        case wrecked
        /// A rest day: planned, taken by the engine, or nothing scheduled.
        case asleep

        private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
        public static func < (a: Mood, b: Mood) -> Bool { a.rank < b.rank }
    }

    /// 4 am the next morning.
    public static let deadline = (24 + Consistency.dayEndHour) * 60
    /// Worried from 8 pm at the earliest.
    public static let evening = 20 * 60
    /// Crumbling for the last four hours.
    public static let lastCall = 24 * 60
    /// Waiting from 1 pm when the session has no time.
    public static let noonish = 13 * 60

    public struct Day: Sendable, Equatable {
        /// Something that counts is done.
        public var answered: Bool
        /// Nothing is asked of today.
        public var rest: Bool
        /// The session's clock time, minutes after midnight. Times before 4 am are read as the
        /// small hours after the day.
        public var start: Int?
        /// A pain check-in of 3/10 or more, or a red recovery day. The pressure stops at worried
        /// and asks only for the 12 minute version or a rest day.
        public var gentle: Bool
        /// Yesterday ended a streak.
        public var lostYesterday: Bool

        public init(answered: Bool = false, rest: Bool = false, start: Int? = nil, gentle: Bool = false, lostYesterday: Bool = false) {
            self.answered = answered
            self.rest = rest
            self.start = start
            self.gentle = gentle
            self.lostYesterday = lostYesterday
        }

        /// The session time on the training day's clock.
        var startMinute: Int? {
            start.map { $0 < Consistency.dayEndHour * 60 ? $0 + 24 * 60 : $0 }
        }
    }

    public struct Moment: Sendable, Equatable {
        public var minute: Int
        public var mood: Mood

        public init(_ minute: Int, _ mood: Mood) {
            self.minute = minute
            self.mood = mood
        }
    }

    /// The moods an unanswered day moves through, each with the minute it starts, from midnight
    /// to the deadline. A widget timeline is these moments; it decays with the app closed.
    public static func moments(for day: Day) -> [Moment] {
        if day.answered { return [Moment(0, .proud)] }
        if day.rest { return [Moment(0, .asleep)] }
        let waiting = day.startMinute.map { $0 + 15 } ?? noonish
        var marks = [
            Moment(0, day.lostYesterday ? .wrecked : .ready),
            Moment(waiting, .waiting),
            Moment(max(evening, waiting + 60), .worried),
            // A session set after midnight gets its half hour before the last call starts.
            Moment(max(lastCall, waiting + 30), .crumbling),
            Moment(deadline, .wrecked),
        ]
        if day.gentle {
            marks = marks.map { Moment($0.minute, min($0.mood, .worried)) }
        }
        // The day only gets worse: a late session can skip a mood, never undo one. The morning
        // after a lost streak starts wrecked and then follows the day like any other.
        var out = [marks[0]]
        for mark in marks.dropFirst().sorted(by: { $0.minute < $1.minute }) {
            let last = out[out.count - 1]
            let floor: Mood? = out.count == 1 && last.mood == .wrecked ? nil : last.mood
            if let floor, mark.mood <= floor { continue }
            if mark.minute <= last.minute {
                out[out.count - 1].mood = mark.mood
            } else {
                out.append(mark)
            }
        }
        return out
    }

    public static func mood(at minute: Int, day: Day) -> Mood {
        moments(for: day).last { $0.minute <= minute }?.mood ?? .ready
    }

    public struct Nudge: Sendable, Equatable {
        public var minute: Int
        /// 1, 2 or 3: each says more than the last.
        public var level: Int
        public var mood: Mood

        public init(_ minute: Int, level: Int, mood: Mood) {
            self.minute = minute
            self.level = level
            self.mood = mood
        }
    }

    /// Fallback times without a session time: 1 pm, 8:30 pm and 12:30 am.
    public static let fallbackNudges = [13 * 60, 20 * 60 + 30, 24 * 60 + 30]
    /// No nudge later than 3 am.
    public static let latestNudge = deadline - 60
    /// Nudges are at least this far apart.
    public static let spacing = 90

    /// The three nudges for an unanswered training day, escalating toward 4 am. None on a
    /// rest day or once the day counts.
    /// - Parameter quiet: minutes (on the training day's clock) when nothing should fire, such
    ///   as a shift. A nudge inside it moves to just before it, or just after it, or is dropped.
    public static func nudges(for day: Day, quiet: Range<Int>? = nil) -> [Nudge] {
        guard !day.answered, !day.rest else { return [] }
        var times: [Int]
        if let start = day.startMinute {
            let first = start + 30
            let second = max(first + 120, fallbackNudges[1])
            times = [first, second, max(second + 120, fallbackNudges[2])]
        } else {
            times = fallbackNudges
        }
        var placed: [Int] = []
        for wanted in times {
            let earliest = (placed.last ?? -spacing) + spacing
            var candidates = [wanted]
            if let quiet, quiet.contains(wanted) {
                candidates = [quiet.lowerBound - 15, quiet.upperBound + 5]
            }
            if let minute = candidates.first(where: { $0 >= max(0, earliest) && $0 <= latestNudge && !(quiet?.contains($0) ?? false) }) {
                placed.append(minute)
            } else if let minute = [max(wanted, earliest)].first(where: { $0 <= latestNudge && !(quiet?.contains($0) ?? false) }) {
                placed.append(minute)
            }
        }
        return placed.enumerated().map { i, minute in
            Nudge(minute, level: i + 1, mood: mood(at: minute, day: day))
        }
    }
}
