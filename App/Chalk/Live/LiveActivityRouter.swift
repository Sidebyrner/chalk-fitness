import Foundation
import SwiftData

/// Carries out a Live Activity button (SessionActivityIntents.swift). Uses the live
/// session on screen when there is one, so the app stays in step; otherwise builds one
/// from the store, the same way Today resumes a workout.
@MainActor
enum LiveActivityRouter {
    /// The session the app has open, registered by `LiveSessionModel.init`.
    static weak var current: LiveSessionModel?
    /// One built here when the app wasn't showing a session, kept so later taps reuse it.
    private static var headless: LiveSessionModel?

    static func register(_ model: LiveSessionModel) {
        current = model
        if headless !== model { headless = nil }
    }

    static func handle(_ action: LiveActivityAction, container: ModelContainer) {
        guard let model = model(for: action.logId, container: container) else {
            // The workout was finished or discarded; take the stale activity away.
            if let id = UUID(uuidString: action.logId) { SessionLiveActivity.end(logId: id, finished: false) }
            return
        }
        switch action {
        case .logSet(_, let stepId, let weight, let reps, let rpe, let doneCount):
            guard let step = UUID(uuidString: stepId) else { return model.refreshActivity() }
            model.logFromActivity(stepId: step, weight: weight, reps: reps, rpe: rpe, doneCount: doneCount)
        case .skipRest:
            model.skipRest()
            model.refreshActivity()
        case .nextMove(_, let stepId):
            guard let step = UUID(uuidString: stepId) else { return model.refreshActivity() }
            model.advanceFromActivity(stepId: step)
        }
    }

    private static func model(for logId: String, container: ModelContainer) -> LiveSessionModel? {
        if let model = current, model.log.id.uuidString == logId { return model.log.isOpen ? model : nil }
        let store = Store(context: container.mainContext)
        guard let log = store.openWorkout(), log.id.uuidString == logId else { return nil }
        let model = LiveSessionModel(store: store, log: log, planned: store.liveSession(for: log),
                                     steps: store.steps(forLog: log))
        headless = model
        return model
    }
}
