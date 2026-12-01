import Foundation
import ChalkKit

extension PlannedBlock {
    /// One line for lists: "4 rounds of 4, 4 min between", "6 on the minute, 2 rounds",
    /// "20 min on, 2 rounds", "1 min on, 1 off, 10 reps".
    var circuitLine: String {
        let c = circuit
        let between = c.rounds > 1 && c.roundRestSeconds > 0 ? ", \(Format.duration(seconds: c.roundRestSeconds)) between" : ""
        switch c.style {
        case .rounds:
            return "\(c.rounds) \(c.rounds == 1 ? "round" : "rounds") of \(c.perRound)\(between)"
        case .everyInterval:
            let every = c.workSeconds == 60 ? "on the minute" : "every \(Format.duration(seconds: c.workSeconds))"
            return "\(c.perRound) \(every), \(c.rounds) \(c.rounds == 1 ? "round" : "rounds")\(between)"
        case .timed where c.perRound == 1:
            return "\(Format.duration(seconds: c.workSeconds)) on, \(c.rounds) \(c.rounds == 1 ? "bout" : "bouts")\(between)"
        case .timed:
            return "\(Format.duration(seconds: c.workSeconds)) on, \(Format.duration(seconds: c.restSeconds)) off, \(c.perRound) reps"
                + (c.rounds > 1 ? ", \(c.rounds) rounds\(between)" : "")
        }
    }

    /// The circuit's title on the live screen: "4x4" style names read better than the type.
    var circuitTitle: String {
        let c = circuit
        switch c.style {
        case .rounds: return "\(c.rounds) rounds of \(c.perRound)"
        case .everyInterval: return c.workSeconds == 60 ? "On the minute" : "Every \(Format.duration(seconds: c.workSeconds))"
        case .timed: return c.perRound == 1 ? "Continuous climbing" : "Intervals"
        }
    }
}

extension Store {
    /// A plan session as the spacing rules see it, on a given day of the week.
    func weekSession(for session: PlannedSession, day: Int) -> WeekSession {
        let types = Set(blocks(of: session).map(\.type))
        return WeekSession(id: session.id, day: day, kind: session.kind, intensity: session.intensity,
                           priority: session.priority, stressesShoulder: session.stressesShoulder,
                           stressesFingers: session.stressesFingers, hasMaxHangs: types.contains(.hangboard),
                           hasLimitBouldering: types.contains(.limitBoulder), status: .planned,
                           minutes: session.estimatedMinutes)
    }
}
