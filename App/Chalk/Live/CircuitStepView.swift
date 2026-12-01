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
            Text([subtitle, block.targetGrade.map { "around \($0)" }].compactMap { $0 }.joined(separator: ", "))
                .font(.subheadline).foregroundStyle(Color.mute)
            ScreenTitle(text: block.circuitTitle)
                .padding(.top, 2)
            if !block.notes.isEmpty {
                Text(block.notes).font(.subheadline).foregroundStyle(Color.mute).padding(.top, 6)
            }

            VStack(spacing: 14) {
                if circuit.style == .rounds {
                    roundsCounter(logged: climbs.count)
                } else {
                    clock
                }
                gradeAndLog
            }
            .frame(maxWidth: .infinity)
            .card(padding: 20)
            .padding(.top, 16)
            .sensoryFeedback(.impact(weight: .light), trigger: logged)

            if !climbs.isEmpty {
                let sent = climbs.filter(\.sent).count
                Text("\(climbs.count) logged, \(sent) sent.")
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .padding(.top, 12)
                SectionTitle(text: "This circuit")
                VStack(spacing: 0) {
                    ForEach(Array(climbs.reversed().enumerated()), id: \.element.id) { i, climb in
                        if i > 0 { Divider().overlay(Color.line) }
                        ClimbRow(climb: climb)
                            .padding(.vertical, 10)
                            .contextMenu {
                                Button("Delete climb", systemImage: "trash", role: .destructive) { model.delete(climb) }
                            }
                    }
                }
                .card()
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
        VStack(spacing: 8) {
            Text(p.finished ? "Circuit done" : "Round \(p.round) of \(circuit.rounds)")
                .font(.headline).foregroundStyle(p.finished ? Color.good : Color.mute)
            Text(p.finished ? "✓" : "Problem \(p.problem) of \(circuit.perRound)")
                .font(.system(size: 40, weight: .bold).monospacedDigit())
                .foregroundStyle(Color.ink)
                .minimumScaleFactor(0.5)
            HStack(spacing: 12) {
                ForEach(0..<circuit.rounds, id: \.self) { r in
                    HStack(spacing: 4) {
                        ForEach(0..<circuit.perRound, id: \.self) { i in
                            Capsule()
                                .fill(r * circuit.perRound + i < logged ? Color.ink : Color.line)
                                .frame(maxWidth: 22, minHeight: 8, maxHeight: 8)
                        }
                    }
                }
            }
            if p.roundDone && !p.finished {
                Text("Rest \(Format.duration(seconds: circuit.roundRestSeconds)) before round \(p.round). The timer is running.")
                    .font(.footnote).foregroundStyle(Color.mute)
                    .multilineTextAlignment(.center)
            }
        }
        .accessibilityElement(children: .combine)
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

    private var gradeAndLog: some View {
        VStack(spacing: 10) {
            BigStepper(value: grade, caption: "Grade",
                       decrement: { grade = Grades.step(grade, by: -1, in: discipline.gradeSystem) },
                       increment: { grade = Grades.step(grade, by: 1, in: discipline.gradeSystem) },
                       decrementLabel: "Easier grade", incrementLabel: "Harder grade")
            HStack(spacing: 10) {
                Button("Sent") { log(sent: true) }
                    .buttonStyle(.primary)
                Button("Fell") { log(sent: false) }
                    .buttonStyle(.secondary)
            }
        }
    }

    private func setUp() {
        guard !ready else { return }
        ready = true
        grade = model.climbs(in: block).last?.gradeLabel
            ?? block.targetGrade.flatMap { Grades.index(of: $0, in: discipline.gradeSystem) != nil ? $0 : nil }
            ?? Grades.defaultLabel(discipline.gradeSystem)
    }

    private func log(sent: Bool) {
        model.logClimb(discipline: discipline, grade: grade, attempts: 1, sent: sent, block: block)
        logged += 1
    }
}

/// The clock for on-the-minute and timed circuits: the phase, the seconds left in it and
/// one mark per interval of the round.
private struct CircuitDial: View {
    let circuit: Circuit
    let phase: Circuit.Phase

    var body: some View {
        VStack(spacing: 8) {
            Text(word).font(.headline).foregroundStyle(phase.isWork ? Color.accent : (phase == .done ? Color.good : Color.mute))
            Text(number)
                .font(.system(size: 72, weight: .bold).monospacedDigit())
                .foregroundStyle(Color.ink)
                .contentTransition(.numericText(countsDown: true))
                .minimumScaleFactor(0.5)
            if circuit.perRound > 1 {
                HStack(spacing: 6) {
                    ForEach(1...circuit.perRound, id: \.self) { i in
                        Capsule().fill(i < current ? Color.ink : (i == current && phase.isWork ? Color.accent : Color.line))
                            .frame(maxWidth: 22, minHeight: 8, maxHeight: 8)
                    }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: key)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(word), \(number)")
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
            s >= 60 ? String(format: "%d:%02d", s / 60, s % 60) : "\(s)"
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
