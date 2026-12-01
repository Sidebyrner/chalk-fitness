import SwiftUI
import SwiftData
import ChalkKit

/// The plan as written: the weekly split, the minimum workout and the prehab track.
/// Claude writes and edits the plan through MCP; the toolbar opens the in-app builder.
struct PlanView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PlannedSession.order) private var sessions: [PlannedSession]
    @Query(sort: \ScheduledSession.date) private var scheduled: [ScheduledSession]
    @Query private var tracks: [PrehabTrack]
    @Query private var plans: [Plan]

    @State private var path = NavigationPath()
    @State private var choosingTemplate = false
    /// The day whose session is being chosen in the picker sheet.
    @State private var choosingDay: ChoosingDay?

    struct ChoosingDay: Identifiable {
        let day: Int
        let week: PlanWeek
        let current: PlannedSession?
        var id: Int { day }
    }

    private var store: Store { Store(context: context) }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let plan = store.activePlan() {
                        content(plan)
                    } else {
                        Text("No active plan. Start one from a template, or ask Claude to write one.")
                            .foregroundStyle(Color.mute)
                        Button("Start from a template") { choosingTemplate = true }
                            .buttonStyle(.primary)
                            .padding(.top, 16)
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.vertical, 12)
            }
            .screenBackground()
            .navigationDestination(for: UUID.self) { id in
                if let session = store.plannedSession(id) {
                    PlannedSessionDetail(session: session)
                }
            }
            // Every editor screen is registered here, at the root, and pushed by value through
            // `path`. Mixing an isPresented destination with value links popped the editor.
            .navigationDestination(for: EditPlan.self) { _ in PlanEditorView(path: $path) }
            .navigationDestination(for: MovesRoute.self) { _ in MovesView() }
            .navigationDestination(for: EditSession.self) { target in
                if let session = store.plannedSession(target.id) { SessionEditorView(session: session) }
            }
            .navigationDestination(for: EditBlock.self) { target in
                if let block = block(target.id) { BlockEditorView(block: block) }
            }
            .navigationDestination(for: EditExercise.self) { target in
                if let item = plannedExercise(target.id) { PlannedExerciseEditor(planned: item) }
            }
            .sheet(isPresented: $choosingTemplate) { TemplateFlowView() }
            .sheet(item: $choosingDay) { choice in
                SessionPickerSheet(day: choice.day, week: choice.week, current: choice.current,
                                   onEdit: { path.append(EditSession(id: $0.id)) },
                                   onNew: {
                                       let session = store.addSession(toWeek: choice.week.id, day: choice.day)
                                       rebuildReminders()
                                       path.append(EditSession(id: session.id))
                                   })
            }
            // Back on the split with nothing pushed: a session added and left empty goes.
            .onChange(of: path.count) { _, depth in
                if depth == 0, store.pruneUntouchedSessions() > 0 { rebuildReminders() }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Edit the plan", systemImage: "square.and.pencil") { path.append(EditPlan()) }
                            .disabled(store.activePlan() == nil)
                        Button("Start from a template", systemImage: "square.stack") { choosingTemplate = true }
                        Divider()
                        Button("Browse moves", systemImage: "figure.strengthtraining.traditional") { path.append(MovesRoute()) }
                    } label: {
                        Label("Change the plan", systemImage: "slider.horizontal.3")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                }
            }
        }
    }

    private func block(_ id: UUID) -> PlannedBlock? {
        var d = FetchDescriptor<PlannedBlock>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try? context.fetch(d).first
    }

    private func plannedExercise(_ id: UUID) -> PlannedExercise? {
        var d = FetchDescriptor<PlannedExercise>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try? context.fetch(d).first
    }

    @ViewBuilder private func content(_ plan: Plan) -> some View {
        let now = Date.now
        let weekStart = WeekMath.weekStart(for: now, calendar: store.calendar)
        Text("Week of \(weekStart.formatted(.dateTime.day().month(.wide)))")
            .font(.subheadline).foregroundStyle(Color.mute)
        ScreenTitle(text: plan.name).padding(.top, 2)
        Text(plan.goal)
            .font(.subheadline).foregroundStyle(Color.mute)
            .padding(.top, 6)

        SectionTitle(text: "Weekly split")
        let week = store.templateWeek(for: now)
        let weekSessions = week.map { store.sessions(inWeek: $0.id) } ?? []
        VStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { offset in
                let day = store.calendar.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
                if let session = weekSessions.first(where: { $0.dayOffset == offset }) {
                    HStack(spacing: 6) {
                        NavigationLink(value: session.id) {
                            DayRow(day: day, session: session, time: time(for: session, on: day))
                        }
                        .buttonStyle(.plain)
                        .contextMenu { if let week { dayMenu(offset, day: day, current: session, week: week) } }
                        if let week {
                            Button { choosingDay = ChoosingDay(day: offset, week: week, current: session) } label: {
                                Image(systemName: "arrow.left.arrow.right")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.accent)
                                    .frame(width: 44, height: 48)
                                    .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Change \(day.formatted(.dateTime.weekday(.wide)))")
                        }
                    }
                } else if let week {
                    Button { choosingDay = ChoosingDay(day: offset, week: week, current: nil) } label: {
                        DayRow(day: day, session: nil, time: nil, canAdd: true)
                    }
                    .contextMenu { dayMenu(offset, day: day, current: nil, week: week) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))), rest. Add a session")
                } else {
                    DayRow(day: day, session: nil, time: nil)
                }
            }
        }
        Text("Tap a rest day to add a session or routine. Use the arrows to swap one in, or press and hold a day for quick changes.")
            .font(.footnote).foregroundStyle(Color.mute)
            .padding(.top, 8)

        if let minimum = store.minimumSession() {
            SectionTitle(text: "When you're short on time")
            NavigationLink(value: minimum.id) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(minimum.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                        Text(minimum.detail.prefix(1).uppercased() + minimum.detail.dropFirst() + ". Always counts.")
                            .font(.footnote).foregroundStyle(Color.mute)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.mute)
                }
                .card()
            }
            .buttonStyle(.plain)
        }

        if let track = tracks.first {
            SectionTitle(text: "Shoulder prehab")
            PrehabCard(track: track, stages: store.prehabStages(of: track), store: store)
        }

        Text("Claude usually writes and adjusts the plan, and its changes show up here. You can also edit it yourself or start again from a template, from the button at the top.")
            .font(.footnote).foregroundStyle(Color.mute)
            .padding(.top, 20)
    }

    /// Everything you can do to one day of the split, without opening the plan editor.
    @ViewBuilder private func dayMenu(_ offset: Int, day: Date, current: PlannedSession?, week: PlanWeek) -> some View {
        let name = day.formatted(.dateTime.weekday(.wide))
        Button("Choose a session for \(name)", systemImage: "list.bullet") {
            choosingDay = ChoosingDay(day: offset, week: week, current: current)
        }
        if let current {
            Button("Edit \(current.name)", systemImage: "square.and.pencil") { path.append(EditSession(id: current.id)) }
        }
        Button("New session on \(name)", systemImage: "plus") {
            let session = store.addSession(toWeek: week.id, day: offset)
            rebuildReminders()
            path.append(EditSession(id: session.id))
        }
        if current != nil {
            Button("Make \(name) a rest day", systemImage: "moon", role: .destructive) {
                store.clear(day: offset, inWeek: week.id)
                rebuildReminders()
            }
        }
    }

    private func rebuildReminders() {
        let store = store
        Task { await Reminders.rebuild(store: store) }
    }

    private func time(for session: PlannedSession, on day: Date) -> Date? {
        scheduled.first { $0.plannedSessionId == session.id && $0.date == day }?.startAt
    }
}

private struct DayRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let day: Date
    let session: PlannedSession?
    let time: Date?
    /// A rest day that opens the day menu when tapped.
    var canAdd = false

    var body: some View {
        HStack(spacing: 10) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.formatted(.dateTime.weekday(.wide))).font(.subheadline.weight(.bold))
                    content
                }
            } else {
                Text(day.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.body.weight(.bold))
                    .fixedSize()
                    .frame(minWidth: 44, alignment: .leading)
                content
            }
            if session != nil {
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.mute)
            }
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, typeSize.isAccessibilitySize ? 10 : 0)
        .frame(minHeight: 48)
        .background(session == nil ? Color.clear : Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
        .overlay {
            if session == nil {
                RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
                    .strokeBorder(Color.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        // The whole row answers taps, not just its text: rest days have a clear background.
        .contentShape(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var content: some View {
        HStack(spacing: 10) {
            if let session {
                (Text(session.name).fontWeight(.semibold) + Text(session.detail.isEmpty ? "" : " \(session.detail)").foregroundColor(.mute).font(.footnote))
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                Spacer(minLength: 6)
                if let time {
                    Text(time.formatted(date: .omitted, time: .shortened))
                        .font(.footnote.monospacedDigit()).foregroundStyle(Color.mute)
                }
            } else {
                Text("Rest").foregroundStyle(Color.mute)
                Spacer()
                if canAdd {
                    Label("Add", systemImage: "plus")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.accent)
                }
            }
        }
    }
}

private struct PrehabCard: View {
    let track: PrehabTrack
    let stages: [PrehabStage]
    let store: Store

    var body: some View {
        let current = stages.first { $0.index == track.currentStageIndex }
        VStack(alignment: .leading, spacing: 0) {
            Text("Stage \(track.currentStageIndex + 1) of \(stages.count)\(current.map { ": \($0.name)" } ?? "")")
                .font(.body.weight(.semibold)).foregroundStyle(Color.ink)
            Text("Moves up a stage after two clean sessions in a row. Pain of 3 or more steps it back.")
                .font(.footnote).foregroundStyle(Color.mute)
                .padding(.top, 2).padding(.bottom, 8)
            if let current {
                ForEach(Array(current.items.enumerated()), id: \.offset) { i, item in
                    if i > 0 { Divider().overlay(Color.line) }
                    if let exercise = store.exercise(item.exerciseId) {
                        HStack {
                            Text(exercise.name).foregroundStyle(Color.ink)
                            Spacer()
                            Text("\(item.sets) × \(exercise.measure == .seconds ? Format.duration(seconds: item.amount) : "\(item.amount)")")
                                .font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute)
                        }
                        .padding(.vertical, 9)
                    }
                }
            }
        }
        .card()
    }
}

struct PlannedSessionDetail: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutLog.startedAt, order: .reverse) private var logs: [WorkoutLog]
    let session: PlannedSession

    @State private var live: LiveSessionModel?
    @State private var timing: ScheduledSession?

    var body: some View {
        let store = Store(context: context)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle(text: session.name)
                Text(capitalized([session.detail, Format.minutes(session.estimatedMinutes), session.place.lowercased(), intensity]
                    .filter { !$0.isEmpty }.joined(separator: ", ")) + ".")
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .padding(.top, 6)
                if let entry = thisWeek(store), entry.status == .planned {
                    Button { timing = entry } label: {
                        HStack {
                            Text("This week, \(entry.date.formatted(.dateTime.weekday(.wide)))")
                                .foregroundStyle(Color.ink)
                            Spacer()
                            Text(entry.startAt.map { $0.formatted(date: .omitted, time: .shortened) } ?? "Add a time")
                                .foregroundStyle(Color.accent)
                        }
                        .font(.subheadline)
                        .card(padding: 14)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 16)
                }

                SectionTitle(text: "What you'll do")
                StepList(steps: store.substituteRisky(store.steps(for: session), now: .now))

                if logs.contains(where: { $0.isOpen }) {
                    Text("Finish the workout in progress before starting another.")
                        .font(.footnote).foregroundStyle(Color.mute)
                        .padding(.top, 20)
                } else {
                    Button("Start this session now") { start(store) }
                        .buttonStyle(.primary)
                        .padding(.top, 20)
                    Text(footnote(store))
                        .font(.footnote).foregroundStyle(Color.mute)
                        .padding(.top, 8)
                }
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.vertical, 12)
        }
        .screenBackground()
        .inlineTitle()
        .fullScreenCover(item: $live) { model in
            LiveSessionView(model: model) { live = nil }
        }
        .sheet(item: $timing) { TimeSheet(scheduled: $0) }
    }

    private func thisWeek(_ store: Store) -> ScheduledSession? {
        store.ensureWeekScheduled(containing: .now).first { $0.plannedSessionId == session.id && $0.status == .planned }
    }

    /// Doing a session on another day than planned counts as that week's entry for it.
    private func start(_ store: Store) {
        let now = Date.now
        let week = store.ensureWeekScheduled(containing: now)
        let scheduled: ScheduledSession? = session.kind == .minimum
            ? week.first { store.calendar.isDateInToday($0.date) && !$0.status.counts }
            : week.first { $0.plannedSessionId == session.id && !$0.status.counts }
        let log = store.startWorkout(planned: session, scheduled: scheduled, isMinimum: session.kind == .minimum, now: now)
        live = LiveSessionModel(store: store, log: log, planned: session, steps: store.steps(forLog: log))
    }

    private func footnote(_ store: Store) -> String {
        if session.kind == .minimum { return "Counts for today whether or not a session is planned." }
        let start = WeekMath.weekStart(for: .now, calendar: store.calendar)
        let end = store.calendar.date(byAdding: .day, value: 7, to: start) ?? .now
        let doneThisWeek = store.scheduled(from: start, to: end).contains { $0.plannedSessionId == session.id && $0.status.counts }
        return doneThisWeek
            ? "Already done this week. Doing it again logs an extra session."
            : "Shifts moved? Doing it today counts as this week's \(session.name.lowercased())."
    }

    private func capitalized(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }

    private var intensity: String {
        switch session.intensity {
        case .hard: "hard day"
        case .moderate: "moderate day"
        case .easy: "easy day"
        }
    }
}

struct EditPlan: Hashable {}

struct MovesRoute: Hashable {}
