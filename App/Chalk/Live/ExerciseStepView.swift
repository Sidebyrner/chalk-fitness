import SwiftUI
import ChalkKit

/// One exercise: what last time looked like, what today asks for, and a row per
/// set to tick off.
struct ExerciseStepView: View {
    let model: LiveSessionModel
    let step: SessionStep

    @State private var editing: Editing?

    private struct Editing: Identifiable {
        enum Target { case draft(Int), logged(SetLog) }
        let id = UUID()
        let target: Target
        var value: SetDraft
    }

    var body: some View {
        if let exercise = model.exercise(for: step), case .exercise(let planned, _) = step.kind {
            content(exercise, planned)
                .sheet(item: $editing) { edit in
                    SetEditorSheet(exercise: exercise, value: edit.value) { newValue in
                        switch edit.target {
                        case .draft(let i): model.updateDraft(step, at: i, to: newValue)
                        case .logged(let set): model.update(set, to: newValue)
                        }
                    } onDelete: {
                        switch edit.target {
                        case .draft(let i): model.removeDraft(step, at: i)
                        case .logged(let set): model.untick(step, set); model.removeDraft(step, at: 0)
                        }
                    }
                }
        }
    }

    private func content(_ exercise: Exercise, _ planned: PlannedExercise) -> some View {
        let logged = model.loggedSets(step)
        let pending = model.pending(step)
        let suggestion = model.suggestion(step)

        return VStack(alignment: .leading, spacing: 0) {
            Text(step.block.type.label)
                .font(.subheadline).foregroundStyle(Color.mute)
            ScreenTitle(text: exercise.name)
                .padding(.top, 2)

            shoulderNote

            VStack(alignment: .leading, spacing: 4) {
                if let last = model.lastTime(step) {
                    Text("Last time: \(describe(last, exercise))")
                }
                Text("Today: \(step.targetSets) sets of \(amount(planned, exercise))\(step.targetRPE.map { ", stop at RPE \(Format.rpe($0))" } ?? "").")
                if step.isAdjusted {
                    Text("Eased from \(step.plannedSets) sets\(step.plannedRPE.map { " at RPE \(Format.rpe($0))" } ?? "") for today's recovery.")
                }
                if let note = step.note {
                    Text(note)
                }
                if planned.progression != .none, exercise.defaultIncrement > 0,
                   let suggestion, let reason = reasonText(suggestion, exercise) {
                    Text(reason)
                }
            }
            .font(.subheadline)
            .foregroundStyle(Color.mute)
            .padding(.top, 8)

            VStack(spacing: 8) {
                ForEach(Array(logged.enumerated()), id: \.element.id) { i, set in
                    SetRow(number: i + 1, exercise: exercise,
                           value: SetDraft(weight: set.weightLb, reps: set.reps, rpe: set.rpe), done: true,
                           onEdit: { editing = Editing(target: .logged(set), value: SetDraft(weight: set.weightLb, reps: set.reps, rpe: set.rpe)) },
                           onTick: { model.untick(step, set) })
                }
                ForEach(Array(pending.enumerated()), id: \.offset) { i, draft in
                    SetRow(number: logged.count + i + 1, exercise: exercise, value: draft, done: false,
                           onEdit: { editing = Editing(target: .draft(i), value: draft) },
                           onTick: { model.tick(step, draftAt: i) })
                }
                Button {
                    model.addSet(step)
                } label: {
                    Label("Add a set", systemImage: "plus")
                }
                .buttonStyle(.secondary)
                .padding(.top, 4)
            }
            .card()
            .padding(.top, 16)

            if let first = pending.first, model.isRecord(step, first) {
                Text("\(first.reps) \(exercise.measure == .seconds ? "seconds" : "reps") at \(Format.load(first.weight, bodyweight: exercise.isBodyweight)) would be a record for this exercise.")
                    .font(.subheadline).foregroundStyle(Color.good)
                    .padding(.top, 12)
            }

            if !exercise.cue.isEmpty {
                Text(exercise.cue)
                    .font(.footnote).foregroundStyle(Color.mute)
                    .padding(.top, 12)
            }
        }
    }

    // MARK: Shoulder

    @ViewBuilder private var shoulderNote: some View {
        if let original = model.original(for: step) {
            if model.isSwapped(step) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(model.isAutoSwapped(step)
                         ? "Swapped from \(original.name) while the shoulder settles."
                         : "Swapped from \(original.name).")
                    Button("Use the original") { model.swap(step, to: nil) }
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.accent)
                }
                .font(.subheadline)
                .foregroundStyle(Color.mute)
                .padding(.top, 8)
            } else if original.shoulderRisk != .none {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        ShoulderChip()
                        Text(original.cautionNote)
                            .font(.subheadline)
                            .foregroundStyle(Color.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let sub = model.substitutes(for: step).first {
                        Button("Swap to \(sub.name)") { model.swap(step, to: sub.id) }
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.warnTint.opacity(0.5), in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                .padding(.top, 10)
            }
        }
    }

    // MARK: Text

    private func amount(_ planned: PlannedExercise, _ exercise: Exercise) -> String {
        exercise.measure == .seconds
            ? Format.duration(seconds: planned.repMax)
            : Format.range(planned.repMin, planned.repMax)
    }

    private func describe(_ session: SessionSets, _ exercise: Exercise) -> String {
        let working = session.working
        let reps = working.map { exercise.measure == .seconds ? "\($0.reps)s" : "\($0.reps)" }.joined(separator: ", ")
        let weights = Set(working.map(\.weight))
        if weights.count == 1, let w = weights.first {
            return "\(reps) at \(Format.load(w, bodyweight: exercise.isBodyweight))."
        }
        return working.map { "\($0.reps) at \(Format.weight($0.weight))" }.joined(separator: ", ") + " lb."
    }

    private func reasonText(_ s: LoadSuggestion, _ exercise: Exercise) -> String? {
        switch s.reason {
        case .firstTime:
            return "First time logging this. Pick a load you could lift two more times."
        case .increase(let by):
            return "Every set reached the top of the range last time, so add \(Format.weight(by)) lb."
        case .repeatLoad:
            return nil
        case .hold:
            return "Two sessions in a row came up short. Same load, aim for clean sets."
        case .deload(let percent):
            return "Three sessions in a row came up short. Down \(percent)% to build back up."
        }
    }
}

// MARK: - Set row

private struct SetRow: View {
    let number: Int
    let exercise: Exercise
    let value: SetDraft
    let done: Bool
    let onEdit: () -> Void
    let onTick: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("\(number)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Color.mute)
                .frame(width: 20)
            Button(action: onEdit) {
                HStack(spacing: 8) {
                    if exercise.isBodyweight && value.weight == 0 {
                        cell("BW", "added")
                    } else {
                        cell((exercise.isBodyweight && value.weight > 0 ? "+" : "") + Format.weight(value.weight), "lb")
                    }
                    cell("\(value.reps)", exercise.measure == .seconds ? "sec" : "reps")
                    cell(Format.rpe(value.rpe), "RPE")
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit set \(number)")

            Button(action: onTick) {
                Image(systemName: "checkmark")
                    .font(.headline)
                    .frame(width: 48, height: 48)
                    .foregroundStyle(done ? Color.paper : Color.ink)
                    .background(done ? Color.good : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(done ? Color.good : Color.ink, lineWidth: 1.5))
                    .contentShape(Rectangle())
            }
            .sensoryFeedback(.impact(weight: .light), trigger: done)
            .accessibilityLabel(done ? "Set \(number) done. Tap to undo." : "Mark set \(number) done")
        }
        .opacity(done ? 0.75 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        let load = exercise.isBodyweight && value.weight == 0 ? "bodyweight" : Format.load(value.weight, bodyweight: exercise.isBodyweight)
        let amount = exercise.measure == .seconds ? "\(value.reps) seconds" : "\(value.reps) reps"
        return "Set \(number), \(load), \(amount), RPE \(Format.rpe(value.rpe)), \(done ? "done" : "not done")"
    }

    private func cell(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(.body, design: .default).weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !unit.isEmpty {
                Text(unit).font(.caption2).foregroundStyle(Color.mute)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(Color.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.line, lineWidth: 1))
    }
}

// MARK: - Set editor

struct SetEditorSheet: View {
    let exercise: Exercise
    @State var value: SetDraft
    let onSave: (SetDraft) -> Void
    var onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                BigStepper(value: Format.load(value.weight, bodyweight: exercise.isBodyweight), caption: exercise.isBodyweight ? "Added load" : "Weight",
                           decrement: { value.weight -= weightStep }, increment: { value.weight += weightStep },
                           decrementLabel: "Less weight", incrementLabel: "More weight")
                HStack {
                    Text("Or type it").font(.subheadline).foregroundStyle(Color.mute)
                    Spacer()
                    TextField("0", value: $value.weight, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(.body.monospacedDigit())
                        .frame(width: 90)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 40)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Text("lb").foregroundStyle(Color.mute)
                }
                .padding(.top, -10)
                BigStepper(value: "\(value.reps)", caption: exercise.measure == .seconds ? "Seconds" : "Reps",
                           decrement: { value.reps = max(0, value.reps - repStep) }, increment: { value.reps += repStep },
                           decrementLabel: "Fewer", incrementLabel: "More")
                BigStepper(value: Format.rpe(value.rpe), caption: "RPE",
                           decrement: { value.rpe = max(5, (value.rpe ?? 8) - 0.5) },
                           increment: { value.rpe = min(10, (value.rpe ?? 7) + 0.5) },
                           decrementLabel: "Lower RPE", incrementLabel: "Higher RPE")
                Spacer()
                Button("Save") { onSave(value); dismiss() }
                    .buttonStyle(.primary)
                if let onDelete {
                    Button("Remove this set", role: .destructive) { onDelete(); dismiss() }
                        .foregroundStyle(Color.bad)
                        .frame(minHeight: 44)
                }
            }
            .padding(Metrics.margin)
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .screenBackground()
        }
        .presentationDetents([.medium, .large])
    }

    private var weightStep: Double { exercise.defaultIncrement > 0 ? exercise.defaultIncrement : 5 }
    private var repStep: Int { exercise.measure == .seconds ? 5 : 1 }
}
