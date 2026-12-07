import AppIntents
import Foundation

// The Live Activity's buttons: Done, Skip rest and Next move (DESIGN.md section 7).
// The widget extension only draws them; a LiveActivityIntent always runs in the app's
// process (launched in the background if needed), where `LiveActivityActions.handler`
// is set at launch. Each button carries what it showed, so it acts on exactly that.

enum LiveActivityAction: Sendable {
    case logSet(logId: String, stepId: String, weight: Double, reps: Int, rpe: Double?, doneCount: Int)
    case skipRest(logId: String)
    case nextMove(logId: String, stepId: String)

    var logId: String {
        switch self {
        case .logSet(let id, _, _, _, _, _), .skipRest(let id), .nextMove(let id, _): id
        }
    }
}

enum LiveActivityActions {
    /// Set by the app at launch; nil in the widget extension, which never performs.
    @MainActor static var handler: (@MainActor (LiveActivityAction) -> Void)?

    static func send(_ action: LiveActivityAction) async {
        await MainActor.run { handler?(action) }
    }
}

struct LogSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Log this set"
    static let isDiscoverable = false

    @Parameter(title: "Workout") var logId: String
    @Parameter(title: "Step") var stepId: String
    @Parameter(title: "Weight") var weight: Double
    @Parameter(title: "Reps") var reps: Int
    @Parameter(title: "RPE") var rpe: Double?
    @Parameter(title: "Sets done") var doneCount: Int

    init() {}

    init(logId: String, stepId: String, weight: Double, reps: Int, rpe: Double?, doneCount: Int) {
        self.logId = logId
        self.stepId = stepId
        self.weight = weight
        self.reps = reps
        self.rpe = rpe
        self.doneCount = doneCount
    }

    func perform() async throws -> some IntentResult {
        await LiveActivityActions.send(.logSet(logId: logId, stepId: stepId, weight: weight, reps: reps,
                                               rpe: rpe, doneCount: doneCount))
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip rest"
    static let isDiscoverable = false

    @Parameter(title: "Workout") var logId: String

    init() {}
    init(logId: String) { self.logId = logId }

    func perform() async throws -> some IntentResult {
        await LiveActivityActions.send(.skipRest(logId: logId))
        return .result()
    }
}

struct NextMoveIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Next move"
    static let isDiscoverable = false

    @Parameter(title: "Workout") var logId: String
    @Parameter(title: "Step") var stepId: String

    init() {}
    init(logId: String, stepId: String) {
        self.logId = logId
        self.stepId = stepId
    }

    func perform() async throws -> some IntentResult {
        await LiveActivityActions.send(.nextMove(logId: logId, stepId: stepId))
        return .result()
    }
}
