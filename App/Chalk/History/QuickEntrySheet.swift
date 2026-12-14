import SwiftUI
import SwiftData
import ChalkKit

/// Log a workout after the fact. Creates the workout, then opens it for sets, climbs and swims.
struct QuickEntrySheet: View {
    @Environment(\.modelContext) private var context
    let onDone: (WorkoutLog?) -> Void

    private enum Choice: Hashable {
        case planned(UUID)
        case other(SessionKind)
    }

    @State private var choice: Choice = .other(.lift)
    @State private var started = Date.now.addingTimeInterval(-3600)
    @State private var minutes = 60
    @State private var ready = false

    private var store: Store { Store(context: context) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Workout", selection: $choice) {
                        ForEach(planned, id: \.id) { session in
                            Text(session.name).tag(Choice.planned(session.id))
                        }
                        Text("Other lifting").tag(Choice.other(.lift))
                        Text("Other climbing").tag(Choice.other(.climb))
                        Text("A swim").tag(Choice.other(.swim))
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .tint(Color.accentText)
                } header: {
                    FormHeader(text: "What did you do?")
                }
                .listRowBackground(Color.surface)
                Section {
                    DatePicker("Started", selection: $started, in: ...Date.now)
                    BigStepper(value: "\(minutes)", caption: "Minutes",
                               decrement: { minutes = max(5, minutes - 5) },
                               increment: { minutes = min(300, minutes + 5) },
                               decrementLabel: "5 minutes shorter", incrementLabel: "5 minutes longer")
                        .padding(.vertical, 6)
                } header: {
                    FormHeader(text: "When")
                }
                .listRowBackground(Color.surface)
                Section {
                    Button("Create and add details") { create() }
                        .buttonStyle(.primary)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            .formSurface()
            .screenBackground()
            .navigationTitle("Add a workout")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { onDone(nil) } }
            }
            .onAppear(perform: setUp)
        }
    }

    private var planned: [PlannedSession] {
        var list = store.templateWeek(for: started).map { store.sessions(inWeek: $0.id) } ?? []
        list.sort { ($0.dayOffset ?? 9) < ($1.dayOffset ?? 9) }
        if let minimum = store.minimumSession() { list.append(minimum) }
        return list
    }

    /// Defaults to whatever was scheduled today and not yet done.
    private func setUp() {
        guard !ready else { return }
        ready = true
        let today = store.ensureWeekScheduled(containing: .now).filter { store.calendar.isDateInToday($0.date) && !$0.status.counts }
        if let first = today.first { choice = .planned(first.plannedSessionId) }
        if case .planned(let id) = choice, let session = store.plannedSession(id) { minutes = session.estimatedMinutes }
    }

    private func create() {
        let log: WorkoutLog
        switch choice {
        case .planned(let id):
            guard let session = store.plannedSession(id) else { return }
            let isMinimum = session.kind == .minimum
            let day = store.calendar.startOfDay(for: started)
            let match = store.ensureWeekScheduled(containing: started).first {
                $0.date == day && !$0.status.counts && (isMinimum || $0.plannedSessionId == id)
            }
            log = WorkoutLog(scheduledSessionId: match?.id, plannedSessionId: id, name: session.name, kind: session.kind,
                             startedAt: started, isMinimum: isMinimum, entryMode: .quick)
            match?.status = isMinimum ? .minimum : .done
        case .other(let kind):
            let name = switch kind {
            case .climb: "Climbing"
            case .swim: "Swim"
            default: "Lifting"
            }
            log = WorkoutLog(name: name, kind: kind, startedAt: started, entryMode: .quick)
        }
        log.endedAt = started.addingTimeInterval(TimeInterval(minutes * 60))
        context.insert(log)
        store.save()
        onDone(log)
    }
}
