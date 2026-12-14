import SwiftUI
import ChalkKit

/// One exercise: the move on stone, moving, with what today asks for; what last time
/// looked like; and a row per set to tick off.
struct ExerciseStepView: View {
    let model: LiveSessionModel
    let step: SessionStep

    @Environment(\.dynamicTypeSize) private var typeSize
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
            hero(exercise, planned)

            shoulderNote

            coachLines(exercise, planned, suggestion)

            VStack(spacing: 0) {
                if let next = pending.first, next.weight > 0, case .bar(let name, let bar) = exercise.loadTool {
                    LoadLine(load: PlateMath.load(next.weight, bar: bar), barName: name, bar: bar)
                        .padding(.bottom, 6)
                } else if let next = pending.first, next.weight > 0, exercise.loadTool == .belt {
                    BeltLine(plates: PlateMath.stack(next.weight))
                        .padding(.bottom, 6)
                }
                ForEach(Array(logged.enumerated()), id: \.element.id) { i, set in
                    SetRow(number: i + 1, exercise: exercise,
                           value: SetDraft(weight: set.weightLb, reps: set.reps, rpe: set.rpe), done: true, current: false,
                           onEdit: { editing = Editing(target: .logged(set), value: SetDraft(weight: set.weightLb, reps: set.reps, rpe: set.rpe)) },
                           onTick: { withAnimation(Motion.snappy) { model.untick(step, set) } })
                    Rectangle().fill(Color.line).frame(height: 1)
                }
                ForEach(Array(pending.enumerated()), id: \.offset) { i, draft in
                    SetRow(number: logged.count + i + 1, exercise: exercise, value: draft, done: false, current: i == 0,
                           onEdit: { editing = Editing(target: .draft(i), value: draft) },
                           onTick: { withAnimation(Motion.snappy) { model.tick(step, draftAt: i) } })
                    Rectangle().fill(Color.line).frame(height: 1)
                }
                Button {
                    withAnimation(Motion.snappy) { model.addSet(step) }
                } label: {
                    Label("Add a set", systemImage: "plus")
                }
                .buttonStyle(.secondary)
                .padding(.top, 12)
            }
            .card(padding: 16)
            .padding(.top, 18)

            if let best = model.bestYet, best.stepId == step.id {
                BestYetLine(text: best.text)
                    .id(best.id)
                    .padding(.top, 12)
            } else if let first = pending.first, model.isRecord(step, first) {
                Text("\(first.reps) \(exercise.measure == .seconds ? "seconds" : "reps") at \(Format.load(first.weight, bodyweight: exercise.isBodyweight)) would be a record for this exercise.")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.good)
                    .padding(.top, 12)
            }

            if !exercise.cue.isEmpty {
                Text(exercise.cue)
                    .font(.footnote).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
            }
        }
    }

    // MARK: Hero

    /// The move on stone: its name big, the figure moving, and today's ask in a sentence.
    private func hero(_ exercise: Exercise, _ planned: PlannedExercise) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                LiveTitle(eyebrow: step.block.type.label, title: exercise.name)
                    .frame(maxWidth: .infinity, alignment: .leading)
                actionsMenu(exercise)
                    .padding(.top, -6)
                    .padding(.trailing, -6)
            }

            // The figure sits beside today's ask, so the set rows stay on screen.
            if typeSize.isAccessibilitySize {
                figure(exercise).frame(height: 120).frame(maxWidth: .infinity).padding(.top, 8)
                ask(exercise, planned).padding(.top, 10)
            } else {
                HStack(alignment: .bottom, spacing: 12) {
                    ask(exercise, planned)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    figure(exercise).frame(width: 120, height: 140)
                }
                .padding(.top, 6)
            }
        }
        .stone(glow: model.planned.kind.glow, padding: 20)
    }

    private func figure(_ exercise: Exercise) -> some View {
        MoveFigure(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups)
            .accessibilityLabel("\(exercise.name), shown moving")
    }

    private func ask(_ exercise: Exercise, _ planned: PlannedExercise) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Today: \(step.targetSets) sets of \(amount(planned, exercise))\(step.targetRPE.map { ", stop at RPE \(Format.rpe($0))" } ?? "").")
                .font(.display(20, relativeTo: .title3))
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button { showingHow = true } label: {
                Label("How it's done", systemImage: "play.circle")
            }
            .buttonStyle(.textLink)
        }
    }

    // MARK: How, swap, skip

    private func actionsMenu(_ exercise: Exercise) -> some View {
        Menu {
            Button { choosingSwap = true } label: { Label("Swap for another move", systemImage: "arrow.left.arrow.right") }
            if model.canSkip(step) {
                Button(role: .destructive) { model.skip(step) } label: {
                    Label(model.isAdded(step) ? "Remove from today" : "Skip today", systemImage: "forward")
                }
            }
        } label: {
            RoundIcon(symbol: "ellipsis", fill: Color.ink.opacity(0.1))
        }
        .accessibilityLabel("Change this move")
    }

    // MARK: Words before numbers

    /// Last time, what the week's phase or today's recovery changed, and why the load moved.
    private func coachLines(_ exercise: Exercise, _ planned: PlannedExercise, _ suggestion: LoadSuggestion?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let last = model.lastTime(step) {
                Text("Last time: ").foregroundStyle(Color.ink).fontWeight(.semibold)
                    + Text(describe(last, exercise))
            }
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
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 16)
        .padding(.horizontal, 4)
    }

    // MARK: Shoulder

    @ViewBuilder private var shoulderNote: some View {
        if let original = model.original(for: step) {
            if model.isSwapped(step) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.isAutoSwapped(step)
                         ? "Swapped from \(original.name) while the shoulder settles."
                         : "Swapped from \(original.name).")
                        .font(.subheadline)
                        .foregroundStyle(Color.mute)
                    Button("Use the original") { model.swap(step, to: nil) }
                        .buttonStyle(.textLink)
                }
                .padding(.top, 12)
                .padding(.horizontal, 4)
            } else if original.shoulderRisk != .none {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        ShoulderChip()
                        Text(original.cautionNote)
                            .font(.subheadline)
                            .foregroundStyle(Color.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let sub = model.substitutes(for: step).first {
                        Button("Swap to \(sub.name)") { model.swap(step, to: sub.id) }
                            .buttonStyle(.textLink)
                    }
                }
                .padding(.leading, 14)
                .padding(.trailing, 12)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.warnTint.opacity(0.6), in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.warn).frame(width: 3).padding(.vertical, 12).padding(.leading, 4)
                }
                .padding(.top, 14)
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
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.ink.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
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
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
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
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.ink.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Set row

/// A set as big numerals you tap to change, and a round tick you tap to log it. The tick
/// draws in chalk with a light tap. The next set to do has an amber ring.
private struct SetRow: View {
    let number: Int
    let exercise: Exercise
    let value: SetDraft
    let done: Bool
    let current: Bool
    let onEdit: () -> Void
    let onTick: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            Text("\(number)")
                .font(.numerals(18, relativeTo: .subheadline).monospacedDigit())
                .foregroundStyle(Color.mute)
                .frame(minWidth: 18, alignment: .leading)
            Button(action: onEdit) {
                figures
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // A done set's numbers step back; its tick stays at full strength.
            .opacity(done ? 0.5 : 1)
            .animation(Motion.snappy, value: done)
            .accessibilityLabel("Edit set \(number)")

            Button(action: onTick) {
                ZStack {
                    Circle()
                        .fill(done ? Color.good : Color.ink.opacity(0.05))
                    Circle()
                        .strokeBorder(current ? Color.accent : Color.ink.opacity(0.22), lineWidth: current ? 2.5 : 1.5)
                        .opacity(done ? 0 : 1)
                    ChalkTick(on: done, color: .paper, size: 28, lineWidth: 3.5)
                }
                .frame(width: 56, height: 56)
                .scaleEffect(done ? 1 : 0.96)
                .animation(Motion.snappy, value: done)
                .contentShape(Circle())
            }
            .buttonStyle(PressScaleStyle())
            .sensoryFeedback(.impact(weight: .light), trigger: done)
            .accessibilityLabel(done ? "Set \(number) done. Tap to undo." : "Mark set \(number) done")
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
    }

    /// Weight and reps in numerals, then RPE quieter. Two lines at accessibility sizes.
    private var figures: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if exercise.isBodyweight && value.weight == 0 {
                    big("BW"); unit("added")
                } else {
                    big((exercise.isBodyweight && value.weight > 0 ? "+" : "") + Format.weight(value.weight)); unit("lb")
                }
                Text("×").font(.title3.weight(.medium)).foregroundStyle(Color.mute)
                big("\(value.reps)"); unit(exercise.measure == .seconds ? "sec" : "reps")
            }
            Text("RPE \(Format.rpe(value.rpe))")
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.mute)
        }
    }

    private func big(_ text: String) -> some View {
        Text(text)
            .font(.numerals(34, relativeTo: .title).monospacedDigit())
            .foregroundStyle(Color.ink)
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private func unit(_ text: String) -> some View {
        Text(text).font(.caption.weight(.medium)).foregroundStyle(Color.mute)
    }

    private var spoken: String {
        let load = exercise.isBodyweight && value.weight == 0 ? "bodyweight" : Format.load(value.weight, bodyweight: exercise.isBodyweight)
        let amount = exercise.measure == .seconds ? "\(value.reps) seconds" : "\(value.reps) reps"
        return "Set \(number), \(load), \(amount), RPE \(Format.rpe(value.rpe)), \(done ? "done" : "not done")"
    }
}

// MARK: - Set editor
