import SwiftUI
import SwiftData
import ChalkKit

/// "Start something else": a workout that isn't today's. Pick the moves, start empty and
/// add as you go, or do any session from the plan, saved ones included.
struct StartOtherSheet: View {
    enum Choice {
        case moves([Exercise])
        case empty
        case session(PlannedSession)
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let onChoose: (Choice) -> Void

    @State private var picking = false

    private var store: Store { Store(context: context) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { picking = true } label: {
                        row("Pick the moves", "Sets and reps fill in from last time.", icon: "figure.strengthtraining.traditional")
                    }
                    Button { onChoose(.empty) } label: {
                        row("Start empty", "Add moves as you go.", icon: "plus.circle")
                    }
                }
                .listRowBackground(Color.surface)

                let sessions = store.startableSessions()
                if !sessions.isEmpty {
                    Section {
                        ForEach(sessions) { session in
                            Button { onChoose(.session(session)) } label: {
                                row(session.name, when(session), icon: nil)
                            }
                        }
                    } header: {
                        Text("From your plan")
                    } footer: {
                        Text("Sessions you save from a workout sit here until you give them a day.")
                    }
                    .listRowBackground(Color.surface)
                }
            }
            .formSurface()
            .screenBackground()
            .navigationTitle("Start something else")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .navigationDestination(isPresented: $picking) {
                MovesView(mode: .pick(multiple: true, title: "Pick the moves", action: "Start") { picked in
                    onChoose(.moves(picked))
                }, showsCancel: false)
            }
        }
    }

    private func when(_ session: PlannedSession) -> String {
        let day = session.dayOffset.map { PlanText.weekday($0) } ?? "Not on a day"
        return "\(day), \(Format.minutes(session.estimatedMinutes))"
    }

    private func row(_ title: String, _ detail: String, icon: String?) -> some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon).font(.title3).foregroundStyle(Color.accent).frame(width: 28)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                Text(detail).font(.footnote).foregroundStyle(Color.mute)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
