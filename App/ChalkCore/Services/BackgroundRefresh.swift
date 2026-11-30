import BackgroundTasks
import Foundation
import SwiftData

/// Background app refresh: pull what Claude changed (times above all), run the engine and
/// rebuild reminders, so a session booked while the app is closed still gets its reminder.
/// iOS decides when this runs; asking for hourly is a hint, not a promise (ARCHITECTURE.md §10).
@MainActor
enum BackgroundRefresh {
    static let identifier = "co.connor.chalk.refresh"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func run(_ container: ModelContainer) async {
        schedule()
        let store = Store(context: container.mainContext)
        await SyncEngine.shared.sync()
        await RecoveryRefresh.refreshEstimate(store: store)
        Adapter(store: store).run()
        await Reminders.rebuild(store: store)
        WidgetPublisher.publish(store: store)
        await SyncEngine.shared.sync()
    }
}
