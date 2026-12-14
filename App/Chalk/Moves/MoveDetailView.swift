import SwiftUI
import SwiftData
import ChalkKit

/// One move: its figure, how it's done, your history with it, and the ways to use it.
struct MoveDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let exercise: Exercise
    var showsDone = false
    /// Off inside a live workout, where the figure and history are what matter.
    var showsActions = true

    @State private var choosingSession = false
    @State private var notice: String?
    // Loaded once on appear, not in body: fetching while rendering kept the Mac
    // re-rendering the detail in a loop.
    @State private var past: [SessionSets] = []
    @State private var substitutes: [Exercise] = []
    @State private var planSessions: [PlannedSession] = []

    private var store: Store { Store(context: context) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                MoveFigure(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups)
                    .frame(maxWidth: .infinity)
                    .frame(height: 260)
                    .padding(12)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                Text(Self.pauseHint)
                    .font(.caption).foregroundStyle(Color.mute)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)

                ScreenTitle(text: exercise.name).padding(.top, 14)
                Text(exercise.subtitle).font(.subheadline).foregroundStyle(Color.mute).padding(.top, 4)

                if !exercise.cue.isEmpty {
                    Text(exercise.cue).font(.body).foregroundStyle(Color.ink).padding(.top, 12)
                }

                if exercise.shoulderRisk != .none {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            ShoulderChip()
                            Text(exercise.cautionNote.isEmpty ? "Take care with the shoulder on this one." : exercise.cautionNote)
                                .font(.subheadline).foregroundStyle(Color.ink)
                        }
                        if !substitutes.isEmpty {
                            Text("Instead: \(substitutes.map(\.name).formatted(.list(type: .or))).")
                                .font(.subheadline).foregroundStyle(Color.mute)
                        }
                    }
                    .card(padding: 14)
                    .padding(.top, 14)
                }

                SectionTitle(text: "Your history")
                history

                if showsActions {
                    SectionTitle(text: "Use it")
                    VStack(spacing: 10) {
                        Button("Add to a session") {
                        planSessions = loadPlanSessions()
                        choosingSession = true
                    }
                            .buttonStyle(.primary)
                        if let notice {
                            Text(notice).font(.footnote).foregroundStyle(Color.mute)
                        }
                    }
                }
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.vertical, 12)
            #if os(macOS)
            // A readable column on a wide window, as Mac detail views do.
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            #endif
        }
        .screenBackground()
        .navigationTitle(exercise.name)
        .inlineTitle()
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .onAppear {
            past = store.history(of: exercise.id, excluding: nil, limit: 3)
            substitutes = exercise.substitutionIds.compactMap { store.exercise($0) }
        }
        .confirmationDialog("Add \(exercise.name) to which session?", isPresented: $choosingSession, titleVisibility: .visible) {
            ForEach(planSessions) { session in
                Button(session.name) { add(to: session) }
            }
        } message: {
            Text("It lands in the right part of the session with sets and reps filled in.")
        }
    }

    #if os(macOS)
    private static let pauseHint = "Click the figure to pause it."
    #else
    private static let pauseHint = "Tap the figure to pause it."
    #endif

    // MARK: Pieces

    @ViewBuilder private var history: some View {
        if past.isEmpty {
            Text("You haven't logged this one yet.").font(.subheadline).foregroundStyle(Color.mute)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(past.enumerated()), id: \.offset) { i, session in
                    Text("\(i == 0 ? "Last time" : "Before that"): \(exercise.describe(session))")
                        .font(.subheadline).foregroundStyle(i == 0 ? Color.ink : Color.mute)
                }
            }
            .card(padding: 14)
        }
    }

    /// The active plan's sessions, training days first, then the 12 minute version.
    private func loadPlanSessions() -> [PlannedSession] {
        guard let week = store.editableWeek() else { return [] }
        var list = store.trainingSessions(inWeek: week.id)
        if let minimum = store.minimumSession() { list.append(minimum) }
        return list
    }

    private func add(to session: PlannedSession) {
        let added = store.addMoves([exercise], to: session)
        if let planned = added.first {
            notice = "Added to \(session.name): \(PlanText.prescription(planned, exercise))."
        }
    }
}

/// A new move for the library. The pattern picks its figure, shown as you choose.
struct AddMoveView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State var name: String
    let onAdd: (Exercise) -> Void

    @State private var pattern: MovementPattern = .squat
    @State private var patternTouched = false
    @State private var category: ExerciseCategory = .lift
    @State private var equipment = ""
    @State private var muscles = ""
    @State private var timed = false

    init(name: String = "", onAdd: @escaping (Exercise) -> Void = { _ in }) {
        _name = State(initialValue: name)
        self.onAdd = onAdd
    }

    var body: some View {
        Form {
            Section {
                MoveFigure(pattern: pattern, name: name, muscles: muscles.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.surface)
            }
            Section {
                TextField("Name", text: $name)
                    .onChange(of: name) { _, value in
                        if !patternTouched { pattern = MovementPattern.infer(name: value, category: category) }
                    }
                Picker("Movement", selection: Binding(get: { pattern }, set: { pattern = $0; patternTouched = true })) {
                    ForEach(MovementPattern.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker("Kind", selection: $category) {
                    Text("Lift").tag(ExerciseCategory.lift)
                    Text("Climbing strength").tag(ExerciseCategory.climbStrength)
                    Text("Shoulder prehab").tag(ExerciseCategory.prehab)
                    Text("Mobility").tag(ExerciseCategory.mobility)
                }
                Toggle("Timed, in seconds", isOn: $timed)
                TextField("Equipment", text: $equipment, prompt: Text("Dumbbells, cable, none"))
                TextField("Muscles", text: $muscles, prompt: Text("Glutes, hamstrings"))
            } footer: {
                Text("The movement picks the figure. Sets and reps fill in when you add it to a session.")
            }
            .listRowBackground(Color.surface)
        }
        .formSurface()
        .screenBackground()
        .navigationTitle("New move")
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add move") { save() }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear { if !name.isEmpty { pattern = MovementPattern.infer(name: name) } }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let exercise = Exercise(name: trimmed, category: category, equipment: equipment.trimmingCharacters(in: .whitespaces),
                                muscleGroups: muscles.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty },
                                measure: timed ? .seconds : .reps,
                                defaultIncrement: equipment.isEmpty ? 0 : 5)
        exercise.patternRaw = pattern.rawValue
        context.insert(exercise)
        try? context.save()
        onAdd(exercise)
        dismiss()
    }
}
