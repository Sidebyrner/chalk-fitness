import SwiftUI
import WidgetKit

// DESIGN.md section 7. Home Screen: small stone heroes (kind, recovery, session, time) and
// medium (plus the change note's first line and three exercises). Lock Screen: session
// and time; circular: the recovery dial.

struct DayEntry: TimelineEntry {
    let date: Date
    let day: WidgetSnapshot.Day?
    let next: WidgetSnapshot.Day?
    let recovery: WidgetSnapshot.Recovery?
    /// True when there is no snapshot yet (Chalk has not been opened since install).
    let empty: Bool
}

struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        completion(context.isPreview ? .sample : entries(now: .now).first ?? .sample)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let list = entries(now: .now)
        // Ask again the day after the snapshot runs out; the app rewrites it before then.
        let refresh = list.last.map { Calendar.current.date(byAdding: .day, value: 1, to: $0.date) ?? $0.date }
            ?? .now.addingTimeInterval(3600)
        completion(Timeline(entries: list, policy: .after(refresh)))
    }

    /// One entry per day the snapshot covers, starting now.
    private func entries(now: Date) -> [DayEntry] {
        guard let snapshot = WidgetSnapshot.load() else {
            return [DayEntry(date: now, day: nil, next: nil, recovery: nil, empty: true)]
        }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        return snapshot.days.filter { $0.date >= today }.map { day in
            let recovery = snapshot.recovery.flatMap { calendar.isDate($0.date, inSameDayAs: day.date) ? $0 : nil }
            return DayEntry(date: max(now, day.date), day: day, next: snapshot.next(after: day.date),
                            recovery: recovery, empty: false)
        }
    }
}

extension DayEntry {
    static let sample = DayEntry(
        date: .now,
        day: .init(date: Calendar.current.startOfDay(for: .now), kind: .session, name: "Upper pull", detail: "with shoulder work",
                   startAt: nil, minutes: 55, place: "Commercial gym", note: "Eased back a little.",
                   exercises: ["Weighted pull-up", "Overhead press", "Chest-supported row"]),
        next: nil,
        recovery: .init(date: .now, score: 62, band: "yellow", source: "whoop"),
        empty: false)
}

// MARK: - Shared pieces

extension WidgetSnapshot.Day {
    /// "5:30 PM" when Claude booked a time, otherwise the length.
    var when: String {
        if let startAt { return startAt.formatted(date: .omitted, time: .shortened) }
        return minutes >= 60 ? "\(minutes / 60) h \(String(format: "%02d", minutes % 60))" : "\(minutes) min"
    }
}

func bandColor(_ band: String?) -> Color {
    switch band {
    case "green": .good
    case "yellow": .warn
    case "red": .bad
    default: .line
    }
}

func bandLabel(_ band: String) -> String {
    switch band {
    case "green": "Recovered"
    case "red": "Low recovery"
    default: "Middling recovery"
    }
}

// MARK: - Views

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    let entry: DayEntry

    private var kind: WidgetKind { WidgetKind(entry.empty ? nil : entry.day) }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            rectangular.containerBackground(.clear, for: .widget)
        case .accessoryInline:
            inline.containerBackground(.clear, for: .widget)
        case .systemMedium:
            medium.onStone(kind.glow)
        default:
            small.onStone(kind.glow)
        }
    }

    // MARK: Home Screen

    /// The kind and recovery on top, the day's name and time at the foot.
    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 6) {
                pill
                Spacer(minLength: 4)
                recoveryBadge
            }
            Spacer(minLength: 8)
            if let day = entry.day, !entry.empty {
                Text(entry.date, format: .dateTime.weekday(.wide))
                    .font(.eyebrow)
                    .foregroundStyle(Color.mute)
                    .padding(.bottom, 1)
                Text(day.name)
                    .font(.displayHeavy(23, relativeTo: .title2))
                    .tracking(-0.5)
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .widgetAccentable()
                    .padding(.bottom, 4)
                footLine(day)
            } else {
                Text("Open Chalk to see today.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.mute)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Time, done, or the next session.
    @ViewBuilder private func footLine(_ day: WidgetSnapshot.Day) -> some View {
        switch day.kind {
        case .session:
            Text(day.when)
                .font(.numerals(22, relativeTo: .title3).monospacedDigit())
                .foregroundStyle(Color.ink.opacity(0.92))
                .lineLimit(1)
        case .done:
            HStack(spacing: 6) {
                ChalkTick(on: true, color: mode == .fullColor ? .good : .primary, size: 16, lineWidth: 2.4)
                Text("Done today")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(mode == .fullColor ? Color.good : Color.primary)
            }
            .accessibilityElement(children: .combine)
        case .rest:
            if let next = entry.next {
                Text("Next: \(next.name), \(next.date.formatted(.dateTime.weekday(.wide)))")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.mute)
                    .lineLimit(2)
            }
        }
    }

    /// The small widget, plus the change note's first line and three exercises as quiet rows.
    private var medium: some View {
        HStack(alignment: .top, spacing: 16) {
            small
            if let day = entry.day, !entry.empty {
                if day.kind != .rest {
                    VStack(alignment: .leading, spacing: 0) {
                        if let note = day.note, day.kind == .session {
                            changeNote(note).padding(.bottom, 6)
                        }
                        ForEach(Array(day.exercises.prefix(3).enumerated()), id: \.offset) { index, name in
                            if index > 0 {
                                Rectangle().fill(Color.ink.opacity(0.1)).frame(height: 1)
                                    .padding(.leading, 22)
                            }
                            exerciseRow(index: index + 1, name: name)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else if let note = day.note {
                    changeNote(note)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func exerciseRow(index: Int, name: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(index)")
                .font(.numerals(14, relativeTo: .subheadline).monospacedDigit())
                .foregroundStyle(Color.mute)
                .frame(width: 12, alignment: .leading)
            Text(name)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.ink.opacity(0.88))
                .lineLimit(1)
        }
        .padding(.vertical, 6)
    }

    /// A bar in the band colour and the note's first sentence, on a faint tile.
    private func changeNote(_ note: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Capsule()
                .fill(mode == .fullColor ? bandColor(entry.recovery?.band) : Color.primary)
                .frame(width: 3)
                .widgetAccentable()
            Text(note)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder private var pill: some View {
        if let day = entry.day, !entry.empty {
            switch day.kind {
            case .done: WidgetPill(text: kind.label, dot: .good)
            case .session, .rest: WidgetPill(text: kind.label, dot: kind.glow)
            }
        } else {
            WidgetPill(text: "Chalk", dot: nil)
        }
    }

    /// The band dot and score; a faint dot alone when there is no reading.
    private var recoveryBadge: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(mode == .fullColor ? bandColor(entry.recovery?.band) : Color.primary.opacity(entry.recovery == nil ? 0.3 : 1))
                .frame(width: 7, height: 7)
                .widgetAccentable()
            if let recovery = entry.recovery {
                Text("\(recovery.score)")
                    .font(.numerals(17, relativeTo: .subheadline).monospacedDigit())
                    .foregroundStyle(Color.ink)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.recovery.map { "\(bandLabel($0.band)), \($0.score) percent" } ?? "No recovery reading")
    }

    // MARK: Lock Screen

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let day = entry.day, !entry.empty {
                switch day.kind {
                case .rest:
                    Text("Rest day")
                        .font(.displayBold(17, relativeTo: .headline))
                        .widgetAccentable()
                    if let next = entry.next {
                        Text("Next: \(next.name)").font(.caption).lineLimit(1)
                            .foregroundStyle(.secondary)
                    }
                case .session, .done:
                    Text(day.name)
                        .font(.displayBold(17, relativeTo: .headline))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .widgetAccentable()
                    if day.kind == .done {
                        Text("Done today").font(.caption.weight(.semibold))
                    } else {
                        Text(day.when)
                            .font(.numerals(15, relativeTo: .caption).monospacedDigit())
                    }
                    if let note = day.note, day.kind == .session {
                        Text(note).font(.caption2).lineLimit(1)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("Open Chalk to see today.").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inline: some View {
        Group {
            if let day = entry.day, !entry.empty {
                switch day.kind {
                case .rest: Text("Rest day")
                case .done: Text("\(day.name), done")
                case .session: Text("\(day.name), \(day.when)")
                }
            } else {
                Text("Chalk")
            }
        }
    }
}

private extension View {
    /// Home Screen content on stone: the tokens resolve as chalk on dark stone in both
    /// modes. In tinted and clear modes the system drops the stone and tints the content.
    func onStone(_ glow: Color) -> some View {
        environment(\.colorScheme, .dark)
            .containerBackground(for: .widget) { WidgetStone(glow: glow) }
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.widgetKind, provider: DayProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Today")
        .description("Today's session, already adjusted for recovery.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Recovery dial

struct RecoveryWidgetView: View {
    let entry: DayEntry

    var body: some View {
        WidgetRecoveryDial(score: entry.recovery?.score, band: entry.recovery?.band, size: 58, colored: false)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(entry.recovery.map { "\(bandLabel($0.band)), \($0.score) percent" }
                                ?? "No recovery reading today")
    }
}

struct RecoveryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.recoveryKind, provider: DayProvider()) { entry in
            RecoveryWidgetView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Recovery")
        .description("This morning's recovery score.")
        .supportedFamilies([.accessoryCircular])
    }
}

// MARK: - Previews

extension DayEntry {
    static let restSample = DayEntry(
        date: .now,
        day: .init(date: Calendar.current.startOfDay(for: .now), kind: .rest, name: "Rest day", detail: "",
                   startAt: nil, minutes: 0, place: "", note: "Today is a rest day.", exercises: []),
        next: .init(date: Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now,
                    kind: .session, name: "Limit bouldering", detail: "", startAt: nil, minutes: 90,
                    place: "Climbing gym", note: nil, exercises: []),
        recovery: .init(date: .now, score: 31, band: "red", source: "whoop"),
        empty: false)

    static let climbSample = DayEntry(
        date: .now,
        day: .init(date: Calendar.current.startOfDay(for: .now), kind: .session, name: "4x4 bouldering", detail: "",
                   startAt: Calendar.current.date(bySettingHour: 17, minute: 30, second: 0, of: .now),
                   minutes: 75, place: "Climbing gym", note: nil,
                   exercises: ["Warm-up traverse", "4x4 circuit", "Antagonist push-ups"]),
        next: nil,
        recovery: .init(date: .now, score: 78, band: "green", source: "whoop"),
        empty: false)

    static let doneSample = DayEntry(
        date: .now,
        day: .init(date: Calendar.current.startOfDay(for: .now), kind: .done, name: "Upper pull", detail: "",
                   startAt: nil, minutes: 55, place: "Commercial gym", note: nil,
                   exercises: ["Weighted pull-up", "Overhead press", "Chest-supported row"]),
        next: nil,
        recovery: .init(date: .now, score: 62, band: "yellow", source: "whoop"),
        empty: false)

    static let emptySample = DayEntry(date: .now, day: nil, next: nil, recovery: nil, empty: true)
}

#Preview("Small", as: .systemSmall) {
    TodayWidget()
} timeline: {
    DayEntry.sample
    DayEntry.climbSample
    DayEntry.doneSample
    DayEntry.restSample
    DayEntry.emptySample
}

#Preview("Medium", as: .systemMedium) {
    TodayWidget()
} timeline: {
    DayEntry.sample
    DayEntry.climbSample
    DayEntry.doneSample
    DayEntry.restSample
}

#Preview("Lock rectangular", as: .accessoryRectangular) {
    TodayWidget()
} timeline: {
    DayEntry.sample
    DayEntry.restSample
}

#Preview("Lock inline", as: .accessoryInline) {
    TodayWidget()
} timeline: {
    DayEntry.sample
}

#Preview("Recovery", as: .accessoryCircular) {
    RecoveryWidget()
} timeline: {
    DayEntry.sample
    DayEntry.emptySample
}

