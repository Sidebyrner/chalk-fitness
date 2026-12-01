import Foundation

/// How a climbing circuit runs (ADAPTATION.md section 13). A circuit block stores its
/// style and numbers on the planned block: rounds in `sets`, problems per round in `reps`,
/// work seconds in `hangSeconds`, rest between problems or intervals in `restSeconds`
/// and rest between rounds in `setRestSeconds`.
public enum CircuitStyle: String, Codable, Sendable, CaseIterable {
    /// Self-paced: climb the round's problems back to back, then rest (4x4s, linked circuits).
    case rounds
    /// Start a problem at the top of every interval; the rest is what's left (on-the-minute).
    case everyInterval
    /// Fixed work and rest, as long as the timer says (ARC, route intervals, 1 on 1 off).
    case timed

    public var label: String {
        switch self {
        case .rounds: "Rounds"
        case .everyInterval: "On the minute"
        case .timed: "Timed intervals"
        }
    }
}

/// A circuit's numbers. Times are seconds.
public struct Circuit: Sendable, Equatable {
    public var style: CircuitStyle
    public var rounds: Int
    /// Problems per round (rounds), problems in a round of intervals (everyInterval), or
    /// work intervals per round (timed).
    public var perRound: Int
    /// Work time: the interval length for everyInterval, the climbing time for timed.
    public var workSeconds: Int
    /// Rest between timed intervals. Unused for rounds and everyInterval.
    public var restSeconds: Int
    /// Rest between rounds.
    public var roundRestSeconds: Int
    public var prepSeconds: Int

    public init(style: CircuitStyle, rounds: Int, perRound: Int, workSeconds: Int = 0, restSeconds: Int = 0,
                roundRestSeconds: Int = 0, prepSeconds: Int = 10) {
        self.style = style
        self.rounds = max(1, rounds)
        self.perRound = max(1, perRound)
        self.workSeconds = max(0, workSeconds)
        self.restSeconds = max(0, restSeconds)
        self.roundRestSeconds = max(0, roundRestSeconds)
        self.prepSeconds = max(0, prepSeconds)
    }

    public var totalProblems: Int { rounds * perRound }

    /// The length of one round on the clock; nil for self-paced rounds.
    public var roundSeconds: Int? {
        switch style {
        case .rounds: nil
        case .everyInterval: perRound * workSeconds
        case .timed: perRound * workSeconds + (perRound - 1) * restSeconds
        }
    }

    /// Clock length of the whole circuit, prep included; nil when self-paced.
    public var totalSeconds: Int? {
        roundSeconds.map { prepSeconds + rounds * $0 + (rounds - 1) * roundRestSeconds }
    }

    /// Rough minutes for planning, self-paced rounds counting about 4 minutes of climbing a round.
    public var estimatedMinutes: Int {
        if let total = totalSeconds { return Int((Double(total) / 60).rounded(.up)) }
        return rounds * 4 + (rounds - 1) * roundRestSeconds / 60
    }

    public enum Phase: Sendable, Equatable {
        case prep(secondsLeft: Int)
        /// Climbing: which round and which problem or interval, and the seconds left in it.
        case work(round: Int, item: Int, secondsLeft: Int)
        case rest(round: Int, afterItem: Int, secondsLeft: Int)
        case roundRest(afterRound: Int, secondsLeft: Int)
        case done

        public var isWork: Bool { if case .work = self { true } else { false } }
    }

    /// Where the clock is, for everyInterval and timed circuits. Self-paced rounds have no
    /// clock of their own; they use the rest timer between rounds.
    public func phase(atElapsed elapsed: TimeInterval) -> Phase {
        guard let round = roundSeconds else { return .done }
        let t = max(0, elapsed)
        if t < Double(prepSeconds) { return .prep(secondsLeft: left(Double(prepSeconds) - t)) }
        var inRun = t - Double(prepSeconds)
        for r in 1...rounds {
            if inRun < Double(round) { return within(round: r, at: inRun) }
            inRun -= Double(round)
            guard r < rounds else { break }
            if inRun < Double(roundRestSeconds) { return .roundRest(afterRound: r, secondsLeft: left(Double(roundRestSeconds) - inRun)) }
            inRun -= Double(roundRestSeconds)
        }
        return .done
    }

    private func within(round r: Int, at t: Double) -> Phase {
        switch style {
        case .everyInterval:
            let item = Int(t / Double(workSeconds))
            return .work(round: r, item: item + 1, secondsLeft: left(Double((item + 1) * workSeconds) - t))
        case .timed:
            let cycle = Double(workSeconds + restSeconds)
            let item = Int(t / cycle)
            let into = t - Double(item) * cycle
            if into < Double(workSeconds) { return .work(round: r, item: item + 1, secondsLeft: left(Double(workSeconds) - into)) }
            return .rest(round: r, afterItem: item + 1, secondsLeft: left(cycle - into))
        case .rounds:
            return .done
        }
    }

    private func left(_ seconds: Double) -> Int { Int(seconds.rounded(.up)) }

    /// Self-paced rounds: where you are from the number of problems logged so far.
    public func position(logged: Int) -> (round: Int, problem: Int, roundDone: Bool, finished: Bool) {
        let done = min(logged, totalProblems)
        if done == totalProblems { return (rounds, perRound, true, true) }
        let round = done / perRound + 1
        let problem = done % perRound + 1
        return (round, problem, done > 0 && done % perRound == 0, false)
    }
}
