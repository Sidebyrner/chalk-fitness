import Foundation

/// How long a session will take and what it works, from what is in it. The builder shows
/// both live as you add moves, so the length is never a number you have to guess.
public enum SessionEstimate {
    /// One thing in a session, as the estimate sees it.
    public enum Item: Sendable, Equatable {
        /// Sets of a move: each set is the work plus the rest after it.
        /// `workSeconds` is the hold time for timed moves; reps count about 40 s a set.
        case move(sets: Int, restSeconds: Int, workSeconds: Int? = nil, pattern: MovementPattern? = nil)
        /// A climbing block planned by time.
        case climb(minutes: Int)
        /// A hangboard protocol: `sets` of `reps` hangs.
        case hang(sets: Int, reps: Int, hangSeconds: Int, restSeconds: Int, setRestSeconds: Int)
        case circuit(Circuit)
        /// One swim set; how long it takes depends on the swimmer's pace.
        case swim(SwimSet)
    }

    /// Seconds a rep-counted set takes to do, matching the scaling engine's estimate.
    public static let secondsPerSet = 40
    /// Minutes to move between things: setting up a bar, finding a board.
    public static let changeoverMinutes = 1
    /// Pace per 100 m when no CSS is known: the slow end of recreational (SWIMMING.md §1).
    public static let defaultPacePer100 = 150
    /// A climbing block with no minutes set.
    public static let defaultClimbMinutes = 30

    /// Seconds for one item. Swims use `pacePer100` seconds per 100 m, a little slower for
    /// drills and kick, faster for fast sets.
    public static func seconds(_ item: Item, pacePer100: Int = defaultPacePer100) -> Int {
        switch item {
        case let .move(sets, rest, work, _):
            let s = max(0, sets)
            return s * (max(0, work ?? secondsPerSet) + max(0, rest))
        case let .climb(minutes):
            return max(0, minutes) * 60
        case let .hang(sets, reps, hang, rest, setRest):
            let s = max(0, sets), r = max(0, reps)
            guard s > 0, r > 0 else { return 0 }
            let perSet = r * max(0, hang) + (r - 1) * max(0, rest)
            return s * perSet + (s - 1) * max(0, setRest)
        case let .circuit(circuit):
            return circuit.estimatedMinutes * 60
        case let .swim(set):
            let pace = Double(max(30, pacePer100)) * paceFactor(set)
            let swim = Double(set.metres) / 100 * pace
            return Int(swim.rounded()) + max(0, set.reps - 1) * set.restSeconds
        }
    }

    /// Drills and kick are slower than swimming; fast and test sets are quicker.
    static func paceFactor(_ set: SwimSet) -> Double {
        if set.stroke == .kick || set.role == .kick { return 1.35 }
        if set.stroke == .drill || set.role == .drill || set.drill != nil { return 1.25 }
        switch set.effort {
        case .fast, .test: return 0.9
        case .css: return 0.95
        default: return 1
        }
    }

    /// Whole minutes for a session, rounded up to five past 10, with a minute between
    /// things. Empty sessions are 0.
    public static func minutes(_ items: [Item], pacePer100: Int = defaultPacePer100) -> Int {
        guard !items.isEmpty else { return 0 }
        let work = items.reduce(0) { $0 + seconds($1, pacePer100: pacePer100) }
        let changeovers = (items.count - 1) * changeoverMinutes * 60
        let total = Int((Double(work + changeovers) / 60).rounded(.up))
        return total <= 10 ? max(1, total) : Int((Double(total) / 5).rounded(.up)) * 5
    }

    /// How many moves work each area, in a fixed order, leaving out areas with none.
    /// Climbing and swim blocks count as climbing and, for swims, shoulders and back.
    public static func coverage(_ items: [Item]) -> [(area: BodyArea, count: Int)] {
        var counts: [BodyArea: Int] = [:]
        for item in items {
            switch item {
            case let .move(_, _, _, pattern?): counts[pattern.area, default: 0] += 1
            case .climb, .hang, .circuit: counts[.climbing, default: 0] += 1
            default: break
            }
        }
        return BodyArea.allCases.compactMap { area in counts[area].map { (area, $0) } }
    }

    /// Areas a lifting session with this coverage leaves out, for a gentle note in the
    /// builder. Only legs, push and pull: core and shoulders are optional, and a session
    /// that is all climbing or all mobility is not a lifting session.
    public static func gaps(_ items: [Item]) -> [BodyArea] {
        let covered = Set(coverage(items).map(\.area))
        let lifting: Set<BodyArea> = [.legs, .push, .pull]
        guard !covered.isDisjoint(with: lifting) else { return [] }
        return [BodyArea.legs, .push, .pull].filter { !covered.contains($0) }
    }
}
