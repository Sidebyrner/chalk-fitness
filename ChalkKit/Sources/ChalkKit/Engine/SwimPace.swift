import Foundation

/// Swim pace and progress numbers (SWIMMING.md sections 2 and 6). Mirrored on the server
/// and checked against shared/vectors/swim.json.
public enum SwimPace {
    /// Critical Swim Speed from a 400 m and a 200 m time trial, in seconds per 100 m:
    /// (400 time − 200 time) ÷ 2. Nil when the pair is not valid: the 400 must be slower
    /// than twice the 200, and both times positive.
    public static func css(seconds400: Double, seconds200: Double) -> Double? {
        guard seconds200 > 0, seconds400 > 2 * seconds200 else { return nil }
        return (seconds400 - seconds200) / 2
    }

    /// Seconds per 100 m for a swim, or nil with no distance or time.
    public static func per100(distanceM: Double, seconds: Double) -> Double? {
        guard distanceM > 0, seconds > 0 else { return nil }
        return seconds / distanceM * 100
    }

    /// "2:20" for 140 seconds, rounded to the second.
    public static func format(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded())
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

/// A swim that was done, as the progress numbers need it.
public struct SwimEntry: Sendable, Equatable {
    /// Local day, yyyy-MM-dd.
    public var day: String
    public var reps: Int
    /// Per repeat.
    public var distanceM: Int
    /// Swum without stopping. A single repeat is continuous unless marked otherwise.
    public var continuous: Bool

    public init(day: String, reps: Int = 1, distanceM: Int, continuous: Bool? = nil) {
        self.day = day
        self.reps = max(1, reps)
        self.distanceM = max(0, distanceM)
        self.continuous = continuous ?? (reps <= 1)
    }

    public var metres: Int { reps * distanceM }
}

public enum SwimProgress {
    /// Metres swum, over whatever entries are given (a week's, for metres a week).
    public static func metres(_ entries: [SwimEntry]) -> Int {
        entries.reduce(0) { $0 + $1.metres }
    }

    /// The longest swim done without stopping, or 0 when there is none.
    public static func longestContinuous(_ entries: [SwimEntry]) -> Int {
        entries.filter(\.continuous).map(\.distanceM).max() ?? 0
    }
}
