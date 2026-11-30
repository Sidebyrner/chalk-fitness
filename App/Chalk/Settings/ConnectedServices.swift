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
                    .disabled(busy != nil)
            }
        } header: {
            Text("Whoop and Strava")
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
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                Text(detail(item))
                    .font(.footnote)
                    .foregroundStyle(item.lastError != nil ? Color.warn : Color.mute)
            }
            Spacer()
            if !item.configured {
                EmptyView()
            } else if item.connected {
                Button("Disconnect") { confirmDisconnect = item }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Color.mute)
            } else {
                Button(busy == item.provider ? "Opening…" : "Connect") { connect(item) }
                    .buttonStyle(.borderless)
                    .fontWeight(.semibold)
                    .disabled(busy != nil)
            }
        }
        .padding(.vertical, 2)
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
