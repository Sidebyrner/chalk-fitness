import SwiftUI
import SwiftData
import UserNotifications

@main
struct ChalkApp: App {
    let container: ModelContainer
    @Environment(\.scenePhase) private var scenePhase

    init() {
        do {
            container = try ModelContainer(
                for: Schema(versionedSchema: ChalkSchemaV4.self),
                migrationPlan: ChalkMigrationPlan.self)
        } catch {
            fatalError("Could not open the Chalk store: \(error)")
        }
        Seed.runIfNeeded(container.mainContext)
        MoveLibrary.topUp(container.mainContext)
        #if DEBUG
        DemoHistory.runIfRequested(container.mainContext)
        #endif
        SyncEngine.shared.configure(container)
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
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
    /// Also set by `NotificationRouter`, so the weekly summary opens Week.
    @AppStorage(NotificationRouter.tabKey) private var tab = "today"

    var body: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "sun.max", value: "today") { TodayView() }
            Tab("Plan", systemImage: "list.bullet.rectangle", value: "plan") { PlanView() }
            Tab("Week", systemImage: "checkmark.seal", value: "week") { WeekView() }
            Tab("Trends", systemImage: "chart.xyaxis.line", value: "trends") { TrendsView() }
        }
    }
}
