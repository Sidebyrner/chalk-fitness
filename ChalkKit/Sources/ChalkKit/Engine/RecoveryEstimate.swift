import Foundation

/// An estimated recovery score from Apple Health when no Whoop reading exists.
/// Ported from Nocturne's ProxyRecovery. Always labelled "Estimated".
public enum RecoveryEstimate {
    public struct Inputs: Sendable, Equatable {
        public var hrv: Double?
        /// Daily HRV averages before today, oldest first.
        public var hrvHistory: [Double]
        public var restingHR: Double?
        public var restingHRHistory: [Double]
        public var sleepHours: Double?

        public init(hrv: Double?, hrvHistory: [Double], restingHR: Double?, restingHRHistory: [Double], sleepHours: Double?) {
            self.hrv = hrv
            self.hrvHistory = hrvHistory
            self.restingHR = restingHR
            self.restingHRHistory = restingHRHistory
            self.sleepHours = sleepHours
        }
    }

    public static let baselineDays = 14
    public static let minimumBaselineDays = 7
    public static let sleepTargetHours = 7.5

    /// Nil when there is no honest score to give: without HRV against at least a
    /// week of baseline the plan should stand (R6) rather than act on a guess.
    public static func score(_ inputs: Inputs) -> Int? {
        guard let hrv = inputs.hrv, let hrvBase = baseline(inputs.hrvHistory), hrvBase > 0 else { return nil }

        var parts: [(weight: Double, value: Double)] = [(0.60, clamp((hrv / hrvBase - 0.7) / 0.5))]
        if let sleep = inputs.sleepHours {
            parts.append((0.25, clamp(sleep / sleepTargetHours)))
        }
        if let rhr = inputs.restingHR, let rhrBase = baseline(inputs.restingHRHistory) {
            parts.append((0.15, clamp(1 - (rhr - rhrBase) / 10)))
        }
        // Missing parts shift their weight rather than dragging the score down.
        let total = parts.reduce(0) { $0 + $1.weight }
        let value = parts.reduce(0) { $0 + $1.weight * $1.value } / total
        return Int((value * 100).rounded())
    }

    public static func baseline(_ values: [Double]) -> Double? {
        let window = values.suffix(baselineDays)
        guard window.count >= minimumBaselineDays else { return nil }
        return window.reduce(0, +) / Double(window.count)
    }

    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
}
