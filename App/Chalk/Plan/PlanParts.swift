import SwiftUI
import ChalkKit

// Small pieces the Plan screens share, in the "Chalk on stone" style (DESIGN.md §3 and §5).
// Kept in the Plan folder so the Mac target gets them too.

/// A rounded tile with a symbol in the session kind's colour, on that colour at 12%.
struct PlanKindTile: View {
    let symbol: String
    var color: Color
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension PlanKindTile {
    init(kind: SessionKind, size: CGFloat = 44) {
        self.init(symbol: kind.symbol, color: kind.color, size: size)
    }
}

/// An empty day's tile: a dashed outline with a quiet plus, like the week strip's planned days.
struct PlanRestTile: View {
    var size: CGFloat = 44
    var canAdd = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
        ZStack {
            shape.fill(Color.ink.opacity(0.035))
            shape.strokeBorder(Color.mute.opacity(0.35), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            if canAdd {
                Image(systemName: "plus")
                    .font(.system(size: size * 0.32, weight: .semibold))
                    .foregroundStyle(Color.mute)
            } else {
                Capsule().fill(Color.mute.opacity(0.4)).frame(width: size * 0.24, height: 2.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A form section header in the display face, sentence case, instead of the system's small grey caps.
struct PlanFormHeader: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.display(17, relativeTo: .headline))
            .foregroundStyle(Color.ink)
            .textCase(nil)
            .padding(.top, 6)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

/// An action row in a form: an accent symbol and label, for "Add a session", "Add moves".
struct PlanAddLabel: View {
    let text: String
    var symbol = "plus"

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.onAccent)
                .frame(width: 26, height: 26)
                .background(Color.accent, in: Circle())
                .accessibilityHidden(true)
            Text(text)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// A training block's weeks as capsules: past weeks in ink, this week amber, the rest faint.
/// The same drawing as Today's block line.
struct PlanWeekCapsules: View {
    let week: Int
    let length: Int
    var past: Color = Color.ink.opacity(0.55)
    var future: Color = .line

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(length, 1), id: \.self) { i in
                Capsule()
                    .fill(i < week ? past : i == week ? Color.accent : future)
                    .frame(width: i == week ? 22 : 12, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A short pill on stone or paper: "55 min", "Hard day".
struct PlanPill: View {
    let text: String
    var symbol: String? = nil
    var highlighted = false

    var body: some View {
        Group {
            if let symbol {
                Label(text, systemImage: symbol).labelStyle(.titleAndIcon)
            } else {
                Text(text)
            }
        }
        .font(.caption.weight(.semibold).monospacedDigit())
        .foregroundStyle(highlighted ? Color.accentText : Color.ink.opacity(0.85))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.ink.opacity(0.08), in: Capsule())
        .fixedSize()
    }
}

extension BlockType {
    /// The symbol for a block in the session editor.
    var planSymbol: String {
        switch self {
        case .warmup: "flame"
        case .mainLift: "dumbbell.fill"
        case .accessory: "dumbbell"
        case .shoulderAccessory: "figure.arms.open"
        case .limitBoulder, .board: "mountain.2"
        case .volume, .routes, .openClimb: "figure.climbing"
        case .circuit: "arrow.triangle.2.circlepath"
        case .hangboard, .campus: "hand.raised"
        case .swim: "figure.pool.swim"
        case .cooldown: "figure.cooldown"
        }
    }

    /// What kind of training a block is, so "Volume" or "Circuit" reads as climbing.
    var family: BlockFamily {
        switch self {
        case .mainLift, .accessory, .shoulderAccessory: .lifting
        case .limitBoulder, .volume, .routes, .board, .circuit, .openClimb, .hangboard, .campus: .climbing
        case .swim: .swimming
        case .warmup, .cooldown: .mobility
        }
    }
}

/// The groups of block types: the eyebrow on a block and the sections of "Add a block".
enum BlockFamily: CaseIterable {
    case lifting, climbing, swimming, mobility

    var label: String {
        switch self {
        case .lifting: "Lifting"
        case .climbing: "Climbing"
        case .swimming: "Swimming"
        case .mobility: "Warm-up and cool-down"
        }
    }

    var symbol: String {
        switch self {
        case .lifting: "dumbbell.fill"
        case .climbing: "figure.climbing"
        case .swimming: "figure.pool.swim"
        case .mobility: "figure.cooldown"
        }
    }

    /// The short form for a block's eyebrow.
    var tag: String {
        self == .mobility ? "Mobility" : label
    }

    var types: [BlockType] { BlockType.allCases.filter { $0.family == self } }

    /// The family a session of this kind is mostly made of, listed first when adding a block.
    static func leading(for kind: SessionKind) -> BlockFamily {
        switch kind {
        case .climb: .climbing
        case .swim: .swimming
        case .prehab: .mobility
        case .lift, .minimum: .lifting
        }
    }
}
