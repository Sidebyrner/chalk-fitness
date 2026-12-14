import SwiftUI
import SwiftData

enum MacSection: String, CaseIterable, Identifiable {
    case today, plan, moves, history, week, trends

    static let storageKey = "ChalkMacSection"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .plan: "Plan"
        case .moves: "Moves"
        case .history: "History"
        case .week: "Week"
        case .trends: "Trends"
        }
    }

    var icon: String {
        switch self {
        case .today: "sun.max"
        case .plan: "list.bullet.rectangle"
        case .moves: "figure.strengthtraining.traditional"
        case .history: "clock.arrow.circlepath"
        case .week: "checkmark.seal"
        case .trends: "chart.xyaxis.line"
        }
    }
}

/// Sidebar and a wide content area. Syncs on open, every five minutes while the window
/// is up, and on ⌘R.
struct MacRootView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(MacSection.storageKey) private var section: MacSection = .today
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedMove: UUID?
    private let sync = SyncEngine.shared

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<MacSection?>(get: { section }, set: { if let s = $0 { section = s } })) {
                ForEach(MacSection.allCases) { item in
                    Label(item.title, systemImage: item.icon).tag(item)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
            .safeAreaInset(edge: .bottom) { syncStatus }
        } detail: {
            Group {
                switch section {
                case .today: MacTodayView()
                case .plan: MacPlanView()
                case .moves: MacMovesView(selected: $selectedMove)
                case .history: HistoryView()
                case .week: WeekView()
                case .trends: TrendsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await sync.sync() }
                } label: {
                    Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(sync.phase == .syncing || !sync.isConfigured)
                .help("Sync with your home server (⌘R)")
            }
        }
        .task {
            while !Task.isCancelled {
                Store(context: context).pruneUntouchedSessions(olderThan: 600)
                await sync.sync()
                try? await Task.sleep(for: .seconds(300))
            }
        }
        #if DEBUG
        .onAppear {
            MacQA.applyAppearance()
            if let name = MacQA.move, let exercise = (try? context.fetch(FetchDescriptor<Exercise>()))?.first(where: { $0.name == name && $0.deletedAt == nil }) {
                selectedMove = exercise.id
            }
        }
        #endif
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await sync.sync() } }
        }
    }

    @ViewBuilder private var syncStatus: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !sync.isConfigured {
                Text("Not connected. Add your server in Settings (⌘,).")
            } else if sync.phase == .syncing {
                Text("Syncing…")
            } else if let error = sync.lastError {
                Text(error).foregroundStyle(Color.bad)
            } else if let at = sync.lastSyncAt {
                (Text("Synced ") + Text(at, style: .relative) + Text(" ago"))
            }
        }
        .font(.caption)
        .foregroundStyle(Color.mute)
        .lineLimit(3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }
}


/// Moves on the Mac: the library on the left, the chosen move beside it (DESIGN.md §8).
struct MacMovesView: View {
    @Binding var selected: UUID?
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    var body: some View {
        GeometryReader { geo in
            let listWidth = min(380, max(300, geo.size.width * 0.38))
            HStack(spacing: 0) {
                NavigationStack {
                    MovesView(showsCancel: false, onSelect: { selected = $0 }, selectedId: selected)
                }
                .frame(width: listWidth)
                Divider()
                NavigationStack {
                    if let id = selected, let exercise = exercises.first(where: { $0.id == id }) {
                        MoveDetailView(exercise: exercise).id(id)
                    } else {
                        ContentUnavailableView("Choose a move", systemImage: "figure.strengthtraining.traditional",
                                               description: Text("Pick a move on the left to see how it's done."))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .screenBackground()
                    }
                }
                .frame(width: max(0, geo.size.width - listWidth - 1))
            }
        }
        .onAppear {
            if selected == nil { selected = exercises.first(where: { $0.deletedAt == nil })?.id }
        }
    }
}
