import SwiftUI
import SwiftData
import ChalkKit

/// Edits the active plan: its name, the weekly split and the sessions in it.
/// Changes save as they are made and sync like Claude's.
struct PlanEditorView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PlannedSession.order) private var allSessions: [PlannedSession]
    @Query private var plans: [Plan]

    @Binding var path: NavigationPath
    /// On the Mac, sessions open in the column beside the plan instead of being pushed.
    var open: ((UUID) -> Void)? = nil
    /// On the Mac, a new session's draft opens beside the plan; the argument is its week.
    var openNew: ((UUID) -> Void)? = nil
    /// The session open beside the plan, highlighted in the list (Mac).
    var selected: UUID? = nil
    @State private var pendingDelete: PlannedSession?

    private var store: Store { Store(context: context) }

    var body: some View {
        Form {
            if let plan = store.activePlan(), let week = store.editableWeek() {
                planSection(plan)
                blockSection(plan)
                splitSection(week)
                sessionsSection(week)
                if let minimum = store.minimumSession() {
                    Section {
                        sessionLink(minimum.id) {
                            SessionRow(session: minimum, day: nil, isMinimum: true)
                        }
                    } header: {
                        PlanFormHeader("When you're short on time")
                    } footer: {
                        Text("The shoulder block follows the prehab stage you're on.")
                    }
                    .listRowBackground(Color.surface)
                }
            } else {
                Text("There is no active plan to edit. Start one from a template.")
                    .foregroundStyle(Color.mute)
                    .listRowBackground(Color.surface)
            }
        }
        .formSurface()
        .screenBackground()
        .navigationTitle("Edit the plan")
        .inlineTitle()
        // Showing again after a session editor closed: an untouched new session goes.
        .onAppear { if store.pruneUntouchedSessions(olderThan: open == nil ? 0 : 600) > 0 { rebuildReminders() } }
        .confirmationDialog(pendingDelete.map { "Delete \($0.name)?" } ?? "",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete session", role: .destructive) {
                if let session = pendingDelete { store.delete(session); rebuildReminders() }
                pendingDelete = nil
            }
        } message: {
            Text("It comes off the plan and this week's schedule. Workouts you've logged stay in your history.")
        }
    }

    // MARK: Sections

    /// The training block: one phase per week, repeating from a Monday (Phase 8).
    private func blockSection(_ plan: Plan) -> some View {
        let phases = plan.phases
        return Section {
            if let position = store.blockState(on: .now)?.position {
                HStack(spacing: 10) {
                    Text("Week \(position.week + 1) of \(position.length) now")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Color.ink)
                    Spacer(minLength: 8)
                    PlanWeekCapsules(week: position.week, length: position.length)
                }
                .touchHeight()
                .accessibilityElement(children: .combine)
            }
            ForEach(Array(phases.enumerated()), id: \.offset) { i, phase in
                Picker("Week \(i + 1)", selection: Binding(get: { phase }, set: { setPhase(plan, at: i, to: $0) })) {
                    ForEach(Phase.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .touchHeight()
            }
            HStack {
                Button("Add a week") { setPhases(plan, phases + [.build]) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentText)
                    .disabled(phases.count >= 12)
                Spacer()
                Button("Remove the last", role: .destructive) { setPhases(plan, Array(phases.dropLast())) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.bad)
                    .disabled(phases.count <= 1)
            }
            .buttonStyle(.borderless)
            .touchHeight()
            DatePicker("Counts from", selection: Binding(
                get: { plan.blockStart ?? plan.startDate },
                set: { date in
                    plan.blockStart = WeekMath.weekStart(for: date, calendar: store.calendar)
                    store.touch(plan)
                }), displayedComponents: .date)
            TextField("Focus", text: Binding(get: { plan.focusNote ?? "" }, set: { plan.focusNote = $0; store.touch(plan) }),
                      prompt: Text("Preseason: legs and mobility"), axis: .vertical)
                .lineLimit(1...4)
        } header: {
            PlanFormHeader("Training block")
        } footer: {
            Text("Building: as written, the weight climbs when you earn it. Intensifying: main lifts a half RPE harder. Deload: half the sets, same weight. Maintaining: one fewer leg accessory set, for riding season. Sessions are never rewritten; Today says what each week changes.")
        }
        .listRowBackground(Color.surface)
    }

    private func setPhase(_ plan: Plan, at index: Int, to phase: Phase) {
        var phases = plan.phases
        guard phases.indices.contains(index) else { return }
        phases[index] = phase
        setPhases(plan, phases)
    }

    private func setPhases(_ plan: Plan, _ phases: [Phase]) {
        plan.phasesRaw = phases.map(\.rawValue)
        store.touch(plan)
    }

    private func planSection(_ plan: Plan) -> some View {
        Section {
            TextField("Name", text: store.binding(plan, \.name))
            TextField("Goal", text: store.binding(plan, \.goal), axis: .vertical)
        } header: {
            PlanFormHeader("Plan")
        }
        .listRowBackground(Color.surface)
    }

    private func splitSection(_ week: PlanWeek) -> some View {
        let sessions = training(week)
        return Section {
            ForEach(0..<7, id: \.self) { day in
                Picker(PlanText.weekday(day), selection: daySelection(day, week: week, sessions: sessions)) {
                    Text("Rest").tag(UUID?.none)
                    ForEach(sessions) { session in
                        Text(session.name).tag(UUID?.some(session.id))
                    }
                }
                .touchHeight()
            }
        } header: {
            PlanFormHeader("Weekly split")
        } footer: {
            Text("Choosing a session for a day swaps it with the one that was there. This week's schedule follows; sessions you've done stay as they are.")
        }
        .listRowBackground(Color.surface)
    }

    private func sessionsSection(_ week: PlanWeek) -> some View {
        Section {
            ForEach(training(week)) { session in
                sessionLink(session.id) {
                    SessionRow(session: session, day: session.dayOffset, isMinimum: false)
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { pendingDelete = session }
                }
            }
            Button {
                if let openNew { openNew(week.id) } else { path.append(NewSession(weekId: week.id)) }
            } label: {
                PlanAddLabel(text: "Add a session")
            }
            .buttonStyle(.plain)
            .touchHeight()
        } header: {
            PlanFormHeader("Sessions")
        } footer: {
            Text("A new session sits off the week until you give it a day.")
        }
        .listRowBackground(Color.surface)
    }

    // MARK: Helpers

    @ViewBuilder private func sessionLink<Label: View>(_ id: UUID, @ViewBuilder label: () -> Label) -> some View {
        if let open {
            Button { open(id) } label: {
                label()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .background(id == selected ? Color.tint : Color.clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(.horizontal, -8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(id == selected ? .isSelected : [])
        } else {
            NavigationLink(value: EditSession(id: id), label: label)
        }
    }

    private func training(_ week: PlanWeek) -> [PlannedSession] {
        _ = allSessions.count // re-render when sessions change
        return store.trainingSessions(inWeek: week.id)
    }

    private func daySelection(_ day: Int, week: PlanWeek, sessions: [PlannedSession]) -> Binding<UUID?> {
        Binding(
            get: { sessions.first { $0.dayOffset == day }?.id },
            set: { id in
                if let id, let session = sessions.first(where: { $0.id == id }) {
                    store.assign(session, to: day)
                } else if id == nil {
                    store.clear(day: day, inWeek: week.id)
                }
                rebuildReminders()
            })
    }

    /// Reminders belong to the phone; the Mac only edits.
    private func rebuildReminders() {
        #if os(iOS)
        let store = store
        Task { await Reminders.rebuild(store: store) }
        #endif
    }
}

/// Navigation value for the session editor, kept apart from the plan screen's own
/// `UUID` route to the session detail.
struct EditSession: Hashable {
    let id: UUID
}

private struct SessionRow: View {
    let session: PlannedSession
    let day: Int?
    let isMinimum: Bool

    var body: some View {
        HStack(spacing: 12) {
            PlanKindTile(kind: session.kind, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.name.isEmpty ? "Session" : session.name)
                    .font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                Text(subtitle).font(.footnote).foregroundStyle(Color.mute)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let when = isMinimum ? "Any day" : (day.map { PlanText.weekday($0) } ?? "Not on a day")
        return "\(when). \(PlanText.sessionLine(session))."
    }
}
