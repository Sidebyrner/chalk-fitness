import SwiftUI
import SwiftData
import ChalkKit

/// Every workout, newest first, grouped by week. Add one after the fact with +.
struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkoutLog.startedAt, order: .reverse) private var logs: [WorkoutLog]
    @Query private var scheduled: [ScheduledSession]
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Shown as a sheet from Today, it needs a way back.
    var showsDone = false

    @State private var path: [UUID] = []
    @State private var showQuickEntry = false
    /// The bar shows "History" once the big title has scrolled away.
    @State private var titleScrolledAway = false

    private var store: Store { Store(context: context) }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if visible.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .screenBackground()
            #if os(macOS)
            .navigationTitle("History")
            #else
            .navigationTitle(titleScrolledAway || visible.isEmpty ? "History" : "")
            .inlineTitle()
            #endif
            .toolbar {
                if showsDone {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button { showQuickEntry = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add a workout")
                }
            }
            .navigationDestination(for: UUID.self) { id in
                if let log = logs.first(where: { $0.id == id }) {
                    LogEditorView(log: log)
                }
            }
            .sheet(isPresented: $showQuickEntry) {
                QuickEntrySheet { created in
                    showQuickEntry = false
                    if let created { path.append(created.id) }
                }
            }
        }
    }

    private var visible: [WorkoutLog] { logs.filter { $0.deletedAt == nil } }

    private var weeks: [(start: Date, logs: [WorkoutLog])] {
        let calendar = store.calendar
        let grouped = Dictionary(grouping: visible) { WeekMath.weekStart(for: $0.startedAt, calendar: calendar) }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0] ?? []) }
    }

    /// Scheduled sessions finished short of the plan, so their logs can say "Partial".
    private var partialIds: Set<UUID> {
        Set(scheduled.filter { $0.status == .partial && $0.deletedAt == nil }.map(\.id))
    }

    // MARK: List

    private var list: some View {
        let partial = partialIds
        let summary = LogSummary(store: store)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Eyebrow(text: visible.count == 1 ? "1 workout logged" : "\(visible.count) workouts logged")
                    ScreenTitle(text: "History")
                }
                .entrance(0)

                ForEach(Array(weeks.enumerated()), id: \.element.start) { index, week in
                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle(text: title(for: week.start), trailing: daysTrained(week.logs))
                            .padding(.top, index == 0 ? -8 : 0)
                        VStack(spacing: 0) {
                            ForEach(Array(week.logs.enumerated()), id: \.element.id) { i, log in
                                if i > 0 {
                                    Rectangle().fill(Color.line).frame(height: 1)
                                        .padding(.leading, typeSize.isAccessibilitySize ? 0 : LogRow.textInset)
                                }
                                NavigationLink(value: log.id) {
                                    LogRow(log: log, summary: summary.line(for: log),
                                           isPartial: log.scheduledSessionId.map(partial.contains) ?? false)
                                }
                                .buttonStyle(RowPressStyle())
                            }
                        }
                        .ruled()
                    }
                    // Only the first weeks rise in; later ones arrive by scrolling.
                    .modifier(EntranceIf(index: index + 1, active: index < 3))
                }
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
            #if os(macOS)
            // A readable column with margins, not rows stretched across the window.
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            #endif
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 60
        } action: { _, away in
            withAnimation(Motion.snappy) { titleScrolledAway = away }
        }
    }

    /// "This week", "Last week", then "Week of 30 Nov".
    private func title(for start: Date) -> String {
        let calendar = store.calendar
        let current = WeekMath.weekStart(for: .now, calendar: calendar)
        if start == current { return "This week" }
        if let previous = calendar.date(byAdding: .day, value: -7, to: current), start == previous { return "Last week" }
        return "Week of \(start.formatted(.dateTime.day().month(.abbreviated)))"
    }

    private func daysTrained(_ logs: [WorkoutLog]) -> String {
        let days = Set(logs.map { store.calendar.startOfDay(for: $0.startedAt) }).count
        return "\(days) day\(days == 1 ? "" : "s") trained"
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 18) {
            ChalkTally(done: 0, target: 5, ghost: Color.mute.opacity(0.3), height: 52)
            VStack(spacing: 8) {
                Text("Nothing logged yet")
                    .font(.sectionTitle)
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Workouts you finish show up here. Add one you did without the app with the plus button.")
                    .font(.subheadline)
                    .foregroundStyle(Color.mute)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Add a workout") { showQuickEntry = true }
                .buttonStyle(.secondary)
                .frame(maxWidth: 220)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A workout in History: a tile in its kind's colour, the name, what it held, and its
/// length in numerals on the right.
private struct LogRow: View {
    let log: WorkoutLog
    let summary: String
    let isPartial: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    static let tile: CGFloat = 44
    static let textInset: CGFloat = tile + 14

    private var kind: SessionKind { log.isMinimum ? .minimum : log.kind }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: kind.symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(kind.color)
                    .frame(width: Self.tile, height: Self.tile)
                    .background(kind.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .center, spacing: 8) {
                    Text(log.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    chip
                }
                Text("\(log.startedAt.formatted(.dateTime.weekday(.wide).day().month())). \(summary)")
                    .font(.footnote)
                    .foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !log.isOpen {
                minutes
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.mute.opacity(0.6))
                .accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var chip: some View {
        if log.isOpen {
            Chip(text: "In progress", tone: .warn)
        } else if log.isMinimum {
            Chip(text: "Minimum", tone: .good)
        } else if isPartial {
            Chip(text: "Partial")
        }
    }

    /// "55 min" with the number in numerals; hours read "1 h 20".
    private var minutes: some View {
        let m = log.minutes
        let text: Text = m >= 60
            ? Text("\(m / 60)").font(.numerals(22, relativeTo: .title3))
                + Text(" h ").font(.caption.weight(.medium)).foregroundStyle(Color.mute)
                + Text(String(format: "%02d", m % 60)).font(.numerals(22, relativeTo: .title3))
            : Text("\(m)").font(.numerals(22, relativeTo: .title3))
                + Text(" min").font(.caption.weight(.medium)).foregroundStyle(Color.mute)
        return text
            .monospacedDigit()
            .foregroundStyle(Color.ink.opacity(0.85))
            .fixedSize()
            .accessibilityLabel(Format.minutes(m))
    }
}

private struct EntranceIf: ViewModifier {
    let index: Int
    let active: Bool

    func body(content: Content) -> some View {
        if active { content.entrance(index) } else { content }
    }
}

/// A list row that dims a touch while pressed, as a system list row does.
private struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.ink.opacity(configuration.isPressed ? 0.05 : 0))
            .animation(Motion.press, value: configuration.isPressed)
    }
}
