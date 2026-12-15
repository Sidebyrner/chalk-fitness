#if DEBUG
import SwiftUI
import UserNotifications

/// Every pending local notification, soonest first, for checking the nudges: the cap, nothing
/// on rest days, today's gone after a finish, the pain and red-day copy.
struct PendingNotificationsView: View {
    @Environment(\.modelContext) private var context
    @State private var rows: [Row] = []

    struct Row: Identifiable {
        var id: String
        var at: Date?
        var title: String
        var body: String
    }

    var body: some View {
        List {
            Section {
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.at.map { $0.formatted(.dateTime.weekday(.abbreviated).hour().minute()) } ?? "No date")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Color.mute)
                        Text(row.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                        Text(row.body).font(.footnote).foregroundStyle(Color.ink)
                        Text(row.id).font(.caption2.monospaced()).foregroundStyle(Color.mute)
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("\(rows.count) pending, cap \(Reminders.cap)")
            }
            .listRowBackground(Color.surface)
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Pending")
        .toolbar {
            Button("Rebuild") {
                Task {
                    await Reminders.rebuild(store: Store(context: context))
                    await load()
                }
            }
        }
        .task {
            await Reminders.rebuild(store: Store(context: context))
            await load()
        }
    }

    private func load() async {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        rows = requests.map {
            Row(id: $0.identifier, at: ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate(),
                title: $0.content.title, body: $0.content.body)
        }
        .sorted { ($0.at ?? .distantFuture) < ($1.at ?? .distantFuture) }
    }
}
#endif
