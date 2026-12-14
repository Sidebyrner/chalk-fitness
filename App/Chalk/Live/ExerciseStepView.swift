import SwiftUI
import ChalkKit

/// One exercise: what last time looked like, what today asks for, and a row per
/// set to tick off.
struct ExerciseStepView: View {
    let model: LiveSessionModel
    let step: SessionStep

    @State private var editing: Editing?
    @State private var showingHow = false
    @State private var choosingSwap = false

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
                    SetEditorSheet(exercise: exercise, value: edit.value,
                                   lastWeight: model.lastTime(step)?.working.first?.weight) { newValue in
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
                .sheet(isPresented: $showingHow) {
                    NavigationStack { MoveDetailView(exercise: exercise, showsDone: true, showsActions: false) }
                }
                .sheet(isPresented: $choosingSwap) {
                    NavigationStack {
                        MovesView(mode: .pick(multiple: false, title: "Swap \(exercise.name)", action: "Swap") { picked in
                            if let other = picked.first { model.swap(step, to: other.id) }
                        }, startArea: exercise.pattern.area)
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

            actions(exercise)

            shoulderNote

            VStack(alignment: .leading, spacing: 4) {
                if let last = model.lastTime(step) {
                    Text("Last time: \(describe(last, exercise))")
                }
                Text("Today: \(step.targetSets) sets of \(amount(planned, exercise))\(step.targetRPE.map { ", stop at RPE \(Format.rpe($0))" } ?? "").")
                if let line = phaseLine {
                    Text(line)
                }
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
                if let next = pending.first, next.weight > 0, case .bar(let name, let bar) = exercise.loadTool {
                    LoadLine(load: PlateMath.load(next.weight, bar: bar), barName: name, bar: bar)
                } else if let next = pending.first, next.weight > 0, exercise.loadTool == .belt {
                    BeltLine(plates: PlateMath.stack(next.weight))
                }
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

            if let best = model.bestYet, best.stepId == step.id {
                BestYetLine(text: best.text)
                    .id(best.id)
                    .padding(.top, 12)
            } else if let first = pending.first, model.isRecord(step, first) {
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

    // MARK: How, swap, skip

    private func actions(_ exercise: Exercise) -> some View {
        HStack(spacing: 10) {
            Button { showingHow = true } label: {
                HStack(spacing: 10) {
                    MoveThumbnail(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups, size: 40)
                    Text("How it's done").font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentText)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            Menu {
                Button { choosingSwap = true } label: { Label("Swap for another move", systemImage: "arrow.left.arrow.right") }
                if model.canSkip(step) {
                    Button(role: .destructive) { model.skip(step) } label: {
                        Label(model.isAdded(step) ? "Remove from today" : "Skip today", systemImage: "forward")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title2).foregroundStyle(Color.accentText)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Change this move")
        }
        .padding(.top, 6)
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
                        .foregroundStyle(Color.accentText)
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

    private var prescriptionTarget: Int { model.prescription(step)?.repMin ?? 0 }

    /// What this week's phase changed on this move, in a sentence.
    private var phaseLine: String? {
        guard let phase = step.phase, step.phaseChanged else { return nil }
        var changes: [String] = []
        if let from = step.phaseFromSets, from != step.targetSets { changes.append("\(step.targetSets) sets instead of \(from)") }
        if let from = step.phaseFromRPE, let to = step.targetRPE, from != to { changes.append("stop at RPE \(Format.rpe(to)), not \(Format.rpe(from))") }
        guard !changes.isEmpty else { return nil }
        let lead = switch phase {
        case .deload: "Deload week"
        case .intensify: "Intensifying week"
        case .maintain: "In season"
        case .build: "This week"
        }
        return "\(lead): \(changes.joined(separator: ", ")).\(phase == .deload ? " Same weight as last time." : "")"
    }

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
        case .overload(let by, let reps, let weight):
            return "You got \(reps) at \(Format.weight(weight)) lb against a target of \(prescriptionTarget), so today is \(Format.weight(by)) lb heavier."
        }
    }
}

// MARK: - Load line

/// What to put on the bar for the next set: a small bar with its plates and the
/// plates a side in words.
private struct LoadLine: View {
    let load: PlateMath.Load
    let barName: String
    let bar: Double

    var body: some View {
        HStack(spacing: 12) {
            BarView(load: load)
                .scaleEffect(0.42, anchor: .center)
                .frame(width: 144, height: 40)
                .clipped()
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Color.mute)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
    }

    private var text: String {
        if load.underBar { return "Under the \(Format.weight(bar)) lb \(barName)." }
        if load.perSide.isEmpty { return "Just the \(barName)." }
        return "Load \(load.perSide.map(Format.weight).joined(separator: " + ")) a side."
    }
}

/// "Best yet: 6 × 105 lb." A short accent sweep crosses it once, with a firm tap.
/// Reduce Motion: it fades in and nothing crosses it.
private struct BestYetLine: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var sweep: CGFloat = -0.4

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "arrow.up.right").font(.subheadline.weight(.bold)).foregroundStyle(Color.accentText)
            Text(text).font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Color.tint
                    if !reduceMotion {
                        LinearGradient(colors: [.clear, Color.accent.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.4)
                            .offset(x: geo.size.width * sweep)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
        }
        .opacity(shown ? 1 : 0)
        .sensoryFeedback(.impact(weight: .medium), trigger: shown) { _, now in now }
        .accessibilityElement(children: .combine)
        .onAppear {
            withAnimation(.easeOut(duration: 0.2)) { shown = true }
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.7).delay(0.1)) { sweep = 1.0 }
        }
    }
}

/// Above a weighted pull-up or dip: the plates for the next set, on the belt.
private struct BeltLine: View {
    let plates: [Double]

    var body: some View {
        HStack(spacing: 12) {
            BeltView(plates: plates)
                .scaleEffect(0.42, anchor: .top)
                .frame(width: 72, height: 40, alignment: .top)
                .clipped()
            Text("Hang \(plates.map(Format.weight).joined(separator: " + ")) on the belt.")
                .font(.subheadline)
                .foregroundStyle(Color.mute)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            // A done set's numbers step back; its tick stays at full strength.
            .opacity(done ? 0.75 : 1)
            .accessibilityLabel("Edit set \(number)")

            Button(action: onTick) {
                Image(systemName: "checkmark")
                    .font(.headline.weight(.bold))
                    // One small bounce as the set is ticked; nothing with Reduce Motion.
                    .symbolEffect(.bounce.up, options: .nonRepeating, value: reduceMotion ? false : done)
                    .frame(width: 48, height: 48)
                    .foregroundStyle(done ? Color.paper : Color.ink)
                    .background(done ? Color.good : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(done ? Color.good : Color.ink, lineWidth: 1.5))
                    .contentShape(Rectangle())
            }
            .sensoryFeedback(.impact(weight: .light), trigger: done)
            .accessibilityLabel(done ? "Set \(number) done. Tap to undo." : "Mark set \(number) done")
        }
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
