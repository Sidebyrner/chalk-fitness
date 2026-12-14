import SwiftUI
import SwiftData
import ChalkKit

/// Today, read only: recovery, the session as the phone adjusted it, and what changed.
/// The adaptation engine runs on the phone (CLAUDE.md §11.3); the Mac shows its events
/// as they sync. Logging happens on the phone.
struct MacTodayView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ScheduledSession.date) private var scheduledAll: [ScheduledSession]
    @Query private var events: [AdaptationEvent]
    @Query private var snapshots: [RecoverySnapshot]
    @Query(sort: \WorkoutLog.startedAt, order: .reverse) private var logs: [WorkoutLog]

    private var store: Store { Store(context: context) }
    private var now: Date { .now }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.subheadline).foregroundStyle(Color.mute)
                ScreenTitle(text: "Here's today.").padding(.top, 2)

                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 0) {
                        recovery
                        if let state = store.blockState(on: now) {
                            BlockLine(state: state).padding(.bottom, 14)
                        }
                        session
                        SectionTitle(text: "This week")
                        WeekStrip(days: WeekStrip.days(store: store, scheduled: scheduledAll, now: now),
                                  today: store.calendar.startOfDay(for: now))
                        Text(weekSummary)
                            .font(.subheadline).foregroundStyle(Color.mute)
                            .padding(.top, 10)
                    }
                    .frame(maxWidth: 520, alignment: .leading)
                    if let steps, !steps.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            SectionTitle(text: "What you'll do")
                            StepList(steps: steps)
                        }
                        .frame(maxWidth: 520, alignment: .leading)
                    }
                }
                .padding(.top, 12)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .screenBackground()
        .navigationTitle("Today")
    }

    @ViewBuilder private var recovery: some View {
        if let reading = store.reading(on: now) {
            let band = store.thresholds().band(reading.score)
            HStack(spacing: 16) {
                RecoveryDial(score: reading.score, band: band)
                VStack(alignment: .leading, spacing: 2) {
                    Text(band.label).font(.headline).foregroundStyle(Color.ink)
                    Text(sourceLine(reading)).font(.subheadline).foregroundStyle(Color.mute)
                }
            }
            .padding(.bottom, 16)
        } else {
            Text("No recovery reading this morning yet.")
                .font(.subheadline).foregroundStyle(Color.mute)
                .padding(.bottom, 16)
        }
    }

    @ViewBuilder private var session: some View {
        if let scheduled = todayScheduled, let planned = store.plannedSession(scheduled.plannedSessionId) {
            VStack(alignment: .leading, spacing: 6) {
                Text(isMinimumDay ? (store.minimumSession()?.name ?? planned.name) : planned.name)
                    .font(.sessionTitle).fontWeight(.semibold).foregroundStyle(Color.ink)
                Text(statusLine(scheduled, planned)).font(.subheadline).foregroundStyle(Color.mute)
                ForEach(todayEvents) { event in
                    ChangeNote(event: event, band: store.reading(on: now).map { store.thresholds().band($0.score) }, onUndo: nil)
                        .padding(.top, 8)
                }
                Text("Start and log it on your phone.")
                    .font(.footnote).foregroundStyle(Color.mute)
                    .padding(.top, 10)
            }
            .card(padding: 18)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Rest day").font(.sessionTitle).fontWeight(.semibold).foregroundStyle(Color.ink)
                Text("Nothing planned today.").font(.subheadline).foregroundStyle(Color.mute)
            }
            .card(padding: 18)
        }
    }

    // MARK: Data

    private var todayScheduled: ScheduledSession? {
        let day = store.calendar.startOfDay(for: now)
        let entries = scheduledAll.filter { $0.date == day && $0.deletedAt == nil }
        return entries.first { $0.status == .planned || $0.status == .inProgress } ?? entries.first
    }

    private var todayEvents: [AdaptationEvent] {
        guard let s = todayScheduled else { return [] }
        return events.filter { $0.scheduledSessionId == s.id && $0.isActive }.sorted { $0.createdAt < $1.createdAt }
    }

    private var isMinimumDay: Bool { todayEvents.contains { $0.kind == .minimum } }

    private var steps: [SessionStep]? {
        _ = snapshots.count
        guard let s = todayScheduled else { return nil }
        if isMinimumDay { return store.minimumSteps(now: now) }
        return s.status == .planned ? store.effectiveSteps(for: s, now: now)
            : store.plannedSession(s.plannedSessionId).map { store.steps(for: $0) }
    }

    private var weekSummary: String {
        _ = logs.count
        let score = Stats(store: store).week(containing: now)
        return "\(score.done) of \(score.target) planned sessions done this week."
    }

    private func statusLine(_ scheduled: ScheduledSession, _ planned: PlannedSession) -> String {
        var parts: [String] = []
        if let start = scheduled.startAt { parts.append(start.formatted(date: .omitted, time: .shortened)) }
        parts.append(Format.minutes(planned.estimatedMinutes))
        if !planned.place.isEmpty { parts.append(planned.place) }
        switch scheduled.status {
        case .done, .partial: parts.append("done")
        case .minimum: parts.append("done as the 12 minute version")
        case .inProgress: parts.append("in progress on your phone")
        case .missed: parts.append("missed")
        default: break
        }
        return parts.joined(separator: ", ")
    }

    private func sourceLine(_ reading: RecoveryReading) -> String {
        let source = switch reading.source {
        case .whoop: "Whoop"
        case .manual: "Typed in"
        case .estimate: "Estimated from Health"
        }
        guard let hours = reading.sleepHours else { return "\(source)." }
        return "\(source), slept \(Format.hoursMinutes(hours))."
    }
}
