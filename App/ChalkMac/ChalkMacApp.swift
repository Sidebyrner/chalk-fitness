import SwiftUI
import SwiftData

/// The Mac app (CLAUDE.md §6.8, DESIGN.md §8): the same store and sync as the phone,
/// for reviewing and editing at a desk. Logging happens on the phone; the Mac never runs
/// the adaptation engine, reads Health or schedules reminders.
@main
struct ChalkMacApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(
                for: Schema(versionedSchema: ChalkSchemaV8.self),
                migrationPlan: ChalkMigrationPlan.self)
        } catch {
            fatalError("Could not open the Chalk store: \(error)")
        }
        Seed.runIfNeeded(container.mainContext)
        MoveLibrary.topUp(container.mainContext)
        SyncEngine.shared.configure(container)
    }

    var body: some Scene {
        WindowGroup("Chalk", id: "main") {
            MacRootView()
                .tint(Color.accentText)
                .frame(minWidth: 860, minHeight: 560)
        }
        .defaultSize(width: 1280, height: 860)
        .modelContainer(container)
        .commands { MacCommands() }

        Settings {
            MacSettingsView()
                .tint(Color.accentText)
                .modelContainer(container)
        }
    }
}

/// Menu commands: sync, and one shortcut per section.
struct MacCommands: Commands {
    @AppStorage(MacSection.storageKey) private var section: MacSection = .today

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Sync Now") { Task { await SyncEngine.shared.sync() } }
                .keyboardShortcut("r")
        }
        CommandMenu("Go") {
            ForEach(Array(MacSection.allCases.enumerated()), id: \.element) { i, item in
                Button(item.title) { section = item }
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
            }
        }
    }
}
