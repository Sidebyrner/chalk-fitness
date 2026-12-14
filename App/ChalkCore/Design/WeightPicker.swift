import SwiftUI
import ChalkKit

/// Picking a weight without the keyboard: a big number, the bar loading up with
/// plates (or a dumbbell growing), a ruler you drag with a click at every notch, and
/// quick jumps. Tapping the number still lets you type it.
struct WeightPicker: View {
    @Binding var weight: Double
    let tool: LoadTool
    let step: Double
    let bodyweight: Bool
    var lastWeight: Double?

    @State private var typing = false
    @State private var typed = ""
    @FocusState private var typeFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            number
            picture
            WeightRuler(weight: $weight, step: step, range: range, labelEvery: labelEvery)
            jumps
        }
        .onAppear {
            // A bar lift with nothing picked yet starts at the empty bar.
            if weight == 0, case .bar(_, let bar) = tool { weight = bar }
        }
    }

    // MARK: Number

    private var number: some View {
        VStack(spacing: 2) {
            if typing {
                TextField(Format.weight(weight), text: $typed)
                    .decimalKeyboard()
                    .focused($typeFocused)
                    .multilineTextAlignment(.center)
                    .font(.display(56, relativeTo: .largeTitle).monospacedDigit())
                    .foregroundStyle(Color.ink)
                    .onSubmit(finishTyping)
                    .onChange(of: typeFocused) { _, focused in if !focused { finishTyping() } }
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboardIfAvailable) {
                            Spacer()
                            Button("Done", action: finishTyping).fontWeight(.semibold)
                        }
                    }
            } else {
                Button(action: startTyping) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(bodyweight && weight == 0 ? "BW" : (bodyweight && weight > 0 ? "+" : "") + Format.weight(weight))
                            .font(.display(64, relativeTo: .largeTitle).monospacedDigit())
                            .tracking(-1)
                            .foregroundStyle(Color.ink)
                            .contentTransition(reduceMotion ? .opacity : .numericText(value: weight))
                            .animation(.snappy(duration: 0.18), value: weight)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        if !(bodyweight && weight == 0) {
                            Text("lb").font(.title3.weight(.semibold)).foregroundStyle(Color.mute)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(spoken)
                .accessibilityHint("Type a weight")
            }
            Text(caption)
                .font(.subheadline)
                .foregroundStyle(Color.mute)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.15), value: caption)
        }
    }

    private func startTyping() {
        typed = ""
        typing = true
        typeFocused = true
    }

    private func finishTyping() {
        guard typing else { return }
        if let value = Double(typed.replacingOccurrences(of: ",", with: ".")), value >= 0 {
            weight = min(value, 1000)
        }
        typing = false
    }

    // MARK: Picture

    @ViewBuilder private var picture: some View {
        switch tool {
        case .bar(_, let bar):
            BarView(load: PlateMath.load(weight, bar: bar))
        case .dumbbell:
            DumbbellView(weight: weight)
        case .belt:
            BeltView(plates: PlateMath.stack(weight))
        case .plain:
            EmptyView()
        }
    }

    private var caption: String {
        if bodyweight {
            if weight == 0 { return "Bodyweight, nothing added" }
            if tool == .belt {
                let stack = PlateMath.stack(weight)
                let made = stack.reduce(0, +)
                let plates = stack.map(Format.weight).joined(separator: " + ")
                return made == weight ? "\(plates) on the belt" : "\(plates) on the belt. Closest the plates make is \(Format.weight(made))"
            }
            return "Added to bodyweight"
        }
        switch tool {
        case .bar(let name, let bar):
            let load = PlateMath.load(weight, bar: bar)
            if load.underBar { return "Under the \(Format.weight(bar)) lb \(name). The weight counts the bar." }
            if load.perSide.isEmpty { return "Just the \(name)" }
            let side = load.perSide.map(Format.weight).joined(separator: " + ")
            let note = load.loadable == weight ? "" : ". Closest you can load is \(Format.weight(load.loadable))"
            return "\(side) a side on the \(Format.weight(bar)) lb \(name)\(note)"
        case .dumbbell:
            return "Each dumbbell"
        case .belt:
            return "On the belt"
        case .plain:
            return "Pounds"
        }
    }

    private var spoken: String {
        if bodyweight && weight == 0 { return "Bodyweight" }
        return "\(Format.weight(weight)) pounds. \(caption)"
    }

    // MARK: Jumps

    private var jumps: some View {
        HStack(spacing: 8) {
            if let lastWeight, lastWeight != weight {
                jump("Last \(Format.weight(lastWeight))", label: "Last time's weight, \(Format.weight(lastWeight)) pounds") { weight = lastWeight }
            }
            jump("−\(Format.weight(step))", label: "\(Format.weight(step)) pounds less") { weight = max(range.lowerBound, weight - step) }
            jump("+\(Format.weight(step))", label: "\(Format.weight(step)) pounds more") { weight = min(range.upperBound, weight + step) }
            jump("+\(Format.weight(step * 2))", label: "\(Format.weight(step * 2)) pounds more") { weight = min(range.upperBound, weight + step * 2) }
        }
    }

    private func jump(_ text: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.75)) { action() }
        } label: {
            Text(text)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.tint, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                .foregroundStyle(Color.ink)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Range

    private var range: ClosedRange<Double> {
        switch tool {
        case .bar: 0...max(600, weight + 100)
        case .dumbbell: 0...max(200, weight + 50)
        case .belt: 0...max(150, weight + 50)
        case .plain: 0...max(bodyweight ? 150 : 400, weight + 100)
        }
    }

    private var labelEvery: Int {
        // A labelled tick every 25 lb on a 5 lb step, every 10 lb on 2.5.
        step >= 5 ? 5 : 4
    }
}

// MARK: - Ruler

/// A horizontal ruler you drag under a fixed marker. Snaps to each notch, with a
/// selection click as each one passes.
struct WeightRuler: View {
    @Binding var weight: Double
    let step: Double
    let range: ClosedRange<Double>
    let labelEvery: Int

    @State private var position: Int?
    private let spacing: CGFloat = 14

    private var count: Int { Int((range.upperBound - range.lowerBound) / step) }
    private func index(_ w: Double) -> Int { min(count, max(0, Int(((w - range.lowerBound) / step).rounded()))) }
    private func value(_ i: Int) -> Double { range.lowerBound + Double(i) * step }

    var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(0...count, id: \.self) { i in
                        tick(i).frame(width: spacing)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max(0, geo.size.width / 2 - spacing / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $position, anchor: .center)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                         .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
            .overlay(alignment: .top) {
                Capsule().fill(Color.accent).frame(width: 4, height: 40)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 64)
        // Tick labels sit 25 lb apart; past this size they run into each other.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .onAppear { position = index(weight) }
        .onChange(of: position) { _, p in
            // Only the user's drag writes back, so an off-grid weight isn't rounded on open.
            if let p, p != index(weight) { weight = value(p) }
        }
        .onChange(of: weight) { _, w in
            let i = index(w)
            if position != i { withAnimation(.snappy) { position = i } }
        }
        .sensoryFeedback(.selection, trigger: position)
        .accessibilityElement()
        .accessibilityLabel("Weight")
        .accessibilityValue("\(Format.weight(weight)) pounds")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: weight = min(range.upperBound, weight + step)
            case .decrement: weight = max(range.lowerBound, weight - step)
            @unknown default: break
            }
        }
    }

    private func tick(_ i: Int) -> some View {
        let major = i % labelEvery == 0
        return VStack(spacing: 6) {
            Capsule()
                .fill(major ? Color.ink : Color.mute.opacity(0.6))
                .frame(width: major ? 2 : 1.5, height: major ? 28 : 14)
                .frame(height: 28, alignment: .top)
            Text(major ? Format.weight(value(i)) : " ")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Color.mute)
                .fixedSize()
                .frame(width: spacing)
        }
        .padding(.top, 6)
    }
}

// MARK: - Bar

/// A bar seen from the side with this load's plates on both ends. Plates slide on
/// and off as the weight changes.
struct BarView: View {
    let load: PlateMath.Load
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Capsule().fill(Color.mute.opacity(0.55)).frame(height: 6)
            HStack(spacing: 0) {
                side(load.perSide.reversed(), leading: true)
                Spacer(minLength: 64)
                side(load.perSide, leading: false)
            }
            .padding(.horizontal, 10)
        }
        .frame(height: 92)
        .opacity(load.underBar ? 0.45 : 1)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.68), value: load)
        .accessibilityHidden(true)
    }

    private func side(_ plates: [Double], leading: Bool) -> some View {
        HStack(spacing: 1.5) {
            if !leading { collar }
            ForEach(Array(plates.enumerated()), id: \.offset) { i, plate in
                PlateShape(plate: plate)
                    .id("\(leading)-\(i)-\(plate)")
                    .transition(reduceMotion ? .opacity
                                : .asymmetric(insertion: .move(edge: leading ? .leading : .trailing).combined(with: .opacity),
                                              removal: .scale(scale: 0.6).combined(with: .opacity)))
            }
            if leading { collar }
        }
        .frame(width: 128, alignment: leading ? .trailing : .leading)
    }

    private var collar: some View {
        RoundedRectangle(cornerRadius: 1.5).fill(Color.mute).frame(width: 5, height: 18)
    }
}

struct PlateShape: View {
    let plate: Double
    var scale: CGFloat = 1

    var body: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(plate >= 25 ? Color.accent : Color.ink)
            .frame(width: width, height: height * scale)
    }

    private var height: CGFloat {
        switch plate {
        case 45: 88
        case 35: 78
        case 25: 66
        case 10: 50
        case 5: 40
        default: 32
        }
    }

    private var width: CGFloat {
        switch plate {
        case 45: 13
        case 35: 12
        case 25: 10
        case 10: 8
        case 5: 7
        default: 5
        }
    }
}

// MARK: - Belt

/// A dip belt seen from the front: the strap, a chain, and the plates hanging on it.
/// Plates drop onto the chain from above as the weight goes up, like the bar's.
struct BeltView: View {
    let plates: [Double]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            // The strap, curving round the hips.
            BeltStrap()
                .stroke(Color.mute, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .frame(width: 150, height: 22)
            // The chain: short links down to the plates.
            VStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule().stroke(Color.mute, lineWidth: 2).frame(width: 7, height: 9)
                }
            }
            // Plates hang edge-on, the heaviest nearest you, on a short pin.
            ZStack {
                Capsule().fill(Color.mute.opacity(0.55)).frame(width: 36, height: 4)
                HStack(spacing: 1.5) {
                    ForEach(Array(plates.enumerated()), id: \.offset) { i, plate in
                        PlateShape(plate: plate, scale: 0.62)
                            .id("belt-\(i)-\(plate)")
                            .transition(reduceMotion ? .opacity
                                        : .asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                      removal: .scale(scale: 0.6).combined(with: .opacity)))
                    }
                }
            }
            .frame(height: 56, alignment: .top)
        }
        .frame(height: 92, alignment: .top)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.34, dampingFraction: 0.62), value: plates)
        .accessibilityHidden(true)
    }
}

private struct BeltStrap: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY * 1.6))
        return p
    }
}

// MARK: - Dumbbell

/// A dumbbell whose heads grow with the weight, so heavier feels heavier.
struct DumbbellView: View {
    let weight: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let t = min(1, weight / 120)
        let head = 30 + 46 * t
        let thick = 14 + 16 * t
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.accent).frame(width: thick, height: head)
            Capsule().fill(Color.mute).frame(width: 56, height: 8)
            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.accent).frame(width: thick, height: head)
        }
        .frame(height: 92)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.65), value: weight)
        .accessibilityHidden(true)
    }
}

private extension ToolbarItemPlacement {
    static var keyboardIfAvailable: ToolbarItemPlacement {
        #if os(iOS)
        .keyboard
        #else
        .automatic
        #endif
    }
}
