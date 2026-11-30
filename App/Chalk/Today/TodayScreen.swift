import SwiftUI
import SwiftData
import ChalkKit

/// Home. Answers "what do I do today" before anything else (CLAUDE.md §6.1),
/// already adjusted for recovery, with what changed and why.
struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    // Queried so the view refreshes when any of these change.
    @Query(sort: \ScheduledSession.date) private var scheduledAll: [ScheduledSession]
    @Query(sort: \WorkoutLog.startedAt, order: .reverse) private var logs: [WorkoutLog]
    @Query private var events: [AdaptationEvent]
    @Query private var snapshots: [RecoverySnapshot]
    @Query private var settingsRows: [AppSettings]

    @State private var now = Date.now
    @State private var live: LiveSessionModel?
    @State private var discarding: WorkoutLog?
    @State private var showSettings = false
    @State private var showHistory = false
    @State private var showRecovery = false
    @State private var timing: ScheduledSession?

    private var store: Store { Store(context: context) }
    private var calendar: Calendar { store.calendar }
    private var adapter: Adapter { Adapter(store: store) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .font(.subheadline)
                        .foregroundStyle(Color.mute)
                    ScreenTitle(text: "Here's today.")
                        .padding(.top, 2)

                    recoveryRow
                        .padding(.top, 16)

                    hero
                        .padding(.top, 16)

                    shoulderNote

                    if openLog == nil, let steps = todaySteps, !steps.isEmpty {
                        SectionTitle(text: "What you'll do")
                        StepList(steps: steps)
                    }

                    SectionTitle(text: "This week")
                    WeekStrip(days: weekDays, today: calendar.startOfDay(for: now))
                    Text(weekSummary)
                        .font(.subheadline)
                        .foregroundStyle(Color.mute)
                        .padding(.top, 10)

                    changesThisWeek
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.vertical, 12)
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showHistory = true } label: { Image(systemName: "clock.arrow.circlepath") }
                        .accessibilityLabel("History")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showHistory, onDismiss: refresh) { HistoryView(showsDone: true) }
            .sheet(isPresented: $showRecovery, onDismiss: refresh) { RecoverySheet(day: now) }
            .sheet(item: $timing, onDismiss: refresh) { TimeSheet(scheduled: $0) }
            .fullScreenCover(item: $live, onDismiss: refresh) { model in
                LiveSessionView(model: model) { live = nil }
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: scenePhase) { _, phase in if phase == .active { refresh() } }
    }

    private func refresh() {
        now = .now
        adapter.run(now: now)
        WidgetPublisher.publish(store: store, now: now)
        Task {
            // Pull first, so times and plan changes from Claude are in before the engine runs.
            await SyncEngine.shared.sync()
            await RecoveryRefresh.refreshEstimate(store: store, now: now)
            adapter.run(now: now)
            await Reminders.rebuild(store: store, now: now)
            WidgetPublisher.publish(store: store, now: now)
            await SyncEngine.shared.sync()
        }
    }

    // MARK: Data

    private var todayScheduled: ScheduledSession? {
        let day = calendar.startOfDay(for: now)
        let entries = scheduledAll.filter { $0.date == day && $0.deletedAt == nil }
        return entries.first { $0.status == .planned || $0.status == .inProgress } ?? entries.first
    }

    private var todayPlanned: PlannedSession? {
        todayScheduled.flatMap { store.plannedSession($0.plannedSessionId) }
    }

    private var openLog: WorkoutLog? { logs.first { $0.isOpen } }

    private var todayEvents: [AdaptationEvent] {
        guard let s = todayScheduled else { return [] }
        return events.filter { $0.scheduledSessionId == s.id && $0.isActive && $0.deletedAt == nil }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private var isMinimumDay: Bool { todayEvents.contains { $0.kind == .minimum } }

    private var todaySteps: [SessionStep]? {
        guard let s = todayScheduled, s.status == .planned else { return nil }
        return isMinimumDay ? store.minimumSteps(now: now) : store.effectiveSteps(for: s, now: now)
    }

    private var reading: RecoveryReading? {
        _ = snapshots.count
        return store.reading(on: now)
    }

    private var weekDays: [WeekStrip.Day] {
        let start = WeekMath.weekStart(for: now, calendar: calendar)
        return WeekMath.days(ofWeekStarting: start, calendar: calendar).map { day in
            let entries = scheduledAll.filter { $0.date == day && $0.deletedAt == nil }
            let live = entries.filter { $0.status != .missed && $0.status != .dropped }
            let kind = live.compactMap { store.plannedSession($0.plannedSessionId)?.kind }.first
            let state: WeekStrip.Day.State
            if entries.contains(where: { $0.status.counts }) { state = .done }
            else if entries.contains(where: { $0.status == .missed }) && live.isEmpty { state = .missed }
            else if entries.contains(where: { $0.status == .dropped }) && live.isEmpty { state = .off }
            else { state = .pending }
            return WeekStrip.Day(date: day, kind: kind, state: state)
        }
    }

    private var weekSummary: String {
        _ = logs.count
        let stats = Stats(store: store)
        let score = stats.week(containing: now)
        let streak = stats.streak(now: now)
        var text = "\(score.done) of \(score.target) planned sessions done this week."
        if score.target < score.planned { text += " Target is down one after two low mornings." }
        if streak > 1 { text += " \(streak) day streak." }
        return text
    }

    // MARK: Recovery

    @ViewBuilder private var recoveryRow: some View {
        if let reading {
            let band = store.thresholds().band(reading.score)
            Button { showRecovery = true } label: {
                HStack(spacing: 14) {
                    RecoveryDial(score: reading.score, band: band)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(band.label).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                        Text(recoveryDetail(reading)).font(.subheadline).foregroundStyle(Color.mute)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit today's recovery")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("No recovery reading this morning. The plan stands.")
                    .font(.subheadline).foregroundStyle(Color.mute)
                Button("Add today's recovery") { showRecovery = true }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
        }
    }

    private func recoveryDetail(_ r: RecoveryReading) -> String {
        var parts = [r.source.label]
        if let sleep = r.sleepHours { parts.append("slept \(Format.hoursMinutes(sleep))") }
        if let hrv = store.recovery(on: now)?.hrvMs { parts.append("HRV \(Int(hrv)) ms") }
        return parts.joined(separator: ", ") + "."
    }

    // MARK: Hero

    @ViewBuilder private var hero: some View {
        if let log = openLog {
            resumeCard(log)
        } else if let scheduled = todayScheduled, let planned = todayPlanned {
            if scheduled.status.counts {
                doneCard(planned, scheduled)
            } else if scheduled.status == .dropped {
                engineRestCard(scheduled)
            } else if isMinimumDay {
                minimumDayCard(planned, scheduled)
            } else {
                sessionCard(planned, scheduled)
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
                Button {
                    timing = scheduled
                } label: {
                    Text(scheduled.startAt.map { $0.formatted(date: .omitted, time: .shortened) } ?? "Add a time")
                        .underline(scheduled.startAt == nil)
                }
                .foregroundStyle(scheduled.startAt == nil ? Color.accent : Color.mute)
                Text(Format.minutes(planned.estimatedMinutes))
                Text(planned.place)
            }
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Color.mute)
            .padding(.top, 8)
            .padding(.bottom, 16)

            ForEach(todayEvents.filter { $0.kind.isRecovery }) { event in
                ChangeNote(event: event, band: reading.map { store.thresholds().band($0.score) }) {
                    adapter.doAsPlanned(scheduled)
                }
            }
            ForEach(todayEvents.filter { !$0.kind.isRecovery }) { event in
                ChangeNote(event: event, band: nil, onUndo: nil)
            }

            Button("Start workout") { start(planned, scheduled: scheduled, minimum: false) }
                .buttonStyle(.primary)
            minimumButton(scheduled: scheduled, label: "Short on time? Do the 12 minute version")
                .padding(.top, 8)
        }
        .card(padding: 18)
    }

    private func minimumDayCard(_ planned: PlannedSession, _ scheduled: ScheduledSession) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(store.minimumSession()?.name ?? "The 12 minute version")
                .font(.sessionTitle).fontWeight(.semibold).tracking(-0.4)
                .foregroundStyle(Color.ink)
            Text("Shoulder prehab and mobility, in place of \(planned.name.lowercased()).")
                .font(.subheadline).foregroundStyle(Color.mute)
                .padding(.bottom, 16)
            ForEach(todayEvents.filter { $0.kind == .minimum }) { event in
                ChangeNote(event: event, band: .red, onUndo: nil)
            }
            Button("Start the 12 minutes") {
                if let minimum = store.minimumSession() { start(minimum, scheduled: scheduled, minimum: true) }
            }
            .buttonStyle(.primary)
            Button("Do the full session anyway") { adapter.doAsPlanned(scheduled) }
                .buttonStyle(.secondary)
                .padding(.top, 8)
        }
        .card(padding: 18)
    }

    private func engineRestCard(_ scheduled: ScheduledSession) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Rest today")
                .font(.sessionTitle).fontWeight(.semibold).tracking(-0.4)
                .foregroundStyle(Color.ink)
                .padding(.bottom, 12)
            ForEach(todayEvents.filter { $0.kind == .rest }) { event in
                ChangeNote(event: event, band: .red) { adapter.doAsPlanned(scheduled) }
            }
            minimumButton(scheduled: nil, label: "Want to move anyway? Do the 12 minute version")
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
            Button("Discard workout") { discarding = log }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.bad)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .card(padding: 18)
        .confirmationDialog("Discard this workout?", isPresented: Binding(get: { discarding != nil }, set: { if !$0 { discarding = nil } }), titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) {
                if let log = discarding { store.delete(log, now: .now) }
                discarding = nil
                refresh()
            }
            Button("Keep it", role: .cancel) { discarding = nil }
        } message: {
            Text("Anything logged in it is removed and the session goes back to planned.")
        }
    }

    private func minimumButton(scheduled: ScheduledSession?, label: String) -> some View {
        Button(label) {
            if let minimum = store.minimumSession() { start(minimum, scheduled: scheduled, minimum: true) }
        }
        .buttonStyle(.secondary)
    }

    private var nextSession: (name: String, date: Date)? {
        let today = calendar.startOfDay(for: now)
        for entry in scheduledAll where entry.date > today && entry.deletedAt == nil && entry.status == .planned {
            if let planned = store.plannedSession(entry.plannedSessionId), planned.kind != .minimum { return (planned.name, entry.date) }
        }
        return nil
    }

    // MARK: Notes

    @ViewBuilder private var shoulderNote: some View {
        if let until = settingsRows.first?.shoulderAutoUntil, until > now {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                ShoulderChip()
                Text("Risky moves swap automatically until \(until.formatted(.dateTime.weekday(.wide).day().month())), after a sore check-in.")
                    .font(.subheadline).foregroundStyle(Color.ink)
            }
            .padding(.top, 14)
        }
    }

    @ViewBuilder private var changesThisWeek: some View {
        let start = WeekMath.weekStart(for: now, calendar: calendar)
        let todayId = todayScheduled?.id
        let others = events
            .filter { $0.isActive && $0.createdAt >= start && $0.scheduledSessionId != todayId && !$0.kind.isRecovery }
            .sorted { $0.createdAt > $1.createdAt }
            .prefix(3)
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(others)) { event in
                    Text(event.message).font(.subheadline).foregroundStyle(Color.mute)
                }
            }
            .padding(.top, 12)
        }
    }

    // MARK: Actions

    private func start(_ planned: PlannedSession, scheduled: ScheduledSession?, minimum: Bool) {
        let log = store.startWorkout(planned: planned, scheduled: scheduled, isMinimum: minimum, now: .now)
        live = LiveSessionModel(store: store, log: log, planned: planned, steps: store.steps(forLog: log))
    }

    private func resume(_ log: WorkoutLog) {
        guard let id = log.plannedSessionId, let planned = store.plannedSession(id) else { return }
        live = LiveSessionModel(store: store, log: log, planned: planned, steps: store.steps(forLog: log))
    }
}

// MARK: - Pieces

struct RecoveryDial: View {
    let score: Int
    let band: Band

    var body: some View {
        ZStack {
            Circle().stroke(Color.line, lineWidth: 6)
            Circle()
                .trim(from: 0, to: CGFloat(score) / 100)
                .stroke(band.color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)")
                .font(.system(size: 19, weight: .bold).monospacedDigit())
                .foregroundStyle(Color.ink)
        }
        .frame(width: 58, height: 58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Recovery \(score) percent, \(band.rawValue)")
    }
}

extension Band {
    var color: Color {
        switch self {
        case .green: .good
        case .yellow: .warn
        case .red: .bad
        }
    }
}

/// What changed and why (DESIGN.md section 5): a bar in the band colour, the
/// message, and the way back.
struct ChangeNote: View {
    let event: AdaptationEvent
    let band: Band?
    let onUndo: (() -> Void)?

    var body: some View {
        let parts = split(event.message)
        VStack(alignment: .leading, spacing: 3) {
            Text(parts.head).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
            if !parts.rest.isEmpty {
                Text(parts.rest).font(.subheadline).foregroundStyle(Color.ink)
            }
            if let onUndo {
                Button("Do it as planned", action: onUndo)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accent)
                    .frame(minHeight: 36)
            }
        }
        .padding(.leading, 12)
        .overlay(alignment: .leading) {
            Rectangle().fill(band?.color ?? Color.line).frame(width: 3)
        }
        .padding(.bottom, 16)
    }

    /// The first sentence is the headline.
    private func split(_ text: String) -> (head: String, rest: String) {
        guard let range = text.range(of: ". ") else { return (text, "") }
        return (String(text[..<range.lowerBound]) + ".", String(text[range.upperBound...]))
    }
}
