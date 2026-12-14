import SwiftUI
import SwiftData
import ChalkKit

/// Edit any workout after the fact: times, sets, climbs, hangs, notes.
struct LogEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var log: WorkoutLog

    @Query(sort: \SetLog.order) private var allSets: [SetLog]
    @Query(sort: \ClimbLog.order) private var allClimbs: [ClimbLog]
    @Query(sort: \HangLog.order) private var allHangs: [HangLog]
    @Query(sort: \SwimLog.order) private var allSwims: [SwimLog]

    @State private var editingSet: SetLog?
    @State private var editingClimb: ClimbLog?
    @State private var addingClimb = false
    @State private var editingSwim: SwimLog?
    @State private var addingSwim = false
    @State private var pickingExercise = false
    @State private var confirmDelete = false
    @State private var savedNotice: String?

    private var store: Store { Store(context: context) }
    private var sets: [SetLog] { allSets.filter { $0.workoutLogId == log.id && $0.deletedAt == nil } }
    private var climbs: [ClimbLog] { allClimbs.filter { $0.workoutLogId == log.id && $0.deletedAt == nil } }
    private var hangs: [HangLog] { allHangs.filter { $0.workoutLogId == log.id && $0.deletedAt == nil } }
    private var swims: [SwimLog] { allSwims.filter { $0.workoutLogId == log.id && $0.deletedAt == nil } }

    var body: some View {
        Form {
            summarySection

            ForEach(exerciseGroups, id: \.exerciseId) { group in
                if let exercise = store.exercise(group.exerciseId) {
                    Section(exercise.name) {
                        ForEach(Array(group.sets.enumerated()), id: \.element.id) { i, set in
                            Button { editingSet = set } label: {
                                HStack {
                                    Text("Set \(i + 1)").foregroundStyle(Color.mute)
                                    Spacer()
                                    Text(setLine(set, exercise))
                                        .monospacedDigit()
                                        .foregroundStyle(Color.ink)
                                }
                            }
                            .swipeActions { Button("Delete", role: .destructive) { store.softDelete(set) } }
                        }
                        Button("Add a set") { addSet(exerciseId: exercise.id, copying: group.sets.last) }
                    }
                    .listRowBackground(Color.surface)
                }
            }

            Section {
                Button("Add a move") { pickingExercise = true }
            }
            .listRowBackground(Color.surface)

            if log.kind == .climb || !climbs.isEmpty {
                Section("Climbs") {
                    ForEach(climbs) { climb in
                        Button { editingClimb = climb } label: { ClimbRow(climb: climb) }
                            .swipeActions { Button("Delete", role: .destructive) { store.softDelete(climb) } }
                    }
                    Button("Add a climb") { addingClimb = true }
                }
                .listRowBackground(Color.surface)
            }

            if log.kind == .swim || !swims.isEmpty {
                Section {
                    ForEach(swims) { swim in
                        Button { editingSwim = swim } label: { SwimLogRow(swim: swim) }
                            .swipeActions { Button("Delete", role: .destructive) { store.softDelete(swim) } }
                    }
                    Button("Add a swim") { addingSwim = true }
                } header: {
                    Text("Swims")
                } footer: {
                    let metres = swims.reduce(0) { $0 + $1.metres }
                    if metres > 0 { Text("\(SwimText.metres(metres)) in all.") }
                }
                .listRowBackground(Color.surface)
            }

            if !hangs.isEmpty {
                Section("Hangboard") {
                    ForEach(hangs) { hang in
                        HStack {
                            Text("\(hang.edgeMm) mm, \(hang.grip.label)")
                            Spacer()
                            Text("\(Format.load(hang.loadLb, bodyweight: true)), \(hang.repsDone) of \(hang.repsPlanned)")
                                .monospacedDigit().foregroundStyle(Color.mute)
                        }
                        .swipeActions { Button("Delete", role: .destructive) { store.softDelete(hang) } }
                    }
                }
                .listRowBackground(Color.surface)
            }

            if !sets.isEmpty {
                Section {
                    Button("Save as a session") {
                        if let session = store.saveAsSession(log, name: log.name) {
                            savedNotice = "Saved as \(session.name) in your plan, off the week. Give it a day in the plan editor, or start it from Today."
                        }
                    }
                } footer: {
                    Text(savedNotice ?? "Makes a session from these moves, with these sets, reps and top weights.")
                }
                .listRowBackground(Color.surface)
            }

            Section {
                Button("Delete workout", role: .destructive) { confirmDelete = true }
                    .foregroundStyle(Color.bad)
            }
            .listRowBackground(Color.surface)
        }
        .formSurface()
        .screenBackground()
        .navigationTitle(log.name)
        .inlineTitle()
        .onDisappear { log.updatedAt = .now; store.save() }
        .sheet(item: $editingSet) { set in
            if let exercise = store.exercise(set.exerciseId) {
                SetEditorSheet(exercise: exercise, value: SetDraft(weight: set.weightLb, reps: set.reps, rpe: set.rpe)) { value in
                    set.weightLb = value.weight
                    set.reps = value.reps
                    set.rpe = value.rpe
                    set.updatedAt = .now
                    store.save()
                } onDelete: {
                    store.softDelete(set)
                }
            }
        }
        .sheet(item: $editingClimb) { climb in
            ClimbEditorSheet(climb: climb) { discipline, grade, attempts, sent in
                climb.update(discipline: discipline, grade: grade, attempts: attempts, sent: sent)
                store.save()
            } onDelete: {
                store.softDelete(climb)
            }
        }
        .sheet(isPresented: $addingClimb) {
            ClimbEditorSheet(climb: nil) { discipline, grade, attempts, sent in
                let order = (climbs.map(\.order).max() ?? -1) + 1
                context.insert(ClimbLog(workoutLogId: log.id, order: order, discipline: discipline, grade: grade,
                                        attempts: attempts, sent: sent, loggedAt: log.startedAt))
                store.save()
            }
        }
        .sheet(item: $editingSwim) { swim in
            SwimEditorSheet(title: "Change swim", value: SwimDraft(swim)) { draft in
                store.update(swim, with: draft)
            } onDelete: {
                store.softDelete(swim)
            }
        }
        .sheet(isPresented: $addingSwim) {
            SwimEditorSheet(title: "Add a swim", value: swims.last.map(SwimDraft.init) ?? SwimDraft()) { draft in
                store.addSwim(draft, block: nil, in: log, now: log.startedAt.addingTimeInterval(TimeInterval(swims.count * 60)))
            }
        }
        .sheet(isPresented: $pickingExercise) {
            NavigationStack {
                MovesView(mode: .pick(multiple: false, title: "Add a move", action: "Add") { picked in
                    if let exercise = picked.first { addSet(exerciseId: exercise.id, copying: nil) }
                })
            }
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete workout", role: .destructive) {
                store.delete(log, now: .now)
                dismiss()
            }
        } message: {
            Text("Every set, climb and swim in it is removed.")
        }
    }

    // MARK: Summary

    private var summarySection: some View {
        Section {
            DatePicker("Started", selection: $log.startedAt)
            if log.endedAt != nil {
                Stepper("Length: \(Format.minutes(log.minutes))", value: lengthBinding, in: 5...300, step: 5)
            } else {
                LabeledContent("Length", value: "In progress")
            }
            Picker("Session RPE", selection: rpeBinding) {
                Text("Not set").tag(0)
                ForEach(1...10, id: \.self) { Text("\($0)").tag($0) }
            }
            TextField("Notes", text: $log.notes, axis: .vertical)
                .lineLimit(2...5)
        }
        .listRowBackground(Color.surface)
    }

    private var lengthBinding: Binding<Int> {
        Binding(get: { log.minutes }, set: { log.endedAt = log.startedAt.addingTimeInterval(TimeInterval($0 * 60)) })
    }

    private var rpeBinding: Binding<Int> {
        Binding(get: { log.sessionRPE ?? 0 }, set: { log.sessionRPE = $0 == 0 ? nil : $0 })
    }

    // MARK: Sets

    private var exerciseGroups: [(exerciseId: UUID, sets: [SetLog])] {
        var order: [UUID] = []
        var grouped: [UUID: [SetLog]] = [:]
        for set in sets {
            if grouped[set.exerciseId] == nil { order.append(set.exerciseId) }
            grouped[set.exerciseId, default: []].append(set)
        }
        return order.map { ($0, grouped[$0] ?? []) }
    }

    private func setLine(_ set: SetLog, _ exercise: Exercise) -> String {
        let amount = exercise.measure == .seconds ? "\(set.reps) s" : "\(set.reps)"
        let load = Format.load(set.weightLb, bodyweight: exercise.isBodyweight)
        return "\(load) × \(amount)\(set.rpe.map { " @ \(Format.rpe($0))" } ?? "")"
    }

    private func addSet(exerciseId: UUID, copying last: SetLog?) {
        let order = (sets.map(\.order).max() ?? -1) + 1
        let set = SetLog(workoutLogId: log.id, exerciseId: exerciseId, order: order, reps: last?.reps ?? 8,
                         weightLb: last?.weightLb ?? 0, rpe: last?.rpe, loggedAt: log.startedAt.addingTimeInterval(TimeInterval(order)))
        context.insert(set)
        store.save()
        editingSet = set
    }
}

// MARK: - Climb editor

struct ClimbEditorSheet: View {
    let climb: ClimbLog?
    let onSave: (ClimbDiscipline, String, Int, Bool) -> Void
    var onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var discipline: ClimbDiscipline = .boulder
    @State private var grade = "V3"
    @State private var attempts = 1
    @State private var sent = true
    @State private var ready = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                PillPicker(options: ClimbDiscipline.allCases, selection: $discipline) { $0.label }
                HStack(spacing: 12) {
                    BigStepper(value: grade, caption: "Grade",
                               decrement: { grade = Grades.step(grade, by: -1, in: discipline.gradeSystem) },
                               increment: { grade = Grades.step(grade, by: 1, in: discipline.gradeSystem) },
                               decrementLabel: "Easier grade", incrementLabel: "Harder grade")
                    BigStepper(value: "\(attempts)", caption: "Attempts",
                               decrement: { attempts = max(1, attempts - 1) }, increment: { attempts += 1 },
                               decrementLabel: "Fewer attempts", incrementLabel: "More attempts")
                }
                Toggle("Sent", isOn: $sent)
                    .font(.body.weight(.semibold))
                    .tint(Color.good)
                Spacer()
                Button("Save") { onSave(discipline, grade, attempts, sent); dismiss() }
                    .buttonStyle(.primary)
                if let onDelete {
                    Button("Delete climb", role: .destructive) { onDelete(); dismiss() }
                        .foregroundStyle(Color.bad)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .padding(Metrics.margin)
            .screenBackground()
            .navigationTitle(climb == nil ? "Add a climb" : "Edit climb")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear {
                guard !ready else { return }
                ready = true
                if let climb {
                    discipline = climb.discipline
                    grade = climb.gradeLabel
                    attempts = climb.attempts
                    sent = climb.sent
                }
            }
            .onChange(of: discipline) { _, new in
                if Grades.index(of: grade, in: new.gradeSystem) == nil { grade = Grades.defaultLabel(new.gradeSystem) }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
