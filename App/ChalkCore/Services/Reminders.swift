import Foundation
import UserNotifications
import ChalkKit

/// Local reminders only (CLAUDE.md §6.6). Rebuilt from scratch on every refresh:
/// one per session with a time in the next 14 days, a Sunday evening summary, and the
/// streak nudges (Phase 11): three on an unanswered training day, escalating toward the
/// 4 am deadline, and a notice the morning after the streak is lost.
@MainActor
enum Reminders {
    static let enabledKey = "ChalkRemindersEnabled"
    static let nudgesKey = "ChalkNudgesEnabled"
    static let quietOnKey = "ChalkQuietHoursOn"
    static let quietStartKey = "ChalkQuietStart"
    static let quietEndKey = "ChalkQuietEnd"
    static let prefix = "chalk."
    static let nudgePrefix = "chalk.nudge."
    static let lostPrefix = "chalk.lost."
    static let horizonDays = 14
    /// Days of nudges kept scheduled. Only today's speak with the streak count; later days are
    /// neutral until the app has run on them.
    static let nudgeDays = 7
    /// iOS keeps 64 pending requests per app; stay under it.
    static let cap = 60
    /// The morning-after notice, 10 am the day after (minutes from the missed day's midnight).
    static let lostMinute = 24 * 60 + 10 * 60
    /// userInfo key naming the tab a notification opens.
    nonisolated static let openKey = "open"

    static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// Streak nudges. On once notifications are allowed (`askOnce`), off in Settings.
    static var nudgesEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: nudgesKey) }
        set { UserDefaults.standard.set(newValue, forKey: nudgesKey) }
    }

    /// Clock minutes after midnight; nudges inside them move out or are dropped. For shifts.
    static var quietHours: (on: Bool, start: Int, end: Int) {
        get {
            let d = UserDefaults.standard
            return (d.bool(forKey: quietOnKey),
                    d.object(forKey: quietStartKey) as? Int ?? 18 * 60,
                    d.object(forKey: quietEndKey) as? Int ?? 2 * 60)
        }
        set {
            let d = UserDefaults.standard
            d.set(newValue.on, forKey: quietOnKey)
            d.set(newValue.start, forKey: quietStartKey)
            d.set(newValue.end, forKey: quietEndKey)
        }
    }

    /// Quiet hours as `Pressure` minutes on a training day (0 is midnight, the day ends at
    /// 28 h). A range that starts before 4 am belongs to the night, so it moves a day on.
    static func quietRange(start: Int, end: Int) -> Range<Int>? {
        guard start != end else { return nil }
        var from = start, to = end
        if to <= from { to += 24 * 60 }
        if from < Consistency.dayEndHour * 60 { from += 24 * 60; to += 24 * 60 }
        return from..<to
    }

    static func requestAccess() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// The first time Today opens: ask for notifications, and turn the nudges on if allowed.
    static func askOnce() async {
        guard UserDefaults.standard.object(forKey: nudgesKey) == nil else { return }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        switch status {
        case .notDetermined: nudgesEnabled = await requestAccess()
        case .denied: nudgesEnabled = false
        default: nudgesEnabled = true
        }
    }

    /// Fast path after a workout is finished or discarded: drops today's nudges and the
    /// morning-after notice once the day counts, otherwise rebuilds them.
    static func dayChanged(store: Store, now: Date = .now, rebuildIfOpen: Bool = true) async {
        let basis = StreakStatus.basis(store: store, now: now)
        guard basis.day.answered || basis.day.rest else {
            if rebuildIfOpen { await rebuild(store: store, now: now) }
            return
        }
        let key = dayKey(basis.trainingDay, calendar: store.calendar)
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix(nudgePrefix + key) || $0 == lostPrefix + key }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    static func rebuild(store: Store, now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        var requests = enabled ? sessionRequests(store: store, now: now) : []
        if nudgesEnabled { requests += nudgeRequests(store: store, now: now) }
        // Soonest first, so a full queue drops the far end; the app rebuilds long before then.
        let calendar = store.calendar
        let sorted = requests.sorted { fireDate($0, calendar) < fireDate($1, calendar) }
        for request in sorted.prefix(cap) {
            try? await center.add(request)
        }
    }

    private static func fireDate(_ request: UNNotificationRequest, _ calendar: Calendar) -> Date {
        (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantFuture
    }

    private static func request(_ id: String, at date: Date, title: String, body: String,
                                calendar: Calendar, userInfo: [String: String] = [:]) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = userInfo
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date), repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    /// "2026-12-15", the training day a nudge belongs to.
    static func dayKey(_ day: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Today's nudges in Chip's voice with the streak, the morning-after notice if today is
    /// missed, then later training days' nudges in a neutral voice.
    static func nudgeRequests(store: Store, now: Date) -> [UNNotificationRequest] {
        let calendar = store.calendar
        let basis = StreakStatus.basis(store: store, now: now)
        let q = quietHours
        let quiet = q.on ? quietRange(start: q.start, end: q.end) : nil
        let open = [openKey: "today"]
        var out: [UNNotificationRequest] = []

        // Today, with what the engine knows: count, pain and recovery.
        let today = basis.trainingDay
        let key = dayKey(today, calendar: calendar)
        let run = basis.run
        // A pain or red day gets one gentle nudge, not three.
        let todays = Pressure.nudges(for: basis.day, quiet: quiet).prefix(basis.day.gentle ? 1 : 3)
        for nudge in todays {
            let at = today.addingTimeInterval(Double(nudge.minute) * 60)
            guard at > now else { continue }
            let mood = ChipMood(rawValue: nudge.mood.rawValue) ?? .waiting
            let text = StreakStatus.nudge(level: nudge.level, mood: mood, count: run.current, gentle: basis.day.gentle,
                                          session: basis.session, start: basis.startAt, at: at)
            out.append(request(nudgePrefix + key + ".\(nudge.level)", at: at, title: text.title, body: text.body,
                               calendar: calendar, userInfo: open))
        }
        if !basis.day.answered, !basis.day.rest,
           let text = StreakStatus.lostNotice(count: run.current, freezeHeld: run.freezeHeld, gentle: basis.day.gentle) {
            var minute = lostMinute
            if let quiet, quiet.contains(minute) { minute = quiet.upperBound + 5 }
            let at = today.addingTimeInterval(Double(minute) * 60)
            if at > now {
                out.append(request(lostPrefix + key, at: at, title: text.title, body: text.body, calendar: calendar, userInfo: open))
            }
        }

        // Later days: not yet seen by the engine, so no count, no guilt, nothing on rest days.
        guard let last = calendar.date(byAdding: .day, value: nudgeDays - 1, to: today) else { return out }
        _ = store.ensureWeekScheduled(containing: last)
        for offset in 1..<nudgeDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let entry = store.scheduled(on: day).first {
                $0.status == .planned && store.plannedSession($0.plannedSessionId)?.kind != .minimum
            }
            guard let entry, let planned = store.plannedSession(entry.plannedSessionId) else { continue }
            let pd = Pressure.Day(start: StreakStatus.minute(of: entry.startAt, in: day))
            for nudge in Pressure.nudges(for: pd, quiet: quiet) {
                let at = day.addingTimeInterval(Double(nudge.minute) * 60)
                let text = StreakStatus.neutralNudge(level: nudge.level, session: planned.name)
                out.append(request(nudgePrefix + dayKey(day, calendar: calendar) + ".\(nudge.level)", at: at,
                                   title: text.title, body: text.body, calendar: calendar, userInfo: open))
            }
        }
        return out
    }

    /// One reminder per timed session in the next 14 days, and the Sunday summary.
    static func sessionRequests(store: Store, now: Date) -> [UNNotificationRequest] {
        var out: [UNNotificationRequest] = []
        let calendar = store.calendar
        let lead = TimeInterval(store.settings().reminderLeadMinutes * 60)
        let end = calendar.date(byAdding: .day, value: horizonDays, to: now) ?? now
        for scheduled in store.scheduled(from: calendar.startOfDay(for: now), to: end) where scheduled.status == .planned {
            guard let start = scheduled.startAt, start.addingTimeInterval(-lead) > now,
                  let planned = store.plannedSession(scheduled.plannedSessionId) else { continue }
            out.append(request(prefix + scheduled.id.uuidString, at: start.addingTimeInterval(-lead), title: planned.name,
                               body: "\(start.formatted(date: .omitted, time: .shortened)), \(Format.minutes(planned.estimatedMinutes)) at the \(planned.place.lowercased()). The 12 minute version is there if the day gets away.",
                               calendar: calendar))
        }

        // Weekly summary, Sunday 8 pm. Rebuilt on every refresh, so its numbers are the
        // week as of the last time Chalk ran; tapping it opens the Week tab.
        let weekStart = WeekMath.weekStart(for: now, calendar: calendar)
        if let sunday = calendar.date(byAdding: DateComponents(day: 6, hour: 20), to: weekStart), sunday > now {
            out.append(request(prefix + "weekly", at: sunday, title: "Your week",
                               body: weeklySummary(Stats(store: store).week(containing: now)),
                               calendar: calendar, userInfo: [openKey: "week"]))
        }
        return out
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
