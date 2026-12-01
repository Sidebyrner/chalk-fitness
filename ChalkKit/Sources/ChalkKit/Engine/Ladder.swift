import Foundation

/// When a move should give way to a harder or different one (ADAPTATION.md section 12,
/// rules G1 and G2). Only ever a suggestion: the user accepts or not.
public enum Ladder {
    /// G1: sessions in a row at the top of the range, at or under the RPE target.
    public static let sessionsToStepUp = 3
    /// G2: of the last `stallWindow` sessions, this many came up short.
    public static let shortSessionsToStall = 4
    public static let stallWindow = 6

    public enum Suggestion: Sendable, Equatable {
        /// G1: ready for the harder version. `reps` and `rpe` describe the latest session.
        case stepUp(sessions: Int, sets: Int, reps: Int, rpe: Double?)
        /// G2: stuck; try a different version.
        case stalled(short: Int, of: Int)
    }

    /// - Parameter history: past sessions for this move, most recent first.
    public static func evaluate(history: [SessionSets], prescription p: Prescription) -> Suggestion? {
        let usable = history.filter { !$0.wasAdjusted && !$0.working.isEmpty }

        // G1, for moves that can't take more weight.
        if p.increment == 0 {
            let recent = usable.prefix(sessionsToStepUp)
            let topped = recent.count == sessionsToStepUp && recent.allSatisfy { session in
                session.working.count >= p.sets && session.working.allSatisfy {
                    $0.reps >= p.repMax && Progression.withinTarget($0.rpe, p.rpeTarget)
                }
            }
            if topped, let latest = recent.first {
                return .stepUp(sessions: sessionsToStepUp, sets: latest.working.count,
                               reps: latest.working.map(\.reps).min() ?? p.repMax,
                               rpe: latest.working.compactMap(\.rpe).max())
            }
            return nil
        }

        // G2, for loaded moves.
        let window = usable.prefix(stallWindow)
        guard window.count == stallWindow else { return nil }
        let short = window.filter { $0.working.contains { $0.reps < p.repMin } }.count
        return short >= shortSessionsToStall ? .stalled(short: short, of: stallWindow) : nil
    }
}
