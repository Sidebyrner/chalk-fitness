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
            } header: {
                Text("Home server")
            } footer: {
                Text("The same server and device token as your phone. Tailscale must be on.")
                    .foregroundStyle(Color.mute)
            }

            Section {
                LabeledContent("Status") {
                    HStack(spacing: 7) {
                        Circle().fill(statusColor).frame(width: 7, height: 7).accessibilityHidden(true)
                        status.foregroundStyle(notice != nil || sync.lastError != nil ? Color.bad : Color.mute)
                            .multilineTextAlignment(.trailing)
                    }
                }
                if notice == nil, sync.lastError == nil, let summary = sync.lastSummary, !summary.isEmpty {
                    LabeledContent("Last sync", value: summary)
                        .foregroundStyle(Color.mute)
                }
            } header: {
                Text("Sync")
            } footer: {
                HStack {
                    Text("The Mac reads and edits your plan and history; logging, recovery from Health and reminders stay on the phone.")
                        .foregroundStyle(Color.mute)
                    Spacer(minLength: 16)
                    Button(sync.phase == .syncing ? "Syncing…" : "Save and Sync Now") { save() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(sync.phase == .syncing || serverURL.isEmpty || deviceToken.isEmpty)
                }
                .padding(.top, 4)
            }
        }
        .formStyle(.grouped)
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var status: some View {
        if let notice {
            Text(notice)
        } else if !sync.isConfigured {
            Text("Not connected")
        } else if sync.phase == .syncing {
            Text("Syncing…")
        } else if let error = sync.lastError {
            Text(error)
        } else if let at = sync.lastSyncAt {
            Text("Synced ") + Text(at, style: .relative) + Text(" ago")
        } else {
            Text("Not synced yet")
        }
    }

    private var statusColor: Color {
        if notice != nil || sync.lastError != nil { return Color.bad }
        if sync.phase == .syncing { return Color.accent }
        return sync.isConfigured && sync.lastSyncAt != nil ? Color.good : Color.mute.opacity(0.6)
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
