import SwiftUI
import ChalkKit

// Pieces shared by the live logging screens (DESIGN.md sections 0, 4 and 5): the title on
// the stone hero, the big grade stepper, the phase ring of the timers, chalk dashes for
// reps and problems, the round icon button and the floating footer panel.

// MARK: - Title on stone

/// The eyebrow and the big title at the top of a live step's stone hero.
struct LiveTitle: View {
    let eyebrow: String?
    let title: String
    var notes: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let eyebrow, !eyebrow.isEmpty {
                Eyebrow(text: eyebrow)
            }
            Text(title)
                .font(.heroTitle)
                .tracking(-0.8)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 4)
            if let notes, !notes.isEmpty {
                Text(notes)
                    .font(.subheadline)
                    .foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
    }
}

// MARK: - Round icon button

/// A round, filled icon button at least 44 pt: close, more, add.
struct RoundIcon: View {
    let symbol: String
    var size: CGFloat = 44
    var fill: Color = Color.ink.opacity(0.08)
    var color: Color = .ink

    var body: some View {
        Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(fill, in: Circle())
            .contentShape(Circle())
    }
}

// MARK: - Grade stepper

/// The grade, very big, between two round buttons. The one number you change most on a
/// climbing day, so it gets the room.
struct GradeStepper: View {
    let grade: String
    var caption = "Grade"
    let easier: () -> Void
    let harder: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            step("minus", "Easier grade", easier)
            VStack(spacing: 0) {
                Text(grade)
                    .font(.numerals(76, relativeTo: .largeTitle).monospacedDigit())
                    .foregroundStyle(Color.ink)
                    .contentTransition(.numericText())
                    .animation(Motion.snappy, value: grade)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(caption).font(.caption.weight(.medium)).foregroundStyle(Color.mute)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            step("plus", "Harder grade", harder)
        }
        .sensoryFeedback(.selection, trigger: grade)
    }

    private func step(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title2.weight(.bold))
                .frame(width: 60, height: 60)
                .background(Color.ink.opacity(0.1), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .foregroundStyle(Color.ink)
        .accessibilityLabel(label)
    }
}

// MARK: - Phase ring

/// A calm ring around a timer: the track in faint ink, the part of the phase still to run
/// in the phase's colour. Amber while you work.
struct PhaseRing<Content: View>: View {
    /// 0 to 1, the share of the phase still to run.
    let fraction: Double
    let color: Color
    var lineWidth: CGFloat = 10
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.ink.opacity(0.1), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.45), radius: 8)
                .animation(reduceMotion ? nil : .linear(duration: 0.25), value: fraction)
                .animation(reduceMotion ? nil : Motion.snappy, value: color)
            content
                .padding(lineWidth + 14)
        }
        .padding(lineWidth / 2)
    }
}

// MARK: - Chalk dashes

/// A row of short chalk strokes, one per rep, problem or interval: done in ink, the current
/// one in amber, the rest faint.
struct ChalkDashes: View {
    let count: Int
    let done: Int
    /// The index drawn in amber, if any.
    var current: Int? = nil
    var width: CGFloat = 22
    var seed: UInt64 = 11

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<max(count, 0), id: \.self) { i in
                ChalkStroke(start: CGPoint(x: 0.04, y: 0.5), end: CGPoint(x: 0.96, y: 0.5),
                            seed: seed &+ UInt64(i) &* 97, bow: 0.08)
                    .stroke(color(i), style: StrokeStyle(lineWidth: i == current ? 5 : 4, lineCap: .round))
                    .frame(maxWidth: width)
                    .frame(height: 10)
            }
        }
        .animation(Motion.snappy, value: done)
        .animation(Motion.snappy, value: current)
        .accessibilityHidden(true)
    }

    private func color(_ i: Int) -> Color {
        if i == current { return .accent }
        return i < done ? Color.ink.opacity(0.9) : Color.ink.opacity(0.16)
    }
}

// MARK: - Status mark

/// A round mark at the head of a checklist row: an empty ring, then a chalk tick on green
/// once done.
struct StatusMark: View {
    let done: Bool
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            Circle()
                .fill(done ? Color.good : Color.clear)
            Circle()
                .strokeBorder(Color.ink.opacity(0.2), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                .opacity(done ? 0 : 1)
            ChalkTick(on: done, color: .paper, size: size * 0.62, lineWidth: 3)
        }
        .frame(width: size, height: size)
        .animation(Motion.snappy, value: done)
        .accessibilityHidden(true)
    }
}

// MARK: - Floating panel

/// The live footer floats over the content: glass on iOS 26, a solid surface before it.
struct FloatingPanel: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular, in: shape)
        } else {
            content
                .background(Color.surface, in: shape)
                .overlay(shape.strokeBorder(scheme == .dark ? Color.white.opacity(0.07) : Color.ink.opacity(0.06), lineWidth: 1))
                .shadow(color: Color.black.opacity(scheme == .dark ? 0.4 : 0.1), radius: 20, y: 8)
        }
    }
}

extension View {
    func floatingPanel() -> some View { modifier(FloatingPanel()) }
}

// MARK: - Layout

/// Side by side, or stacked at accessibility sizes.
struct ButtonPair<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder let content: Content

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        layout { content }
    }
}

/// "1:32" past a minute, "45" under it.
func clockText(_ seconds: Int) -> String {
    seconds >= 60 ? String(format: "%d:%02d", seconds / 60, seconds % 60) : "\(seconds)"
}
