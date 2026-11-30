import SwiftUI
import WidgetKit

// DESIGN.md section 7. Home Screen: small (session, time, band dot) and medium (plus the
// adjustment's first line and three exercises). Lock Screen: session and time.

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
    let entry: DayEntry

    var body: some View {
        switch family {
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        case .systemMedium: medium
        default: small
        }
    }

    // Home Screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            Spacer(minLength: 0)
            if let day = entry.day {
                switch day.kind {
                case .rest:
                    Text("Rest day").font(.headline).foregroundStyle(Color.ink)
                    if let next = entry.next {
                        Text("Next: \(next.name), \(next.date.formatted(.dateTime.weekday(.wide)))")
                            .font(.caption).foregroundStyle(Color.mute).lineLimit(2)
                    }
                case .session, .done:
                    Text(day.name).font(.headline).foregroundStyle(Color.ink).lineLimit(2)
                        .minimumScaleFactor(0.85)
                    Text(day.kind == .done ? "Done today" : day.when)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(day.kind == .done ? Color.good : Color.mute)
                }
            } else {
                emptyText
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            small
            if let day = entry.day, day.kind != .rest {
                VStack(alignment: .leading, spacing: 5) {
                    if let note = day.note, day.kind == .session {
                        Text(note).font(.caption.weight(.semibold)).foregroundStyle(bandColor(entry.recovery?.band))
                            .lineLimit(2)
                    }
                    ForEach(day.exercises, id: \.self) { name in
                        Text(name).font(.caption).foregroundStyle(Color.ink).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if let note = entry.day?.note {
                Text(note).font(.caption).foregroundStyle(Color.mute)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Circle().fill(bandColor(entry.recovery?.band)).frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(entry.date, format: .dateTime.weekday(.abbreviated))
                .font(.caption.weight(.semibold)).foregroundStyle(Color.mute)
                .textCase(nil)
            if let recovery = entry.recovery {
                Text("\(recovery.score)%").font(.caption.monospacedDigit()).foregroundStyle(Color.mute)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.recovery.map { "\(bandLabel($0.band)), \($0.score) percent" } ?? "No recovery reading")
    }

    private var emptyText: some View {
        Text("Open Chalk to see today.").font(.subheadline).foregroundStyle(Color.mute)
    }

    // Lock Screen

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let day = entry.day {
                switch day.kind {
                case .rest:
                    Text("Rest day").font(.headline)
                    if let next = entry.next {
                        Text("Next: \(next.name)").font(.caption).lineLimit(1)
                    }
                case .session, .done:
                    Text(day.name).font(.headline).lineLimit(1)
                    Text(day.kind == .done ? "Done today" : day.when).font(.caption)
                    if let note = day.note, day.kind == .session {
                        Text(note).font(.caption2).lineLimit(1)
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
            if let day = entry.day {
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

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.widgetKind, provider: DayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(Color.surface, for: .widget)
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
        if let recovery = entry.recovery {
            Gauge(value: Double(recovery.score), in: 0...100) {
                Text("Recovery")
            } currentValueLabel: {
                Text("\(recovery.score)")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel("\(bandLabel(recovery.band)), \(recovery.score) percent")
        } else {
            Gauge(value: 0, in: 0...100) {
                Text("Recovery")
            } currentValueLabel: {
                Text("–")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel("No recovery reading today")
        }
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
