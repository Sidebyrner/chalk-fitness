import Foundation

/// Strength by movement type: the weekly best estimated max per pattern, and how it has
/// moved. Mirrors `strengthByPattern` in server/src/metrics.ts; both are checked against
/// shared/vectors/strength.json.
public enum StrengthTrend {
    /// Under this change over four weeks counts as stalled.
    public static let stallThreshold = 0.01

    public struct Sample: Sendable, Equatable {
        /// 0 is the oldest week in the window, `weeks - 1` this week.
        public var week: Int
        public var pattern: MovementPattern
        public var set: LoggedSet

        public init(week: Int, pattern: MovementPattern, set: LoggedSet) {
            self.week = week
            self.pattern = pattern
            self.set = set
        }
    }

    public struct Pattern: Sendable, Equatable {
        public var pattern: MovementPattern
        /// Best estimated max each week, nil when the pattern wasn't trained.
        public var weekly: [Double?]
        /// Fractional change, latest against four (eight) weeks back.
        public var change4: Double?
        public var change8: Double?
        public var stalled: Bool
    }

    /// Patterns trained with weight in at least two different weeks, strongest change first.
    public static func byPattern(_ samples: [Sample], weeks: Int) -> [Pattern] {
        let loaded = samples.filter { !$0.set.isWarmup && $0.set.weight > 0 && $0.week >= 0 && $0.week < weeks }
        let grouped = Dictionary(grouping: loaded, by: \.pattern)
        return grouped.compactMap { pattern, items -> Pattern? in
            let weekly: [Double?] = (0..<weeks).map { w in
                items.filter { $0.week == w }.map { round(Progression.estimatedMax($0.set)) }.max()
            }
            guard weekly.compactMap({ $0 }).count >= 2 else { return nil }
            let c4 = change(weekly, back: 4)
            return Pattern(pattern: pattern, weekly: weekly, change4: c4, change8: change(weekly, back: 8),
                           stalled: c4.map { $0 < stallThreshold } ?? false)
        }
        .sorted { ($0.change4 ?? -1, $0.pattern.rawValue) > ($1.change4 ?? -1, $1.pattern.rawValue) }
    }

    /// Latest present value against the last present value at least `back` weeks earlier.
    static func change(_ weekly: [Double?], back: Int) -> Double? {
        guard let latestIndex = weekly.lastIndex(where: { $0 != nil }), let latest = weekly[latestIndex] else { return nil }
        let limit = latestIndex - back
        guard limit >= 0, let earlier = weekly[0...limit].last(where: { $0 != nil }) ?? nil, earlier > 0 else { return nil }
        return ((latest / earlier - 1) * 1000).rounded() / 1000
    }

    static func round(_ value: Double) -> Double { (value * 10).rounded() / 10 }
}
