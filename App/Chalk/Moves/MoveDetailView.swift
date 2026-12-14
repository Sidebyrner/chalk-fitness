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
    /// The bar shows the name once the big title has scrolled away.
    @State private var titleScrolledAway = false
    @State private var addedCount = 0

    private var store: Store { Store(context: context) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                    .entrance(0)

                VStack(alignment: .leading, spacing: 6) {
                    Eyebrow(text: exercise.subtitle)
                        .fixedSize(horizontal: false, vertical: true)
                    ScreenTitle(text: exercise.name)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 26)
                .entrance(1)

                VStack(alignment: .leading, spacing: 0) {
                    if !exercise.cue.isEmpty {
                        Text(exercise.cue)
                            .font(.title3)
                            .foregroundStyle(Color.ink)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 14)
                    }

                    if exercise.shoulderRisk != .none {
                        caution.padding(.top, 20)
                    }

                    SectionTitle(text: "Your history", trailing: past.isEmpty ? nil : historyCount)
                    history

                    if showsActions {
                        VStack(alignment: .leading, spacing: 10) {
                            Button("Add to a session") {
                                planSessions = loadPlanSessions()
                                choosingSession = true
                            }
                            .buttonStyle(.primary)
                            if let notice {
                                Label(notice, systemImage: "checkmark.circle.fill")
                                    .font(.footnote)
                                    .foregroundStyle(Color.ink.opacity(0.8))
                                    .labelStyle(NoticeLabelStyle())
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                        .padding(.top, Metrics.sectionGap)
                        .animation(Motion.gentle, value: notice)
                        .sensoryFeedback(.success, trigger: addedCount)
                    }
                }
                .entrance(2)
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
            #if os(macOS)
            // A readable column on a wide window, as Mac detail views do.
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            #endif
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > Self.heroHeight + 80
        } action: { _, away in
            withAnimation(Motion.snappy) { titleScrolledAway = away }
        }
        .screenBackground()
        #if os(macOS)
        .navigationTitle(exercise.name)
        #else
        .navigationTitle(titleScrolledAway ? exercise.name : "")
        #endif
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

    private static let heroHeight: CGFloat = 300

    /// The figure, big, on stone lit in the colour of what the move is for.
    private var hero: some View {
        VStack(spacing: 10) {
            stoneFigure
            Text(Self.pauseHint)
                .font(.caption)
                .foregroundStyle(Color.mute)
                .frame(maxWidth: .infinity)
        }
    }

    private var stoneFigure: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Circle().fill(exercise.category.glow).frame(width: 7, height: 7)
                Text(exercise.category.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ink)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.ink.opacity(0.1), in: Capsule())
            .accessibilityElement(children: .combine)

            MoveFigure(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups)
                .frame(maxWidth: .infinity)
                .frame(height: Self.heroHeight - 60)
                .padding(.top, 8)
        }
        .stone(glow: exercise.category.glow, padding: 18)
    }

    /// The shoulder caution: the chip, why, and what to do instead.
    private var caution: some View {
        HStack(alignment: .top, spacing: 12) {
            Capsule().fill(Color.warn).frame(width: 3)
            VStack(alignment: .leading, spacing: 6) {
                ShoulderChip()
                Text(exercise.cautionNote.isEmpty ? "Take care with the shoulder on this one." : exercise.cautionNote)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ink)
                if !substitutes.isEmpty {
                    Text("Instead: \(substitutes.map(\.name).formatted(.list(type: .or))).")
                        .font(.subheadline)
                        .foregroundStyle(Color.ink.opacity(0.75))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .background(Color.warnTint.opacity(0.55), in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var historyCount: String {
        past.count == 1 ? "1 time" : "Last \(past.count) times"
    }

    @ViewBuilder private var history: some View {
        if past.isEmpty {
            Text("You haven't logged this one yet.")
                .font(.subheadline).foregroundStyle(Color.mute)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 14)
                .ruled()
        } else {
            VStack(spacing: 0) {
                ForEach(Array(past.enumerated()), id: \.offset) { i, session in
                    if i > 0 { Rectangle().fill(Color.line).frame(height: 1) }
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(i == 0 ? "Last time" : "Before that")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(i == 0 ? Color.ink : Color.ink.opacity(0.8))
                            Text(exercise.describe(session))
                                .font(.footnote).foregroundStyle(Color.mute)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        if let top = topLine(session) {
                            (Text(top.value).font(.numerals(26, relativeTo: .title3))
                             + Text(" " + top.unit).font(.subheadline.weight(.medium)).foregroundStyle(Color.mute))
                                .monospacedDigit()
                                .foregroundStyle(i == 0 ? Color.ink : Color.ink.opacity(0.8))
                                .fixedSize()
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
            .ruled()
        }
    }

    /// The headline number of a past session: the top weight, or the most reps or seconds.
    private func topLine(_ session: SessionSets) -> (value: String, unit: String)? {
        let working = session.working
        guard !working.isEmpty else { return nil }
        let top = working.map(\.weight).max() ?? 0
        if top != 0 {
            return ((exercise.isBodyweight && top > 0 ? "+" : "") + Format.weight(top), "lb")
        }
        let most = working.map(\.reps).max() ?? 0
        return ("\(most)", exercise.measure == .seconds ? "s" : (most == 1 ? "rep" : "reps"))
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
            addedCount += 1
        }
    }
}

/// A notice with its symbol in the good colour, aligned to the first line.
private struct NoticeLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            configuration.icon.foregroundStyle(Color.good)
            configuration.title
        }
    }
}

extension ExerciseCategory {
    /// The light on a stone surface showing a move of this kind.
    var glow: Color {
        switch self {
        case .lift: Glow.lift
        case .climbStrength: Glow.climb
        case .prehab, .mobility: Glow.mobility
        }
    }

    var label: String {
        switch self {
        case .lift: "Lift"
        case .climbStrength: "Climbing strength"
        case .prehab: "Shoulder prehab"
        case .mobility: "Mobility"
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
