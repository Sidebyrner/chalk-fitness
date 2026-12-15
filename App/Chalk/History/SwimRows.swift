import SwiftUI
import ChalkKit

// Swim rows and the swim editor, shared by the pool step, quick entry and History on
// iPhone and Mac.

/// A logged swim: what was swum, then the time and pace if the watch gave one.
struct SwimLogRow: View {
    let swim: SwimLog

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: "figure.pool.swim")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.swim)
                    .frame(width: 36, height: 36)
                    .background(Color.swim.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(amount).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let time = SwimText.time(swim.seconds) {
                Text(time)
                    .font(.numerals(20, relativeTo: .body).monospacedDigit())
                    .foregroundStyle(Color.ink.opacity(0.85))
                    .fixedSize()
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var amount: String {
        let reps = swim.reps > 1 ? "\(swim.reps) × \(swim.distanceM)" : "\(swim.distanceM)"
        return "\(reps) m \(swim.what)"
    }

    private var detail: String? {
        var parts: [String] = []
        if let feel = swim.feel.flatMap(SwimDrill.feelLabel) { parts.append("Felt \(feel.lowercased())") }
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Capsule().fill(Color.swim).frame(width: 3)
                Text(drill.purpose)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(drill.cues.enumerated()), id: \.offset) { i, cue in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(i + 1)")
                        .font(.numerals(14, relativeTo: .subheadline).monospacedDigit())
                        .foregroundStyle(Color.swim)
                        .frame(width: 24, height: 24)
                        .background(Color.swim.opacity(0.14), in: Circle())
                    Text(cue)
                        .font(.subheadline)
                        .foregroundStyle(Color.ink)
                        .padding(.top, 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            Text("Stop the drill if \(drill.stopIf.prefix(1).lowercased() + drill.stopIf.dropFirst())")
                .font(.footnote)
                .foregroundStyle(Color.mute)
                .fixedSize(horizontal: false, vertical: true)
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
                    if value.stroke == .drill { drillFields }
                    pair {
                        BigStepper(value: "\(value.reps)", caption: value.reps == 1 ? "Repeat" : "Repeats",
                                   decrement: { value.reps = max(1, value.reps - 1) }, increment: { value.reps += 1 },
                                   decrementLabel: "Fewer repeats", incrementLabel: "More repeats")
                        BigStepper(value: "\(value.distanceM)", caption: "Metres each",
                                   decrement: { value.distanceM = max(25, value.distanceM - 25) }, increment: { value.distanceM += 25 },
                                   decrementLabel: "25 metres less", incrementLabel: "25 metres more")
                    }
                    (Text(SwimText.metres(value.reps * value.distanceM)).font(.numerals(22, relativeTo: .title3)).foregroundStyle(Color.ink)
                     + Text(" in all.").font(.subheadline).foregroundStyle(Color.mute))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(Motion.snappy, value: value.reps * value.distanceM)

                    VStack(alignment: .leading, spacing: 6) {
                        FormHeader(text: value.reps > 1 ? "Time for the whole set" : "Time")
                        TextField("0:00", text: $timeText)
                            .font(.numerals(24, relativeTo: .title3).monospacedDigit())
                            .focused($timeFocused)
                            #if os(iOS)
                            .keyboardType(.numbersAndPunctuation)
                            #endif
                            .padding(.horizontal, 14)
                            .frame(minHeight: 52)
                            .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
                                .strokeBorder(timeFocused ? Color.accent : Color.line, lineWidth: timeFocused ? 1.5 : 1))
                            .animation(Motion.snappy, value: timeFocused)
                        Text(timeIsValid ? "Minutes and seconds from your watch, like 8:40. Leave it empty if you didn't time it." : "Enter minutes and seconds, like 8:40.")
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

                    if value.reps == 1 && value.stroke != .drill {
                        Toggle("Without stopping", isOn: $value.continuous)
                            .font(.body.weight(.semibold))
                            .tint(Color.good)
                    }
                    TextField("Note", text: $value.note, axis: .vertical)
                        .lineLimit(1...3)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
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
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.bad)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .background {
                    LinearGradient(stops: [.init(color: Color.paper.opacity(0), location: 0),
                                           .init(color: Color.paper, location: 0.3)],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                }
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

    /// Which drill, and how it felt: the feel is what the drill's history charts.
    @ViewBuilder private var drillFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            FormHeader(text: "Drill")
            Picker("Drill", selection: $value.drill) {
                Text("Choose a drill").tag(String?.none)
                ForEach(SwimDrill.all) { Text($0.name).tag(Optional($0.id)) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(Color.accentText)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .padding(.horizontal, 6)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
            .sensoryFeedback(.selection, trigger: value.drill)
            if let drill = value.drill.flatMap(SwimDrill.named) {
                Text(drill.purpose).font(.footnote).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if value.drill != nil {
            VStack(alignment: .leading, spacing: 6) {
                FormHeader(text: "How it felt")
                FeelPicker(feel: $value.feel)
            }
        }
    }
}

/// Five steps from "Fell apart" to "Clicked". Tapping the chosen one again clears it.
struct FeelPicker: View {
    @Binding var feel: Int?

    var body: some View {
        FlowRow(spacing: 6) {
            ForEach(1...5, id: \.self) { step in
                let selected = feel == step
                Button(SwimDrill.feelLabel(step) ?? "") {
                    withAnimation(Motion.snappy) { feel = selected ? nil : step }
                }
                .buttonStyle(.plain)
                .font(.subheadline.weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.paper : Color.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .contentShape(Capsule())
                .background(selected ? Color.swim : Color.tint, in: Capsule())
                .accessibilityLabel("Felt \((SwimDrill.feelLabel(step) ?? "").lowercased())")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: feel)
    }
}
