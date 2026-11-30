import Foundation
import UserNotifications
import ChalkKit

/// Local reminders only (CLAUDE.md §6.6). Rebuilt from scratch on every refresh:
/// one per session with a time in the next 14 days, and a Sunday evening summary.
@MainActor
enum Reminders {
    static let enabledKey = "ChalkRemindersEnabled"
    static let prefix = "chalk."
    static let horizonDays = 14
    /// userInfo key naming the tab a notification opens.
    nonisolated static let openKey = "open"

    static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static func requestAccess() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func rebuild(store: Store, now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard enabled else { return }

        let calendar = store.calendar
        let lead = TimeInterval(store.settings().reminderLeadMinutes * 60)
        let end = calendar.date(byAdding: .day, value: horizonDays, to: now) ?? now
        for scheduled in store.scheduled(from: calendar.startOfDay(for: now), to: end) where scheduled.status == .planned {
            guard let start = scheduled.startAt, start.addingTimeInterval(-lead) > now,
                  let planned = store.plannedSession(scheduled.plannedSessionId) else { continue }
            let content = UNMutableNotificationContent()
            content.title = planned.name
            content.body = "\(start.formatted(date: .omitted, time: .shortened)), \(Format.minutes(planned.estimatedMinutes)) at the \(planned.place.lowercased()). The 12 minute version is there if the day gets away."
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: start.addingTimeInterval(-lead)),
                repeats: false)
            try? await center.add(UNNotificationRequest(identifier: prefix + scheduled.id.uuidString, content: content, trigger: trigger))
        }

        // Weekly summary, Sunday 8 pm. Rebuilt on every refresh, so its numbers are the
        // week as of the last time Chalk ran; tapping it opens the Week tab.
        let weekStart = WeekMath.weekStart(for: now, calendar: calendar)
        if let sunday = calendar.date(byAdding: DateComponents(day: 6, hour: 20), to: weekStart), sunday > now {
            let content = UNMutableNotificationContent()
            content.title = "Your week"
            content.body = weeklySummary(Stats(store: store).week(containing: now))
            content.userInfo = [openKey: "week"]
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: sunday), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: prefix + "weekly", content: content, trigger: trigger))
        }
    }

    /// "4 of 5 planned sessions, plus one other session. 5 h 37 over 5 days. Tap for the week in review."
    static func weeklySummary(_ s: Consistency.WeekScore) -> String {
        var first = s.target > 0 ? "\(s.done) of \(s.target) planned sessions" : "No plan this week"
        if s.imported > 0 { first += s.imported == 1 ? ", plus one other session" : ", plus \(s.imported) other sessions" }
        let days = s.trainingDays == 1 ? "1 day" : "\(s.trainingDays) days"
        let second = s.minutes > 0 ? " \(Format.minutes(s.minutes)) over \(days)." : ""
        return first + "." + second + " Tap for the week in review."
    }
}

/// Opens the tab a tapped notification names (the weekly summary opens Week).
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationRouter()
    static let tabKey = "ChalkTab"

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let tab = response.notification.request.content.userInfo[Reminders.openKey] as? String else { return }
        await MainActor.run { UserDefaults.standard.set(tab, forKey: Self.tabKey) }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
