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
        let hanging = model.isHanging && model.hangBlockId == block.id

        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                LiveTitle(eyebrow: "\(block.edgeMm ?? 20) mm edge, \(block.grip.label)",
                          title: "Hangboard",
                          notes: block.notes)

                Text("Set \(min(done.count + 1, planned)) of \(planned) at \(Format.load(load, bodyweight: true).lowercased()). " + (proto.reps == 1 ? "One \(proto.hangSeconds) second hang." : "\(proto.hangSeconds) seconds on, \(proto.restSeconds) off, \(proto.reps) hangs."))
                    .font(.display(20, relativeTo: .title3))
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)

                VStack(spacing: 16) {
                    if hanging, let started = model.hangStartedAt {
                        TimelineView(.periodic(from: started, by: 0.25)) { context in
                            HangDial(proto: proto, phase: proto.phase(atElapsed: context.date.timeIntervalSince(started)))
                        }
                        Button("Stop the set") { model.stopHang(block) }
                            .buttonStyle(.secondary)
                        Button("Cancel without logging") { model.cancelHang() }
                            .font(.footnote.weight(.medium)).foregroundStyle(Color.mute)
                            .frame(minHeight: 44)
                    } else {
                        HangDial(proto: proto, phase: .prep(secondsLeft: proto.prepSeconds))
                            .opacity(0.5)
                        BigStepper(value: Format.load(load, bodyweight: true), caption: "Load",
                                   decrement: { model.hangLoad[block.id] = load - 5 },
                                   increment: { model.hangLoad[block.id] = load + 5 },
                                   decrementLabel: "Less load", incrementLabel: "More load")
                        Button(done.count >= planned ? "Start an extra set" : "Start set \(done.count + 1)") { model.startHang(block) }
                            .buttonStyle(.primary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
            }
            .stone(glow: Glow.climb, padding: 20)
            .sensoryFeedback(.impact(weight: .medium), trigger: hanging) { _, now in now }

            if let last = model.lastHangSummary(block) {
                Text(last)
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                    .padding(.horizontal, 4)
            }

            if !done.isEmpty {
                SectionTitle(text: "Done", trailing: "\(done.count) of \(planned)")
                VStack(spacing: 0) {
                    ForEach(Array(done.enumerated()), id: \.element.id) { i, hang in
                        if i > 0 { Rectangle().fill(Color.line).frame(height: 1) }
                        let full = hang.repsDone >= hang.repsPlanned
                        HStack(spacing: 14) {
                            StatusMark(done: full, size: 28)
                            Text("Set \(i + 1)").font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                            Spacer()
                            Text("\(Format.load(hang.loadLb, bodyweight: true)), \(hang.repsDone) of \(hang.repsPlanned)")
                                .font(.subheadline.weight(.medium).monospacedDigit())
                                .foregroundStyle(full ? Color.ink.opacity(0.8) : Color.warn)
                        }
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .combine)
                        .contextMenu {
                            Button("Delete set", systemImage: "trash", role: .destructive) { model.delete(hang) }
                        }
                    }
                }
                .card(padding: 16)
            }
        }
    }
}

/// The hang clock: a ring draining through the phase, amber while you hang; the phase
/// word and the seconds in big numerals; one chalk mark per hang under it.
private struct HangDial: View {
    let proto: HangProtocol
    let phase: HangProtocol.Phase

    @ScaledMetric(relativeTo: .largeTitle) private var side: CGFloat = 230

    var body: some View {
        VStack(spacing: 14) {
            PhaseRing(fraction: fraction, color: ringColor) {
                VStack(spacing: 0) {
                    Text(word)
                        .font(.headline)
                        .foregroundStyle(wordColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if case .done = phase {
                        ChalkTick(on: true, color: .good, size: 60, lineWidth: 6)
                            .padding(.top, 6)
                    } else {
                        Text(number)
                            .font(.numerals(88, relativeTo: .largeTitle).monospacedDigit())
                            .foregroundStyle(Color.ink)
                            .contentTransition(.numericText(countsDown: true))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                }
            }
            .frame(width: min(side, 320), height: min(side, 320))
            ChalkDashes(count: proto.reps, done: phase.completedReps(of: proto.reps), current: currentRep, width: 24)
                .frame(maxWidth: CGFloat(proto.reps) * 30)
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: phaseKey)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phase == .done ? word : "\(word), \(number)")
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

    /// The hang in progress, drawn in amber.
    private var currentRep: Int? {
        if case .hang(let rep, _) = phase { return rep - 1 }
        return nil
    }

    /// The share of this phase still to run.
    private var fraction: Double {
        func share(_ left: Int, _ length: Int) -> Double { length > 0 ? Double(left) / Double(length) : 1 }
        switch phase {
        case .prep(let s): return share(s, proto.prepSeconds)
        case .hang(_, let s): return share(s, proto.hangSeconds)
        case .rest(_, let s): return share(s, proto.restSeconds)
        case .done: return 1
        }
    }

    private var ringColor: Color {
        switch phase {
        case .hang: .accent
        case .done: .good
        default: Color.ink.opacity(0.45)
        }
    }

    private var wordColor: Color {
        switch phase {
        case .hang: .accentText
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
