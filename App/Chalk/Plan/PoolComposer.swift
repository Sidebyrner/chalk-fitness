import SwiftUI
import ChalkKit

// The pool in the session builder. Swim blocks in a row are one pool session (they make
// one checklist after the lifting), so the builder shows them under one "Pool" header,
// set by set, each opening in place. A whole swim from SWIMMING.md §7 is one tap.

/// Several on or off choices, such as the gear for a set.
struct TrayToggles<Value: Hashable>: View {
    let options: [Value]
    let selected: [Value]
    let label: (Value) -> String
    let toggle: (Value) -> Void

    var body: some View {
        FlowRow(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let on = selected.contains(option)
                Button {
                    withAnimation(Motion.snappy) { toggle(option) }
                } label: {
                    HStack(spacing: 5) {
                        if on { Image(systemName: "checkmark").font(.caption.weight(.bold)) }
                        Text(label(option))
                    }
                }
                .buttonStyle(.plain)
                .font(.subheadline.weight(on ? .semibold : .medium))
                .foregroundStyle(on ? Color.paper : Color.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .contentShape(Capsule())
                .background(on ? Color.ink : Color.tint, in: Capsule())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }
}

enum PoolText {
    static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    /// One set, as the pool list shows it: "6 × 50 catch-up, 20 s rest".
    static func line(_ set: SwimSet) -> String {
        guard set.stroke == .drill, let drill = set.drill.flatMap(SwimDrill.named) else { return capitalized(set.summary) }
        let amount = set.reps > 1 ? "\(set.reps) × \(set.distanceM)" : "\(set.distanceM)"
        let rest = set.reps > 1 && set.restSeconds > 0 ? ", \(set.restSeconds) s rest" : ""
        return "\(amount) \(drill.name.lowercased())\(rest)"
    }
}

/// One swim set, closed: its part of the swim and what to swim.
struct SwimSetSummary: View {
    let set: SwimSet
    let open: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the largest sizes the metres move under the line so the line keeps the width.
        let stacked = typeSize.isAccessibilitySize
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(set.role.label)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.swim)
                Text(PoolText.line(set))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.numericText())
                    .animation(Motion.snappy, value: PoolText.line(set))
                if stacked { metres }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !stacked { metres }
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.mute)
                .rotationEffect(.degrees(open ? 180 : 0))
                .accessibilityHidden(true)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var metres: some View {
        Text(SwimText.metres(set.metres))
            .font(.subheadline.weight(.medium).monospacedDigit())
            .foregroundStyle(Color.mute)
    }
}

/// Everything about one swim set: what part of the swim it is, the stroke or drill, how
/// many and how far, the rest, the effort and the gear.
struct SwimSetTray: View {
    let block: PlannedBlock
    let edit: (() -> Void) -> Void
    let duplicate: () -> Void
    let remove: () -> Void

    private static let distances = [25, 50, 100, 200, 400]
    private static let rests = [0, 15, 20, 30, 40]

    /// The drill's page, opened from the drill row.
    @State private var drillDetail: SwimDrill?

    private var set: SwimSet { block.swimSet ?? SwimSet(role: .main, distanceM: 200) }

    /// Writes the whole set back, so its fields stay in step.
    private func change(_ update: @escaping (inout SwimSet) -> Void) {
        edit {
            var new = set
            update(&new)
            block.swimSet = new
        }
    }

    var body: some View {
        let set = set
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Part of the swim")
                TrayPills(options: SwimRole.allCases, selection: set.role, label: { $0.label }) { role in
                    change { s in
                        s.role = role
                        // The part brings its usual stroke with it.
                        if role == .drill, s.stroke != .drill { s.stroke = .drill; s.drill = s.drill ?? "catch-up" }
                        if role == .kick, s.stroke != .kick { s.stroke = .kick }
                        if role == .test { s.effort = .test }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Stroke")
                TrayPills(options: SwimStroke.allCases, selection: set.stroke,
                          label: { PoolText.capitalized($0.label) }) { stroke in
                    change { s in
                        s.stroke = stroke
                        if stroke == .drill { s.drill = s.drill ?? "catch-up" } else { s.drill = nil }
                    }
                }
                if set.stroke == .drill {
                    TrayMenuRow(title: "Drill", options: SwimDrill.all.map(\.id), selection: set.drill ?? "catch-up",
                                label: { SwimDrill.named($0)?.name ?? $0 }) { id in
                        change { $0.drill = id }
                    }
                    if let drill = SwimDrill.named(set.drill ?? "catch-up") { drillLink(drill) }
                }
            }

            TrayStepper(title: "Repeats", value: Binding(
                get: { set.reps }, set: { value in change { $0.reps = value } }), range: 1...40)

            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: set.reps > 1 ? "Metres each" : "Metres", trailing: set.reps > 1 ? "\(SwimText.metres(set.metres)) in all" : nil)
                TrayPills(options: Self.distances, selection: set.distanceM, label: { "\($0)" }) { value in
                    change { $0.distanceM = value }
                }
                TrayStepper(title: "Exactly", value: Binding(
                    get: { set.distanceM }, set: { value in change { $0.distanceM = value } }),
                            range: 25...3000, step: 25, format: { "\($0) m" })
            }

            if set.reps > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    TrayLabel(text: "Rest after each")
                    TrayPills(options: Self.rests, selection: set.restSeconds,
                              label: { $0 == 0 ? "None" : "\($0) s" }) { value in change { $0.restSeconds = value } }
                }
            }

            if set.stroke != .drill {
                VStack(alignment: .leading, spacing: 8) {
                    TrayLabel(text: "Effort")
                    TrayPills(options: SwimEffort.allCases, selection: set.effort,
                              label: { PoolText.capitalized($0.label) }) { value in change { $0.effort = value } }
                    TrayNote(text: effortNote(set.effort))
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Gear")
                TrayToggles(options: SwimGear.allCases, selected: set.gear,
                            label: { PoolText.capitalized($0.label) }) { gear in
                    change { s in
                        if s.gear.contains(gear) { s.gear.removeAll { $0 == gear } } else { s.gear.append(gear) }
                    }
                }
                if set.gear.contains(where: \.loadsShoulder) {
                    TrayNote(text: "Paddles and the pull buoy load the shoulder. They come off on a hard upper-body day and while the shoulder is flagged.")
                }
            }

            TextField("A note for this set", text: Binding(
                get: { block.notes }, set: { value in edit { block.notes = value } }), axis: .vertical)
                .font(.subheadline)
                .foregroundStyle(Color.ink.opacity(0.8))
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Color.tint.opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            TrayActions(duplicate: duplicate, remove: remove)
        }
        .sheet(item: $drillDetail) { drill in
            NavigationStack { SwimDrillDetailView(drill: drill, showsDone: true, showsActions: false) }
        }
    }

    /// The drill's swimmer and purpose, opening its page: cues, faults and your history.
    private func drillLink(_ drill: SwimDrill) -> some View {
        Button { drillDetail = drill } label: {
            HStack(alignment: .top, spacing: 12) {
                SwimDrillThumbnail(drill: drill, size: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text(drill.purpose)
                        .font(.footnote)
                        .foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("How it's done")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.accentText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens how \(drill.inlineName) is done")
    }

    private func effortNote(_ effort: SwimEffort) -> String {
        switch effort {
        case .easy: "You could talk. About 3 of 10."
        case .steady: "Comfortable but working. About 5 of 10."
        case .css: "Hard but even, the pace you could hold for about 1500 m. About 7 of 10."
        case .fast: "Short and quick with full recovery. About 9 of 10."
        case .test: "As fast as you can hold evenly for the distance."
        }
    }
}
