import Foundation

/// Personal records, derived from logs and never stored (DATA_MODEL.md section 9).
public enum Records {
    /// Epley. A single is its own one-rep max.
    public static func estimatedOneRepMax(weight: Double, reps: Int) -> Double {
        guard reps > 1 else { return weight }
        return weight * (1 + Double(reps) / 30)
    }

    /// Heaviest working weight lifted for at least `reps` reps.
    public static func bestWeight(atLeast reps: Int, in sets: [LoggedSet]) -> Double? {
        sets.filter { !$0.isWarmup && $0.reps >= reps }.map(\.weight).max()
    }

    /// True when no earlier working set matched or beat this one on both weight and
    /// reps. With no history there is nothing to beat, so nothing is called a record.
    public static func isRepRecord(_ candidate: LoggedSet, history: [LoggedSet]) -> Bool {
        let working = history.filter { !$0.isWarmup }
        guard !candidate.isWarmup, !working.isEmpty else { return false }
        return !working.contains { $0.weight >= candidate.weight && $0.reps >= candidate.reps }
    }

    /// Hardest grade index among sends; nil when nothing was sent.
    public static func hardestSend(_ climbs: [(gradeIndex: Int, sent: Bool)]) -> Int? {
        climbs.filter(\.sent).map(\.gradeIndex).max()
    }
}
