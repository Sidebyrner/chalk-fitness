import SwiftUI
import SwiftData

@main
struct ChalkApp: App {
    let container: ModelContainer
    @Environment(\.scenePhase) private var scenePhase

    init() {
        do {
            container = try ModelContainer(
                for: Schema(versionedSchema: ChalkSchemaV1.self),
                migrationPlan: ChalkMigrationPlan.self)
        } catch {
            fatalError("Could not open the Chalk store: \(error)")
        }
        Seed.runIfNeeded(container.mainContext)
        #if DEBUG
        DemoHistory.runIfRequested(container.mainContext)
        #endif
        SyncEngine.shared.configure(container)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(.accent)
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                BackgroundRefresh.schedule()
                Task { await SyncEngine.shared.sync() }
            }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) { [container] in
            await BackgroundRefresh.run(container)
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Today", systemImage: "sun.max") { TodayView() }
            Tab("Plan", systemImage: "list.bullet.rectangle") { PlanView() }
            Tab("Week", systemImage: "checkmark.seal") { WeekView() }
            Tab("History", systemImage: "clock.arrow.circlepath") { HistoryView() }
        }
    }
}
