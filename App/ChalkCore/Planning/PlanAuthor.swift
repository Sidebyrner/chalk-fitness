import Foundation
import ChalkKit

// The planning seam (CLAUDE.md §6.3, ARCHITECTURE.md §3). An author proposes a week as
// plain values; `Store.apply(_:)` turns a draft into records. Views talk to `PlanAuthor`
// only, so an on-device author can replace the templates without touching them.

/// What an author knows when it proposes a week.
struct PlanContext: Sendable {
    /// The days the user trains, 0 Monday to 6 Sunday, in any order.
    var weekdays: [Int]
    /// Names of the exercises in the library. An author may only use these.
    var libraryNames: Set<String> = []
}

protocol PlanAuthor: Sendable {
    func proposeWeek(context: PlanContext) async throws -> WeekDraft
}

/// One proposed template week, the first (and only) week of a new plan.
struct WeekDraft: Sendable {
    var planName: String
    var goal: String
    var focus: String
    var sessions: [SessionDraft]

    /// Sessions on a day, Monday first. The minimum workout is not among them.
    var trainingSessions: [SessionDraft] {
        sessions.filter { $0.dayOffset != nil }.sorted { ($0.dayOffset ?? 9) < ($1.dayOffset ?? 9) }
    }

    var minimum: SessionDraft? { sessions.first { $0.kind == .minimum } }
}

struct SessionDraft: Sendable {
    var name: String
    var detail: String = ""
    var kind: SessionKind
    var intensity: Intensity
    var priority: Int = 2
    var estimatedMinutes: Int
    var stressesShoulder = false
    var stressesFingers = false
    var place: String
    /// 0 Monday to 6 Sunday; nil for the minimum workout.
    var dayOffset: Int?
    var blocks: [BlockDraft] = []
}

struct BlockDraft: Sendable {
    var type: BlockType
    var notes: String = ""
    // Climbing blocks
    var targetGrade: String?
    var targetMinutes: Int?
    // Hangboard blocks
    var edgeMm: Int?
    var grip: Grip?
    var loadLb: Double?
    var hangSeconds: Int?
    var restSeconds: Int?
    var reps: Int?
    var sets: Int?
    var setRestSeconds: Int?
    var exercises: [ExerciseDraft] = []
}

struct ExerciseDraft: Sendable {
    /// A name from the exercise library.
    var name: String
    var sets: Int
    var repMin: Int
    var repMax: Int
    var rpeTarget: Double?
    var restSeconds: Int = 90
    var progression: ProgressionType = .doubleProgression

    init(_ name: String, sets: Int, reps: ClosedRange<Int>, rpe: Double? = nil, rest: Int = 90,
         progression: ProgressionType = .doubleProgression) {
        self.name = name
        self.sets = sets
        self.repMin = reps.lowerBound
        self.repMax = reps.upperBound
        self.rpeTarget = rpe
        self.restSeconds = rest
        self.progression = progression
    }
}

enum PlanningError: LocalizedError {
    case wrongDayCount(needed: Int, got: Int)
    case unknownExercises([String])

    var errorDescription: String? {
        switch self {
        case .wrongDayCount(let needed, let got):
            "This template needs \(needed) training days. You picked \(got)."
        case .unknownExercises(let names):
            "These exercises are not in the library: \(names.joined(separator: ", "))."
        }
    }
}
