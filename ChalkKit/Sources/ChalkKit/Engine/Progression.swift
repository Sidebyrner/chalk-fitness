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

    public init(sets: Int, repMin: Int, repMax: Int, rpeTarget: Double? = nil, increment: Double = 5, startingWeight: Double? = nil) {
        self.sets = sets
        self.repMin = repMin
        self.repMax = max(repMin, repMax)
        self.rpeTarget = rpeTarget
        self.increment = increment
        self.startingWeight = startingWeight
    }
}

public struct LoadSuggestion: Sendable, Equatable {
    public enum Reason: Sendable, Equatable {
        case firstTime
        case increase(by: Double)
        case repeatLoad
        case hold
        case deload(percent: Int)
    }

    public var weight: Double
    public var reps: Int
    public var reason: Reason
}

/// ADAPTATION.md section 8, rules P1, P2 and P4.
public enum Progression {
    public static let missesBeforeHold = 2
    public static let missesBeforeDeload = 3
    public static let deloadPercent = 10

    /// - Parameter history: past sessions for this exercise, most recent first.
    public static func suggest(history: [SessionSets], prescription p: Prescription) -> LoadSuggestion {
        // P4: adjusted days are logged but never drive progression.
        let usable = history.filter { !$0.wasAdjusted && !$0.working.isEmpty }
        guard let last = usable.first else {
            return LoadSuggestion(weight: p.startingWeight ?? 0, reps: p.repMin, reason: .firstTime)
        }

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

    static func withinTarget(_ rpe: Double?, _ target: Double?) -> Bool {
        guard let rpe, let target else { return true }
        return rpe <= target
    }

    static func roundDown(_ value: Double, to step: Double) -> Double {
        guard step > 0 else { return value }
        return (value / step).rounded(.down) * step
    }
}
