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

        // Weekly summary, Sunday 8 pm, with the numbers as they stand now.
        let weekStart = WeekMath.weekStart(for: now, calendar: calendar)
        if let sunday = calendar.date(byAdding: DateComponents(day: 6, hour: 20), to: weekStart), sunday > now {
            let score = Stats(store: store).week(containing: now)
            let content = UNMutableNotificationContent()
            content.title = "Your week"
            content.body = "\(score.done) of \(score.target) planned sessions so far, \(Format.minutes(score.minutes)) in all. Open Chalk for the scorecard."
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: sunday), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: prefix + "weekly", content: content, trigger: trigger))
        }
    }
}
