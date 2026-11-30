import Foundation

/// The arithmetic behind the Trends screen. Plain values in, plain values out.
public enum TrendMath {
    public struct RecoverySplit: Sendable, Equatable {
        public let threshold: Int
        /// Mean adherence in weeks whose average recovery was at or above the threshold.
        public let above: Double?
        public let below: Double?
        public let aboveWeeks: Int
        public let belowWeeks: Int

        /// Worth a sentence once each side has at least two weeks.
        public var isComparable: Bool { aboveWeeks >= 2 && belowWeeks >= 2 }
    }

    public struct WeekPoint: Sendable {
        public let adherence: Double
        public let target: Int
        public let averageRecovery: Double?

        public init(adherence: Double, target: Int, averageRecovery: Double?) {
            self.adherence = adherence
            self.target = target
            self.averageRecovery = averageRecovery
        }
    }

    /// Adherence against recovery. Weeks with nothing planned or no readings are left out.
    public static func adherenceByRecovery(_ weeks: [WeekPoint], threshold: Int) -> RecoverySplit {
        let usable = weeks.filter { $0.target > 0 && $0.averageRecovery != nil }
        let above = usable.filter { $0.averageRecovery! >= Double(threshold) }.map(\.adherence)
        let below = usable.filter { $0.averageRecovery! < Double(threshold) }.map(\.adherence)
        return RecoverySplit(threshold: threshold, above: mean(above), below: mean(below),
                             aboveWeeks: above.count, belowWeeks: below.count)
    }

    public static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// Change from the first to the last value present, for "up 15 lb in eight weeks".
    public static func change(_ series: [Double?]) -> Double? {
        let present = series.compactMap { $0 }
        guard let first = present.first, let last = present.last, present.count >= 2 else { return nil }
        return last - first
    }

    /// The best of each week, carried as nil when the week has none.
    public static func weeklyBest<T>(_ items: [(week: Int, value: Double, item: T)], weeks: Int) -> [Double?] {
        (0..<weeks).map { w in items.filter { $0.week == w }.map(\.value).max() }
    }
}
