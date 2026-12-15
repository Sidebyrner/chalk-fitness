import SwiftUI
import WidgetKit

@main
struct ChalkWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        RecoveryWidget()
        StreakWidget()
        SessionLiveActivityWidget()
    }
}
