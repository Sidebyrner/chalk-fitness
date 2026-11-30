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
    @State private var choosingTemplate = false

    private var store: Store { Store(context: context) }

    var body: some View {
        HStack(spacing: 0) {
            NavigationStack(path: $leftPath) {
                PlanEditorView(path: $leftPath, open: { id in
                    selected = id
                    rightPath = NavigationPath()
                }, selected: selected)
            }
            .frame(minWidth: 340, idealWidth: 380, maxWidth: 440)

            Divider()

            NavigationStack(path: $rightPath) {
                Group {
                    if let session = selectedSession {
                        SessionEditorView(session: session)
                            .id(session.id)
                    } else {
                        ContentUnavailableView("Choose a session",
                                               systemImage: "list.bullet.rectangle",
                                               description: Text("Pick a session on the left to edit its blocks and exercises."))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .screenBackground()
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
