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
    @State private var pendingDelete: PlannedSession?

    private var store: Store { Store(context: context) }

    var body: some View {
        Form {
            if let plan = store.activePlan(), let week = store.editableWeek() {
                planSection(plan)
                splitSection(week)
                sessionsSection(week)
                if let minimum = store.minimumSession() {
                    Section {
                        NavigationLink(value: EditSession(id: minimum.id)) {
                            SessionRow(session: minimum, day: nil, isMinimum: true)
                        }
                    } header: {
                        Text("When you're short on time")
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
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Edit the plan")
        .navigationBarTitleDisplayMode(.inline)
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

    private func planSection(_ plan: Plan) -> some View {
        Section("Plan") {
            TextField("Name", text: store.binding(plan, \.name))
            TextField("Goal", text: store.binding(plan, \.goal), axis: .vertical)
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
                .frame(minHeight: 44)
            }
        } header: {
            Text("Weekly split")
        } footer: {
            Text("Choosing a session for a day swaps it with the one that was there. This week's schedule follows; sessions you've done stay as they are.")
        }
        .listRowBackground(Color.surface)
    }

    private func sessionsSection(_ week: PlanWeek) -> some View {
        Section {
            ForEach(training(week)) { session in
                NavigationLink(value: EditSession(id: session.id)) {
                    SessionRow(session: session, day: session.dayOffset, isMinimum: false)
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { pendingDelete = session }
                }
            }
            Button("Add a session") {
                let session = store.addSession(toWeek: week.id, day: nil)
                path.append(EditSession(id: session.id))
            }
            .frame(minHeight: 44)
        } header: {
            Text("Sessions")
        } footer: {
            Text("A new session sits off the week until you give it a day.")
        }
        .listRowBackground(Color.surface)
    }

    // MARK: Helpers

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

    private func rebuildReminders() {
        let store = store
        Task { await Reminders.rebuild(store: store) }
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
        VStack(alignment: .leading, spacing: 2) {
            Text(session.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
            Text(subtitle).font(.footnote).foregroundStyle(Color.mute)
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String {
        let when = isMinimum ? "Any day" : (day.map { PlanText.weekday($0) } ?? "Not on a day")
        return "\(when). \(PlanText.sessionLine(session))."
    }
}
