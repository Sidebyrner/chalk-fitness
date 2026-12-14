import SwiftUI
import SwiftData
import ChalkKit

/// One block of a session. Climbing blocks carry a grade and minutes, hangboard blocks
/// the hang protocol, and the rest an ordered list of exercises.
struct BlockEditorView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PlannedExercise.order) private var allPlanned: [PlannedExercise]
    let block: PlannedBlock

    @State private var picking = false

    private var store: Store { Store(context: context) }
    private var planned: [PlannedExercise] {
        allPlanned.filter { $0.blockId == block.id && $0.deletedAt == nil }
    }

    var body: some View {
        Form {
            Section(header: PlanFormHeader("Notes")) {
                TextField("What to do and how it should feel", text: store.binding(block, \.notes), axis: .vertical)
            }
            .listRowBackground(Color.surface)

            if block.type == .hangboard {
                hangboardSection
            } else if block.type == .circuit {
                circuitSection
            } else if block.type == .swim {
                swimSection
            } else if block.type.isClimbing {
                climbingSection
            } else {
                exercisesSection
            }
        }
        .formSurface()
        .screenBackground()
        .navigationTitle(block.type.label)
        .inlineTitle()
        .toolbar {
            #if os(iOS)
            if !block.type.isClimbing && block.type != .hangboard { EditButton() }
            #endif
        }
        .sheet(isPresented: $picking) {
            NavigationStack {
                MovesView(mode: .pick(multiple: true, title: "Add moves", action: "Add") { picked in
                    for exercise in picked { store.add(exercise, to: block) }
                })
            }
        }
    }

    // MARK: Exercises

    private var exercisesSection: some View {
        Section {
            ForEach(planned) { item in
                let exercise = store.exercise(item.exerciseId)
                NavigationLink(value: EditExercise(id: item.id)) {
                    HStack(spacing: 14) {
                        if let exercise {
                            MoveThumbnail(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups, size: 44)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(exercise?.name ?? "Unknown exercise")
                                    .font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                                if let exercise, exercise.shoulderRisk != .none { ShoulderChip() }
                            }
                            Text(PlanText.prescription(item, exercise))
                                .font(.subheadline.weight(.medium).monospacedDigit())
                                .foregroundStyle(Color.ink.opacity(0.8))
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            }
            .onMove { from, to in
                var ordered = planned
                ordered.move(fromOffsets: from, toOffset: to)
                store.reorder(ordered)
            }
            .onDelete { offsets in
                for i in offsets { store.delete(planned[i]) }
            }
            Button { picking = true } label: {
                PlanAddLabel(text: "Add moves")
            }
            .buttonStyle(.plain)
            .touchHeight()
        } header: {
            PlanFormHeader("Exercises")
        } footer: {
            Text("Tap Edit to reorder. Swipe an exercise to remove it.")
        }
        .listRowBackground(Color.surface)
    }

    // MARK: Climbing

    private var gradeSystem: GradeSystem { block.type == .routes ? .yds : .vScale }

    private var climbingSection: some View {
        Section(header: PlanFormHeader("Target")) {
            Picker("Grade", selection: store.binding(block, \.targetGrade)) {
                Text("None").tag(String?.none)
                ForEach(Grades.labels(gradeSystem), id: \.self) { label in
                    Text(label).tag(String?.some(label))
                }
            }
            .touchHeight()
            intStepper("Minutes", \.targetMinutes, default: 30, range: 5...180, step: 5) {
                Format.minutes($0)
            }
        }
        .listRowBackground(Color.surface)
    }

    // MARK: Swim

    /// One swim set. Changes write the whole set back, so the fields stay in step.
    private func swimBinding<T>(_ keyPath: WritableKeyPath<SwimSet, T>) -> Binding<T> {
        Binding(
            get: { (block.swimSet ?? SwimSet(role: .main, distanceM: 200))[keyPath: keyPath] },
            set: { value in
                var set = block.swimSet ?? SwimSet(role: .main, distanceM: 200)
                set[keyPath: keyPath] = value
                block.swimSet = set
                store.touch(block)
            })
    }

    private var swimSection: some View {
        let set = block.swimSet ?? SwimSet(role: .main, distanceM: 200)
        return Section {
            Picker("Part", selection: swimBinding(\.role)) {
                ForEach(SwimRole.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .touchHeight()
            Picker("Stroke", selection: swimBinding(\.stroke)) {
                ForEach(SwimStroke.allCases, id: \.self) { Text($0.label.prefix(1).uppercased() + $0.label.dropFirst()).tag($0) }
            }
            .touchHeight()
            Stepper(value: swimBinding(\.reps), in: 1...40) {
                LabeledContent("Repeats", value: "\(set.reps)")
            }
            Stepper(value: swimBinding(\.distanceM), in: 25...3000, step: 25) {
                LabeledContent("Metres each", value: "\(set.distanceM) m")
            }
            Stepper(value: swimBinding(\.restSeconds), in: 0...300, step: 5) {
                LabeledContent("Rest after each", value: set.restSeconds == 0 ? "None" : "\(set.restSeconds) s")
            }
            Picker("Effort", selection: swimBinding(\.effort)) {
                ForEach(SwimEffort.allCases, id: \.self) { Text($0.label.prefix(1).uppercased() + $0.label.dropFirst()).tag($0) }
            }
            .touchHeight()
            Picker("Drill", selection: swimBinding(\.drill)) {
                Text("None").tag(String?.none)
                ForEach(SwimDrill.all) { Text($0.name).tag(String?.some($0.id)) }
            }
            .touchHeight()
            ForEach(SwimGear.allCases, id: \.self) { gear in
                Toggle(gear.label.prefix(1).uppercased() + gear.label.dropFirst(), isOn: Binding(
                    get: { set.gear.contains(gear) },
                    set: { on in
                        var gearList = set.gear.filter { $0 != gear }
                        if on { gearList.append(gear) }
                        swimBinding(\.gear).wrappedValue = gearList
                    }))
            }
        } header: {
            PlanFormHeader("Swim set")
        } footer: {
            Text("\(set.summary.prefix(1).uppercased() + set.summary.dropFirst()), \(SwimText.metres(set.metres)) in all. Swim blocks in a row make one pool checklist, after the lifting.")
        }
        .listRowBackground(Color.surface)
    }

    // MARK: Circuit

    private var circuitSection: some View {
        Section {
            Picker("Style", selection: Binding(get: { block.circuitStyle }, set: { block.circuitRaw = $0.rawValue; store.touch(block) })) {
                ForEach(CircuitStyle.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .touchHeight()
            Picker("Grade", selection: store.binding(block, \.targetGrade)) {
                Text("None").tag(String?.none)
                ForEach(Grades.labels(.vScale), id: \.self) { Text($0).tag(String?.some($0)) }
            }
            .touchHeight()
            intStepper("Rounds", \.sets, default: 4, range: 1...12, step: 1) { "\($0)" }
            intStepper(block.circuitStyle == .timed ? "Intervals a round" : "Problems a round", \.reps, default: 4, range: 1...30, step: 1) { "\($0)" }
            if block.circuitStyle != .rounds {
                intStepper(block.circuitStyle == .everyInterval ? "Every" : "Climbing time", \.hangSeconds, default: 60, range: 15...3600, step: 15) {
                    Format.duration(seconds: $0)
                }
            }
            if block.circuitStyle == .timed {
                intStepper("Rest between intervals", \.restSeconds, default: 60, range: 0...900, step: 15) { Format.duration(seconds: $0) }
            }
            intStepper("Rest between rounds", \.setRestSeconds, default: 240, range: 0...1200, step: 30) { Format.duration(seconds: $0) }
        } header: {
            PlanFormHeader("Circuit")
        } footer: {
            Text(block.circuitLine + ". Rounds: climb the problems back to back, then rest. On the minute: start a problem at the top of each interval. Timed: climb and rest on the clock.")
        }
        .listRowBackground(Color.surface)
    }

    // MARK: Hangboard

    private var hangboardSection: some View {
        Section(header: PlanFormHeader("Protocol")) {
            intStepper("Edge", \.edgeMm, default: 20, range: 6...45, step: 1) { "\($0) mm" }
            Picker("Grip", selection: Binding(
                get: { block.grip },
                set: { grip in
                    block.gripRaw = grip.rawValue
                    store.touch(block)
                })) {
                ForEach(Grip.allCases, id: \.self) { grip in
                    Text(grip.label.prefix(1).uppercased() + grip.label.dropFirst()).tag(grip)
                }
            }
            .touchHeight()
            Stepper(value: Binding(
                get: { block.loadLb ?? 0 },
                set: { block.loadLb = $0; store.touch(block) }), in: -60...120, step: 2.5) {
                LabeledContent("Load", value: Format.load(block.loadLb ?? 0, bodyweight: true))
            }
            intStepper("Hang", \.hangSeconds, default: 7, range: 3...30, step: 1) { "\($0) sec" }
            intStepper("Rest between hangs", \.restSeconds, default: 3, range: 0...60, step: 1) { "\($0) sec" }
            intStepper("Hangs per set", \.reps, default: 6, range: 1...12, step: 1) { "\($0)" }
            intStepper("Sets", \.sets, default: 4, range: 1...10, step: 1) { "\($0)" }
            intStepper("Rest between sets", \.setRestSeconds, default: 180, range: 30...600, step: 15) {
                Format.duration(seconds: $0)
            }
        }
        .listRowBackground(Color.surface)
    }

    private func intStepper(_ title: String, _ keyPath: ReferenceWritableKeyPath<PlannedBlock, Int?>, default value: Int,
                            range: ClosedRange<Int>, step: Int, format: @escaping (Int) -> String) -> some View {
        Stepper(value: Binding(
            get: { block[keyPath: keyPath] ?? value },
            set: { block[keyPath: keyPath] = $0; store.touch(block) }), in: range, step: step) {
            LabeledContent(title, value: format(block[keyPath: keyPath] ?? value))
        }
    }
}

struct EditExercise: Hashable {
    let id: UUID
}

/// Sets, reps, effort, rest and progression for one exercise in a block.
struct PlannedExerciseEditor: View {
    @Environment(\.modelContext) private var context
    let planned: PlannedExercise

    private var store: Store { Store(context: context) }

    var body: some View {
        let exercise = store.exercise(planned.exerciseId)
        let seconds = exercise?.measure == .seconds
        Form {
            if let exercise, exercise.shoulderRisk != .none {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        ShoulderChip()
                        Text(exercise.cautionNote.isEmpty ? "Hard on an AC joint." : exercise.cautionNote)
                            .font(.subheadline).foregroundStyle(Color.ink)
                        Text("A pain check-in of 3 or more swaps it for a substitute for 7 days.")
                            .font(.footnote).foregroundStyle(Color.mute)
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(Color.surface)
            }

            Section(header: PlanFormHeader("Prescription")) {
                Stepper(value: store.binding(planned, \.sets), in: 1...10) {
                    LabeledContent("Sets", value: "\(planned.sets)")
                }
                Stepper(value: Binding(
                    get: { planned.repMin },
                    set: { value in
                        planned.repMin = value
                        if planned.repMax < value { planned.repMax = value }
                        store.touch(planned)
                    }), in: 1...600, step: seconds ? 5 : 1) {
                    LabeledContent(seconds ? "Seconds, from" : "Reps, from", value: amount(planned.repMin, seconds))
                }
                Stepper(value: Binding(
                    get: { planned.repMax },
                    set: { value in
                        planned.repMax = max(value, planned.repMin)
                        store.touch(planned)
                    }), in: 1...600, step: seconds ? 5 : 1) {
                    LabeledContent(seconds ? "Seconds, up to" : "Reps, up to", value: amount(planned.repMax, seconds))
                }
                Toggle("RPE target", isOn: Binding(
                    get: { planned.rpeTarget != nil },
                    set: { on in
                        planned.rpeTarget = on ? 8 : nil
                        store.touch(planned)
                    }))
                if planned.rpeTarget != nil {
                    Stepper(value: Binding(
                        get: { planned.rpeTarget ?? 8 },
                        set: { planned.rpeTarget = $0; store.touch(planned) }), in: 5...10, step: 0.5) {
                        LabeledContent("RPE", value: Format.rpe(planned.rpeTarget))
                    }
                }
                Stepper(value: store.binding(planned, \.restSeconds), in: 0...600, step: 15) {
                    LabeledContent("Rest", value: Format.duration(seconds: planned.restSeconds))
                }
            }
            .listRowBackground(Color.surface)

            Section {
                Picker("Progression", selection: store.binding(planned, \.progressionRaw)) {
                    ForEach(PlanText.progressions, id: \.self) { type in
                        Text(PlanText.progression(type)).tag(type.rawValue)
                    }
                }
                .touchHeight()
            } footer: {
                Text("How the next session's target moves after this one.")
            }
            .listRowBackground(Color.surface)
        }
        .formSurface()
        .screenBackground()
        .navigationTitle(exercise?.name ?? "Exercise")
        .inlineTitle()
    }

    private func amount(_ value: Int, _ seconds: Bool) -> String {
        seconds ? Format.duration(seconds: value) : "\(value)"
    }
}
