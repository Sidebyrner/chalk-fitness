import SwiftUI
import SwiftData
import ChalkKit

// Pieces of Today shared with the Mac app.

/// Recovery as an open arc in the band colour, the score in big numerals inside.
/// The arc fills on first appearance.
struct RecoveryDial: View {
    let score: Int
    let band: Band
    var size: CGFloat = 68

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fill: CGFloat = 0

    /// The arc runs 270 degrees, open at the bottom.
    private let sweep: CGFloat = 0.75

    var body: some View {
        let width = size * 0.11
        ZStack {
            Circle()
                .trim(from: 0, to: sweep)
                .stroke(Color.line, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle()
                .trim(from: 0, to: sweep * fill)
                .stroke(band.color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(135))
            Text("\(score)")
                .font(.numerals(size * 0.38, relativeTo: .title2).monospacedDigit())
                .foregroundStyle(Color.ink)
                .minimumScaleFactor(0.6)
                .offset(y: size * 0.02)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Recovery \(score) percent, \(band.rawValue)")
        .onAppear {
            let target = CGFloat(min(max(score, 0), 100)) / 100
            if reduceMotion { fill = target } else {
                withAnimation(.easeOut(duration: 0.9).delay(0.1)) { fill = target }
            }
        }
        .onChange(of: score) { _, value in
            withAnimation(Motion.gentle) { fill = CGFloat(min(max(value, 0), 100)) / 100 }
        }
    }
}

extension Band {
    var color: Color {
        switch self {
        case .green: .good
        case .yellow: .warn
        case .red: .bad
        }
    }
}

/// What changed and why (DESIGN.md section 5): a bar in the band colour, the
/// message, and the way back. Sits on a faint tile so it reads on paper and on stone.
struct ChangeNote: View {
    let event: AdaptationEvent
    let band: Band?
    let onUndo: (() -> Void)?

    @State private var expanded = false

    /// Long notes open to their first sentence; the rest is a tap away.
    private var long: Bool { event.message.count > 110 }

    var body: some View {
        let parts = split(event.message)
        let open = expanded || !long
        HStack(alignment: .top, spacing: 12) {
            Capsule()
                .fill(event.kind == .swim ? Color.swim : band?.color ?? Color.mute)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 3) {
                if event.kind == .swim {
                    Text("Pool").font(.caption.weight(.semibold)).foregroundStyle(Color.swim)
                }
                Text(parts.head).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    .lineLimit(open ? nil : 2)
                if !parts.rest.isEmpty, open {
                    Text(parts.rest).font(.footnote).foregroundStyle(Color.ink.opacity(0.75))
                        .transition(.opacity)
                }
                if long || onUndo != nil {
                    HStack(spacing: 16) {
                        if let onUndo {
                            Button("Do it as planned", action: onUndo)
                                .buttonStyle(.textLink)
                        }
                        if long {
                            Button {
                                withAnimation(Motion.snappy) { expanded.toggle() }
                            } label: {
                                Label(expanded ? "Less" : "More", systemImage: expanded ? "chevron.up" : "chevron.down")
                                    .labelStyle(.titleAndIcon)
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.mute)
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(expanded ? "Show less" : "Show the whole note")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(12)
        .background(Color.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.bottom, 10)
    }

    /// The first sentence is the headline.
    private func split(_ text: String) -> (head: String, rest: String) {
        guard let range = text.range(of: ". ") else { return (text, "") }
        return (String(text[..<range.lowerBound]) + ".", String(text[range.upperBound...]))
    }
}

/// The week as a chalk tally with its count beside it: "2 of 5".
/// The streak at the centre of the screen: Chip, the count, Chip's line and the facts under it
/// (Phase 11, Track B). The same card on Today, Week and the Mac.
struct StreakCard: View {
    let status: StreakStatus
    var chipSize: CGFloat = 96

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
        layout {
            ChipView(mood: status.mood, size: chipSize)
            VStack(alignment: .leading, spacing: 4) {
                (Text("\(status.count)").font(.numerals(44, relativeTo: .largeTitle).monospacedDigit()).foregroundStyle(Color.ink)
                 + Text(status.count == 1 ? " day" : " day streak").font(.displayMedium(18, relativeTo: .title3)).foregroundStyle(Color.mute))
                    .contentTransition(.numericText())
                Text(status.line)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(status.detail)
                    .font(.footnote)
                    .foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .card(padding: 18)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(status.count) day streak. \(status.mood.spoken). \(status.line) \(status.detail)")
    }
}

struct WeekTally: View {
    let done: Int
    let target: Int
    var note: String? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            ChalkTally(done: done, target: target, color: .ink, ghost: Color.mute.opacity(0.22), height: 46)
            VStack(alignment: .leading, spacing: 2) {
                (Text("\(done)").font(.numerals(34, relativeTo: .title2).monospacedDigit()).foregroundStyle(Color.ink)
                 + Text(" of \(target)").font(.displayMedium(20, relativeTo: .title3)).foregroundStyle(Color.mute))
                    .contentTransition(.numericText())
                Text(note ?? "planned sessions done")
                    .font(.footnote).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
/// Every mood with a sample line, for checking Chip (`-ChalkQASheet mascot`).
struct ChipGallery: View {
    private let now = Calendar.current.date(bySettingHour: 18, minute: 40, second: 0, of: .now) ?? .now

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .top)], spacing: 12) {
                    ForEach(ChipMood.allCases, id: \.self) { mood in
                        VStack(alignment: .leading, spacing: 6) {
                            ChipView(mood: mood, size: 130)
                                .frame(maxWidth: .infinity)
                            Text(mood.rawValue.capitalized).font(.headline).foregroundStyle(Color.ink)
                            Text(StreakStatus.line(mood: mood, count: 23, lost: 23, gentle: false, frozeYesterday: false,
                                                   session: "Upper pull", start: nil, now: now))
                                .font(.footnote).foregroundStyle(Color.mute)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .card(padding: 12)
                    }
                }
                .padding(Metrics.margin)
            }
            .screenBackground()
            .navigationTitle("Chip")
        }
    }
}
#endif
