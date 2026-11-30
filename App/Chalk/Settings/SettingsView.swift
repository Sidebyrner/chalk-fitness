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
    @State private var serverURL = SyncSettings.url?.absoluteString ?? ""
    @State private var deviceToken = SyncSettings.token ?? ""
    private let sync = SyncEngine.shared

    private var store: Store { Store(context: context) }

    private func saveServer() {
        let trimmed = serverURL.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: trimmed), let scheme = url.scheme, ["https", "http"].contains(scheme), url.host != nil else {
            notice = "That address doesn't look right. It starts with https:// and is your server's Tailscale name."
            return
        }
        notice = nil
        // A different server starts from scratch: send everything, pull everything.
        if SyncSettings.url != url { sync.resetState() }
        SyncSettings.url = url
        SyncSettings.token = deviceToken.trimmingCharacters(in: .whitespaces)
        Task {
            await sync.sync()
            Adapter(store: store).run()
            await Reminders.rebuild(store: store)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Server address", text: $serverURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.URL)
                    SecureField("Device token", text: $deviceToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(sync.phase == .syncing ? "Syncing…" : "Save and sync now") { saveServer() }
                        .disabled(sync.phase == .syncing || serverURL.isEmpty || deviceToken.isEmpty)
                    if let error = sync.lastError {
                        Text(error).foregroundStyle(Color.bad)
                    } else if let at = sync.lastSyncAt {
                        (Text("Synced ") + Text(at, style: .relative) + Text(" ago. ") + Text(sync.lastSummary ?? ""))
                            .foregroundStyle(Color.mute)
                    }
                } header: {
                    Text("Home server")
                } footer: {
                    Text("Your server on Tailscale, where Claude reads your training and writes plans and session times. The address looks like https://chalk.your-tailnet.ts.net:8443. The token is the server's DEVICE_TOKEN and stays in this iPhone's Keychain. Without a server, everything still works on this iPhone.")
                }
                .listRowBackground(Color.surface)

                ConnectedServicesSection()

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
                    Toggle("Read Apple Health", isOn: $health)
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text("Reads sleep, HRV and resting heart rate to estimate recovery when there's no Whoop score, and workouts from your watch and other apps so they count toward your week. The estimate needs a week of HRV history. Chalk never writes to Health.")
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
                    LabeledContent("Data", value: sync.isConfigured ? "This iPhone and your server" : "On this iPhone")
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
                        await sync.sync()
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
