import SwiftUI
import ChalkKit

/// Full-screen live logging. Walks the session's steps in order; any step can be
/// jumped to from the progress bar.
struct LiveSessionView: View {
    @Bindable var model: LiveSessionModel
    let onClose: () -> Void

    @State private var showFinish = false
    @State private var confirmCancel = false
    @State private var addingMoves = false

    var body: some View {
        VStack(spacing: 0) {
            header
            progress
            ScrollView {
                if let step = model.current {
                    stepView(step)
                        .id(step.id)
                        .padding(.horizontal, Metrics.margin)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Nothing here yet. Add the moves you're doing and log them as you go.")
                            .foregroundStyle(Color.mute)
                        Button("Add moves") { addingMoves = true }
                            .buttonStyle(.primary)
                    }
                    .padding(Metrics.margin)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .screenBackground()
        .sensoryFeedback(.success, trigger: model.restFinished)
        .sheet(isPresented: $showFinish) {
            FinishSheet(model: model) { saved in
                showFinish = false
                if saved { onClose() }
            }
        }
        .sheet(isPresented: $addingMoves) {
            NavigationStack {
                MovesView(mode: .pick(multiple: true, title: "Add to today", action: "Add") { picked in
                    model.addMoves(picked)
                })
            }
        }
        .confirmationDialog("Discard this workout?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { discardAndClose() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("What you logged is removed and the session goes back to planned. To keep it, use Finish instead.")
        }
    }

    /// Backs out of a workout started by mistake. With nothing logged there is nothing
    /// to lose, so it closes at once; otherwise it asks first.
    private func cancel() {
        if model.hasLogged { confirmCancel = true } else { discardAndClose() }
    }

    private func discardAndClose() {
        model.discard()
        onClose()
    }

    // MARK: Header and progress

    private var header: some View {
        HStack(alignment: .center) {
            Button("Cancel", action: cancel)
                .foregroundStyle(Color.accentText)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityHint(model.hasLogged ? "Asks before discarding this workout" : "Discards this workout; nothing is logged yet")
            Spacer(minLength: 8)
            VStack(spacing: 2) {
                Text(model.planned.name)
                    .font(.headline)
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                (Text(model.log.startedAt, style: .timer) + Text(" in"))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.mute)
            }
            .multilineTextAlignment(.center)
            Spacer(minLength: 8)
            Button("Finish") { showFinish = true }
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentText)
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 8)
    }

    private var progress: some View {
        HStack(spacing: 4) {
            ForEach(Array(model.steps.enumerated()), id: \.element.id) { i, step in
                Button { model.go(to: i) } label: {
                    Capsule()
                        .fill(i == model.index ? Color.accent : (model.isTouched(step) ? Color.ink : Color.line))
                        .frame(height: 4)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(step.title), step \(i + 1) of \(model.steps.count)\(model.isTouched(step) ? ", logged" : "")")
            }
            Button { addingMoves = true } label: {
                Image(systemName: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentText)
                    .frame(width: 32, height: 24)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Add a move to today")
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.vertical, 6)
    }

    @ViewBuilder private func stepView(_ step: SessionStep) -> some View {
        switch step.kind {
        case .exercise: ExerciseStepView(model: model, step: step)
        case .climb(let block) where block.type == .circuit: CircuitStepView(model: model, block: block)
        case .climb(let block): ClimbStepView(model: model, block: block)
        case .hang(let block): HangStepView(model: model, block: block)
        case .swim(let blocks): PoolStepView(model: model, step: step, blocks: blocks)
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 10) {
            if let end = model.restEndsAt {
                RestBanner(model: model, end: end)
            }
            HStack(spacing: 10) {
                if model.index > 0 {
                    Button("Back") { model.go(to: model.index - 1) }
                        .buttonStyle(.secondary)
                        .frame(width: 96)
                }
                if model.steps.isEmpty {
                    Button("Add moves") { addingMoves = true }
                        .buttonStyle(.primary)
                } else if model.isLastStep {
                    Button("Finish and save") { showFinish = true }
                        .buttonStyle(.primary)
                } else {
                    Button(nextLabel) { model.go(to: model.index + 1) }
                        .buttonStyle(.primary)
                }
            }
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color.paper)
        .overlay(alignment: .top) { Divider().overlay(Color.line) }
    }

    private var nextLabel: String {
        let next = model.steps[model.index + 1]
        return "Next: \(next.title)"
    }
}

// MARK: - Rest banner

private struct RestBanner: View {
    let model: LiveSessionModel
    let end: Date

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Rest").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    Spacer()
                    Text(timerInterval: Date.now...max(end, .now), countsDown: true)
                        .font(.system(size: 28, weight: .bold).monospacedDigit())
                        .foregroundStyle(Color.ink)
                }
                ProgressView(timerInterval: end.addingTimeInterval(-model.restLength)...end, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(Color.accent)
            }
            VStack(spacing: 4) {
                Button("+30 s") { model.addRest(30) }
                Button("Skip") { model.skipRest() }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.accentText)
        }
        .padding(12)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Finish

struct FinishSheet: View {
    let model: LiveSessionModel
    let onDone: (_ saved: Bool) -> Void

    @State private var rpe: Int?
    @State private var notes = ""
    @State private var confirmDiscard = false
    @State private var pain: Int?
    @State private var keepAsSession = false
    @State private var sessionName = ""
    @State private var saved = 0

    private var painHint: String {
        guard let pain else { return "0 is no pain, 10 is the worst. Optional, and it steers the prehab." }
        if pain >= Prehab.painThreshold {
            return "Risky moves will swap automatically for a week, and prehab steps back a stage."
        }
        return pain <= Prehab.cleanPainMax ? "Good. Clean sessions move the prehab forward." : "Noted. Prehab holds where it is."
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: model.isComplete ? "Nice and complete." : "Finishing early.")
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(tallies, id: \.label) { t in
                            CountUp(value: t.value, label: t.label)
                        }
                    }
                    .padding(.top, 14)
                    if let note = skippedNote {
                        Text(note)
                            .font(.subheadline).foregroundStyle(Color.mute)
                            .padding(.top, 10)
                    }

                    SectionTitle(text: "How hard was it?")
                    PillPicker(options: Array(1...10), selection: Binding(get: { rpe ?? 0 }, set: { rpe = $0 })) { "\($0)" }
                    Text("Session RPE, 1 easy to 10 everything you had. Optional.")
                        .font(.footnote).foregroundStyle(Color.mute)
                        .padding(.top, 8)

                    SectionTitle(text: "How's the shoulder?")
                    PillPicker(options: Array(0...10), selection: Binding(get: { pain ?? -1 }, set: { pain = $0 })) { "\($0)" }
                    Text(painHint)
                        .font(.footnote).foregroundStyle(pain.map { $0 >= Prehab.painThreshold } == true ? Color.warn : Color.mute)
                        .padding(.top, 8)

                    SectionTitle(text: "Notes")
                    TextField("Anything worth remembering", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                        .padding(12)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))

                    if model.hasLiftSets {
                        SectionTitle(text: "Do it again")
                        Toggle("Save as a session in your plan", isOn: $keepAsSession)
                            .tint(Color.accent)
                        if keepAsSession {
                            TextField("Session name", text: $sessionName)
                                .padding(12)
                                .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                                .padding(.top, 8)
                        }
                        Text(keepAsSession
                             ? "The moves you logged, with today's sets, reps and top weight. It sits off the week until you give it a day."
                             : "Keeps what you did here as a session you can start again or put on a day.")
                            .font(.footnote).foregroundStyle(Color.mute)
                            .padding(.top, 8)
                    }

                    Button("Save workout") {
                        model.finish(sessionRPE: rpe, notes: notes, shoulderPain: pain)
                        if keepAsSession && model.hasLiftSets {
                            let name = sessionName.trimmingCharacters(in: .whitespaces)
                            model.store.saveAsSession(model.log, name: name.isEmpty ? model.planned.name : name)
                        }
                        saved += 1
                        onDone(true)
                    }
                    .buttonStyle(.primary)
                    .sensoryFeedback(.success, trigger: saved)
                    .padding(.top, 24)

                    Button("Discard workout", role: .destructive) { confirmDiscard = true }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Color.bad)
                        .padding(.top, 8)
                }
                .padding(Metrics.margin)
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Keep going") { onDone(false) }
                }
            }
            .onAppear {
                if sessionName.isEmpty { sessionName = model.planned.name }
                // A workout built on the spot is the one most worth keeping.
                if model.log.plannedSessionId == nil { keepAsSession = model.hasLiftSets }
            }
            .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard workout", role: .destructive) {
                    model.discard()
                    onDone(true)
                }
            } message: {
                Text("Everything logged in it is removed.")
            }
        }
        .presentationDetents([.large])
    }

    /// Minutes, then what was logged: sets and pounds moved, or climbs and sends.
    private var tallies: [(value: Int, label: String)] {
        let minutes = max(1, Int(Date.now.timeIntervalSince(model.log.startedAt) / 60))
        var list: [(Int, String)] = [(minutes, "Minutes")]
        let store = model.store
        let sets = store.sets(in: model.log).filter { !$0.isWarmup }
        let climbs = store.climbs(in: model.log)
        let metres = store.swims(in: model.log).reduce(0) { $0 + $1.metres }
        if metres > 0 { list.append((metres, "Metres swum")) }
        if !climbs.isEmpty {
            list.append((climbs.count, climbs.count == 1 ? "Climb" : "Climbs"))
            list.append((climbs.filter(\.sent).count, "Sent"))
        }
        if !sets.isEmpty {
            list.append((sets.count, sets.count == 1 ? "Set" : "Sets"))
            let pounds = Int(sets.reduce(0) { $0 + $1.weightLb * Double($1.reps) })
            if pounds > 0, list.count < 3 { list.append((pounds, "Pounds moved")) }
        }
        return Array(list.prefix(3))
    }

    private var skippedNote: String? {
        let counted = model.steps.filter { !$0.isSwim }
        if counted.isEmpty {
            return model.isComplete ? nil : "Some pool sets are not logged; it saves as partial."
        }
        let skipped = counted.filter { !model.isTouched($0) }.count
        if skipped > 0 { return "\(skipped) of \(counted.count) steps not logged; it saves as partial." }
        if model.steps.contains(where: { $0.isSwim && !model.isTouched($0) }) {
            return "The pool is not logged. The session still counts as done."
        }
        return nil
    }
}


/// A finish-sheet number that counts up from zero once, when the sheet opens.
/// Reduce Motion shows the number with a fade.
private struct CountUp: View {
    let value: Int
    let label: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0
    @State private var visible = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(shown.formatted())
                .font(.display(34, relativeTo: .largeTitle).monospacedDigit())
                .foregroundStyle(Color.ink)
                .contentTransition(.numericText(value: Double(shown)))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label).font(.footnote).foregroundStyle(Color.mute)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(visible ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value.formatted()) \(label.lowercased())")
        .task {
            if reduceMotion {
                shown = value
                withAnimation(.easeOut(duration: 0.25)) { visible = true }
                return
            }
            withAnimation(.easeOut(duration: 0.2)) { visible = true }
            // A few steps up to the number, quick at first and settling at the end.
            let steps = 12
            for i in 1...steps {
                try? await Task.sleep(for: .milliseconds(40 + i * 6))
                let t = Double(i) / Double(steps)
                let eased = 1 - pow(1 - t, 3)
                withAnimation(.snappy(duration: 0.12)) { shown = Int((Double(value) * eased).rounded()) }
            }
            shown = value
        }
    }
}
