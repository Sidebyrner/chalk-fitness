import ActivityKit
import Foundation

/// Starts, updates and ends the workout's Live Activity (ARCHITECTURE.md section 11).
/// Local only: every update comes from the app while the session is open, and the rest
/// timer is drawn from its end date, so nothing has to run while the phone is locked.
///
/// `Activity` is not Sendable, so the work happens in nonisolated helpers that look the
/// activity up themselves; only the log id and the (Sendable) content cross over.
@MainActor
enum SessionLiveActivity {
    typealias Content = ActivityContent<SessionActivityAttributes.ContentState>

    /// Shows the state, starting the activity on the first call for this workout. Any
    /// activity left over from another workout is ended.
    static func show(logId: UUID, sessionName: String, startedAt: Date, state: SessionActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // Stale a while after the rest ends, so the system can dim it if the app was killed mid-session.
        let content = Content(state: state, staleDate: (state.restEndsAt ?? .now).addingTimeInterval(30 * 60))
        let id = logId.uuidString
        if exists(id) {
            Task { await Self.update(id, content) }
        } else {
            let attributes = SessionActivityAttributes(logId: id, sessionName: sessionName, startedAt: startedAt)
            _ = try? ActivityKit.Activity.request(attributes: attributes, content: content, pushType: nil)
            Task { await Self.endAll(except: id) }
        }
    }

    /// Ends the activity: on finish it stays on the Lock Screen for a while, on discard it goes at once.
    static func end(logId: UUID, finished: Bool, summary: SessionActivityAttributes.ContentState? = nil) {
        let id = logId.uuidString
        Task { await Self.end(id, finished: finished, summary: summary) }
    }

    private static func exists(_ id: String) -> Bool {
        ActivityKit.Activity<SessionActivityAttributes>.activities.contains { $0.attributes.logId == id }
    }

    nonisolated private static func update(_ id: String, _ content: Content) async {
        await ActivityKit.Activity<SessionActivityAttributes>.activities.first { $0.attributes.logId == id }?.update(content)
    }

    nonisolated private static func end(_ id: String, finished: Bool, summary: SessionActivityAttributes.ContentState?) async {
        guard let activity = ActivityKit.Activity<SessionActivityAttributes>.activities.first(where: { $0.attributes.logId == id }) else { return }
        let content = summary.map { Content(state: $0, staleDate: nil) } ?? activity.content
        await activity.end(content, dismissalPolicy: finished ? .after(.now.addingTimeInterval(15 * 60)) : .immediate)
    }

    nonisolated private static func endAll(except id: String) async {
        for other in ActivityKit.Activity<SessionActivityAttributes>.activities where other.attributes.logId != id {
            await other.end(nil, dismissalPolicy: .immediate)
        }
    }
}
