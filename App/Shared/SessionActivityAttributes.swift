import ActivityKit
import Foundation

/// The Live Activity shown during a workout (DESIGN.md section 7): the current exercise,
/// "Set 2 of 3", and the rest timer. Started and updated by the app only; the rest timer
/// counts down from a date, so it needs no updates and no push.
struct SessionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// The current exercise or block, such as "Weighted pull-up" or "Hangboard".
        var title: String
        /// "Set 2 of 3", "3 climbs logged", "Rep 4 of 6".
        var progress: String
        /// Which step of the session, for the bar under the title.
        var step: Int
        var stepCount: Int
        var restStartedAt: Date?
        var restEndsAt: Date?
        /// What the next set is, so it can be read from the Lock Screen during rest:
        /// "8 × 105 lb", or "Next: Romanian deadlift, 8 × 95 lb" once this move is done.
        /// Nil when there is nothing to show (climbs, hangs, the end).
        var next: String? = nil
        /// The plates for that set on a bar lift: "25 + 5 a side", "Just the bar".
        var plates: String? = nil

        // What the buttons need (SessionActivityIntents.swift). A button carries the set it
        // shows, so it logs exactly that even if the app was closed and its drafts are gone.
        /// The current step's id.
        var stepId: String? = nil
        /// The set shown as next on this step; nil when the step has none pending.
        var setWeight: Double? = nil
        var setReps: Int? = nil
        var setRPE: Double? = nil
        /// Sets already logged on this step, so a stale tap can be told apart.
        var doneCount: Int = 0
        /// This step is done and another follows.
        var canAdvance: Bool = false
        /// Set once the workout is saved: how long it ran. The timer stops and shows this.
        var finishedMinutes: Int? = nil
    }

    /// The workout log's id, so a relaunched app finds its own activity.
    var logId: String
    var sessionName: String
    var startedAt: Date
}
