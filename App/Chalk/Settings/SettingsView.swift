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
    @State private var nudges = Reminders.nudgesEnabled
    @State private var quietOn = Reminders.quietHours.on
    @State private var quietStart = Reminders.quietHours.start
    @State private var quietEnd = Reminders.quietHours.end
    @State private var health = RecoveryRefresh.healthEnabled
    @State private var notice: String?
    @State private var serverURL = SyncSettings.url?.absoluteString ?? ""
    @State private var deviceToken = SyncSettings.token ?? ""
    /// The bar shows "Settings" once the header has scrolled away.
    @State private var titleScrolledAway = false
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
                header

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
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentText)
                        .disabled(sync.phase == .syncing || serverURL.isEmpty || deviceToken.isEmpty)
                    if let error = sync.lastError {
                        statusLine(Text(error), color: .bad)
                    } else if let at = sync.lastSyncAt {
                        statusLine(Text("Synced ") + Text(at, style: .relative) + Text(" ago. ") + Text(sync.lastSummary ?? ""), color: .good)
                    }
                } header: {
                    FormHeader(text: "Home server")
                } footer: {
                    Text("Your server on Tailscale, where Claude reads your training and writes plans and session times. The address looks like https://chalk.your-tailnet.ts.net:8443. The token is the server's DEVICE_TOKEN and stays in this iPhone's Keychain. Without a server, everything still works on this iPhone.")
                }
                .listRowBackground(Color.surface)

                ConnectedServicesSection()

                Section {
                    Toggle("Workout reminders", isOn: $reminders)
                        .tint(Color.good)
                    if reminders, let settings = settingsRows.first {
                        Stepper("\(settings.reminderLeadMinutes) minutes before",
                                value: Binding(get: { settings.reminderLeadMinutes },
                                               set: { settings.reminderLeadMinutes = $0; settings.updatedAt = .now; rebuild() }),
                                in: 10...120, step: 5)
                    }
                } header: {
                    FormHeader(text: "Reminders")
                } footer: {
                    Text("Reminders fire from the times set on sessions, plus a summary on Sunday evening.")
                }
                .listRowBackground(Color.surface)

                Section {
                    Toggle("Streak nudges", isOn: $nudges)
                        .tint(Color.good)
                    if nudges {
                        Toggle("Quiet hours", isOn: $quietOn)
                            .tint(Color.good)
                        if quietOn {
                            DatePicker("From", selection: clock($quietStart), displayedComponents: .hourAndMinute)
                            DatePicker("To", selection: clock($quietEnd), displayedComponents: .hourAndMinute)
                        }
                    }
                    #if DEBUG
                    NavigationLink("Pending notifications") { PendingNotificationsView() }
                    #endif
                } header: {
                    FormHeader(text: "Streak")
                } footer: {
                    Text("Up to three nudges on a training day that hasn't counted yet, the last before the day ends at 4 am, and a note the morning after a missed day. They stop the moment a workout or the 12 minute version is logged, and never come on rest days. Quiet hours move them out of a shift.")
                }
                .listRowBackground(Color.surface)

                Section {
                    Toggle("Read Apple Health", isOn: $health)
                        .tint(Color.good)
                } header: {
                    FormHeader(text: "Apple Health")
                } footer: {
                    Text("Reads sleep, HRV and resting heart rate to estimate recovery when there's no Whoop score, and workouts from your watch and other apps so they count toward your week. The estimate needs a week of HRV history. Chalk never writes to Health.")
                }
                .listRowBackground(Color.surface)

                if let notice {
                    Section { statusLine(Text(notice), color: .warn) }
                        .listRowBackground(Color.surface)
                }

                Section {
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Export everything as JSON", systemImage: "square.and.arrow.up")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Color.accentText)
                        }
                    }
                    if !csvURLs.isEmpty {
                        ShareLink(items: csvURLs) {
                            Label("Export logs as CSV", systemImage: "tablecells")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Color.accentText)
                        }
                    }
                    if let exportError {
                        statusLine(Text(exportError), color: .bad)
                    } else if exportURL == nil {
                        ProgressView()
                    }
                } header: {
                    FormHeader(text: "Your data")
                } footer: {
                    Text("JSON holds everything, the plan included. CSV gives one file each for workouts, sets, climbs, hangs, recovery, shoulder check-ins and changes. \(logs.filter { $0.deletedAt == nil }.count) workouts so far.")
                }
                .listRowBackground(Color.surface)

                Section {
                    LabeledContent("Version") {
                        Text(version).monospacedDigit()
                    }
                    LabeledContent("Data", value: sync.isConfigured ? "This iPhone and your server" : "On this iPhone")
                } header: {
                    FormHeader(text: "About")
                }
                .listRowBackground(Color.surface)
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 90
            } action: { _, away in
                withAnimation(Motion.snappy) { titleScrolledAway = away }
            }
            .navigationTitle(titleScrolledAway ? "Settings" : "")
            .inlineTitle()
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
            .onChange(of: nudges) { _, on in
                Task {
                    if on, !(await Reminders.requestAccess()) {
                        notice = "Notifications are off for Chalk. Turn them on in the iPhone's Settings app, under Notifications."
                        nudges = false
                    }
                    Reminders.nudgesEnabled = nudges
                    rebuild()
                }
            }
            .onChange(of: quietOn) { saveQuiet() }
            .onChange(of: quietStart) { saveQuiet() }
            .onChange(of: quietEnd) { saveQuiet() }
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

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// The app's name in the display face with a stroke of chalk under it.
    private var header: some View {
        Section {
            Text("Settings")
                .font(.screenTitle)
                .tracking(-0.9)
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
            .listRowBackground(Color.clear)
        }
    }

    /// A sync, export or permission message with a dot in its tone.
    private func statusLine(_ text: Text, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(color).frame(width: 7, height: 7)
                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 4 }
                .accessibilityHidden(true)
            text.font(.subheadline).foregroundStyle(color == .good ? Color.mute : color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func saveQuiet() {
        Reminders.quietHours = (quietOn, quietStart, quietEnd)
        rebuild()
    }

    /// Minutes after midnight as a time of day for the picker.
    private func clock(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(byAdding: .minute, value: minutes.wrappedValue, to: Calendar.current.startOfDay(for: .now)) ?? .now },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            })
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
