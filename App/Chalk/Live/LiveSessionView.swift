import SwiftUI
import ChalkKit

/// Full-screen live logging. Walks the session's steps in order; any step can be
/// jumped to from the progress bar.
struct LiveSessionView: View {
    @Bindable var model: LiveSessionModel
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showFinish = false
    @State private var confirmCancel = false
    @State private var addingMoves = false
    /// Which way the last step change went, so the next step slides in from that side.
    @State private var forward = true

    var body: some View {
        VStack(spacing: 0) {
            header
            progress
            ScrollView {
                ZStack(alignment: .top) {
                    if let step = model.current {
                        stepView(step)
                            .id(step.id)
                            .transition(stepTransition)
                    } else {
                        emptyState
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .entrance(0)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) { footer }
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

    private var stepTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .offset(x: forward ? 36 : -36).combined(with: .opacity),
                           removal: .opacity.animation(.easeOut(duration: 0.12)))
    }

    /// Moves to a step, sliding the new one in from the side it lies on.
    private func go(to i: Int) {
        forward = i >= model.index
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : Motion.snappy) { model.go(to: i) }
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

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Nothing here yet. Add the moves you're doing and log them as you go.")
                .font(.display(22, relativeTo: .title3))
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button("Add moves") { addingMoves = true }
                .buttonStyle(.primary)
        }
        .padding(.top, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Header and progress

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: cancel) { RoundIcon(symbol: "xmark") }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel("Cancel")
                .accessibilityHint(model.hasLogged ? "Asks before discarding this workout" : "Discards this workout; nothing is logged yet")
            Spacer(minLength: 4)
            VStack(spacing: 0) {
                Text(model.planned.name)
                    .font(.eyebrow)
                    .foregroundStyle(Color.mute)
                    .lineLimit(1)
                (Text(model.log.startedAt, style: .timer)
                    .font(.numerals(26, relativeTo: .title2).monospacedDigit())
                    .foregroundStyle(Color.ink)
                 + Text(" in").font(.subheadline.weight(.medium)).foregroundStyle(Color.mute))
                    .lineLimit(1)
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            Button("Finish") { showFinish = true }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentText)
                .padding(.horizontal, 16)
                .frame(minWidth: 44, minHeight: 44)
                .background(Color.ink.opacity(0.07), in: Capsule())
                .buttonStyle(PressScaleStyle())
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 8)
    }

    /// One chalk stroke per step: done ones in ink, the current one in amber, the rest faint.
    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(Array(model.steps.enumerated()), id: \.element.id) { i, step in
                let current = i == model.index
                let touched = model.isTouched(step)
                Button { go(to: i) } label: {
                    ChalkStroke(start: CGPoint(x: 0.03, y: 0.5), end: CGPoint(x: 0.97, y: 0.5),
                                seed: UInt64(i + 1) &* 7919, bow: 0.06)
                        .stroke(current ? Color.accent : (touched ? Color.ink.opacity(0.85) : Color.ink.opacity(0.15)),
                                style: StrokeStyle(lineWidth: current ? 5 : 3.5, lineCap: .round))
                        .frame(height: 10)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(step.title), step \(i + 1) of \(model.steps.count)\(touched ? ", logged" : "")")
                .accessibilityAddTraits(current ? .isSelected : [])
            }
            Button { addingMoves = true } label: {
                Image(systemName: "plus")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.accentText)
                    .frame(width: 44, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityLabel("Add a move to today")
        }
        .animation(Motion.snappy, value: model.index)
        .padding(.horizontal, Metrics.margin - 2)
        .padding(.top, 4)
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

    /// Floats over the bottom of the step: the rest timer when one runs, then Back and Next.
    private var footer: some View {
        VStack(spacing: 12) {
            if let end = model.restEndsAt {
                RestBanner(model: model, end: end)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
            HStack(spacing: 10) {
                if model.index > 0 {
                    Button { go(to: model.index - 1) } label: {
                        Image(systemName: "chevron.left").font(.body.weight(.bold))
                    }
                    .buttonStyle(.secondary)
                    .frame(width: 64)
                    .accessibilityLabel("Back")
                }
                if model.steps.isEmpty {
                    Button("Add moves") { addingMoves = true }
                        .buttonStyle(.primary)
                } else if model.isLastStep {
                    Button("Finish and save") { showFinish = true }
                        .buttonStyle(FooterStyle(lit: currentStepDone))
                } else {
                    Button { go(to: model.index + 1) } label: {
                        Text(nextLabel).lineLimit(1)
                    }
                    .buttonStyle(FooterStyle(lit: currentStepDone))
                }
            }
        }
        .padding(10)
        .floatingPanel()
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : Motion.gentle, value: model.restEndsAt != nil)
    }

    private var nextLabel: String {
        let next = model.steps[model.index + 1]
        return "Next: \(next.title)"
    }

    /// Amber goes on what you press next: the set's tick while sets are waiting, then
    /// Next once they are all ticked, as on the Live Activity (DESIGN.md §7).
    private var currentStepDone: Bool {
        guard let step = model.current else { return true }
        if case .exercise = step.kind { return model.pending(step).isEmpty }
        return model.isTouched(step)
    }
}

/// The footer's forward button: secondary while the step has work left, primary once it is done.
private struct FooterStyle: ButtonStyle {
    let lit: Bool

    func makeBody(configuration: Configuration) -> some View {
        Group {
            if lit {
                PrimaryButtonStyle().makeBody(configuration: configuration)
            } else {
                // Primary's height, so the footer doesn't shift when the step is done.
                SecondaryButtonStyle().makeBody(configuration: configuration)
                    .frame(minHeight: 56)
            }
        }
        .animation(Motion.snappy, value: lit)
    }
}

// MARK: - Rest banner

/// The rest between sets: the seconds left in big rolling numerals and a calm stroke that
/// drains as the rest runs out. The success tap at the end is on the live screen.
private struct RestBanner: View {
    let model: LiveSessionModel
    let end: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, Int(end.timeIntervalSince(context.date).rounded(.up)))
            let fraction = min(1, max(0, Double(left) / max(1, model.restLength)))
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        Eyebrow(text: "Rest")
                        Text(clockText(left))
                            .font(.numerals(48, relativeTo: .largeTitle).monospacedDigit())
                            .foregroundStyle(Color.ink)
                            .contentTransition(.numericText(countsDown: true))
                            .animation(reduceMotion ? nil : Motion.snappy, value: left)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Rest, \(left) seconds left")
                    Spacer(minLength: 6)
                    pill("+30 s") { model.addRest(30) }
                        .accessibilityLabel("Add 30 seconds")
                    pill("Skip") { model.skipRest() }
                        .accessibilityLabel("Skip rest")
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.ink.opacity(0.1))
                        Capsule().fill(Color.ink.opacity(0.7))
                            .frame(width: geo.size.width * fraction)
                            .animation(reduceMotion ? nil : .linear(duration: 1), value: fraction)
                    }
                }
                .frame(height: 4)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)
        }
        .accessibilityElement(children: .contain)
    }

    private func pill(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 14)
            .frame(minWidth: 44, minHeight: 44)
            .background(Color.ink.opacity(0.08), in: Capsule())
            .buttonStyle(PressScaleStyle())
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
    /// The streak before this workout, so the celebration can show it moving.
    @State private var before: StreakStatus?
    @State private var celebration: FinishCelebration.Content?

    private var painHint: String {
        guard let pain else { return "0 is no pain, 10 is the worst. Optional, and it steers the prehab." }
        if pain >= Prehab.painThreshold {
            return "Risky moves will swap automatically for a week, and prehab steps back a stage."
        }
        return pain <= Prehab.cleanPainMax ? "Good. Clean sessions move the prehab forward." : "Noted. Prehab holds where it is."
    }

    var body: some View {
        Group {
            if let celebration {
                FinishCelebration(content: celebration) { onDone(true) }
                    .transition(.opacity)
            } else {
                form
            }
        }
        .animation(Motion.snappy, value: celebration != nil)
        .presentationDetents([.large])
        .interactiveDismissDisabled(celebration != nil)
    }

    private var form: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    hero
                        .entrance(0)

                    Group {
                        SectionTitle(text: "How hard was it?")
                        NumeralTiles(range: 1...10, selection: $rpe, label: "Session RPE")
                        Text("Session RPE, 1 easy to 10 everything you had. Optional.")
                            .font(.footnote).foregroundStyle(Color.mute)
                            .padding(.top, 10)
                    }
                    .entrance(1)

                    Group {
                        SectionTitle(text: "How's the shoulder?")
                        NumeralTiles(range: 0...10, selection: $pain, label: "Shoulder pain",
                                     warnFrom: Prehab.painThreshold)
                        Text(painHint)
                            .font(.footnote).foregroundStyle(pain.map { $0 >= Prehab.painThreshold } == true ? Color.warn : Color.mute)
                            .padding(.top, 10)
                            .animation(Motion.snappy, value: pain)
                    }
                    .entrance(2)

                    Group {
                        SectionTitle(text: "Notes")
                        TextField("Anything worth remembering", text: $notes, axis: .vertical)
                            .lineLimit(3...6)
                            .padding(14)
                            .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))

                        if model.hasLiftSets {
                            SectionTitle(text: "Do it again")
                            Toggle("Save as a session in your plan", isOn: $keepAsSession.animation(Motion.snappy))
                                .font(.body.weight(.medium))
                                .tint(Color.accent)
                            if keepAsSession {
                                TextField("Session name", text: $sessionName)
                                    .padding(14)
                                    .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                                    .padding(.top, 8)
                                    .transition(.opacity)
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
                            celebrate()
                        }
                        .buttonStyle(.primary)
                        .sensoryFeedback(.success, trigger: saved)
                        .padding(.top, 28)

                        Button("Discard workout", role: .destructive) { confirmDiscard = true }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(Color.bad)
                            .padding(.top, 8)
                    }
                    .entrance(3)
                }
                .padding(Metrics.margin)
            }
            // Scrolled content passes under the bar, so fade it out there.
            .overlay(alignment: .top) {
                LinearGradient(
                    stops: [.init(color: .paper, location: 0),
                            .init(color: .paper, location: 0.7),
                            .init(color: .paper.opacity(0), location: 1)],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(height: 72)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Keep going") { onDone(false) }
                }
            }
            .onAppear {
                if before == nil { before = StreakStatus.make(store: model.store, now: .now) }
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
    }

    /// Swaps the form for the celebration, with the streak as it stands now.
    private func celebrate() {
        let now = Date.now
        let store = model.store
        let after = StreakStatus.make(store: store, now: now)
        let week = Stats(store: store).week(containing: now)
        celebration = .init(before: before ?? after, after: after,
                            weekDone: week.done, weekTarget: week.target, records: model.records())
    }

    /// The session on stone: its name, how it went in a line, and the numbers counting up.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            LiveTitle(eyebrow: model.planned.name,
                      title: model.isComplete ? "Nice and complete." : "Finishing early.")
            HStack(alignment: .top, spacing: 12) {
                ForEach(tallies, id: \.label) { t in
                    CountUp(value: t.value, label: t.label)
                }
            }
            .padding(.top, 20)
            if let note = skippedNote {
                Text(note)
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
            }
        }
        .stone(glow: model.planned.kind.glow)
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

/// A scale as round numeral tiles: RPE 1 to 10, shoulder 0 to 10. The picked one fills
/// in ink; on the shoulder, a high pick fills in the caution colour.
private struct NumeralTiles: View {
    let range: ClosedRange<Int>
    @Binding var selection: Int?
    let label: String
    var warnFrom: Int? = nil

    @ScaledMetric(relativeTo: .title3) private var side: CGFloat = 50

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: side, maximum: side + 14), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(Array(range), id: \.self) { n in
                let picked = selection == n
                let warn = warnFrom.map { n >= $0 } ?? false
                Button {
                    withAnimation(Motion.snappy) { selection = n }
                } label: {
                    Text("\(n)")
                        .font(.numerals(24, relativeTo: .title3).monospacedDigit())
                        .foregroundStyle(picked ? (warn ? Color.onAccent : Color.paper) : Color.ink)
                        .frame(width: side, height: side)
                        .background(picked ? (warn ? Color.accent : Color.ink) : Color.tint, in: Circle())
                        .scaleEffect(picked ? 1.06 : 1)
                        .contentShape(Circle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel("\(label) \(n)")
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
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
        VStack(alignment: .leading, spacing: 0) {
            Text(shown.formatted())
                .font(.numerals(48, relativeTo: .largeTitle).monospacedDigit())
                .foregroundStyle(Color.ink)
                .contentTransition(.numericText(value: Double(shown)))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(label).font(.footnote.weight(.medium)).foregroundStyle(Color.mute)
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
