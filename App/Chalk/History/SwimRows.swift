import SwiftUI
import ChalkKit

// Swim rows and the swim editor, shared by the pool step, quick entry and History on
// iPhone and Mac.

/// A logged swim: what was swum, then the time and pace if the watch gave one.
struct SwimLogRow: View {
    let swim: SwimLog

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(amount).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                if let detail { Text(detail).font(.footnote).foregroundStyle(Color.mute) }
            }
            Spacer(minLength: 8)
            if let time = SwimText.time(swim.seconds) {
                Text(time).font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var amount: String {
        let reps = swim.reps > 1 ? "\(swim.reps) × \(swim.distanceM)" : "\(swim.distanceM)"
        return "\(reps) m \(swim.stroke.label)"
    }

    private var detail: String? {
        var parts: [String] = []
        if swim.reps <= 1, swim.continuous { parts.append("Without stopping") }
        if let pace = swim.pacePer100 { parts.append("\(SwimPace.format(pace)) per 100 m") }
        if let rpe = swim.rpe { parts.append("RPE \(Format.rpe(rpe))") }
        if let strokes = swim.strokesPer25 { parts.append("\(strokes) strokes a length") }
        if !swim.note.isEmpty { parts.append(swim.note) }
        return parts.isEmpty ? nil : parts.joined(separator: ". ")
    }
}

/// "How it's done" for a drill: what it is for, three cues, and when to stop.
struct SwimDrillCard: View {
    let drill: SwimDrill

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(drill.purpose).font(.subheadline).foregroundStyle(Color.ink)
            ForEach(Array(drill.cues.enumerated()), id: \.offset) { i, cue in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(i + 1)").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Color.swim)
                    Text(cue).font(.subheadline).foregroundStyle(Color.ink)
                }
            }
            Text("Stop the drill if \(drill.stopIf.prefix(1).lowercased() + drill.stopIf.dropFirst())")
                .font(.footnote).foregroundStyle(Color.mute)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Enter or change a swim set. Times come off the watch, typed as minutes and seconds.
struct SwimEditorSheet: View {
    let title: String
    @State var value: SwimDraft
    /// Tests ask for the time first.
    var asksForTime = false
    let onSave: (SwimDraft) -> Void
    var onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var timeText = ""
    @State private var ready = false
    @FocusState private var timeFocused: Bool

    private var timeIsValid: Bool { timeText.trimmingCharacters(in: .whitespaces).isEmpty || SwimText.parseTime(timeText) != nil }

    private var pair: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 16))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PillPicker(options: SwimStroke.allCases, selection: $value.stroke) { $0.label.prefix(1).uppercased() + $0.label.dropFirst() }
                    pair {
                        BigStepper(value: "\(value.reps)", caption: value.reps == 1 ? "Repeat" : "Repeats",
                                   decrement: { value.reps = max(1, value.reps - 1) }, increment: { value.reps += 1 },
                                   decrementLabel: "Fewer repeats", incrementLabel: "More repeats")
                        BigStepper(value: "\(value.distanceM)", caption: "Metres each",
                                   decrement: { value.distanceM = max(25, value.distanceM - 25) }, increment: { value.distanceM += 25 },
                                   decrementLabel: "25 metres less", incrementLabel: "25 metres more")
                    }
                    Text("\(SwimText.metres(value.reps * value.distanceM)) in all.")
                        .font(.subheadline).foregroundStyle(Color.mute)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(value.reps > 1 ? "Time for the whole set" : "Time")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                        TextField("Minutes and seconds, like 8:40", text: $timeText)
                            .font(.title3.monospacedDigit())
                            .focused($timeFocused)
                            #if os(iOS)
                            .keyboardType(.numbersAndPunctuation)
                            #endif
                            .padding(12)
                            .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).stroke(Color.line, lineWidth: 1))
                        Text(timeIsValid ? "From your watch. Leave it empty if you didn't time it." : "Enter minutes and seconds, like 8:40.")
                            .font(.footnote).foregroundStyle(timeIsValid ? Color.mute : Color.bad)
                    }

                    pair {
                        BigStepper(value: value.rpe.map { Format.rpe($0) } ?? "–", caption: "RPE",
                                   decrement: { value.rpe = value.rpe.flatMap { (r: Double) -> Double? in r <= 1 ? nil : r - 1 } },
                                   increment: { value.rpe = min(10, (value.rpe ?? 4) + 1) },
                                   decrementLabel: "Lower RPE", incrementLabel: "Higher RPE")
                        BigStepper(value: value.strokesPer25.map(String.init) ?? "–", caption: "Strokes / 25",
                                   decrement: { value.strokesPer25 = value.strokesPer25.flatMap { (n: Int) -> Int? in n <= 5 ? nil : n - 1 } },
                                   increment: { value.strokesPer25 = (value.strokesPer25 ?? 17) + 1 },
                                   decrementLabel: "Fewer strokes", incrementLabel: "More strokes")
                    }

                    if value.reps == 1 {
                        Toggle("Without stopping", isOn: $value.continuous)
                            .font(.body.weight(.semibold))
                            .tint(Color.good)
                    }
                    TextField("Note", text: $value.note, axis: .vertical)
                        .lineLimit(1...3)
                }
                .padding(Metrics.margin)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 4) {
                    Button("Save") {
                        value.seconds = SwimText.parseTime(timeText)
                        onSave(value)
                        dismiss()
                    }
                    .buttonStyle(.primary)
                    .disabled(!timeIsValid)
                    if let onDelete {
                        Button("Remove this set", role: .destructive) { onDelete(); dismiss() }
                            .foregroundStyle(Color.bad)
                            .frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 8)
                .background(Color.paper)
            }
            .navigationTitle(title)
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .screenBackground()
            .onAppear {
                guard !ready else { return }
                ready = true
                timeText = SwimText.time(value.seconds) ?? ""
                if asksForTime { timeFocused = true }
            }
        }
        .presentationDetents([.large])
    }
}
