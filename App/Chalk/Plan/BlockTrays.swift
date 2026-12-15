import SwiftUI
import ChalkKit

// What opens under a climbing, hangboard or circuit block in the session builder. Like
// the move tray, every change saves at once through `edit`, so the length follows.

/// Duplicate and Remove, at the foot of a tray.
struct TrayActions: View {
    let duplicate: () -> Void
    let remove: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Button(action: duplicate) {
                Label("Duplicate", systemImage: "plus.square.on.square")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.ink)
            .background(Color.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Button(role: .destructive, action: remove) {
                Label("Remove", systemImage: "trash")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.bad)
            .background(Color.badTint.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .font(.subheadline.weight(.semibold))
    }
}

/// A labelled menu for a long list of choices, such as grades.
struct TrayMenuRow<Value: Hashable>: View {
    let title: String
    let options: [Value]
    let selection: Value
    let label: (Value) -> String
    let choose: (Value) -> Void

    var body: some View {
        HStack {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Color.ink)
            Spacer(minLength: 8)
            Picker(title, selection: Binding(get: { selection }, set: { choose($0) })) {
                ForEach(options, id: \.self) { Text(label($0)).tag($0) }
            }
            .labelsHidden()
            .tint(Color.accentText)
        }
        .touchHeight()
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// A caption under a tray's controls.
struct TrayNote: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color.mute)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A grade to aim at, or none.
private struct GradeRow: View {
    let block: PlannedBlock
    let system: GradeSystem
    let edit: (() -> Void) -> Void

    var body: some View {
        TrayMenuRow(title: "Grade", options: [""] + Grades.labels(system), selection: block.targetGrade ?? "",
                    label: { $0.isEmpty ? "No target" : $0 }) { value in
            edit { block.targetGrade = value.isEmpty ? nil : value }
        }
    }
}

private func intBinding(_ block: PlannedBlock, _ keyPath: ReferenceWritableKeyPath<PlannedBlock, Int?>, default value: Int,
                        edit: @escaping (() -> Void) -> Void) -> Binding<Int> {
    Binding(get: { block[keyPath: keyPath] ?? value },
            set: { new in edit { block[keyPath: keyPath] = new } })
}

// MARK: Climbing

/// A climbing block's target: a grade and how long.
struct ClimbTray: View {
    let block: PlannedBlock
    let edit: (() -> Void) -> Void
    let duplicate: () -> Void
    let remove: () -> Void

    private static let minutes = [20, 30, 45, 60, 90]

    private var defaultMinutes: Int { block.type == .openClimb ? 60 : SessionEstimate.defaultClimbMinutes }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if block.type != .openClimb {
                GradeRow(block: block, system: block.type == .routes ? .yds : .vScale, edit: edit)
            }
            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "How long")
                TrayPills(options: Self.minutes, selection: block.targetMinutes ?? defaultMinutes,
                          label: { Format.minutes($0) }) { value in edit { block.targetMinutes = value } }
                TrayStepper(title: "Exactly", value: intBinding(block, \.targetMinutes, default: defaultMinutes, edit: edit),
                            range: 5...180, step: 5, format: { Format.minutes($0) })
            }
            if let note { TrayNote(text: note) }
            TrayActions(duplicate: duplicate, remove: remove)
        }
    }

    private var note: String? {
        switch block.type {
        case .limitBoulder: "Sections of 3 to 5 moves, a grade or two above your max. Rest 3 to 5 minutes between goes, and stop when they get worse."
        case .openClimb: "Climb what you like and log each climb."
        default: nil
        }
    }
}

// MARK: Hangboard

/// A hangboard protocol: edge, grip, load, and the hang and rest clock.
struct HangTray: View {
    let block: PlannedBlock
    let edit: (() -> Void) -> Void
    let apply: (HangPreset) -> Void
    let duplicate: () -> Void
    let remove: () -> Void

    private static let edges = [15, 18, 20, 25]

    var body: some View {
        let preset = HangPreset.matching(block)
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Protocol")
                TrayPills(options: HangPreset.all, selection: preset, label: { $0.name }) { apply($0) }
                if let preset { TrayNote(text: preset.note) }
            }
            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Edge")
                TrayPills(options: Self.edges, selection: block.edgeMm ?? 20, label: { "\($0) mm" }) { value in
                    edit { block.edgeMm = value }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Grip")
                TrayPills(options: Grip.allCases, selection: block.grip,
                          label: { $0.label.prefix(1).uppercased() + $0.label.dropFirst() }) { value in
                    edit { block.gripRaw = value.rawValue }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                TrayStepper(title: "Load", value: Binding(
                    get: { Int((block.loadLb ?? 0).rounded()) },
                    set: { value in edit { block.loadLb = Double(value) } }),
                            range: -60...120, step: 5, format: { Format.load(Double($0), bodyweight: true) })
                if (block.loadLb ?? 0) > 0 {
                    TrayNote(text: "Added weight is for advanced climbers. Below that, bodyweight or less does the job.")
                }
            }
            TrayStepper(title: "Hang", value: intBinding(block, \.hangSeconds, default: 7, edit: edit), range: 3...30,
                        format: { "\($0) sec" })
            TrayStepper(title: "Hangs a set", value: intBinding(block, \.reps, default: 6, edit: edit), range: 1...12)
            if (block.reps ?? 6) > 1 {
                TrayStepper(title: "Rest between hangs", value: intBinding(block, \.restSeconds, default: 3, edit: edit),
                            range: 0...60, format: { "\($0) sec" })
            }
            TrayStepper(title: "Sets", value: intBinding(block, \.sets, default: 4, edit: edit), range: 1...10)
            TrayStepper(title: "Rest between sets", value: intBinding(block, \.setRestSeconds, default: 180, edit: edit),
                        range: 30...600, step: 15, format: { Format.duration(seconds: $0) })
            TrayActions(duplicate: duplicate, remove: remove)
        }
    }
}

// MARK: Circuit

/// A climbing circuit: one tap for a known shape, then every number to adjust.
struct CircuitTray: View {
    let block: PlannedBlock
    let edit: (() -> Void) -> Void
    let apply: (CircuitPreset) -> Void
    let duplicate: () -> Void
    let remove: () -> Void

    var body: some View {
        let circuit = block.circuit
        let preset = CircuitPreset.matching(circuit)
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Start from")
                TrayPills(options: CircuitPreset.all, selection: preset, label: { $0.name }) { apply($0) }
                TrayNote(text: preset?.note ?? "Your own circuit.")
            }
            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "How it runs")
                TrayPills(options: CircuitStyle.allCases, selection: circuit.style, label: { $0.label }) { value in
                    edit { block.circuitRaw = value.rawValue }
                }
                TrayNote(text: styleNote(circuit.style))
            }
            GradeRow(block: block, system: .vScale, edit: edit)
            TrayStepper(title: "Rounds", value: intBinding(block, \.sets, default: 4, edit: edit), range: 1...12)
            TrayStepper(title: circuit.style == .timed ? "Intervals a round" : "Problems a round",
                        value: intBinding(block, \.reps, default: 4, edit: edit), range: 1...30)
            if circuit.style != .rounds {
                TrayStepper(title: circuit.style == .everyInterval ? "Every" : "Climb for",
                            value: intBinding(block, \.hangSeconds, default: 60, edit: edit),
                            range: 15...3600, step: circuit.workSeconds >= 300 ? 60 : 15,
                            format: { Format.duration(seconds: $0) })
            }
            if circuit.style == .timed && circuit.perRound > 1 {
                TrayStepper(title: "Rest between", value: intBinding(block, \.restSeconds, default: 60, edit: edit),
                            range: 0...900, step: 15, format: { Format.duration(seconds: $0) })
            }
            if circuit.rounds > 1 {
                TrayStepper(title: "Rest between rounds", value: intBinding(block, \.setRestSeconds, default: 240, edit: edit),
                            range: 0...1200, step: 30, format: { Format.duration(seconds: $0) })
            }
            TrayActions(duplicate: duplicate, remove: remove)
        }
    }

    private func styleNote(_ style: CircuitStyle) -> String {
        switch style {
        case .rounds: "Climb the round's problems back to back, then rest."
        case .everyInterval: "Start a problem at the top of each interval; what's left is rest."
        case .timed: "Climb and rest on the clock."
        }
    }
}
