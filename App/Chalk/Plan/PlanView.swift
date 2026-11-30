import SwiftUI
import SwiftData
import ChalkKit

/// The plan as written: the weekly split, the minimum workout and the prehab track.
/// Read-only in Phase 1; Claude edits through MCP from Phase 3, the builder arrives in Phase 5.
struct PlanView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PlannedSession.order) private var sessions: [PlannedSession]
    @Query(sort: \ScheduledSession.date) private var scheduled: [ScheduledSession]
    @Query private var tracks: [PrehabTrack]

    private var store: Store { Store(context: context) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let plan = store.activePlan() {
                        content(plan)
                    } else {
                        Text("No active plan.").foregroundStyle(Color.mute)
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
        }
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
                    NavigationLink(value: session.id) {
                        DayRow(day: day, session: session, time: time(for: session, on: day))
                    }
                    .buttonStyle(.plain)
                } else {
                    DayRow(day: day, session: nil, time: nil)
                }
            }
        }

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

        Text("This is the starting block. Once the home server is connected, Claude writes and adjusts the plan, and changes show up here.")
            .font(.footnote).foregroundStyle(Color.mute)
            .padding(.top, 20)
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
        .navigationBarTitleDisplayMode(.inline)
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
