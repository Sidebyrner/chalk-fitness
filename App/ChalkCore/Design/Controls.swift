import SwiftUI
import ChalkKit

// docs/DESIGN.md section 5. Buttons, chips, pills and steppers.

// MARK: - Buttons

/// The one thing to press on a screen: amber, full width, tall enough for chalky hands.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.controlRadius + 2, style: .continuous)
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Color.onAccent)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background {
                ZStack {
                    Color.accent
                    LinearGradient(colors: [Color.white.opacity(0.22), .clear], startPoint: .top, endPoint: .center)
                }
                .clipShape(shape)
            }
            .overlay(shape.strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
            .shadow(color: Color.accent.opacity(isEnabled ? 0.35 : 0), radius: configuration.isPressed ? 4 : 12, y: configuration.isPressed ? 2 : 6)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .contentShape(shape)
    }
}

/// The quiet alternative next to a primary: a filled tile, no outline.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.ink)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 14)
            .background(Color.ink.opacity(configuration.isPressed ? 0.12 : 0.07), in: shape)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .contentShape(shape)
    }
}

/// A button that moves you on (Next, Finish): quiet while something on the screen still waits
/// to be pressed, amber once it is the next thing to press (rule 4).
struct AdvanceButtonStyle: ButtonStyle {
    let lit: Bool

    func makeBody(configuration: Configuration) -> some View {
        Group {
            if lit {
                PrimaryButtonStyle().makeBody(configuration: configuration)
            } else {
                // Primary's height, so the row doesn't shift when it lights.
                SecondaryButtonStyle().makeBody(configuration: configuration)
                    .frame(minHeight: 56)
            }
        }
        .animation(Motion.snappy, value: lit)
    }
}

/// A text action in the accent: "Do it as planned", "Undo", "Start something else".
struct LinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.accentText)
            .frame(minHeight: 44)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

extension ButtonStyle where Self == AdvanceButtonStyle {
    static func advance(lit: Bool) -> AdvanceButtonStyle { AdvanceButtonStyle(lit: lit) }
}

extension ButtonStyle where Self == LinkButtonStyle {
    static var textLink: LinkButtonStyle { LinkButtonStyle() }
}

// MARK: - Chips

struct Chip: View {
    enum Tone { case neutral, good, warn, bad }

    let text: String
    var tone: Tone = .neutral

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(background, in: Capsule())
            .fixedSize()
    }

    private var foreground: Color {
        switch tone {
        case .neutral: .ink
        case .good: .good
        case .warn: .warn
        case .bad: .bad
        }
    }

    private var background: Color {
        switch tone {
        case .neutral: .tint
        case .good: .goodTint
        case .warn: .warnTint
        case .bad: .badTint
        }
    }
}

/// The shoulder caution chip (DESIGN.md section 5).
struct ShoulderChip: View {
    var body: some View {
        Chip(text: "Shoulder", tone: .warn)
            .accessibilityLabel("Shoulder caution")
    }
}

/// The session kind as a word with a dot in its colour: "Lift", "Climb".
struct KindPill: View {
    let kind: SessionKind
    var onStone = false

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(onStone ? kind.glow : kind.color).frame(width: 7, height: 7)
            Text(kind.label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.ink)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.ink.opacity(onStone ? 0.1 : 0.06), in: Capsule())
        .fixedSize()
    }
}

/// A short upright bar in the session kind's colour, at the leading edge of a row.
struct KindMark: View {
    let kind: SessionKind
    var height: CGFloat = 22

    var body: some View {
        Capsule()
            .fill(kind.color)
            .frame(width: 4, height: height)
            .accessibilityHidden(true)
    }
}

// MARK: - Pills

struct PillPicker<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let label: (Value) -> String

    var body: some View {
        FlowRow(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button(label(option)) {
                    withAnimation(Motion.snappy) { selection = option }
                }
                .buttonStyle(.plain)
                .font(.subheadline.weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.paper : Color.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .contentShape(Capsule())
                .background(selected ? Color.ink : Color.tint, in: Capsule())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Wraps children onto new lines, left-aligned.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.reduce(0) { $0 + $1.height } + CGFloat(max(0, rows.count - 1)) * spacing
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

// MARK: - Steppers

/// Big minus and plus around a value. Built for chalky hands (DESIGN.md section 3).
struct BigStepper: View {
    let value: String
    let caption: String
    let decrement: () -> Void
    let increment: () -> Void
    var decrementLabel = "Less"
    var incrementLabel = "More"

    var body: some View {
        HStack(spacing: 8) {
            stepButton("minus", decrementLabel, decrement)
            VStack(spacing: 0) {
                Text(value)
                    .font(.numerals(36, relativeTo: .title).monospacedDigit())
                    .foregroundStyle(Color.ink)
                    .contentTransition(.numericText())
                    .animation(Motion.snappy, value: value)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(caption).font(.caption.weight(.medium)).foregroundStyle(Color.mute)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            stepButton("plus", incrementLabel, increment)
        }
        .sensoryFeedback(.selection, trigger: value)
    }

    private func stepButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.bold))
                .frame(width: 52, height: 52)
                .background(Color.tint, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .foregroundStyle(Color.ink)
        .accessibilityLabel(label)
    }
}

/// Shrinks a little while pressed. For round icon buttons and tiles.
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}
