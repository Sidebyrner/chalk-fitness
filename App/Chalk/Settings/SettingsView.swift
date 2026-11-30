import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var logs: [WorkoutLog]
    @Query private var settingsRows: [AppSettings]

    @State private var exportURL: URL?
    @State private var csvURLs: [URL] = []
    @State private var exportError: String?
    @State private var reminders = Reminders.enabled
    @State private var health = RecoveryRefresh.healthEnabled
    @State private var notice: String?

    private var store: Store { Store(context: context) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Workout reminders", isOn: $reminders)
                    if reminders, let settings = settingsRows.first {
                        Stepper("\(settings.reminderLeadMinutes) minutes before",
                                value: Binding(get: { settings.reminderLeadMinutes },
                                               set: { settings.reminderLeadMinutes = $0; settings.updatedAt = .now; rebuild() }),
                                in: 10...120, step: 5)
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text("Reminders fire from the times set on sessions, plus a summary on Sunday evening.")
                }
                .listRowBackground(Color.surface)

                Section {
                    Toggle("Estimate recovery from Apple Health", isOn: $health)
                } header: {
                    Text("Recovery")
                } footer: {
                    Text("Reads sleep, HRV and resting heart rate. Needs a week of HRV history. A score you type in wins over the estimate. Chalk never writes to Health.")
                }
                .listRowBackground(Color.surface)

                if let notice {
                    Section { Text(notice).foregroundStyle(Color.warn) }
                        .listRowBackground(Color.surface)
                }

                Section {
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Export everything as JSON", systemImage: "square.and.arrow.up")
                        }
                    }
                    if !csvURLs.isEmpty {
                        ShareLink(items: csvURLs) {
                            Label("Export logs as CSV", systemImage: "tablecells")
                        }
                    }
                    if let exportError {
                        Text(exportError).foregroundStyle(Color.bad)
                    } else if exportURL == nil {
                        ProgressView()
                    }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("JSON holds everything, the plan included. CSV gives one file each for workouts, sets, climbs, hangs, recovery, shoulder check-ins and changes. \(logs.filter { $0.deletedAt == nil }.count) workouts so far.")
                }
                .listRowBackground(Color.surface)

                Section("About") {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    LabeledContent("Data", value: "On this iPhone")
                }
                .listRowBackground(Color.surface)
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { prepareExport() }
            .onChange(of: reminders) { _, on in
                Task {
                    if on, !(await Reminders.requestAccess()) {
                        notice = "Notifications are off for Chalk. Turn them on in the iPhone's Settings app, under Notifications."
                        reminders = false
                    }
                    Reminders.enabled = reminders
                    rebuild()
                }
            }
            .onChange(of: health) { _, on in
                RecoveryRefresh.healthEnabled = on
                guard on else { return }
                Task {
                    do {
                        try await HealthReader.shared.requestAccess()
                        await RecoveryRefresh.refreshEstimate(store: store)
                        Adapter(store: store).run()
                    } catch {
                        notice = "Apple Health didn't respond: \(error.localizedDescription)"
                    }
                }
            }
        }
    }

    private func rebuild() {
        store.save()
        Task { await Reminders.rebuild(store: store) }
    }

    private func prepareExport() {
        let exporter = Exporter(store: store)
        do {
            exportURL = try exporter.jsonFile()
            csvURLs = try exporter.csvFiles()
        } catch {
            exportError = "Export failed: \(error.localizedDescription). Try again after restarting the app."
        }
    }
}
