import Foundation
import SwiftData
import WidgetKit
import ChalkKit

/// Writes `WidgetSnapshot` for the widgets: today as Today shows it (recovery-adjusted,
/// with the adjustment's first line), then the next six days as planned. Called after
/// Today refreshes and after background refresh; widgets reload only when it changed.
@MainActor
enum WidgetPublisher {
    static let horizonDays = 7

    static func publish(store: Store, now: Date = .now) {
        let snapshot = make(store: store, now: now)
        if snapshot.save() { WidgetCenter.shared.reloadAllTimelines() }
    }

    static func make(store: Store, now: Date) -> WidgetSnapshot {
        let calendar = store.calendar
        let today = calendar.startOfDay(for: now)
        // The next week is scheduled ahead so the widget can show Monday on a Sunday.
        _ = store.ensureWeekScheduled(containing: today)
        if let later = calendar.date(byAdding: .day, value: horizonDays - 1, to: today) {
            _ = store.ensureWeekScheduled(containing: later)
        }
        let events = store.all(AdaptationEvent.self).filter { $0.isActive }

        var days: [WidgetSnapshot.Day] = []
        for offset in 0..<horizonDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            days.append(entry(for: day, isToday: offset == 0, store: store, events: events, now: now))
        }

        var recovery: WidgetSnapshot.Recovery?
        if let reading = store.reading(on: now) {
            recovery = .init(date: today, score: reading.score,
                             band: store.thresholds().band(reading.score).rawValue,
                             source: reading.source.rawValue)
        }
        return WidgetSnapshot(generatedAt: now, recovery: recovery, days: days)
    }

    private static func entry(for day: Date, isToday: Bool, store: Store, events: [AdaptationEvent], now: Date) -> WidgetSnapshot.Day {
        let entries = store.scheduled(on: day).filter { $0.deletedAt == nil }
        let open = entries.first { $0.status == .planned || $0.status == .inProgress }
        guard let scheduled = open ?? entries.first,
              let planned = store.plannedSession(scheduled.plannedSessionId) else {
            return .init(date: day, kind: .rest, name: "Rest day", detail: "", startAt: nil, minutes: 0, place: "", note: nil, exercises: [])
        }
        let isDone = open == nil && [.done, .partial, .minimum].contains(scheduled.status)
        let own = events.filter { $0.scheduledSessionId == scheduled.id }.sorted { $0.createdAt < $1.createdAt }
        // A rest adjustment turns the day into rest; say why.
        if isToday, let rest = own.last(where: { $0.kind == .rest }) {
            return .init(date: day, kind: .rest, name: "Rest day", detail: "", startAt: nil, minutes: 0, place: "",
                         note: firstSentence(rest.message), exercises: [])
        }
        let isMinimum = isToday && own.contains { $0.kind == .minimum }
        let minimum = isMinimum ? store.minimumSession() : nil
        let steps: [SessionStep]
        if isToday && !isDone {
            steps = isMinimum ? store.minimumSteps(now: now) : store.effectiveSteps(for: scheduled, now: now)
        } else {
            steps = store.steps(for: planned)
        }
        return .init(date: day,
                     kind: isDone ? .done : .session,
                     name: minimum?.name ?? planned.name,
                     detail: minimum == nil ? planned.detail : "",
                     startAt: scheduled.startAt,
                     minutes: minimum?.estimatedMinutes ?? planned.estimatedMinutes,
                     place: planned.place,
                     note: isToday ? (scheduled.status == .inProgress ? "In progress." : own.last.map { firstSentence($0.message) }) : nil,
                     exercises: Array(steps.prefix(3).map(\.title)),
                     session: (isMinimum ? SessionKind.minimum : planned.kind).rawValue)
    }

    /// "Eased back a little. Main lifts stop at..." becomes "Eased back a little."
    static func firstSentence(_ text: String) -> String {
        guard let end = text.firstIndex(of: ".") else { return text }
        return String(text[...end])
    }
}
