import Foundation

/// One logged set, reduced to what the rules need.
public struct LoggedSet: Codable, Sendable, Equatable {
    public var reps: Int
    public var weight: Double
    public var rpe: Double?
    public var isWarmup: Bool

    public init(reps: Int, weight: Double, rpe: Double? = nil, isWarmup: Bool = false) {
        self.reps = reps
        self.weight = weight
        self.rpe = rpe
        self.isWarmup = isWarmup
    }
}

/// All the sets of one exercise in one past session.
public struct SessionSets: Sendable, Equatable {
    public var sets: [LoggedSet]
    /// True when the session ran under a recovery adjustment (ADAPTATION.md P4).
    public var wasAdjusted: Bool

    public init(sets: [LoggedSet], wasAdjusted: Bool = false) {
        self.sets = sets
        self.wasAdjusted = wasAdjusted
    }

    public var working: [LoggedSet] { sets.filter { !$0.isWarmup } }
}

/// What the plan asks for on one exercise.
public struct Prescription: Sendable, Equatable {
    public var sets: Int
    public var repMin: Int
    public var repMax: Int
    public var rpeTarget: Double?
    public var increment: Double
    public var startingWeight: Double?
    public var progression: ProgressionType

    public init(sets: Int, repMin: Int, repMax: Int, rpeTarget: Double? = nil, increment: Double = 5, startingWeight: Double? = nil,
                progression: ProgressionType = .doubleProgression) {
        self.sets = sets
        self.repMin = repMin
        self.repMax = max(repMin, repMax)
        self.rpeTarget = rpeTarget
        self.increment = increment
        self.startingWeight = startingWeight
        self.progression = progression
    }
}

public struct LoadSuggestion: Sendable, Equatable {
    public enum Reason: Sendable, Equatable {
        case firstTime
        case increase(by: Double)
        case repeatLoad
        case hold
        case deload(percent: Int)
        /// P5: the reps were beaten, so the load steps up by more than one increment.
        /// `reps` and `weight` are the set that showed it.
        case overload(by: Double, reps: Int, weight: Double)
    }

    public var weight: Double
    public var reps: Int
    public var reason: Reason

    public init(weight: Double, reps: Int, reason: Reason) {
        self.weight = weight
        self.reps = reps
        self.reason = reason
    }
}

/// ADAPTATION.md section 8, rules P1, P2, P4 and P5.
public enum Progression {
    public static let missesBeforeHold = 2
    public static let missesBeforeDeload = 3
    public static let deloadPercent = 10
    /// P5: beating the target by this many reps, or coming in this far under the RPE
    /// target, earns a step sized from the estimated max instead of one increment.
    public static let overloadRepMargin = 2
    public static let overloadRPEMargin = 1.5
    /// P5: the largest single step, as a fraction of the last load.
    public static let overloadCap = 0.05

    /// - Parameter history: past sessions for this exercise, most recent first.
    public static func suggest(history: [SessionSets], prescription p: Prescription) -> LoadSuggestion {
        // P4: adjusted days are logged but never drive progression.
        let usable = history.filter { !$0.wasAdjusted && !$0.working.isEmpty }
        guard let last = usable.first else {
            return LoadSuggestion(weight: p.startingWeight ?? 0, reps: p.repMin, reason: .firstTime)
        }
        // A move that can't take more weight progresses by reps, and steps up a rung (G1).
        switch p.progression {
        case .overload where p.increment > 0:
            return overload(usable, p)
        case .linear where p.increment > 0:
            return linear(usable, p)
        case .none:
            let weight = last.working.map(\.weight).max() ?? 0
            return LoadSuggestion(weight: weight, reps: p.repMin, reason: .repeatLoad)
        default:
            return double(usable, p)
        }
    }

    /// P1 and P2: reps climb to the top of the range, then the load goes up.
    static func double(_ usable: [SessionSets], _ p: Prescription) -> LoadSuggestion {
        let last = usable[0]

        let working = last.working
        let lastWeight = working.map(\.weight).max() ?? 0

        // P1: every planned set at the top of the range, at or under the RPE target.
        let hitTop = working.count >= p.sets && working.allSatisfy { set in
            set.reps >= p.repMax && withinTarget(set.rpe, p.rpeTarget)
        }
        if hitTop {
            return LoadSuggestion(weight: lastWeight + p.increment, reps: p.repMin, reason: .increase(by: p.increment))
        }

        // P2: count sessions in a row, most recent first, with a set under the range.
        let misses = usable.prefix { session in session.working.contains { $0.reps < p.repMin } }.count
        if misses >= missesBeforeDeload {
            let reduced = lastWeight * Double(100 - deloadPercent) / 100
            return LoadSuggestion(weight: roundDown(reduced, to: p.increment), reps: p.repMin, reason: .deload(percent: deloadPercent))
        }

        let lowest = working.map(\.reps).min() ?? p.repMin
        let reps = min(p.repMax, max(p.repMin, lowest + 1))
        return LoadSuggestion(weight: lastWeight, reps: reps, reason: misses >= missesBeforeHold ? .hold : .repeatLoad)
    }

    /// P5: the reps hold at the target (`repMin`) and the load goes up. Every set at the
    /// target, at or under the RPE target: one increment. Beating the target clearly: a
    /// step sized from the estimated max, capped at 5%. Short sets hold, then deload (P2).
    static func overload(_ usable: [SessionSets], _ p: Prescription) -> LoadSuggestion {
        let working = usable[0].working
        let lastWeight = working.map(\.weight).max() ?? 0
        let target = p.repMin
        let top = working.filter { $0.weight >= lastWeight }

        let misses = usable.prefix { session in session.working.contains { $0.reps < target } }.count
        let completed = working.count >= p.sets && working.allSatisfy { $0.reps >= target }
        guard completed, lastWeight > 0 else {
            if misses >= missesBeforeDeload {
                let reduced = lastWeight * Double(100 - deloadPercent) / 100
                return LoadSuggestion(weight: roundDown(reduced, to: p.increment), reps: target, reason: .deload(percent: deloadPercent))
            }
            return LoadSuggestion(weight: lastWeight, reps: target, reason: misses >= missesBeforeHold ? .hold : .repeatLoad)
        }
        guard top.allSatisfy({ withinTarget($0.rpe, p.rpeTarget) }) else {
            return LoadSuggestion(weight: lastWeight, reps: target, reason: .repeatLoad)
        }

        let beatReps = (top.map(\.reps).min() ?? 0) >= target + overloadRepMargin
        let easy = p.rpeTarget.map { t in top.allSatisfy { ($0.rpe ?? t) <= t - overloadRPEMargin } } ?? false
        let oneStep = lastWeight + p.increment
        guard beatReps || easy, let weakest = top.min(by: { estimatedMax($0) < estimatedMax($1) }) else {
            return LoadSuggestion(weight: oneStep, reps: target, reason: .increase(by: p.increment))
        }
        let goal = loadFor(reps: target, rpe: p.rpeTarget, estimatedMax: estimatedMax(weakest))
        let capped = min(goal, lastWeight * (1 + overloadCap))
        let next = max(oneStep, roundDown(capped, to: p.increment))
        guard next > oneStep else {
            return LoadSuggestion(weight: oneStep, reps: target, reason: .increase(by: p.increment))
        }
        return LoadSuggestion(weight: next, reps: target, reason: .overload(by: next - lastWeight, reps: weakest.reps, weight: weakest.weight))
    }

    /// One increment after every completed session, else hold then deload.
    static func linear(_ usable: [SessionSets], _ p: Prescription) -> LoadSuggestion {
        let working = usable[0].working
        let lastWeight = working.map(\.weight).max() ?? 0
        if working.count >= p.sets && working.allSatisfy({ $0.reps >= p.repMin }) {
            return LoadSuggestion(weight: lastWeight + p.increment, reps: p.repMin, reason: .increase(by: p.increment))
        }
        return double(usable, p)
    }

    /// Estimated one-rep max counting the reps left in the tank (10 minus RPE, at most 4).
    public static func estimatedMax(_ set: LoggedSet) -> Double {
        let reserve = set.rpe.map { max(0, min(4, 10 - $0)) } ?? 0
        return Records.estimatedOneRepMax(weight: set.weight, reps: set.reps + Int(reserve.rounded()))
    }

    /// The load that leaves the same reserve at the target RPE for `reps` reps.
    public static func loadFor(reps: Int, rpe: Double?, estimatedMax: Double) -> Double {
        let reserve = rpe.map { max(0, min(4, 10 - $0)) } ?? 1
        let total = Double(reps) + reserve.rounded()
        return total <= 1 ? estimatedMax : estimatedMax / (1 + total / 30)
    }

    static func withinTarget(_ rpe: Double?, _ target: Double?) -> Bool {
        guard let rpe, let target else { return true }
        return rpe <= target
    }

    static func roundDown(_ value: Double, to step: Double) -> Double {
        guard step > 0 else { return value }
        return (value / step).rounded(.down) * step
    }
}
