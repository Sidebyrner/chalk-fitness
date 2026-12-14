import SwiftUI

#if DEBUG
import AppKit

/// Launch arguments for screenshots, Debug builds only:
///
///   open Chalk.app --args -ChalkMacSection moves -ChalkQAAppearance dark -ChalkQAMove "Couch stretch"
///
/// `-AppleInterfaceStyle` in the argument domain does not change a running app's
/// appearance, so this sets `NSApp.appearance` instead. `ChalkQAMove` opens that move's
/// detail in Moves. Neither is written back to the app's defaults.
enum MacQA {
    static var move: String? { UserDefaults.standard.string(forKey: "ChalkQAMove") }

    @MainActor static func applyAppearance() {
        switch UserDefaults.standard.string(forKey: "ChalkQAAppearance") {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: break
        }
    }
}
#endif
