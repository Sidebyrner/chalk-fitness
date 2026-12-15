import Foundation

/// Your history with one drill: how often you've swum it, how it has felt, and whether
/// the feel says to move to its easier or harder neighbour. Pure; the app hands in logs.
public struct DrillHistory: Sendable, Equatable {
    /// One logged drill set.
    public struct Entry: Sendable, Equatable {
        public let workoutId: UUID
        public let date: Date
        public let reps: Int
        public let distanceM: Int
        public let feel: Int?

        public init(workoutId: UUID, date: Date, reps: Int, distanceM: Int, feel: Int?) {
            self.workoutId = workoutId
            self.date = date
            self.reps = max(1, reps)
            self.distanceM = max(0, distanceM)
            self.feel = feel
        }
    }

    /// Every set of the drill in one workout, taken together.
    public struct Session: Sendable, Equatable, Identifiable {
        public let workoutId: UUID
        public let date: Date
        public let entries: [Entry]
        public var id: UUID { workoutId }

        public var metres: Int { entries.reduce(0) { $0 + $1.reps * $1.distanceM } }

        /// The average feel of the rated sets, or nil when none was rated.
        public var feel: Double? {
            let rated = entries.compactMap(\.feel)
            return rated.isEmpty ? nil : Double(rated.reduce(0, +)) / Double(rated.count)
        }

        /// "4 × 25" for one set, "4 × 25, 2 × 50" for several.
        public var shape: String {
            entries.map { "\($0.reps) × \($0.distanceM)" }.joined(separator: ", ")
        }
    }

    public enum Suggestion: Sendable, Equatable {
        case harder(String)
        case easier(String)
    }

    /// Newest first.
    public let sessions: [Session]
    public let drill: SwimDrill

    /// How many recent rated sessions the trend compares.
    public static let window = 6

    public init(drill: SwimDrill, entries: [Entry]) {
        self.drill = drill
        let grouped = Dictionary(grouping: entries, by: \.workoutId)
        sessions = grouped.map { id, list in
            let sorted = list.sorted { $0.date < $1.date }
            return Session(workoutId: id, date: sorted[0].date, entries: sorted)
        }
        .sorted { $0.date > $1.date }
    }

    public var timesSwum: Int { sessions.count }
    public var metres: Int { sessions.reduce(0) { $0 + $1.metres } }

    /// Rated sessions, oldest first, from the last `window`.
    public var ratedTrend: [Session] {
        Array(sessions.filter { $0.feel != nil }.prefix(Self.window).reversed())
    }

    /// The average feel of the older half against the newer half of the recent rated
    /// sessions; nil with fewer than four.
    public var feelChange: (from: Double, to: Double)? {
        let rated = ratedTrend.compactMap(\.feel)
        guard rated.count >= 4 else { return nil }
        let half = rated.count / 2
        let older = rated.prefix(half), newer = rated.suffix(rated.count - half)
        return (older.reduce(0, +) / Double(older.count), newer.reduce(0, +) / Double(newer.count))
    }

    /// The last two rated sessions both felt smooth or better: try the harder neighbour.
    /// Both fell apart or were shaky: the easier one builds the same feel.
    public var suggestion: Suggestion? {
        let lastTwo = sessions.compactMap(\.feel).prefix(2)
        guard lastTwo.count == 2 else { return nil }
        if lastTwo.allSatisfy({ $0 >= 4 }), let harder = drill.harder { return .harder(harder) }
        if lastTwo.allSatisfy({ $0 <= 2 }), let easier = drill.easier { return .easier(easier) }
        return nil
    }

    /// The coach's line under "Your history", or nil before the first time.
    public var line: String? {
        guard let first = sessions.first else { return nil }
        let times = timesSwum == 1 ? "Swum once" : "Swum \(timesSwum) times"
        let total = "\(times), \(metres) m in all."
        guard let change = feelChange else {
            if let feel = first.feel, let label = SwimDrill.feelLabel(Int(feel.rounded())) {
                return "\(total) Last time it felt \(label.lowercased())."
            }
            return total
        }
        let from = Self.label(change.from), to = Self.label(change.to)
        let span = "over your last \(ratedTrend.count) times"
        if change.to - change.from >= 0.5 {
            return "\(total) It's coming together: from \(from) to \(to) \(span)."
        }
        if change.from - change.to >= 0.5 {
            return "\(total) It has felt rougher lately: from \(from) to \(to) \(span)."
        }
        return "\(total) Steady at \(to) \(span)."
    }

    private static func label(_ feel: Double) -> String {
        let n = min(5, max(1, Int(feel.rounded())))
        return (SwimDrill.feelLabel(n) ?? "").lowercased()
    }
}
