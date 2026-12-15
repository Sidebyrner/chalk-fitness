import ChalkKit
import SwiftUI
import SwiftData

enum MacSection: String, CaseIterable, Identifiable {
    // Drills come last so ⌘1 to ⌘6 keep their sections.
    case today, plan, moves, history, week, trends, drills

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
        case .drills: "Swim drills"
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
        case .drills: "figure.pool.swim"
        }
    }

    /// ⌘1 to ⌘7, in sidebar order (MacCommands).
    var shortcut: String { "⌘\((Self.allCases.firstIndex(of: self) ?? 0) + 1)" }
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
                    Label(item.title, systemImage: item.icon)
                        .font(.body.weight(section == item ? .semibold : .regular))
                        .help("\(item.title) (\(item.shortcut))")
                        .tag(item)
                }
            }
            .listStyle(.sidebar)
            .tint(Color.accent)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 250)
            .safeAreaInset(edge: .top, spacing: 0) { SidebarWordmark() }
            .safeAreaInset(edge: .bottom, spacing: 0) { SyncStatusLine(sync: sync) }
        } detail: {
            Group {
                switch section {
                case .today: MacTodayView()
                case .plan: MacPlanView()
                case .moves: MacMovesView(selected: $selectedMove)
                case .history: HistoryView()
                case .week: WeekView()
                case .trends: TrendsView()
                case .drills: MacDrillsView()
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
                        .symbolEffect(.rotate, options: .repeating, isActive: sync.phase == .syncing)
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
                Rectangle().fill(Color.line).frame(width: 1)
                NavigationStack {
                    if let id = selected, let exercise = exercises.first(where: { $0.id == id }) {
                        MoveDetailView(exercise: exercise).id(id)
                    } else {
                        MacEmptyState(title: "Choose a move", symbol: "figure.strengthtraining.traditional",
                                      message: "Pick a move on the left to see how it's done.")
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

/// Swim drills on the Mac: the library on the left, the chosen drill beside it.
struct MacDrillsView: View {
    @AppStorage("ChalkMacDrill") private var selected = SwimDrill.all.first?.id ?? ""

    var body: some View {
        GeometryReader { geo in
            let listWidth = min(380, max(300, geo.size.width * 0.38))
            HStack(spacing: 0) {
                NavigationStack {
                    SwimDrillsView(onSelect: { selected = $0 }, selectedId: selected)
                }
                .frame(width: listWidth)
                Rectangle().fill(Color.line).frame(width: 1)
                NavigationStack {
                    if let drill = SwimDrill.named(selected) {
                        SwimDrillDetailView(drill: drill).id(drill.id)
                    } else {
                        MacEmptyState(title: "Choose a drill", symbol: "figure.pool.swim",
                                      message: "Pick a drill on the left to see how it's done.")
                    }
                }
                .frame(width: max(0, geo.size.width - listWidth - 1))
            }
        }
    }
}
