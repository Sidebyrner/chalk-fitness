import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// docs/DESIGN.md section 1. Chalk & Slate in light mode, Night Shift in dark mode.
// Views use these names only, never raw colours.

extension Color {
    static let paper = Color(light: 0xEEF1EF, dark: 0x151B26)
    static let surface = Color(light: 0xFBFCFB, dark: 0x1E2634)
    static let ink = Color(light: 0x22292D, dark: 0xECE6D8)
    static let mute = Color(light: 0x5E6A6F, dark: 0x97A0B2)
    static let line = Color(light: 0xCCD4D0, dark: 0x2E3849)
    static let accent = Color(light: 0x2F5F85, dark: 0xE3A43C)
    static let onAccent = Color(light: 0xF4F8FB, dark: 0x1A1408)
    static let tint = Color(light: 0xDCE7EF, dark: 0x2B2A22)
    static let good = Color(light: 0x3F7A58, dark: 0x7FC29B)
    static let goodTint = Color(light: 0xD8E9DD, dark: 0x1F3A30)
    static let warn = Color(light: 0x9A6A12, dark: 0xE3A43C)
    static let warnTint = Color(light: 0xF3E7CB, dark: 0x3A3020)
    static let bad = Color(light: 0xA6432F, dark: 0xEE8A72)
    static let badTint = Color(light: 0xF2DAD3, dark: 0x40282A)
    /// Session kinds: a mark on Plan, Week, History and Trends, never a fill behind text.
    static let lift = Color(light: 0x7A4F8F, dark: 0xC59BDD)
    static let climb = Color(light: 0x2C7A77, dark: 0x63C3B9)
    static let mobility = Color(light: 0x8A7240, dark: 0xC8B488)
    static let swim = Color(light: 0x4A55A2, dark: 0x9AA6F0)
    /// The glow on the muscles a move figure works. Only used there.
    static let muscle = Color(light: 0xE5482B, dark: 0xFF7A57)

    init(light: UInt32, dark: UInt32) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
        #else
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
        #endif
    }
}

#if canImport(UIKit)
extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
#else
extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
#endif
