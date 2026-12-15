import SwiftUI
import SwiftData
import ChalkKit

/// Today, read only: recovery, the session as the phone adjusted it, and what changed.
/// The adaptation engine runs on the phone (CLAUDE.md §11.3); the Mac shows its events
/// as they sync. Logging happens on the phone.
///
/// A composed dashboard (DESIGN.md §8): the day and its session on the left, the step
/// list on the right. Under about 900 pt it falls back to one column.
struct MacTodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \ScheduledSession.date) private var scheduledAll: [ScheduledSession]
    @Query private var events: [AdaptationEvent]
    @Query private var snapshots: [RecoverySnapshot]
    @Query(sort: \WorkoutLog.startedAt, order: .reverse) private var logs: [WorkoutLog]

    @State private var now = Date.now
    @State private var width: CGFloat = 1100

    private var store: Store { Store(context: context) }
    private var calendar: Calendar { store.calendar }

    /// Two columns once the content area can give the step list room of its own.
    private var wide: Bool { width >= 900 }

    var body: some View {
        ScrollView {
            Group {
                if wide {
                    HStack(alignment: .top, spacing: 40) {
                        VStack(alignment: .leading, spacing: 0) {
                            header
                            dayColumn
                            week
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        stepsColumn
                            .padding(.top, 58)
                            .frame(width: min(460, max(360, width * 0.36)), alignment: .leading)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        dayColumn
                        stepsColumn
                        week
                    }
                }
            }
            .frame(maxWidth: 1240, alignment: .leading)
            .padding(.horizontal, 36)
            .padding(.top, 28)
            .padding(.bottom, 44)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .screenBackground()
        .navigationTitle("Today")
        .onAppear { now = .now }
        .onChange(of: scenePhase) { _, phase in if phase == .active { now = .now } }
        // A window left open past midnight, or across a sync, moves to the current day.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in now = .now }
        .onReceive(Timer.publish(every: 300, on: .main, in: .common).autoconnect()) { _ in now = .now }
    }

    // MARK: Columns

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Eyebrow(text: now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            ScreenTitle(text: "Here's today.")
        }
        .entrance(0)
    }

    private var dayColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 32) {
                recovery
                    .frame(maxWidth: wide ? 360 : .infinity, alignment: .leading)
                if let state = store.blockState(on: now) {
                    BlockLine(state: state)
                        .padding(.top, 6)
                }
            }
            .padding(.top, 20)
            .entrance(1)

            hero
                .padding(.top, 24)
                .entrance(2)
        }
    }

    @ViewBuilder private var stepsColumn: some View {
        if let steps, !steps.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                MacSectionTitle(text: "What you'll do", trailing: steps.count == 1 ? "1 step" : "\(steps.count) steps")
                StepList(steps: steps)
            }
            .padding(.top, wide ? 0 : Metrics.sectionGap)
            .entrance(3)
        }
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 0) {
            MacSectionTitle(text: "This week")
            StreakCard(status: streak, chipSize: 104)
                .padding(.bottom, 16)
            VStack(alignment: .leading, spacing: 20) {
                WeekTally(done: weekScore.done, target: weekScore.target, note: weekNote)
                WeekStrip(days: WeekStrip.days(store: store, scheduled: scheduledAll, now: now),
                          today: calendar.startOfDay(for: now))
            }
            .card(padding: 22)
        }
        .padding(.top, Metrics.sectionGap)
        .entrance(4)
    }

    // MARK: Recovery

    @ViewBuilder private var recovery: some View {
        if let reading {
            let band = store.thresholds().band(reading.score)
            HStack(spacing: 18) {
                RecoveryDial(score: reading.score, band: band, size: 72)
                VStack(alignment: .leading, spacing: 3) {
                    Text(band.label)
                        .font(.displayBold(20, relativeTo: .title3))
                        .foregroundStyle(Color.ink)
                    Text(recoveryDetail(reading))
                        .font(.subheadline).foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            HStack(spacing: 18) {
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(Color.line, style: StrokeStyle(lineWidth: 7, lineCap: .round, dash: [1, 9]))
                    .rotationEffect(.degrees(135))
                    .frame(width: 72, height: 72)
                    .accessibilityHidden(true)
                Text("No recovery reading this morning. The plan stands.")
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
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
        if let scheduled = todayScheduled, let planned = store.plannedSession(scheduled.plannedSessionId) {
            if scheduled.status.counts {
                doneHero(planned, scheduled)
            } else if scheduled.status == .dropped {
                restHero(title: "Rest today", detail: nil, notes: todayEvents)
            } else if isMinimumDay {
                sessionHero(kind: .minimum,
                            title: store.minimumSession()?.name ?? "The 12 minute version",
                            detail: "Shoulder prehab and mobility, in place of \(planned.name.lowercased()).",
                            scheduled: scheduled, minutes: 12, glow: Glow.mobility)
            } else {
                sessionHero(kind: planned.kind, title: planned.name,
                            detail: [planned.detail, planned.place].filter { !$0.isEmpty }.joined(separator: " · "),
                            scheduled: scheduled, minutes: planned.estimatedMinutes, glow: planned.kind.glow)
            }
        } else {
            restHero(title: "Rest day",
                     detail: nextSession.map { "Next: \($0.name), \($0.date.formatted(.dateTime.weekday(.wide)))." },
                     notes: [])
        }
    }

    private func sessionHero(kind: SessionKind, title: String, detail: String, scheduled: ScheduledSession,
                             minutes: Int, glow: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FlowRow(spacing: 6) {
                KindPill(kind: kind, onStone: true)
                if let start = scheduled.startAt {
                    MacHeroPill(text: start.formatted(date: .omitted, time: .shortened), symbol: "clock")
                } else {
                    MacHeroPill(text: "Needs a time", symbol: "clock", highlighted: true)
                }
                MacHeroPill(text: Format.minutes(minutes), symbol: "timer")
                if scheduled.status == .inProgress {
                    MacHeroPill(text: "In progress on your phone", symbol: "iphone", highlighted: true)
                } else if scheduled.status == .missed {
                    MacHeroPill(text: "Missed", symbol: "minus")
                }
            }

            heroBody(title: title, detail: detail, figure: heroFigure(kind: kind))

            if !todayEvents.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(todayEvents) { event in
                        ChangeNote(event: event, band: event.kind.isRecovery ? band : (event.kind == .minimum ? .red : nil), onUndo: nil)
                    }
                }
                .frame(maxWidth: 620, alignment: .leading)
                .padding(.top, 20)
            }

            phoneLine
                .padding(.top, todayEvents.isEmpty ? 22 : 8)
        }
        .stone(glow: glow, padding: 28)
    }

    private func restHero(title: String, detail: String?, notes: [AdaptationEvent]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heroBody(title: title, detail: detail, figure: AnyView(heroSymbol("moon.stars.fill", glow: Glow.rest)))
            if !notes.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(notes) { event in
                        ChangeNote(event: event, band: event.kind == .rest ? .red : nil, onUndo: nil)
                    }
                }
                .frame(maxWidth: 620, alignment: .leading)
                .padding(.top, 20)
            }
        }
        .stone(glow: Glow.rest, padding: 28)
    }

    private func doneHero(_ planned: PlannedSession, _ scheduled: ScheduledSession) -> some View {
        let log = logs.first { $0.scheduledSessionId == scheduled.id && $0.deletedAt == nil && $0.endedAt != nil }
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                KindPill(kind: planned.kind, onStone: true)
                Spacer()
                Chip(text: scheduled.status == .partial ? "Partial" : "Counts", tone: .good)
            }
            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(scheduled.status == .minimum ? "Minimum done" : "Done for today")
                        .font(.heroTitle).tracking(-0.8)
                        .foregroundStyle(Color.ink)
                    if let log {
                        Text("\(log.name), \(Format.minutes(log.minutes)). \(LogSummary(store: store).line(for: log)).")
                            .font(.subheadline).foregroundStyle(Color.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ChalkTick(on: true, color: Color.good, size: 72, lineWidth: 7.5)
            }
            .padding(.top, 16)
            if let next = nextSession {
                Text("Next: \(next.name), \(next.date.formatted(.dateTime.weekday(.wide))).")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.ink.opacity(0.85))
                    .padding(.top, 16)
            }
        }
        .stone(glow: Glow.climb.mix(with: Color.good, by: 0.5), padding: 28)
    }

    /// The Mac has no Start: a quiet line where the phone has its button.
    private var phoneLine: some View {
        Label("Start and log it on your phone.", systemImage: "iphone")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.mute)
            .labelStyle(.titleAndIcon)
    }

    /// The name in hero type with the day's figure large on the trailing side.
    private func heroBody(title: String, detail: String?, figure: AnyView?) -> some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.heroTitle)
                    .tracking(-0.8)
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail, !detail.isEmpty {
                    Text(detail).font(.body).foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 6)
            if let figure {
                figure
                    .frame(width: 168, height: 190)
                    .padding(.trailing, -4)
            }
        }
        .padding(.top, 12)
    }

    /// The first main move of the day, moving; a symbol for climbing, swimming and rest.
    private func heroFigure(kind: SessionKind) -> AnyView? {
        let exercises = (steps ?? []).compactMap { step -> (SessionStep, Exercise)? in
            if case .exercise(_, let exercise) = step.kind { return (step, exercise) }
            return nil
        }
        let pick = exercises.first { $0.0.block.type == .mainLift } ?? exercises.first { $0.0.block.type != .warmup } ?? exercises.first
        if let (_, exercise) = pick {
            return AnyView(MoveFigure(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups)
                .accessibilityLabel("\(exercise.name), shown moving"))
        }
        return AnyView(heroSymbol(kind.symbol, glow: kind.glow))
    }

    private func heroSymbol(_ name: String, glow: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 76, weight: .regular))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(glow.mix(with: .white, by: 0.35))
            .shadow(color: glow.opacity(0.6), radius: 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }

    // MARK: Data

    private var reading: RecoveryReading? {
        _ = snapshots.count
        return store.reading(on: now)
    }

    private var band: Band? { reading.map { store.thresholds().band($0.score) } }

    private var todayScheduled: ScheduledSession? {
        let day = calendar.startOfDay(for: now)
        let entries = scheduledAll.filter { $0.date == day && $0.deletedAt == nil }
        return entries.first { $0.status == .planned || $0.status == .inProgress } ?? entries.first
    }

    private var todayEvents: [AdaptationEvent] {
        guard let s = todayScheduled else { return [] }
        return events.filter { $0.scheduledSessionId == s.id && $0.isActive && $0.deletedAt == nil }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private var isMinimumDay: Bool { todayEvents.contains { $0.kind == .minimum } }

    private var steps: [SessionStep]? {
        _ = snapshots.count
        guard let s = todayScheduled else { return nil }
        if isMinimumDay { return store.minimumSteps(now: now) }
        return s.status == .planned ? store.effectiveSteps(for: s, now: now)
            : store.plannedSession(s.plannedSessionId).map { store.steps(for: $0) }
    }

    private var nextSession: (name: String, date: Date)? {
        let today = calendar.startOfDay(for: now)
        for entry in scheduledAll where entry.date > today && entry.deletedAt == nil && entry.status == .planned {
            if let planned = store.plannedSession(entry.plannedSessionId), planned.kind != .minimum { return (planned.name, entry.date) }
        }
        return nil
    }

    private var weekScore: (done: Int, target: Int) {
        _ = logs.count
        let score = Stats(store: store).week(containing: now)
        return (score.done, score.target)
    }

    private var weekNote: String {
        _ = logs.count
        let score = Stats(store: store).week(containing: now)
        var text = "planned sessions done this week"
        if score.target < score.planned { text += ". Target is down one after two low mornings" }
        return text + "."
    }

    private var streak: StreakStatus {
        _ = logs.count
        _ = scheduledAll.count
        return StreakStatus.make(store: store, now: now)
    }
}
