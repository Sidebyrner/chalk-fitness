import SwiftUI
import SwiftData
import ChalkKit

/// Home. Answers "what do I do today" before anything else (CLAUDE.md §6.1).
struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \ScheduledSession.date) private var scheduledAll: [ScheduledSession]
    @Query(sort: \WorkoutLog.startedAt, order: .reverse) private var logs: [WorkoutLog]

    @State private var now = Date.now
    @State private var live: LiveSessionModel?
    @State private var showSettings = false

    private var store: Store { Store(context: context) }
    private var calendar: Calendar { store.calendar }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .font(.subheadline)
                        .foregroundStyle(Color.mute)
                    ScreenTitle(text: "Here's today.")
                        .padding(.top, 2)

                    hero
                        .padding(.top, 18)

                    if let today = todaySession, openLog == nil, !(todayScheduled?.status.counts ?? false) {
                        SectionTitle(text: "What you'll do")
                        StepList(steps: store.steps(for: today.planned))
                    }

                    SectionTitle(text: "This week")
                    WeekStrip(days: weekDays, today: calendar.startOfDay(for: now))
                    Text(weekSummary)
                        .font(.subheadline)
                        .foregroundStyle(Color.mute)
                        .padding(.top, 10)
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.vertical, 12)
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .fullScreenCover(item: $live) { model in
                LiveSessionView(model: model) { live = nil }
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: scenePhase) { _, phase in if phase == .active { refresh() } }
    }

    private func refresh() {
        now = .now
        store.ensureWeekScheduled(containing: now)
    }

    // MARK: Data

    private var todayScheduled: ScheduledSession? {
        let day = calendar.startOfDay(for: now)
        return scheduledAll.first { $0.date == day && $0.deletedAt == nil }
    }

    private var todaySession: (scheduled: ScheduledSession, planned: PlannedSession)? {
        guard let scheduled = todayScheduled, let planned = store.plannedSession(scheduled.plannedSessionId) else { return nil }
        return (scheduled, planned)
    }

    private var openLog: WorkoutLog? {
        logs.first { $0.isOpen }
    }

    private var weekDays: [WeekStrip.Day] {
        let start = WeekMath.weekStart(for: now, calendar: calendar)
        return WeekMath.days(ofWeekStarting: start, calendar: calendar).map { day in
            let entries = scheduledAll.filter { $0.date == day && $0.deletedAt == nil }
            let kinds = entries.compactMap { store.plannedSession($0.plannedSessionId)?.kind }
            return WeekStrip.Day(date: day, kind: kinds.first, done: entries.contains { $0.status.counts })
        }
    }

    private var weekSummary: String {
        let start = WeekMath.weekStart(for: now, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? now
        let done = logs.filter { $0.deletedAt == nil && $0.endedAt != nil && $0.startedAt >= start && $0.startedAt < end }
        let days = Set(done.map { calendar.startOfDay(for: $0.startedAt) }).count
        let target = store.settings().weeklySessionTarget
        switch days {
        case 0: return "Nothing logged yet this week. Target is \(target) days."
        case let n where n >= target: return "\(n) of \(target) days done this week. That's the target."
        default: return "\(days) of \(target) days done this week."
        }
    }

    // MARK: Hero

    @ViewBuilder private var hero: some View {
        if let log = openLog {
            resumeCard(log)
        } else if let today = todaySession {
            if today.scheduled.status.counts {
                doneCard(today.planned, today.scheduled)
            } else {
                sessionCard(today.planned, today.scheduled)
            }
        } else {
            restCard
        }
    }

    private func sessionCard(_ planned: PlannedSession, _ scheduled: ScheduledSession) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(planned.name)
                .font(.sessionTitle).fontWeight(.semibold).tracking(-0.4)
                .foregroundStyle(Color.ink)
            if !planned.detail.isEmpty {
                Text(planned.detail).font(.subheadline).foregroundStyle(Color.mute)
            }
            HStack(spacing: 14) {
                if let start = scheduled.startAt {
                    Text(start.formatted(date: .omitted, time: .shortened))
                }
                Text(Format.minutes(planned.estimatedMinutes))
                Text(planned.place)
            }
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Color.mute)
            .padding(.top, 8)
            .padding(.bottom, 16)

            Button("Start workout") { start(planned, scheduled: scheduled, minimum: false) }
                .buttonStyle(.primary)
            minimumButton(scheduled: scheduled, label: "Short on time? Do the 12 minute version")
                .padding(.top, 8)
        }
        .card(padding: 18)
    }

    private var restCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Rest day")
                .font(.sessionTitle).fontWeight(.semibold).tracking(-0.4)
                .foregroundStyle(Color.ink)
            if let next = nextSession {
                Text("Next: \(next.name), \(next.date.formatted(.dateTime.weekday(.wide))).")
                    .font(.subheadline).foregroundStyle(Color.mute)
            }
            minimumButton(scheduled: nil, label: "Want to move? Do the 12 minute version")
                .padding(.top, 10)
        }
        .card(padding: 18)
    }

    private func doneCard(_ planned: PlannedSession, _ scheduled: ScheduledSession) -> some View {
        let log = logs.first { $0.scheduledSessionId == scheduled.id && $0.deletedAt == nil && $0.endedAt != nil }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(scheduled.status == .minimum ? "Minimum done" : "Done for today")
                    .font(.sessionTitle).fontWeight(.semibold).tracking(-0.4)
                    .foregroundStyle(Color.ink)
                Spacer()
                Chip(text: scheduled.status == .partial ? "Partial" : "Counts", tone: .good)
            }
            if let log {
                Text("\(log.name), \(Format.minutes(log.minutes)). \(LogSummary(store: store).line(for: log)).")
                    .font(.subheadline).foregroundStyle(Color.mute)
            }
            if let next = nextSession {
                Text("Next: \(next.name), \(next.date.formatted(.dateTime.weekday(.wide))).")
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .padding(.top, 4)
            }
        }
        .card(padding: 18)
    }

    private func resumeCard(_ log: WorkoutLog) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(log.name)
                .font(.sessionTitle).fontWeight(.semibold).tracking(-0.4)
                .foregroundStyle(Color.ink)
            (Text("In progress, started ") + Text(log.startedAt, style: .relative) + Text(" ago."))
                .font(.subheadline).foregroundStyle(Color.mute)
                .padding(.bottom, 10)
            Button("Resume workout") { resume(log) }
                .buttonStyle(.primary)
        }
        .card(padding: 18)
    }

    private func minimumButton(scheduled: ScheduledSession?, label: String) -> some View {
        Button(label) {
            if let minimum = store.minimumSession() {
                start(minimum, scheduled: scheduled, minimum: true)
            }
        }
        .buttonStyle(.secondary)
    }

    private var nextSession: (name: String, date: Date)? {
        let today = calendar.startOfDay(for: now)
        let upcoming = scheduledAll.filter { $0.date > today && $0.deletedAt == nil && $0.status == .planned }
        for entry in upcoming {
            if let planned = store.plannedSession(entry.plannedSessionId) { return (planned.name, entry.date) }
        }
        return nil
    }

    // MARK: Actions

    private func start(_ planned: PlannedSession, scheduled: ScheduledSession?, minimum: Bool) {
        let log = store.startWorkout(planned: planned, scheduled: scheduled, isMinimum: minimum, now: .now)
        live = LiveSessionModel(store: store, log: log, planned: planned)
    }

    private func resume(_ log: WorkoutLog) {
        guard let id = log.plannedSessionId, let planned = store.plannedSession(id) else { return }
        live = LiveSessionModel(store: store, log: log, planned: planned)
    }
}

// MARK: - Step list

/// The session at a glance: each exercise or block with its target.
struct StepList: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let steps: [SessionStep]

    /// At accessibility sizes the target moves under the name instead of beside it.
    private var accessible: Bool { typeSize.isAccessibilitySize }
    private var layout: AnyLayout {
        accessible
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if index > 0 { Divider().overlay(Color.line) }
                row(step)
                    .padding(.vertical, 11)
            }
        }
        .card(padding: 16)
    }

    @ViewBuilder private func row(_ step: SessionStep) -> some View {
        switch step.kind {
        case .exercise(let planned, let exercise):
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    if exercise.shoulderRisk != .none {
                        Text(exercise.cautionNote).font(.footnote).foregroundStyle(Color.mute)
                    } else if step.block.type == .shoulderAccessory {
                        Text("Shoulder accessory").font(.footnote).foregroundStyle(Color.mute)
                    }
                }
                if !accessible { Spacer(minLength: 8) }
                VStack(alignment: accessible ? .leading : .trailing, spacing: 4) {
                    if exercise.shoulderRisk != .none { ShoulderChip() }
                    Text("\(planned.sets) × \(amount(planned, exercise))")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Color.mute)
                        .fixedSize()
                }
            }
        case .climb(let block):
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(block.type.label).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    if !block.notes.isEmpty {
                        Text(block.notes).font(.footnote).foregroundStyle(Color.mute)
                    }
                }
                if !accessible { Spacer(minLength: 8) }
                Text(climbTarget(block))
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute).fixedSize()
            }
        case .hang(let block):
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hangboard").font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    Text("\(block.edgeMm ?? 20) mm, \(block.grip.label), \(block.hangSeconds ?? 7) on \(block.restSeconds ?? 3) off")
                        .font(.footnote).foregroundStyle(Color.mute)
                }
                if !accessible { Spacer(minLength: 8) }
                Text("\(block.sets ?? 1) × \(block.reps ?? 1)")
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute).fixedSize()
            }
        }
    }

    private func amount(_ planned: PlannedExercise, _ exercise: Exercise) -> String {
        if exercise.measure == .seconds { return Format.duration(seconds: planned.repMax) }
        return Format.range(planned.repMin, planned.repMax)
    }

    private func climbTarget(_ block: PlannedBlock) -> String {
        [block.targetMinutes.map { "\($0) min" }, block.targetGrade.map { "around \($0)" }]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

// MARK: - Week strip

struct WeekStrip: View {
    struct Day: Identifiable {
        let date: Date
        let kind: SessionKind?
        let done: Bool
        var id: Date { date }
    }

    let days: [Day]
    let today: Date

    var body: some View {
        HStack(spacing: 4) {
            ForEach(days) { day in
                let isToday = day.date == today
                VStack(spacing: 4) {
                    Text(day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.caption.weight(isToday ? .bold : .regular))
                        .foregroundStyle(isToday ? Color.ink : Color.mute)
                    Text(day.kind?.label ?? "Rest")
                        .font(.caption2)
                        .foregroundStyle(day.kind == nil ? Color.mute : Color.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Image(systemName: day.done ? "checkmark.circle.fill" : "circle")
                        .font(.caption2)
                        .foregroundStyle(day.done ? Color.good : (day.kind == nil ? Color.clear : Color.line))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(isToday ? Color.surface : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label(day, isToday: isToday))
            }
        }
        // Seven columns cannot grow past this; each day carries a full spoken label instead.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func label(_ day: Day, isToday: Bool) -> String {
        var parts = [day.date.formatted(.dateTime.weekday(.wide))]
        if isToday { parts.append("today") }
        parts.append(day.kind?.label ?? "rest")
        if day.done { parts.append("done") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Log summary

/// One line describing what a workout contained: "18 sets", "9 climbs, 6 sends".
@MainActor
struct LogSummary {
    let store: Store

    func line(for log: WorkoutLog) -> String {
        let sets = store.sets(in: log).filter { !$0.isWarmup }.count
        let climbs = store.climbs(in: log)
        let hangs = store.hangs(in: log).count
        var parts: [String] = []
        if !climbs.isEmpty {
            let sends = climbs.filter(\.sent).count
            parts.append("\(climbs.count) climb\(climbs.count == 1 ? "" : "s"), \(sends) send\(sends == 1 ? "" : "s")")
        }
        if hangs > 0 { parts.append("\(hangs) hang set\(hangs == 1 ? "" : "s")") }
        if sets > 0 { parts.append("\(sets) set\(sets == 1 ? "" : "s")") }
        return parts.isEmpty ? "Nothing logged" : parts.joined(separator: ", ")
    }
}
