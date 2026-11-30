import SwiftUI
import SwiftData

@main
struct ChalkApp: App {
    let container: ModelContainer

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
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(.accent)
        }
        .modelContainer(container)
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
