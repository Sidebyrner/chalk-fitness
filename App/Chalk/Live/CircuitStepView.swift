import SwiftUI
import ChalkKit

/// A climbing circuit (ADAPTATION.md section 13). Self-paced rounds count problems as you
/// log them and start the rest timer between rounds; on-the-minute and timed circuits run
/// a clock, and you log problems as you go.
struct CircuitStepView: View {
    let model: LiveSessionModel
    let block: PlannedBlock

    @State private var grade = "V2"
    @State private var ready = false
    @State private var logged = 0

    private var circuit: Circuit { block.circuit }
    private var discipline: ClimbDiscipline { block.targetGrade.map { $0.hasPrefix("5.") } == true ? .topRope : .boulder }

    var body: some View {
        let climbs = model.climbs(in: block)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                LiveTitle(eyebrow: [subtitle, block.targetGrade.map { "around \($0)" }].compactMap { $0 }.joined(separator: ", "),
                          title: block.circuitTitle,
                          notes: block.notes)

                VStack(spacing: 16) {
                    if circuit.style == .rounds {
                        roundsCounter(logged: climbs.count)
                    } else {
                        clock
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 20)

                GradeStepper(grade: grade,
                             easier: { grade = Grades.step(grade, by: -1, in: discipline.gradeSystem) },
                             harder: { grade = Grades.step(grade, by: 1, in: discipline.gradeSystem) })
                    .padding(.top, 18)

                ButtonPair {
                    Button("Sent") { log(sent: true) }
                        .buttonStyle(.primary)
                    Button("Fell") { log(sent: false) }
                        .buttonStyle(.secondary)
                }
                .padding(.top, 16)
            }
            .stone(glow: Glow.climb, padding: 20)
            .sensoryFeedback(.impact(weight: .light), trigger: logged)

            if !climbs.isEmpty {
                let sent = climbs.filter(\.sent).count
                Text("\(climbs.count) logged, \(sent) sent.")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.ink.opacity(0.8))
                    .padding(.top, 16)
                    .padding(.horizontal, 4)
                SectionTitle(text: "This circuit")
                ClimbList(climbs: Array(climbs.reversed())) { model.delete($0) }
            }
        }
        .onAppear(perform: setUp)
    }

    /// The line above the title, without repeating it.
    private var subtitle: String {
        guard circuit.style == .rounds else { return block.circuitLine }
        return circuit.rounds > 1 && circuit.roundRestSeconds > 0
            ? "Back to back, \(Format.duration(seconds: circuit.roundRestSeconds)) between rounds"
            : "Back to back"
    }

    // MARK: Rounds

    @ViewBuilder private func roundsCounter(logged: Int) -> some View {
        let p = circuit.position(logged: logged)
        VStack(spacing: 10) {
            Text(p.finished ? "Circuit done" : "Round \(p.round) of \(circuit.rounds)")
                .font(.headline)
                .foregroundStyle(p.finished ? Color.good : Color.mute)
            if p.finished {
                ChalkTick(on: true, color: .good, size: 64, lineWidth: 6)
                    .frame(height: 80)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Problem").font(.display(22, relativeTo: .title3)).foregroundStyle(Color.ink)
                    Text("\(p.problem)")
                        .font(.numerals(80, relativeTo: .largeTitle).monospacedDigit())
                        .foregroundStyle(Color.ink)
                        .contentTransition(.numericText())
                        .animation(Motion.snappy, value: p.problem)
                    Text("of \(circuit.perRound)").font(.display(22, relativeTo: .title3)).foregroundStyle(Color.mute)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            }
            FlowRow(spacing: 14) {
                ForEach(0..<circuit.rounds, id: \.self) { r in
                    let base = r * circuit.perRound
                    let current = p.finished || p.roundDone ? nil : (logged >= base && logged < base + circuit.perRound ? logged - base : nil)
                    ChalkDashes(count: circuit.perRound, done: max(0, min(circuit.perRound, logged - base)),
                                current: current, width: 20, seed: UInt64(r + 1) &* 131)
                        .frame(width: CGFloat(circuit.perRound) * 26)
                }
            }
            if p.roundDone && !p.finished {
                Text("Rest \(Format.duration(seconds: circuit.roundRestSeconds)) before round \(p.round). The timer is running.")
                    .font(.footnote).foregroundStyle(Color.mute)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(p.finished ? "Circuit done" : "Round \(p.round) of \(circuit.rounds), problem \(p.problem) of \(circuit.perRound)")
    }

    // MARK: Clock

    @ViewBuilder private var clock: some View {
        if model.circuitBlockId == block.id, let started = model.circuitStartedAt {
            TimelineView(.periodic(from: started, by: 0.25)) { context in
                CircuitDial(circuit: circuit, phase: circuit.phase(atElapsed: context.date.timeIntervalSince(started)))
            }
            Button("Stop the circuit") { model.stopCircuit() }
                .buttonStyle(.secondary)
        } else {
            CircuitDial(circuit: circuit, phase: .prep(secondsLeft: circuit.prepSeconds))
                .opacity(0.5)
            Text("About \(circuit.estimatedMinutes) minutes on the clock.")
                .font(.footnote).foregroundStyle(Color.mute)
            Button("Start the clock") { model.startCircuit(block) }
                .buttonStyle(.primary)
        }
    }

    // MARK: Logging

    private func setUp() {
        guard !ready else { return }
        ready = true
        grade = model.climbs(in: block).last?.gradeLabel
            ?? block.targetGrade.flatMap { Grades.index(of: $0, in: discipline.gradeSystem) != nil ? $0 : nil }
            ?? Grades.defaultLabel(discipline.gradeSystem)
    }

    private func log(sent: Bool) {
        withAnimation(Motion.snappy) {
            model.logClimb(discipline: discipline, grade: grade, attempts: 1, sent: sent, block: block)
        }
        logged += 1
    }
}

/// The clock for on-the-minute and timed circuits: a ring draining through the phase, the
/// phase word and the seconds left in big numerals, and one chalk mark per interval of the
/// round. Amber while you climb.
private struct CircuitDial: View {
    let circuit: Circuit
    let phase: Circuit.Phase

    @ScaledMetric(relativeTo: .largeTitle) private var side: CGFloat = 230

    var body: some View {
        VStack(spacing: 14) {
            PhaseRing(fraction: fraction, color: ringColor) {
                VStack(spacing: 2) {
                    Text(word)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(phase.isWork ? Color.accentText : (phase == .done ? Color.good : Color.mute))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    if phase == .done {
                        ChalkTick(on: true, color: .good, size: 56, lineWidth: 6)
                    } else {
                        Text(number)
                            .font(.numerals(72, relativeTo: .largeTitle).monospacedDigit())
                            .foregroundStyle(Color.ink)
                            .contentTransition(.numericText(countsDown: true))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                }
            }
            .frame(width: min(side, 320), height: min(side, 320))
            if circuit.perRound > 1 {
                ChalkDashes(count: circuit.perRound, done: max(0, current - 1),
                            current: phase.isWork ? current - 1 : nil, width: 22)
                    .frame(width: CGFloat(circuit.perRound) * 28)
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: key)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(word), \(phase == .done ? "" : number)")
    }

    private var ringColor: Color {
        if phase.isWork { return .accent }
        if phase == .done { return .good }
        return Color.ink.opacity(0.45)
    }

    /// The share of this phase still to run.
    private var fraction: Double {
        func share(_ left: Int, _ length: Int) -> Double { length > 0 ? Double(left) / Double(length) : 1 }
        switch phase {
        case .prep(let s): return share(s, circuit.prepSeconds)
        case .work(_, _, let s): return share(s, circuit.workSeconds)
        case .rest(_, _, let s): return share(s, circuit.restSeconds)
        case .roundRest(_, let s): return share(s, circuit.roundRestSeconds)
        case .done: return 1
        }
    }

    private var current: Int {
        switch phase {
        case .work(_, let item, _): item
        case .rest(_, let item, _): item + 1
        case .roundRest, .done: circuit.perRound + 1
        case .prep: 0
        }
    }

    private var word: String {
        switch phase {
        case .prep: "Get ready"
        case .work(let round, let item, _):
            circuit.style == .everyInterval ? "Round \(round), problem \(item)" : (circuit.perRound == 1 ? "Round \(round), climb" : "Round \(round), climb \(item)")
        case .rest: "Rest"
        case .roundRest(let round, _): "Rest after round \(round)"
        case .done: "Circuit done"
        }
    }

    private var number: String {
        switch phase {
        case .prep(let s), .work(_, _, let s), .rest(_, _, let s), .roundRest(_, let s):
            clockText(s)
        case .done: "✓"
        }
    }

    private var key: String {
        switch phase {
        case .prep: "prep"
        case .work(let r, let i, _): "w\(r)-\(i)"
        case .rest(let r, let i, _): "r\(r)-\(i)"
        case .roundRest(let r, _): "rr\(r)"
        case .done: "done"
        }
    }
}
