import SwiftUI
import SwiftData
import ChalkKit

/// The plan as written: the weekly split, the minimum workout and the prehab track.
/// Claude writes and edits the plan through MCP; the toolbar opens the in-app builder.
struct PlanView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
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
                        VStack(alignment: .leading, spacing: 0) {
                            Text("No active plan. Start one from a template, or ask Claude to write one.")
                                .font(.sessionTitle)
                                .tracking(-0.4)
                                .foregroundStyle(Color.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Button("Start from a template") { choosingTemplate = true }
                                .buttonStyle(.primary)
                                .padding(.top, 22)
                        }
                        .stone(glow: Glow.rest)
                        .entrance(0)
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 8)
                .padding(.bottom, 32)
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
                if let session = store.plannedSession(target.id) { SessionBuilderView(session: session) }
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
            // Screenshot runs: `-ChalkQAEditSession "Upper pull"` opens that session in the builder.
            .task {
                guard let name = UserDefaults.standard.string(forKey: "ChalkQAEditSession"), path.isEmpty,
                      let week = store.editableWeek(),
                      let session = store.sessions(inWeek: week.id).first(where: { $0.name == name }) else { return }
                path.append(EditSession(id: session.id))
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
        let calendar = store.calendar
        let weekStart = WeekMath.weekStart(for: now, calendar: calendar)
        let week = store.templateWeek(for: now)
        let weekSessions = week.map { store.sessions(inWeek: $0.id) } ?? []

        PlanHero(plan: plan, weekStart: weekStart, block: store.blockState(on: now),
                 sessions: weekSessions.filter { $0.dayOffset != nil })
            .entrance(0)

        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Weekly split")
            VStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { offset in
                    let day = calendar.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
                    let isToday = calendar.isDate(day, inSameDayAs: now)
                    if offset > 0 { Rectangle().fill(Color.line).frame(height: 1).padding(.leading, typeSize.isAccessibilitySize ? 58 : 116) }
                    if let session = weekSessions.first(where: { $0.dayOffset == offset }) {
                        HStack(spacing: 4) {
                            NavigationLink(value: session.id) {
                                DayRow(day: day, isToday: isToday, session: session, time: time(for: session, on: day))
                            }
                            .buttonStyle(.plain)
                            .contextMenu { if let week { dayMenu(offset, day: day, current: session, week: week) } }
                            if let week {
                                Button { choosingDay = ChoosingDay(day: offset, week: week, current: session) } label: {
                                    Image(systemName: "arrow.left.arrow.right")
                                        .font(.footnote.weight(.bold))
                                        .foregroundStyle(Color.ink.opacity(0.7))
                                        .frame(width: 34, height: 34)
                                        .background(Color.tint, in: Circle())
                                        .frame(width: 44, height: 56)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(PressScaleStyle())
                                .accessibilityLabel("Change \(day.formatted(.dateTime.weekday(.wide)))")
                            }
                        }
                    } else if let week {
                        Button { choosingDay = ChoosingDay(day: offset, week: week, current: nil) } label: {
                            DayRow(day: day, isToday: isToday, session: nil, time: nil, canAdd: true)
                        }
                        .contextMenu { dayMenu(offset, day: day, current: nil, week: week) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))), rest. Add a session")
                    } else {
                        DayRow(day: day, isToday: isToday, session: nil, time: nil)
                    }
                }
            }
            .ruled()
            Text("Tap a rest day to add a session or routine. Use the arrows to swap one in, or press and hold a day for quick changes.")
                .font(.footnote).foregroundStyle(Color.mute)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .entrance(1)

        if let minimum = store.minimumSession() {
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(text: "When you're short on time")
                NavigationLink(value: minimum.id) {
                    HStack(spacing: 14) {
                        PlanKindTile(kind: .minimum)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(minimum.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                            Text(minimum.detail.prefix(1).uppercased() + minimum.detail.dropFirst() + ". Always counts.")
                                .font(.footnote).foregroundStyle(Color.mute)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Text(Format.minutes(minimum.estimatedMinutes))
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .foregroundStyle(Color.ink.opacity(0.8))
                            .fixedSize()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.mute.opacity(0.7))
                    }
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                    .ruled()
                }
                .buttonStyle(.plain)
            }
            .entrance(2)
        }

        if let track = tracks.first {
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(text: "Shoulder prehab")
                PrehabCard(track: track, stages: store.prehabStages(of: track), store: store)
            }
            .entrance(3)
        }

        Text("Claude usually writes and adjusts the plan, and its changes show up here. You can also edit it yourself or start again from a template, from the button at the top.")
            .font(.footnote).foregroundStyle(Color.mute)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 24)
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

// MARK: - Hero

/// The plan on stone: the week, the plan's name and goal, what the week holds, and where it
/// sits in the training block with the block's weeks as capsules.
private struct PlanHero: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let plan: Plan
    let weekStart: Date
    let block: BlockState?
    let sessions: [PlannedSession]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "Week of \(weekStart.formatted(.dateTime.day().month(.wide)))")
            Text(plan.name)
                .font(.heroTitle)
                .tracking(-0.8)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            if !plan.goal.isEmpty {
                Text(plan.goal)
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }

            HStack(alignment: .lastTextBaseline, spacing: 22) {
                stat("\(sessions.count)", sessions.count == 1 ? "training day" : "training days")
                stat(Format.minutes(sessions.reduce(0) { $0 + $1.estimatedMinutes }), "planned")
                Spacer(minLength: 0)
            }
            .padding(.top, 18)

            if let block {
                Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1).padding(.top, 18)
                blockPart(block).padding(.top, 14)
            }
        }
        .stone(glow: block?.position.phase == .deload ? Glow.rest : Glow.climb)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.numerals(32, relativeTo: .title2).monospacedDigit())
                .foregroundStyle(Color.ink)
            Text(label).font(.footnote.weight(.medium)).foregroundStyle(Color.mute)
        }
        .accessibilityElement(children: .combine)
    }

    private func blockPart(_ state: BlockState) -> some View {
        let p = state.position
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return VStack(alignment: .leading, spacing: 6) {
            layout {
                Text("Week \(p.week + 1) of \(p.length): \(p.phase.label.lowercased()).")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                PlanWeekCapsules(week: p.week, length: p.length, future: Color.white.opacity(0.16))
            }
            Text(state.forcedBy?.message ?? p.phase.summary)
                .font(.subheadline).foregroundStyle(Color.mute)
                .fixedSize(horizontal: false, vertical: true)
            if let focus = state.focus {
                Text(focus).font(.subheadline).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if p.isLastWeek {
                Text("This block ends Sunday. Claude can plan the next one.")
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Day row

/// One day of the split: the day in display type, a tile in the session's kind colour, the
/// name and its detail, and the minutes on the right. A rest day is quiet, with a dashed tile.
private struct DayRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let day: Date
    var isToday = false
    let session: PlannedSession?
    let time: Date?
    /// A rest day that opens the day menu when tapped.
    var canAdd = false

    private var accessible: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            if !accessible {
                dayLabel.frame(width: 44, alignment: .leading)
            }
            if let session {
                PlanKindTile(kind: session.kind)
            } else {
                PlanRestTile(canAdd: canAdd)
            }
            VStack(alignment: .leading, spacing: 2) {
                if accessible {
                    Text(day.formatted(.dateTime.weekday(.wide)) + (isToday ? ", today" : ""))
                        .font(.displayBold(17, relativeTo: .headline))
                        .foregroundStyle(session == nil ? Color.mute : Color.ink)
                }
                if let session {
                    Text(session.name)
                        .font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                        .lineLimit(accessible ? nil : 2)
                    if let line = detail(session) {
                        Text(line)
                            .font(.footnote.monospacedDigit()).foregroundStyle(Color.mute)
                            .lineLimit(accessible ? nil : 2)
                    }
                    if accessible { minutes(session) }
                } else {
                    Text("Rest").font(.body).foregroundStyle(Color.mute)
                }
            }
            Spacer(minLength: 6)
            if let session, !accessible {
                minutes(session)
            } else if session == nil, canAdd {
                Text("Add")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.accentText)
            }
        }
        .padding(.vertical, 12)
        .frame(minHeight: 56)
        // The whole row answers taps, not just its text.
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var dayLabel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(day.formatted(.dateTime.weekday(.abbreviated)))
                .font(.displayBold(19, relativeTo: .headline))
                .tracking(-0.3)
                .foregroundStyle(session == nil && !isToday ? Color.mute : Color.ink)
            Text(isToday ? "Today" : day.formatted(.dateTime.day()))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(isToday ? Color.accentText : Color.mute)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func minutes(_ session: PlannedSession) -> some View {
        Text(Format.minutes(session.estimatedMinutes))
            .font(.subheadline.weight(.medium).monospacedDigit())
            .foregroundStyle(Color.ink.opacity(0.8))
            .fixedSize()
    }

    private func detail(_ session: PlannedSession) -> String? {
        let parts = [session.detail.isEmpty ? nil : session.detail,
                     time.map { $0.formatted(date: .omitted, time: .shortened) }].compactMap { $0 }
        guard !parts.isEmpty else { return nil }
        let text = parts.joined(separator: " · ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

// MARK: - Prehab

/// The prehab track as a stage card: the stage, its place among the stages as chalk strokes,
/// the rule for moving on, and the stage's moves.
private struct PrehabCard: View {
    let track: PrehabTrack
    let stages: [PrehabStage]
    let store: Store

    var body: some View {
        let current = stages.first { $0.index == track.currentStageIndex }
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "Stage \(track.currentStageIndex + 1) of \(stages.count)")
            if let current {
                Text(current.name)
                    .font(.sessionTitle).tracking(-0.4)
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            StageStrokes(current: track.currentStageIndex, count: stages.count)
                .padding(.top, 12)
            Text("Moves up a stage after two clean sessions in a row. Pain of 3 or more steps it back.")
                .font(.footnote).foregroundStyle(Color.mute)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
            if let current, !current.items.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(current.items.enumerated()), id: \.offset) { i, item in
                        if let exercise = store.exercise(item.exerciseId) {
                            if i > 0 { Rectangle().fill(Color.line).frame(height: 1).padding(.leading, 58) }
                            HStack(spacing: 14) {
                                MoveThumbnail(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups, size: 44)
                                Text(exercise.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                                Spacer(minLength: 8)
                                Text("\(item.sets) × \(exercise.measure == .seconds ? Format.duration(seconds: item.amount) : "\(item.amount)")")
                                    .font(.subheadline.weight(.medium).monospacedDigit())
                                    .foregroundStyle(Color.ink.opacity(0.8))
                                    .fixedSize()
                            }
                            .padding(.vertical, 10)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(.top, 8)
            }
        }
        .card()
    }
}

/// The prehab stages as a row of chalk strokes: done stages in chalk, this one amber, the
/// rest faint.
private struct StageStrokes: View {
    let current: Int
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<max(count, 1), id: \.self) { i in
                ChalkStroke(start: CGPoint(x: 0.02, y: 0.5), end: CGPoint(x: 0.98, y: 0.5), seed: UInt64(i + 3) * 131, bow: 0.06)
                    .stroke(color(i), style: StrokeStyle(lineWidth: i == current ? 6 : 4.5, lineCap: .round))
                    .frame(height: 10)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stage \(current + 1) of \(count)")
    }

    private func color(_ i: Int) -> Color {
        if i < current { return Color.ink.opacity(0.7) }
        if i == current { return Color.accent }
        return Color.mute.opacity(0.25)
    }
}

// MARK: - Session detail

struct PlannedSessionDetail: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(sort: \WorkoutLog.startedAt, order: .reverse) private var logs: [WorkoutLog]
    let session: PlannedSession

    @State private var live: LiveSessionModel?
    @State private var timing: ScheduledSession?
    @State private var starts = 0

    var body: some View {
        let store = Store(context: context)
        let steps = store.substituteRisky(store.steps(for: session), now: .now)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(store, steps: steps)
                    .entrance(0)

                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(text: "What you'll do", trailing: steps.count == 1 ? "1 step" : "\(steps.count) steps")
                    StepList(steps: steps)
                }
                .entrance(1)
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .screenBackground()
        .inlineTitle()
        .sensoryFeedback(.impact(weight: .medium), trigger: starts)
        .fullScreenCover(item: $live) { model in
            LiveSessionView(model: model) { live = nil }
        }
        .sheet(item: $timing) { TimeSheet(scheduled: $0) }
    }

    /// Stone with the kind's glow, the name in hero type and the first main move moving beside it.
    private func header(_ store: Store, steps: [SessionStep]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FlowRow(spacing: 6) {
                KindPill(kind: session.kind, onStone: true)
                PlanPill(text: Format.minutes(session.estimatedMinutes), symbol: "timer")
                PlanPill(text: intensity, symbol: session.intensity == .hard ? "flame" : "gauge.with.dots.needle.33percent")
            }

            titleBlock(figure: figure(steps))

            if let entry = thisWeek(store), entry.status == .planned {
                Button { timing = entry } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "calendar")
                            .foregroundStyle(Color.mute)
                            .accessibilityHidden(true)
                        Text("This week, \(entry.date.formatted(.dateTime.weekday(.wide)))")
                            .foregroundStyle(Color.ink)
                        Spacer(minLength: 8)
                        Text(entry.startAt.map { $0.formatted(date: .omitted, time: .shortened) } ?? "Add a time")
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.accentText)
                    }
                    .font(.subheadline.monospacedDigit())
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(Color.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityHint("Set a time for this session")
                .padding(.top, 18)
            }

            if logs.contains(where: { $0.isOpen }) {
                Text("Finish the workout in progress before starting another.")
                    .font(.footnote).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 18)
            } else {
                Button("Start this session now") { start(store) }
                    .buttonStyle(.primary)
                    .padding(.top, 18)
                Text(footnote(store))
                    .font(.footnote).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
        .stone(glow: session.kind.glow)
    }

    @ViewBuilder private func titleBlock(figure: AnyView?) -> some View {
        let detail = [capitalized(session.detail), session.place].filter { !$0.isEmpty }.joined(separator: " · ")
        let text = VStack(alignment: .leading, spacing: 6) {
            Text(session.name)
                .font(.heroTitle)
                .tracking(-0.8)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !detail.isEmpty {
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

    /// The first main move, moving; a symbol in the kind's glow for climbing, swimming and the rest.
    private func figure(_ steps: [SessionStep]) -> AnyView? {
        let exercises = steps.compactMap { step -> (SessionStep, Exercise)? in
            if case .exercise(_, let exercise) = step.kind { return (step, exercise) }
            return nil
        }
        let pick = exercises.first { $0.0.block.type == .mainLift } ?? exercises.first { $0.0.block.type != .warmup } ?? exercises.first
        if let (_, exercise) = pick {
            return AnyView(MoveFigure(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups)
                .accessibilityLabel("\(exercise.name), shown moving"))
        }
        let glow = session.kind.glow
        return AnyView(
            Image(systemName: session.kind.symbol)
                .font(.system(size: 64, weight: .regular))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(glow.mix(with: .white, by: 0.35))
                .shadow(color: glow.opacity(0.6), radius: 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true))
    }

    private func thisWeek(_ store: Store) -> ScheduledSession? {
        store.ensureWeekScheduled(containing: .now).first { $0.plannedSessionId == session.id && $0.status == .planned }
    }

    /// Doing a session on another day than planned counts as that week's entry for it.
    private func start(_ store: Store) {
        starts += 1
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
        case .hard: "Hard day"
        case .moderate: "Moderate day"
        case .easy: "Easy day"
        }
    }
}

struct EditPlan: Hashable {}

struct MovesRoute: Hashable {}
