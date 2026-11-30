import Foundation

/// A repeater hangboard set: a short lead-in, then hang and rest in turn. There is
/// no rest after the last hang.
public struct HangProtocol: Sendable, Equatable {
    public var hangSeconds: Int
    public var restSeconds: Int
    public var reps: Int
    public var prepSeconds: Int

    public init(hangSeconds: Int, restSeconds: Int, reps: Int, prepSeconds: Int = 5) {
        self.hangSeconds = max(1, hangSeconds)
        self.restSeconds = max(0, restSeconds)
        self.reps = max(1, reps)
        self.prepSeconds = max(0, prepSeconds)
    }

    public var totalSeconds: Int {
        prepSeconds + reps * hangSeconds + (reps - 1) * restSeconds
    }

    public enum Phase: Sendable, Equatable {
        case prep(secondsLeft: Int)
        case hang(rep: Int, secondsLeft: Int)
        case rest(afterRep: Int, secondsLeft: Int)
        case done

        /// Reps fully finished at this point in the set.
        public func completedReps(of total: Int) -> Int {
            switch self {
            case .prep: 0
            case .hang(let rep, _): rep - 1
            case .rest(let rep, _): rep
            case .done: total
            }
        }
    }

    public func phase(atElapsed elapsed: TimeInterval) -> Phase {
        let t = max(0, elapsed)
        if t < Double(prepSeconds) {
            return .prep(secondsLeft: Int((Double(prepSeconds) - t).rounded(.up)))
        }
        let inSet = t - Double(prepSeconds)
        let cycle = Double(hangSeconds + restSeconds)
        let rep = Int(inSet / cycle)
        guard rep < reps else { return .done }
        let within = inSet - Double(rep) * cycle
        if within < Double(hangSeconds) {
            return .hang(rep: rep + 1, secondsLeft: Int((Double(hangSeconds) - within).rounded(.up)))
        }
        if rep == reps - 1 { return .done }
        return .rest(afterRep: rep + 1, secondsLeft: Int((cycle - within).rounded(.up)))
    }

    /// ADAPTATION.md P3: every rep of every set completed adds load next time;
    /// anything less repeats it.
    public static func nextLoad(current: Double, completedEverything: Bool, step: Double = 5) -> Double {
        completedEverything ? current + step : current
    }
}
