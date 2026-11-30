import SwiftUI
import ChalkKit

/// Full-screen live logging. Walks the session's steps in order; any step can be
/// jumped to from the progress bar.
struct LiveSessionView: View {
    @Bindable var model: LiveSessionModel
    let onClose: () -> Void

    @State private var showFinish = false
    @State private var confirmCancel = false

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
                    Text("This session has nothing to log. Finish to save it.")
                        .foregroundStyle(Color.mute)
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
                .foregroundStyle(Color.accent)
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
                .foregroundStyle(Color.accent)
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
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.vertical, 6)
    }

    @ViewBuilder private func stepView(_ step: SessionStep) -> some View {
        switch step.kind {
        case .exercise: ExerciseStepView(model: model, step: step)
        case .climb(let block): ClimbStepView(model: model, block: block)
        case .hang(let block): HangStepView(model: model, block: block)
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
                if model.isLastStep {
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
            .foregroundStyle(Color.accent)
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
                    Text(summary)
                        .font(.subheadline).foregroundStyle(Color.mute)
                        .padding(.top, 6)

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

                    Button("Save workout") {
                        model.finish(sessionRPE: rpe, notes: notes, shoulderPain: pain)
                        onDone(true)
                    }
                    .buttonStyle(.primary)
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

    private var summary: String {
        let minutes = max(1, Int(Date.now.timeIntervalSince(model.log.startedAt) / 60))
        let line = LogSummary(store: model.store).line(for: model.log)
        let skipped = model.steps.filter { !model.isTouched($0) }.count
        var text = "\(Format.minutes(minutes)). \(line)."
        if skipped > 0 { text += " \(skipped) of \(model.steps.count) steps not logged; it saves as partial." }
        return text
    }
}
