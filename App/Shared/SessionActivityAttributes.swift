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
    }

    /// The workout log's id, so a relaunched app finds its own activity.
    var logId: String
    var sessionName: String
    var startedAt: Date
}
