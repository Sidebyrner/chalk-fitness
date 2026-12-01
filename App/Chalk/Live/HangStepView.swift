import SwiftUI
import ChalkKit

/// Repeater hangs with a running timer. The set logs itself when the timer ends;
/// stopping early logs the reps you finished.
struct HangStepView: View {
    let model: LiveSessionModel
    let block: PlannedBlock

    var body: some View {
        let proto = model.hangProtocol(block)
        let done = model.hangs()
        let planned = block.sets ?? 1
        let load = model.load(for: block)

        VStack(alignment: .leading, spacing: 0) {
            Text("\(block.edgeMm ?? 20) mm edge, \(block.grip.label)")
                .font(.subheadline).foregroundStyle(Color.mute)
            ScreenTitle(text: "Hangboard")
                .padding(.top, 2)
            if !block.notes.isEmpty {
                Text(block.notes).font(.subheadline).foregroundStyle(Color.mute).padding(.top, 6)
            }

            VStack(spacing: 14) {
                Text("Set \(min(done.count + 1, planned)) of \(planned) at \(Format.load(load, bodyweight: true).lowercased()). " + (proto.reps == 1 ? "One \(proto.hangSeconds) second hang." : "\(proto.hangSeconds) seconds on, \(proto.restSeconds) off, \(proto.reps) hangs."))
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .multilineTextAlignment(.center)

                if model.isHanging && model.hangBlockId == block.id, let started = model.hangStartedAt {
                    TimelineView(.periodic(from: started, by: 0.25)) { context in
                        HangDial(proto: proto, phase: proto.phase(atElapsed: context.date.timeIntervalSince(started)))
                    }
                    Button("Stop the set") { model.stopHang(block) }
                        .buttonStyle(.secondary)
                    Button("Cancel without logging") { model.cancelHang() }
                        .font(.footnote).foregroundStyle(Color.mute)
                        .frame(minHeight: 44)
                } else {
                    BigStepper(value: Format.load(load, bodyweight: true), caption: "Load",
                               decrement: { model.hangLoad[block.id] = load - 5 },
                               increment: { model.hangLoad[block.id] = load + 5 },
                               decrementLabel: "Less load", incrementLabel: "More load")
                    HangDial(proto: proto, phase: .prep(secondsLeft: proto.prepSeconds))
                        .opacity(0.5)
                    Button(done.count >= planned ? "Start an extra set" : "Start set \(done.count + 1)") { model.startHang(block) }
                        .buttonStyle(.primary)
                }
            }
            .frame(maxWidth: .infinity)
            .card(padding: 20)
            .padding(.top, 16)

            if let last = model.lastHangSummary(block) {
                Text(last).font(.subheadline).foregroundStyle(Color.mute).padding(.top, 12)
            }

            if !done.isEmpty {
                SectionTitle(text: "Done")
                VStack(spacing: 0) {
                    ForEach(Array(done.enumerated()), id: \.element.id) { i, hang in
                        if i > 0 { Divider().overlay(Color.line) }
                        HStack {
                            Text("Set \(i + 1)").font(.body.weight(.semibold))
                            Spacer()
                            Text("\(Format.load(hang.loadLb, bodyweight: true)), \(hang.repsDone) of \(hang.repsPlanned)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(hang.repsDone >= hang.repsPlanned ? Color.ink : Color.warn)
                        }
                        .padding(.vertical, 10)
                        .contextMenu {
                            Button("Delete set", systemImage: "trash", role: .destructive) { model.delete(hang) }
                        }
                    }
                }
                .card()
            }
        }
    }
}

private struct HangDial: View {
    let proto: HangProtocol
    let phase: HangProtocol.Phase

    var body: some View {
        VStack(spacing: 8) {
            Text(word)
                .font(.headline)
                .foregroundStyle(phaseColor)
            Text(number)
                .font(.system(size: 84, weight: .bold).monospacedDigit())
                .foregroundStyle(Color.ink)
                .contentTransition(.numericText(countsDown: true))
                .minimumScaleFactor(0.5)
            HStack(spacing: 6) {
                ForEach(0..<proto.reps, id: \.self) { rep in
                    Capsule()
                        .fill(rep < phase.completedReps(of: proto.reps) ? Color.ink : Color.line)
                        .frame(width: 26, height: 8)
                }
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: phaseKey)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(word), \(number)")
    }

    private var word: String {
        switch phase {
        case .prep: "Get ready"
        case .hang(let rep, _): "Hang \(rep)"
        case .rest: "Rest"
        case .done: "Set done"
        }
    }

    private var number: String {
        switch phase {
        case .prep(let s), .hang(_, let s), .rest(_, let s): "\(s)"
        case .done: "✓"
        }
    }

    private var phaseColor: Color {
        switch phase {
        case .hang: .accent
        case .done: .good
        default: .mute
        }
    }

    /// Changes only when the phase itself changes, so the haptic fires once per switch.
    private var phaseKey: String {
        switch phase {
        case .prep: "prep"
        case .hang(let rep, _): "hang\(rep)"
        case .rest(let rep, _): "rest\(rep)"
        case .done: "done"
        }
    }
}
