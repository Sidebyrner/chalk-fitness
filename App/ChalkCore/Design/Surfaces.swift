import SwiftUI
import ChalkKit

// docs/DESIGN.md section 3. Paper for the screen, surface for a card, stone for the one
// thing you act on. Every surface carries the grain.

enum Metrics {
    static let margin: CGFloat = 20
    static let cardPadding: CGFloat = 18
    static let cardGap: CGFloat = 12
    static let cardRadius: CGFloat = 24
    static let heroRadius: CGFloat = 30
    static let controlRadius: CGFloat = 16
    /// The gap above a section title.
    static let sectionGap: CGFloat = 32
}

// MARK: - Paper

struct ScreenBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color.paper
            GrainLayer(opacity: scheme == .dark ? 0.5 : 0.65)
        }
        .ignoresSafeArea()
    }
}

extension View {
    func screenBackground() -> some View {
        background(ScreenBackground())
    }
}

// MARK: - Card

struct CardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat = Metrics.cardPadding
    var radius: CGFloat = Metrics.cardRadius

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: shape)
            .overlay(shape.strokeBorder(scheme == .dark ? Color.white.opacity(0.06) : Color.ink.opacity(0.05), lineWidth: 1))
            .shadow(color: scheme == .dark ? .clear : Color.ink.opacity(0.04), radius: 1, y: 1)
            .shadow(color: scheme == .dark ? .clear : Color.ink.opacity(0.07), radius: 18, y: 10)
    }
}

extension View {
    func card(padding: CGFloat = Metrics.cardPadding, radius: CGFloat = Metrics.cardRadius) -> some View {
        modifier(CardModifier(padding: padding, radius: radius))
    }
}

// MARK: - Stone

/// The hero surface: dark stone in both modes with a glow in the session kind's colour,
/// grain and a lit top edge. Content on it renders in dark mode, so the usual tokens
/// (ink, mute, the figure) read as chalk on stone.
struct StoneModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var glow: Color
    var radius: CGFloat = Metrics.heroRadius
    var padding: CGFloat = 22

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.colorScheme, .dark)
            .background {
                ZStack {
                    Color.stone
                    StoneGlow(color: glow)
                    GrainLayer(opacity: 0.32)
                }
                .clipShape(shape)
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0.03), Color.white.opacity(0.05)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.45 : 0.18), radius: 24, y: 14)
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.3 : 0.08), radius: 2, y: 1)
    }
}

/// Light from the top trailing corner in the kind's colour, falling off into the stone.
struct StoneGlow: View {
    var color: Color

    var body: some View {
        MeshGradient(
            width: 3, height: 3,
            points: [
                [0, 0], [0.55, 0], [1, 0],
                [0, 0.5], [0.62, 0.42], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1],
            ],
            colors: [
                .clear, color.opacity(0.18), color.opacity(0.75),
                .clear, color.opacity(0.14), color.opacity(0.32),
                .clear, .clear, color.opacity(0.06),
            ])
        .blendMode(.screen)
        .accessibilityHidden(true)
    }
}

extension View {
    func stone(glow: Color, radius: CGFloat = Metrics.heroRadius, padding: CGFloat = 22) -> some View {
        modifier(StoneModifier(glow: glow, radius: radius, padding: padding))
    }
}

// MARK: - Ruled rows

extension View {
    /// Rows sitting on the screen background between two hairlines, for sections
    /// that don't need a card of their own (DESIGN.md §3).
    func ruled() -> some View {
        self
            .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }
}

// MARK: - Titles

struct ScreenTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.screenTitle)
            .tracking(-0.9)
            .foregroundStyle(Color.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.sectionTitle)
                .tracking(-0.4)
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing).font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute)
            }
        }
        .padding(.top, Metrics.sectionGap)
        .padding(.bottom, 12)
    }
}

/// A small line over a title, in the display face: the date, a kind, a phase.
struct Eyebrow: View {
    let text: String
    var color: Color = .mute

    var body: some View {
        Text(text)
            .font(.eyebrow)
            .foregroundStyle(color)
    }
}
