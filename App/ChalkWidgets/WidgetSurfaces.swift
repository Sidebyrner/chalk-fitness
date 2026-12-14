import SwiftUI
import WidgetKit

// "Chalk on stone" for the widget extension (DESIGN.md sections 3 and 7). The extension
// doesn't compile App/ChalkCore, so the stone, the kind pill and the recovery dial are
// rebuilt here from the shared tokens, without animation.

// MARK: - Stone

/// Dark stone with a glow from the top trailing corner and grain. Fills a widget's
/// container background or a Live Activity's Lock Screen view.
struct WidgetStone: View {
    var glow: Color
    /// How strong the glow is: 1 for a widget, a little less behind dense text.
    var strength: Double = 1

    var body: some View {
        ZStack {
            Color.stone
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.55, 0], [1, 0],
                    [0, 0.5], [0.62, 0.42], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1],
                ],
                colors: [
                    .clear, glow.opacity(0.18 * strength), glow.opacity(0.75 * strength),
                    .clear, glow.opacity(0.14 * strength), glow.opacity(0.32 * strength),
                    .clear, .clear, glow.opacity(0.06 * strength),
                ])
                .blendMode(.screen)
            GrainLayer(opacity: 0.32)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Session kind

/// What a day is, for its glow and its pill, from the session kind the app writes.
enum WidgetKind {
    case lift, climb, swim, mobility, rest

    init(_ day: WidgetSnapshot.Day?) {
        guard let day else { self = .rest; return }
        if day.kind == .rest { self = .rest; return }
        switch day.session {
        case "lift": self = .lift; return
        case "climb": self = .climb; return
        case "swim": self = .swim; return
        case "prehab", "minimum": self = .mobility; return
        default: break
        }
        // Snapshots written before the kind was carried: read it from the place and name.
        let place = day.place.lowercased()
        let name = day.name.lowercased()
        if place.contains("pool") || name.contains("swim") { self = .swim }
        else if place.contains("climb") { self = .climb }
        else if place.contains("gym") || place == "home" { self = .lift }
        else { self = .mobility }
    }

    var glow: Color {
        switch self {
        case .lift: Glow.lift
        case .climb: Glow.climb
        case .swim: Glow.swim
        case .mobility: Glow.mobility
        case .rest: Glow.rest
        }
    }

    var label: String {
        switch self {
        case .lift: "Lift"
        case .climb: "Climb"
        case .swim: "Swim"
        case .mobility: "Mobility"
        case .rest: "Rest"
        }
    }
}

/// Dot and word on a faint chalk capsule, like `KindPill(onStone:)` in the app.
struct WidgetPill: View {
    var text: String
    var dot: Color?
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        HStack(spacing: 5) {
            if let dot {
                Circle().fill(mode == .fullColor ? dot : Color.primary).frame(width: 6, height: 6)
                    .widgetAccentable()
            }
            Text(text)
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.ink.opacity(0.9))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.ink.opacity(mode == .fullColor ? 0.1 : 0.14), in: Capsule())
        .fixedSize()
    }
}

// MARK: - Recovery dial

/// The open 270 degree arc of `RecoveryDial`, drawn filled (widgets don't animate).
struct WidgetRecoveryDial: View {
    let score: Int?
    let band: String?
    var size: CGFloat = 52
    /// Full colour on the Home Screen; the system tints it elsewhere.
    var colored = true

    private let sweep: CGFloat = 0.75

    var body: some View {
        let width = size * 0.11
        let fill = CGFloat(min(max(score ?? 0, 0), 100)) / 100
        ZStack {
            Circle()
                .trim(from: 0, to: sweep)
                .stroke(colored ? Color.line : Color.primary.opacity(0.25),
                        style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(135))
            if score != nil {
                Circle()
                    .trim(from: 0, to: sweep * fill)
                    .stroke(colored ? bandColor(band) : Color.primary,
                            style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .widgetAccentable()
            }
            Text(score.map(String.init) ?? "–")
                .font(.numerals(size * 0.4, relativeTo: .title2).monospacedDigit())
                .foregroundStyle(colored ? Color.ink : Color.primary)
                .minimumScaleFactor(0.6)
                .offset(y: size * 0.02)
        }
        .frame(width: size, height: size)
    }
}
