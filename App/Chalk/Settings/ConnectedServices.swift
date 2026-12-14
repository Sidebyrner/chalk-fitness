import SwiftUI

/// Whoop and Strava, connected on the home server. Sign-in opens in Safari on the
/// tailnet; the tokens never come to the phone.
struct ConnectedServicesSection: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var items: [IntegrationStatus] = []
    @State private var error: String?
    @State private var busy: String?
    @State private var confirmDisconnect: IntegrationStatus?
    private let sync = SyncEngine.shared

    /// Refreshes on returning from Safari and after each sync (a server saved, an import run).
    private var refreshKey: String { "\(scenePhase)|\(sync.lastSyncAt?.timeIntervalSince1970 ?? 0)|\(sync.isConfigured)" }

    private var client: SyncClient? {
        guard let url = SyncSettings.url, let token = SyncSettings.token else { return nil }
        return SyncClient(base: url, token: token)
    }

    var body: some View {
        Section {
            if client == nil {
                Text("Connect the home server first.").foregroundStyle(Color.mute)
            } else if items.isEmpty, error == nil {
                ProgressView()
            }
            ForEach(items) { item in row(item) }
            if let error { Text(error).foregroundStyle(Color.bad) }
            if items.contains(where: \.connected) {
                Button(busy == "import" ? "Importing…" : "Import now") { importNow() }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accentText)
                    .disabled(busy != nil)
            }
        } header: {
            FormHeader(text: "Whoop and Strava")
        } footer: {
            Text("Your server signs in and checks every 30 minutes, so Claude sees fresh recovery even when this iPhone is closed. Whoop recovery replaces the estimate. Runs, rides and other sports count toward your week, merged with Apple Health so each is counted once.")
        }
        .listRowBackground(Color.surface)
        .task(id: refreshKey) { if scenePhase == .active { await refresh() } }
        .confirmationDialog(confirmDisconnect.map { "Disconnect \($0.name)?" } ?? "", isPresented: Binding(get: { confirmDisconnect != nil }, set: { if !$0 { confirmDisconnect = nil } }), titleVisibility: .visible) {
            if let item = confirmDisconnect {
                Button("Disconnect", role: .destructive) { disconnect(item) }
            }
        } message: {
            Text("The server forgets the sign-in. What was already imported stays.")
        }
    }

    @ViewBuilder private func row(_ item: IntegrationStatus) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: symbol(item))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(item.connected ? Color.ink : Color.mute)
                    .frame(width: 36, height: 36)
                    .background(Color.tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                Text(item.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.ink)
                Spacer(minLength: 8)
                status(item)
            }
            Text(detail(item))
                .font(.footnote)
                .foregroundStyle(item.lastError != nil ? Color.warn : Color.mute)
                .fixedSize(horizontal: false, vertical: true)
            if item.configured {
                if item.connected {
                    Button("Disconnect") { confirmDisconnect = item }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.bad)
                        .frame(minHeight: 44)
                        .buttonStyle(.borderless)
                } else {
                    Button(busy == item.provider ? "Opening…" : "Connect") { connect(item) }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.onAccent)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(Color.accent, in: Capsule())
                        .buttonStyle(.borderless)
                        .disabled(busy != nil)
                        .opacity(busy != nil ? 0.5 : 1)
                }
            }
        }
        .padding(.vertical, 6)
    }

    /// The state in one word on a chip: connected, not connected, not set up, or a problem.
    @ViewBuilder private func status(_ item: IntegrationStatus) -> some View {
        if !item.configured {
            Chip(text: "Not set up")
        } else if !item.connected {
            Chip(text: "Not connected")
        } else if item.lastError != nil {
            Chip(text: "Needs a look", tone: .warn)
        } else {
            Chip(text: "Connected", tone: .good)
        }
    }

    private func symbol(_ item: IntegrationStatus) -> String {
        switch item.provider {
        case "whoop": "waveform.path.ecg"
        case "strava": "figure.run"
        default: "link"
        }
    }

    private func detail(_ item: IntegrationStatus) -> String {
        if !item.configured { return "Not set up on the server yet. Its client id and secret go in /etc/chalk.env." }
        if !item.connected { return "Not connected." }
        if let e = item.lastError { return e }
        var text = item.athlete.map { "Connected as \($0)." } ?? "Connected."
        if let at = item.lastSuccessAt { text += " Checked \(at.formatted(.relative(presentation: .named)))." }
        return text
    }

    private func refresh() async {
        guard let client else { return }
        do {
            items = try await client.integrations()
            error = nil
        } catch {
            self.error = (error as? SyncError)?.message ?? error.localizedDescription
        }
    }

    private func connect(_ item: IntegrationStatus) {
        guard let client else { return }
        busy = item.provider
        Task {
            defer { busy = nil }
            do { openURL(try await client.link(item.provider)) } catch { self.error = (error as? SyncError)?.message ?? error.localizedDescription }
        }
    }

    private func disconnect(_ item: IntegrationStatus) {
        guard let client else { return }
        Task {
            do { items = try await client.disconnect(item.provider) } catch { self.error = (error as? SyncError)?.message ?? error.localizedDescription }
        }
    }

    private func importNow() {
        guard let client else { return }
        busy = "import"
        Task {
            defer { busy = nil }
            do {
                try await client.importNow()
                await sync.sync()
                await refresh()
            } catch {
                self.error = (error as? SyncError)?.message ?? error.localizedDescription
            }
        }
    }
}
