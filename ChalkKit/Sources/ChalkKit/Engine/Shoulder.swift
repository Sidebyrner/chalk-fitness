import Foundation

/// ADAPTATION.md section 7, rules S2 and S4.
public enum Prehab {
    public static let painThreshold = 3
    public static let cleanPainMax = 1
    public static let autoSubstituteDays = 7

    public struct State: Sendable, Equatable {
        /// 0-based stage index.
        public var stage: Int
        public var cleanInARow: Int

        public init(stage: Int, cleanInARow: Int) {
            self.stage = stage
            self.cleanInARow = cleanInARow
        }
    }

    /// S2: pain of 3 or more steps prehab back a stage, resets the clean count and
    /// returns how long risky movements are auto-substituted.
    public static func afterCheckIn(pain: Int, state: State, on date: Date, calendar: Calendar) -> (state: State, autoUntil: Date?) {
        guard pain >= painThreshold else { return (state, nil) }
        let until = calendar.date(byAdding: .day, value: autoSubstituteDays, to: calendar.startOfDay(for: date))
        return (State(stage: max(0, state.stage - 1), cleanInARow: 0), until)
    }

    /// S4: two clean prehab sessions in a row move up a stage.
    public static func afterSession(hitAllTargets: Bool, pain: Int?, state: State, stageCount: Int, advanceAfter: Int = 2) -> State {
        let clean = hitAllTargets && (pain ?? 0) <= cleanPainMax
        guard clean else { return State(stage: state.stage, cleanInARow: 0) }
        let count = state.cleanInARow + 1
        if count >= advanceAfter, state.stage < stageCount - 1 {
            return State(stage: state.stage + 1, cleanInARow: 0)
        }
        return State(stage: state.stage, cleanInARow: count)
    }
}
