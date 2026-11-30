import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var logs: [WorkoutLog]

    @State private var exportURL: URL?
    @State private var exportError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Export everything as JSON", systemImage: "square.and.arrow.up")
                        }
                    } else if let exportError {
                        Text(exportError).foregroundStyle(Color.bad)
                    } else {
                        ProgressView()
                    }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("Every workout, set, climb and the plan, in one file. \(logs.filter { $0.deletedAt == nil }.count) workouts so far.")
                }
                .listRowBackground(Color.surface)

                Section("Shoulder") {
                    LabeledContent("Risky movements", value: "Warn and suggest a swap")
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
        }
    }

    private func prepareExport() {
        do {
            exportURL = try Exporter(store: Store(context: context)).jsonFile()
        } catch {
            exportError = "Export failed: \(error.localizedDescription). Try again after restarting the app."
        }
    }
}
