import SwiftUI
import SwiftData
import ChalkKit

/// Home. Answers "what do I do today" before anything else (CLAUDE.md §6.1),
/// already adjusted for recovery, with what changed and why.
struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    // Queried so the view refreshes when any of these change.
    @Query(sort: \ScheduledSession.date) private var scheduledAll: [ScheduledSession]
    @Query(sort: \WorkoutLog.startedAt, order: .reverse) private var logs: [WorkoutLog]
    @Query private var events: [AdaptationEvent]
    @Query private var snapshots: [RecoverySnapshot]
    @Query private var settingsRows: [AppSettings]
    @Query(sort: \ProgressionStep.createdAt) private var progressionSteps: [ProgressionStep]

    @State private var now = Date.now
    @State private var live: LiveSessionModel?
    @State private var discarding: WorkoutLog?
    @State private var showSettings = false
    @State private var showHistory = false
    @State private var showRecovery = false
    @State private var timing: ScheduledSession?
    @State private var startingOther = false
    @State private var otherChoice: StartOtherSheet.Choice?
    @State private var starts = 0
    #if DEBUG
    @State private var qaMoves = false
    @State private var qaMascot = false
    @State private var qaPending = false
    @State private var qaCelebrate = false
    @State private var qaDrills = false

    /// Screenshot runs: `-ChalkQASheet history|settings|start|moves|mascot|pending|celebrate|drills` opens that sheet on launch.
    private func openQASheet() {
        switch UserDefaults.standard.string(forKey: "ChalkQASheet") {
        case "history": showHistory = true
        case "settings": showSettings = true
        case "start": startingOther = true
        case "moves": qaMoves = true
        case "mascot": qaMascot = true
        case "pending": qaPending = true
        case "celebrate": qaCelebrate = true
        case "drills": qaDrills = true
        default: break
        }
    }
    #endif

    @Namespace private var heroSpace

    private var store: Store { Store(context: context) }
    private var calendar: Calendar { store.calendar }
    private var adapter: Adapter { Adapter(store: store) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow(text: now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .entrance(0)
                    ScreenTitle(text: "Here's today.")
                        .padding(.top, 2)
                        .entrance(0)

                    VStack(alignment: .leading, spacing: 16) {
                        recoveryRow
                        blockLine
                    }
                    .padding(.top, 18)
                    .entrance(1)

                    hero
                        .matchedTransitionSource(id: "hero", in: heroSpace)
                        .padding(.top, 22)
                        .entrance(2)

                    if openLog == nil {
                        Button { startingOther = true } label: {
                            Label("Start something else", systemImage: "plus.circle")
                        }
                        .buttonStyle(.textLink)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                        .entrance(2)
                    }

                    StreakCard(status: streak)
                        .padding(.top, 22)
                        .entrance(2)

                    shoulderNote

                    stepCard

                    if openLog == nil, let steps = todaySteps, !steps.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            SectionTitle(text: "What you'll do", trailing: stepCount(steps))
                            StepList(steps: steps)
                        }
                        .entrance(3)
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle(text: "This week")
                        VStack(alignment: .leading, spacing: 18) {
                            WeekTally(done: weekScore.done, target: weekScore.target, note: weekNote)
                            WeekStrip(days: weekDays, today: calendar.startOfDay(for: now))
                        }
                        .card(padding: 18)
                    }
                    .entrance(4)

                    changesThisWeek
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 8)
                .padding(.bottom, 32)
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
            .sheet(isPresented: $startingOther, onDismiss: {
                // After the sheet is gone, so the live cover can present.
                if let choice = otherChoice { otherChoice = nil; startOther(choice) }
            }) {
                StartOtherSheet { choice in
                    otherChoice = choice
                    startingOther = false
                }
            }
            .fullScreenCover(item: $live, onDismiss: refresh) { model in
                LiveSessionView(model: model) { live = nil }
                    // Leaving goes through Cancel or Finish, never a stray swipe.
                    .interactiveDismissDisabled()
                    .navigationTransition(.zoom(sourceID: "hero", in: heroSpace))
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: starts)
            #if DEBUG
            .sheet(isPresented: $qaMoves) { NavigationStack { MovesView() } }
            .sheet(isPresented: $qaDrills) {
                NavigationStack {
                    // `-ChalkQADrill <id>` opens one drill's page instead of the library.
                    if let drill = UserDefaults.standard.string(forKey: "ChalkQADrill").flatMap(SwimDrill.named) {
                        SwimDrillDetailView(drill: drill, showsDone: true)
                    } else {
                        SwimDrillsView(showsDone: true)
                    }
                }
            }
            .sheet(isPresented: $qaMascot) { ChipGallery() }
            .sheet(isPresented: $qaPending) { NavigationStack { PendingNotificationsView() } }
            .sheet(isPresented: $qaCelebrate) { FinishCelebration(content: qaCelebration) { qaCelebrate = false } }
            .task { openQASheet() }
            #endif
        }
        .onAppear(perform: refresh)
        .onChange(of: scenePhase) { _, phase in if phase == .active { refresh() } }
    }

    private func refresh() {
        now = .now
        store.pruneUntouchedSessions(olderThan: 600, now: now)
        adapter.run(now: now)
        WidgetPublisher.publish(store: store, now: now)
        Task {
            // Nudges for a day that already counts go before anything slower runs.
            await Reminders.dayChanged(store: store, now: now, rebuildIfOpen: false)
            await Reminders.askOnce()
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
        WeekStrip.days(store: store, scheduled: scheduledAll, now: now)
    }

    private var weekScore: (done: Int, target: Int) {
        _ = logs.count
        let score = Stats(store: store).week(containing: now)
        return (score.done, score.target)
    }

    private var weekNote: String {
        _ = logs.count
        let score = Stats(store: store).week(containing: now)
        var text = "planned sessions done"
        if score.target < score.planned { text += ". Target is down one after two low mornings" }
        return text + (text.contains(".") ? "." : "")
    }

    #if DEBUG
    /// The celebration as if today had just been answered: yesterday's count, Chip crumbling.
    /// `-ChalkQAMilestone N` sets the count after.
    private var qaCelebration: FinishCelebration.Content {
        var after = streak
        let n = UserDefaults.standard.integer(forKey: "ChalkQAMilestone"); if n > 0 { after.count = n }
        var before = after
        before.count = max(0, after.count - 1)
        before.answered = false
        before.mood = .crumbling
        return .init(before: before, after: after, weekDone: 3, weekTarget: 5,
                     records: ["Romanian deadlift: 8 × 155 lb", "Hardest boulder yet: V5"])
    }
    #endif

    private var streak: StreakStatus {
        _ = logs.count
        _ = scheduledAll.count
        return StreakStatus.make(store: store, now: now)
    }

    private func stepCount(_ steps: [SessionStep]) -> String {
        steps.count == 1 ? "1 step" : "\(steps.count) steps"
    }

    // MARK: Recovery

    @ViewBuilder private var recoveryRow: some View {
        if let reading {
            let band = store.thresholds().band(reading.score)
            Button { showRecovery = true } label: {
                HStack(spacing: 16) {
                    RecoveryDial(score: reading.score, band: band, size: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(band.label)
                            .font(.displayBold(20, relativeTo: .title3))
                            .foregroundStyle(Color.ink)
                        Text(recoveryDetail(reading)).font(.subheadline).foregroundStyle(Color.mute)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.mute.opacity(0.7))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit today's recovery")
        } else {
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    Circle()
                        .trim(from: 0, to: 0.75)
                        .stroke(Color.line, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(135))
                    Image(systemName: "plus").font(.headline).foregroundStyle(Color.mute)
                }
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("No recovery reading this morning. The plan stands.")
                        .font(.subheadline).foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Add today's recovery") { showRecovery = true }
                        .buttonStyle(.textLink)
                }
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
            heroTop(kind: planned.kind, scheduled: scheduled, minutes: planned.estimatedMinutes, place: nil)

            heroBody(title: planned.name, detail: [planned.detail, planned.place].filter { !$0.isEmpty }.joined(separator: " · "), figure: heroFigure(kind: planned.kind, steps: todaySteps))

            VStack(alignment: .leading, spacing: 0) {
                ForEach(todayEvents.filter { $0.kind.isRecovery }) { event in
                    ChangeNote(event: event, band: reading.map { store.thresholds().band($0.score) }) {
                        adapter.doAsPlanned(scheduled)
                    }
                }
                ForEach(todayEvents.filter { !$0.kind.isRecovery && $0.kind != .swim }) { event in
                    ChangeNote(event: event, band: nil, onUndo: nil)
                }
                swimNotes
            }
            .padding(.top, 18)

            Button("Start workout") { start(planned, scheduled: scheduled, minimum: false) }
                .buttonStyle(.primary)
                .padding(.top, 6)
            minimumButton(scheduled: scheduled, label: "Short on time? Do the 12 minute version")
                .padding(.top, 10)
        }
        .stone(glow: planned.kind.glow)
    }

    /// The kind, and the time, length and place as quiet pills.
    private func heroTop(kind: SessionKind, scheduled: ScheduledSession?, minutes: Int?, place: String?) -> some View {
        FlowRow(spacing: 6) {
            KindPill(kind: kind, onStone: true)
            if let scheduled {
                Button { timing = scheduled } label: {
                    heroPill(scheduled.startAt.map { $0.formatted(date: .omitted, time: .shortened) } ?? "Add a time",
                             symbol: "clock", highlighted: scheduled.startAt == nil)
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityHint("Set a time for this session")
            }
            if let minutes { heroPill(Format.minutes(minutes), symbol: "timer") }
            if let place, !place.isEmpty { heroPill(place, symbol: "mappin") }
        }
    }

    private func heroPill(_ text: String, symbol: String, highlighted: Bool = false) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.semibold).monospacedDigit())
            .labelStyle(.titleAndIcon)
            .foregroundStyle(highlighted ? Color.accentText : Color.ink.opacity(0.85))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.ink.opacity(0.08), in: Capsule())
            .fixedSize()
    }

    /// The name in big display type, with the day's figure beside it.
    @ViewBuilder private func heroBody(title: String, detail: String?, figure: AnyView?) -> some View {
        let text = VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.heroTitle)
                .tracking(-0.8)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let detail, !detail.isEmpty {
                Text(detail).font(.subheadline).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if typeSize.isAccessibilitySize || figure == nil {
            text.padding(.top, 14)
        } else if let figure {
            HStack(alignment: .bottom, spacing: 8) {
                text.frame(maxWidth: .infinity, alignment: .leading)
                figure
                    .frame(width: 132, height: 150)
                    .padding(.trailing, -6)
            }
            .padding(.top, 10)
        }
    }

    /// The first main move of the day, moving; a symbol for climbing, swimming and rest.
    private func heroFigure(kind: SessionKind?, steps: [SessionStep]?) -> AnyView? {
        let exercises = (steps ?? []).compactMap { step -> (SessionStep, Exercise)? in
            if case .exercise(_, let exercise) = step.kind { return (step, exercise) }
            return nil
        }
        let pick = exercises.first { $0.0.block.type == .mainLift } ?? exercises.first { $0.0.block.type != .warmup } ?? exercises.first
        if let (_, exercise) = pick {
            return AnyView(MoveFigure(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups)
                .accessibilityLabel("\(exercise.name), shown moving"))
        }
        guard let kind else { return nil }
        return AnyView(heroSymbol(kind.symbol, glow: kind.glow))
    }

    private func heroSymbol(_ name: String, glow: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 64, weight: .regular))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(glow.mix(with: .white, by: 0.35))
            .shadow(color: glow.opacity(0.6), radius: 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }

    /// W1 to W8: what changed in the pool, undone on its own.
    @ViewBuilder private var swimNotes: some View {
        ForEach(todayEvents.filter { $0.kind == .swim }) { event in
            ChangeNote(event: event, band: nil) { adapter.undo(event) }
        }
    }

    private func minimumDayCard(_ planned: PlannedSession, _ scheduled: ScheduledSession) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heroTop(kind: .minimum, scheduled: nil, minutes: 12, place: nil)
            heroBody(title: store.minimumSession()?.name ?? "The 12 minute version",
                     detail: "Shoulder prehab and mobility, in place of \(planned.name.lowercased()).",
                     figure: heroFigure(kind: .minimum, steps: todaySteps))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(todayEvents.filter { $0.kind == .minimum }) { event in
                    ChangeNote(event: event, band: .red, onUndo: nil)
                }
                ForEach(todayEvents.filter { $0.kind == .swim }) { event in
                    ChangeNote(event: event, band: nil, onUndo: nil)
                }
            }
            .padding(.top, 18)
            Button("Start the 12 minutes") {
                if let minimum = store.minimumSession() { start(minimum, scheduled: scheduled, minimum: true) }
            }
            .buttonStyle(.primary)
            .padding(.top, 6)
            Button("Do the full session anyway") { adapter.doAsPlanned(scheduled) }
                .buttonStyle(.secondary)
                .padding(.top, 10)
        }
        .stone(glow: Glow.mobility)
    }

    private func engineRestCard(_ scheduled: ScheduledSession) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heroBody(title: "Rest today", detail: nil, figure: AnyView(heroSymbol("moon.stars.fill", glow: Glow.rest)))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(todayEvents.filter { $0.kind == .rest }) { event in
                    ChangeNote(event: event, band: .red) { adapter.doAsPlanned(scheduled) }
                }
                ForEach(todayEvents.filter { $0.kind == .swim }) { event in
                    ChangeNote(event: event, band: nil, onUndo: nil)
                }
            }
            .padding(.top, 18)
            minimumButton(scheduled: nil, label: "Want to move anyway? Do the 12 minute version")
        }
        .stone(glow: Glow.rest)
    }

    private var restCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            heroBody(title: "Rest day",
                     detail: nextSession.map { "Next: \($0.name), \($0.date.formatted(.dateTime.weekday(.wide)))." },
                     figure: AnyView(heroSymbol("moon.stars.fill", glow: Glow.rest)))
            minimumButton(scheduled: nil, label: "Want to move? Do the 12 minute version")
                .padding(.top, 20)
        }
        .stone(glow: Glow.rest)
    }

    private func doneCard(_ planned: PlannedSession, _ scheduled: ScheduledSession) -> some View {
        let log = logs.first { $0.scheduledSessionId == scheduled.id && $0.deletedAt == nil && $0.endedAt != nil }
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                KindPill(kind: planned.kind, onStone: true)
                Spacer()
                Chip(text: scheduled.status == .partial ? "Partial" : "Counts", tone: .good)
            }
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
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
                ChalkTick(on: true, color: Color.good, size: 64, lineWidth: 7)
            }
            .padding(.top, 14)
            if let next = nextSession {
                Text("Next: \(next.name), \(next.date.formatted(.dateTime.weekday(.wide))).")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.ink.opacity(0.85))
                    .padding(.top, 14)
            }
        }
        .stone(glow: Glow.climb.mix(with: Color.good, by: 0.5))
    }

    private func resumeCard(_ log: WorkoutLog) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(Color.accent).frame(width: 8, height: 8)
                    .phaseAnimator([1.0, 0.35]) { view, value in view.opacity(value) } animation: { _ in .easeInOut(duration: 1.1) }
                Text("In progress").font(.caption.weight(.semibold)).foregroundStyle(Color.ink)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.ink.opacity(0.08), in: Capsule())
            heroBody(title: log.name, detail: nil, figure: heroFigure(kind: store.liveSession(for: log).kind, steps: store.steps(forLog: log)))
            TimelineView(.everyMinute) { ctx in Text("Started \(Format.startedAgo(log.startedAt, now: ctx.date)).") }
                .font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute)
                .padding(.top, 6)
                .padding(.bottom, 18)
            Button("Resume workout") { resume(log) }
                .buttonStyle(.primary)
            Button("Discard workout") { discarding = log }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.bad)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.top, 4)
        }
        .stone(glow: Glow.amber)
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

    // MARK: Harder versions

    /// One suggestion at a time (G1, G2), and the switch you made today with its undo.
    @ViewBuilder private var stepCard: some View {
        let live = progressionSteps.filter { $0.deletedAt == nil }
        if let step = live.first(where: { $0.status == .suggested }),
           let from = store.exercise(step.exerciseId), let to = store.exercise(step.toExerciseId) {
            VStack(alignment: .leading, spacing: 8) {
                Text(step.kind == .up ? "Ready for \(to.name.lowercased())?" : "Try \(to.name.lowercased()) for a while?")
                    .font(.headline).foregroundStyle(Color.ink)
                Text(step.reason).font(.subheadline).foregroundStyle(Color.mute)
                Text("Switching changes \(from.name.lowercased()) to \(to.name.lowercased()) in your plan and routines. Same sets and reps.")
                    .font(.footnote).foregroundStyle(Color.mute)
                HStack(spacing: 10) {
                    Button("Switch") { store.accept(step); refresh() }
                        .buttonStyle(.primary)
                    Button("Not yet") { store.dismiss(step) }
                        .buttonStyle(.secondary)
                }
                .padding(.top, 4)
            }
            .card(padding: 16)
            .padding(.top, 14)
        } else if let step = live.last(where: { $0.status == .accepted && $0.decidedAt.map { calendar.isDate($0, inSameDayAs: now) } == true }),
                  let from = store.exercise(step.exerciseId), let to = store.exercise(step.toExerciseId) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(to.name) replaces \(from.name.lowercased()) in \(step.changedPlannedExerciseIds.count == 1 ? "1 session" : "\(step.changedPlannedExerciseIds.count) sessions").")
                    .font(.subheadline).foregroundStyle(Color.mute)
                Button("Undo") { store.undo(step); refresh() }
                    .buttonStyle(.textLink)
            }
            .padding(.top, 14)
        }
    }

    // MARK: Block

    /// Where this week sits in the training block (Phase 8), in one or two lines.
    @ViewBuilder private var blockLine: some View {
        if let state = store.blockState(on: now) {
            BlockLine(state: state) { event in adapter.undo(event); refresh() }
        }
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
            .filter { $0.isActive && $0.createdAt >= start && $0.scheduledSessionId != todayId && !$0.kind.isRecovery && $0.kind != .phase && $0.kind != .swim }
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
        starts += 1
        let log = store.startWorkout(planned: planned, scheduled: scheduled, isMinimum: minimum, now: .now)
        live = LiveSessionModel(store: store, log: log, planned: planned, steps: store.steps(forLog: log))
    }

    private func resume(_ log: WorkoutLog) {
        live = LiveSessionModel(store: store, log: log, planned: store.liveSession(for: log), steps: store.steps(forLog: log))
    }

    private func startOther(_ choice: StartOtherSheet.Choice) {
        switch choice {
        case .session(let planned):
            start(planned, scheduled: nil, minimum: false)
        case .moves(let exercises):
            let log = store.startUnplanned(now: .now)
            store.addItems(exercises, to: log)
            live = LiveSessionModel(store: store, log: log, planned: store.liveSession(for: log), steps: [])
        case .swim:
            let log = store.startSwim(now: .now)
            live = LiveSessionModel(store: store, log: log, planned: store.liveSession(for: log), steps: store.steps(forLog: log))
        case .openClimbing:
            let log = store.startOpenClimbing(now: .now)
            live = LiveSessionModel(store: store, log: log, planned: store.liveSession(for: log), steps: store.steps(forLog: log))
        case .empty:
            let log = store.startUnplanned(now: .now)
            live = LiveSessionModel(store: store, log: log, planned: store.liveSession(for: log), steps: [])
        }
    }
}
