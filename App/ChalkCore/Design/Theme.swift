import SwiftUI
import ChalkKit
#if canImport(UIKit)
import UIKit
#endif

// Colour tokens live in App/Shared/Palette.swift, shared with the widgets.

// MARK: Type

extension Font {
    /// Bricolage Grotesque when it is bundled; until then Font.custom falls back to
    /// the system face at the same size, still scaling with Dynamic Type.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom("BricolageGrotesque-SemiBold", size: size, relativeTo: style)
    }

    static let screenTitle = display(31, relativeTo: .largeTitle)
    static let sessionTitle = display(25, relativeTo: .title)
    static let sectionTitle = display(19, relativeTo: .title3)
}

struct ScreenTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.screenTitle)
            .fontWeight(.semibold)
            .tracking(-0.6)
            .foregroundStyle(Color.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.sectionTitle)
            .fontWeight(.semibold)
            .tracking(-0.3)
            .foregroundStyle(Color.ink)
            .padding(.top, 26)
            .padding(.bottom, 10)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: Layout

enum Metrics {
    static let margin: CGFloat = 18
    static let cardPadding: CGFloat = 16
    static let cardGap: CGFloat = 12
    static let cardRadius: CGFloat = 20
    static let controlRadius: CGFloat = 14
}

struct CardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat = Metrics.cardPadding

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            .shadow(color: scheme == .dark ? .clear : Color.ink.opacity(0.08), radius: 12, y: 6)
    }
}

extension View {
    func card(padding: CGFloat = Metrics.cardPadding) -> some View {
        modifier(CardModifier(padding: padding))
    }

    func screenBackground() -> some View {
        background(Color.paper.ignoresSafeArea())
    }
}

// MARK: Buttons

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.onAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.accent.opacity(isEnabled ? 1 : 0.4),
                        in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .contentShape(Rectangle())
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.ink)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 46)
            .padding(.horizontal, 12)
            .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).stroke(Color.line, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

// MARK: Chips

struct Chip: View {
    enum Tone { case neutral, good, warn, bad }

    let text: String
    var tone: Tone = .neutral

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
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

// MARK: Pills

struct PillPicker<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let label: (Value) -> String

    var body: some View {
        FlowRow(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button(label(option)) { selection = option }
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.paper : Color.ink)
                    .padding(.horizontal, 13)
                    .frame(minHeight: 36)
                    .background(selected ? Color.ink : Color.clear, in: Capsule())
                    .overlay(Capsule().stroke(selected ? Color.ink : Color.line, lineWidth: 1))
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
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

// MARK: Steppers

/// Big minus and plus around a value. Built for chalky hands (DESIGN.md section 3).
struct BigStepper: View {
    let value: String
    let caption: String
    let decrement: () -> Void
    let increment: () -> Void
    var decrementLabel = "Less"
    var incrementLabel = "More"

    var body: some View {
        HStack(spacing: 6) {
            stepButton("minus", decrementLabel, decrement)
            VStack(spacing: 2) {
                Text(value)
                    .font(.system(size: 30, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color.ink)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(caption).font(.caption).foregroundStyle(Color.mute)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            stepButton("plus", incrementLabel, increment)
        }
    }

    private func stepButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: 48, height: 48)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.line, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .foregroundStyle(Color.ink)
        .accessibilityLabel(label)
    }
}

// MARK: Formatting

enum Format {
    static func weight(_ lb: Double) -> String {
        lb == lb.rounded() ? String(Int(lb)) : String(format: "%.1f", lb)
    }

    /// Added load for an exercise: "+25 lb", "Bodyweight", "-10 lb".
    static func load(_ lb: Double, bodyweight: Bool) -> String {
        if bodyweight {
            if lb == 0 { return "Bodyweight" }
            return (lb > 0 ? "+" : "") + weight(lb) + " lb"
        }
        return weight(lb) + " lb"
    }

    static func rpe(_ value: Double?) -> String {
        guard let value else { return "–" }
        return value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }

    static func range(_ min: Int, _ max: Int) -> String {
        min == max ? "\(min)" : "\(min) to \(max)"
    }

    static func duration(seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) sec" }
        if seconds % 60 == 0 { return "\(seconds / 60) min" }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    static func hoursMinutes(_ hours: Double) -> String {
        let total = Int((hours * 60).rounded())
        return "\(total / 60) h \(String(format: "%02d", total % 60))"
    }

    static func minutes(_ m: Int) -> String {
        m >= 60 ? "\(m / 60) h \(String(format: "%02d", m % 60))" : "\(m) min"
    }
}

extension Exercise {
    /// Exercises whose load is added to bodyweight.
    var isBodyweight: Bool {
        category == .climbStrength || equipment.isEmpty || equipment.contains("Pull-up bar") || equipment.contains("Dip bars")
    }

    /// What the weight goes on, for the picture in the weight picker.
    var loadTool: LoadTool {
        guard isBodyweight else { return LoadTool(equipment: equipment) }
        return hangsFromBelt ? .belt : .plain
    }

    /// Weight on these is added with a dip belt: pull-ups, chin-ups and dips.
    var hangsFromBelt: Bool {
        if equipment.contains("Pull-up bar") || equipment.contains("Dip bars") { return true }
        let n = name.lowercased()
        return ["pull-up", "chin-up", "dip"].contains { n.contains($0) } && !n.contains("hip")
    }

    /// Mobility and stretches carry no weight.
    var takesWeight: Bool { defaultIncrement > 0 }
}

extension View {
    /// The inline navigation title on iOS; the Mac has no such mode.
    /// The decimal keypad on iOS; the Mac types numbers from the keyboard.
    @ViewBuilder func decimalKeyboard() -> some View {
        #if os(iOS)
        keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

extension View {
    /// Forms on Chalk's paper background. On the Mac also the grouped style, so rows sit
    /// in rounded sections as on the phone instead of the Mac's label-column layout.
    @ViewBuilder func formSurface() -> some View {
        #if os(macOS)
        scrollContentBackground(.hidden).formStyle(.grouped)
        #else
        scrollContentBackground(.hidden)
        #endif
    }
}

extension View {
    /// The 44 pt touch height on iOS; the Mac's pointer needs no padding, and form rows
    /// keep their native height there.
    @ViewBuilder func touchHeight() -> some View {
        #if os(iOS)
        frame(minHeight: 44)
        #else
        self
        #endif
    }
}


// MARK: - Session kinds

extension SessionKind {
    /// Plum for lifting, teal for climbing, ultramarine for swimming, sand for prehab and the minimum.
    var color: Color {
        switch self {
        case .lift: .lift
        case .climb: .climb
        case .swim: .swim
        case .prehab, .minimum: .mobility
        }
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


// MARK: - Ruled rows

extension View {
    /// Rows sitting on the screen background between two hairlines, for sections
    /// that don't need a card of their own (DESIGN.md §5).
    func ruled() -> some View {
        self
            .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }
}
