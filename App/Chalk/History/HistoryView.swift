import SwiftUI
import SwiftData
import ChalkKit

/// Every workout, newest first, grouped by week. Add one after the fact with +.
struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkoutLog.startedAt, order: .reverse) private var logs: [WorkoutLog]
    /// Shown as a sheet from Today, it needs a way back.
    var showsDone = false

    @State private var path: [UUID] = []
    @State private var showQuickEntry = false

    private var store: Store { Store(context: context) }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if visible.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing logged yet", systemImage: "clock")
                    } description: {
                        Text("Workouts you finish show up here. Add one you did without the app with the plus button.")
                    } actions: {
                        Button("Add a workout") { showQuickEntry = true }
                            .buttonStyle(.secondary)
                            .frame(width: 200)
                    }
                } else {
                    list
                }
            }
            .screenBackground()
            .navigationTitle("History")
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

    private var list: some View {
        List {
            ForEach(weeks, id: \.start) { week in
                Section {
                    ForEach(week.logs) { log in
                        NavigationLink(value: log.id) {
                            LogRow(log: log, summary: LogSummary(store: store).line(for: log))
                        }
                        .listRowBackground(Color.surface)
                    }
                } header: {
                    Text(header(for: week.start, count: week.logs.count))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.mute)
                        .textCase(nil)
                }
            }
        }
        .formSurface()
        #if os(macOS)
        // A readable column with margins, not rows stretched across the window.
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        #endif
    }

    private func header(for start: Date, count: Int) -> String {
        let days = Set(weeks.first { $0.start == start }?.logs.map { store.calendar.startOfDay(for: $0.startedAt) } ?? []).count
        return "Week of \(start.formatted(.dateTime.day().month(.abbreviated))). \(days) day\(days == 1 ? "" : "s") trained."
    }
}

private struct LogRow: View {
    let log: WorkoutLog
    let summary: String

    var body: some View {
        HStack(spacing: 10) {
        KindMark(kind: log.isMinimum ? .minimum : log.kind, height: 32)
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(log.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                Spacer()
                if log.isOpen {
                    Chip(text: "In progress", tone: .warn)
                } else if log.isMinimum {
                    Chip(text: "Minimum", tone: .good)
                }
            }
            Text("\(log.startedAt.formatted(.dateTime.weekday(.wide).day().month())). \(log.isOpen ? "" : Format.minutes(log.minutes) + ". ")\(summary)")
                .font(.footnote).foregroundStyle(Color.mute)
        }
        }
        .padding(.vertical, 4)
    }
}
