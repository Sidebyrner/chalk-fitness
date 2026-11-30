import SwiftUI
import UIKit

// docs/DESIGN.md section 1. Chalk & Slate in light mode, Night Shift in dark mode.
// Views use these names only, never raw colours.

extension Color {
    static let paper = Color(light: 0xEEF1EF, dark: 0x151B26)
    static let surface = Color(light: 0xFBFCFB, dark: 0x1E2634)
    static let ink = Color(light: 0x22292D, dark: 0xECE6D8)
    static let mute = Color(light: 0x5E6A6F, dark: 0x97A0B2)
    static let line = Color(light: 0xCCD4D0, dark: 0x2E3849)
    static let accent = Color(light: 0x2F5F85, dark: 0xE3A43C)
    static let onAccent = Color(light: 0xF4F8FB, dark: 0x1A1408)
    static let tint = Color(light: 0xDCE7EF, dark: 0x2B2A22)
    static let good = Color(light: 0x3F7A58, dark: 0x7FC29B)
    static let goodTint = Color(light: 0xD8E9DD, dark: 0x1F3A30)
    static let warn = Color(light: 0x9A6A12, dark: 0xE3A43C)
    static let warnTint = Color(light: 0xF3E7CB, dark: 0x3A3020)
    static let bad = Color(light: 0xA6432F, dark: 0xEE8A72)
    static let badTint = Color(light: 0xF2DAD3, dark: 0x40282A)

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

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
}
