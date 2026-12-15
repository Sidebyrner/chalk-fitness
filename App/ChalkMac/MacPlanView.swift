import SwiftUI
import SwiftData

/// Plan editing in two columns (DESIGN.md §8): the plan and its week on the left, the
/// chosen session's editor on the right, with its blocks and exercises pushed there.
/// Both columns are the phone's editor views, so edits behave and sync the same.
struct MacPlanView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PlannedSession.order) private var sessions: [PlannedSession]

    @State private var leftPath = NavigationPath()
    @State private var rightPath = NavigationPath()
    @State private var selected: UUID?
    /// A new session being built: the draft's week. Cleared when another session is chosen.
    @State private var drafting: UUID?
    /// A fresh draft each time "Add a session" is pressed.
    @State private var draftToken = UUID()
    @State private var choosingTemplate = false

    private var store: Store { Store(context: context) }

    var body: some View {
        HStack(spacing: 0) {
            NavigationStack(path: $leftPath) {
                PlanEditorView(path: $leftPath, open: { id in
                    selected = id
                    drafting = nil
                    rightPath = NavigationPath()
                }, openNew: { weekId in
                    selected = nil
                    drafting = weekId
                    draftToken = UUID()
                    rightPath = NavigationPath()
                }, selected: selected)
            }
            .frame(minWidth: 340, idealWidth: 380, maxWidth: 440)

            Rectangle().fill(Color.line).frame(width: 1)

            NavigationStack(path: $rightPath) {
                Group {
                    // A draft that went on the plan and was then deleted leaves the column empty.
                    if let drafting, selected == nil || selectedSession != nil {
                        // Once it is on the plan it is highlighted on the left; this builder stays.
                        DraftSessionBuilder(target: NewSession(weekId: drafting), onPlaced: { selected = $0 })
                            .id(draftToken)
                    } else if let session = selectedSession {
                        SessionBuilderView(session: session)
                            .id(session.id)
                    } else {
                        MacEmptyState(title: "Choose a session", symbol: "list.bullet.rectangle",
                                      message: "Pick a session on the left to edit its blocks and exercises.")
                    }
                }
                .navigationDestination(for: EditBlock.self) { target in
                    if let block = record(PlannedBlock.self, target.id) { BlockEditorView(block: block) }
                }
                .navigationDestination(for: EditExercise.self) { target in
                    if let item = record(PlannedExercise.self, target.id) { PlannedExerciseEditor(planned: item) }
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity)
        }
        .navigationTitle("Plan")
        .toolbar {
            ToolbarItem {
                Button {
                    choosingTemplate = true
                } label: {
                    Label("Start from a Template", systemImage: "square.stack")
                }
                .help("Replace the plan with a five, four or three day template")
            }
        }
        .sheet(isPresented: $choosingTemplate) {
            TemplateFlowView()
                .frame(minWidth: 520, minHeight: 600)
        }
    }

    /// The chosen session while it still exists; deleting it clears the right column.
    private var selectedSession: PlannedSession? {
        _ = sessions.count
        guard let selected, let session = store.plannedSession(selected), session.deletedAt == nil else { return nil }
        return session
    }

    private func record<T: PersistentModel>(_ type: T.Type, _ id: UUID) -> T? where T: Identifiable, T.ID == UUID {
        (try? context.fetch(FetchDescriptor<T>()))?.first { $0.id == id }
    }
}
