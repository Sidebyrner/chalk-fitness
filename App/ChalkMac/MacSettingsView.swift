import SwiftUI
import SwiftData

/// Settings window (⌘,): the home server. The token stays in this Mac's Keychain.
struct MacSettingsView: View {
    @Environment(\.modelContext) private var context
    @State private var serverURL = SyncSettings.url?.absoluteString ?? ""
    @State private var deviceToken = SyncSettings.token ?? ""
    @State private var notice: String?
    private let sync = SyncEngine.shared

    var body: some View {
        Form {
            Section {
                TextField("Server address", text: $serverURL, prompt: Text("https://chalk.your-tailnet.ts.net:8443"))
                    .autocorrectionDisabled()
                    .textContentType(.URL)
                SecureField("Device token", text: $deviceToken)
                HStack {
                    Button(sync.phase == .syncing ? "Syncing…" : "Save and Sync Now") { save() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(sync.phase == .syncing || serverURL.isEmpty || deviceToken.isEmpty)
                    Spacer()
                }
                if let notice {
                    Text(notice).foregroundStyle(Color.bad)
                } else if let error = sync.lastError {
                    Text(error).foregroundStyle(Color.bad)
                } else if let at = sync.lastSyncAt {
                    (Text("Synced ") + Text(at, style: .relative) + Text(" ago. ") + Text(sync.lastSummary ?? ""))
                        .foregroundStyle(Color.mute)
                }
            } header: {
                Text("Home server")
            } footer: {
                Text("The same server and device token as your phone. The Mac reads and edits your plan and history; logging, recovery from Health and reminders stay on the phone. Tailscale must be on.")
                    .foregroundStyle(Color.mute)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .padding(.vertical, 8)
    }

    private func save() {
        let trimmed = serverURL.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: trimmed), let scheme = url.scheme, ["https", "http"].contains(scheme), url.host != nil else {
            notice = "That address doesn't look right. It starts with https:// and is your server's Tailscale name."
            return
        }
        notice = nil
        if SyncSettings.url != url { sync.resetState() }
        SyncSettings.url = url
        SyncSettings.token = deviceToken.trimmingCharacters(in: .whitespaces)
        Task { await sync.sync() }
    }
}
