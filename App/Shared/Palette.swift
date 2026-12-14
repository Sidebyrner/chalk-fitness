import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// docs/DESIGN.md section 1. "Chalk on stone": warm chalk paper by day, basalt at night,
// and one dark stone surface for the thing you act on, in both modes.
// Views use these names only, never raw colours.

extension Color {
    // Ground
    static let paper = Color(light: 0xF3F0E8, dark: 0x0D1116)
    static let surface = Color(light: 0xFFFDF8, dark: 0x161C24)
    /// A filled control or tile on paper or surface: chips, thumbnails, secondary buttons.
    static let tint = Color(light: 0xEAE5D9, dark: 0x222A35)
    static let ink = Color(light: 0x17191C, dark: 0xF1ECE0)
    static let mute = Color(light: 0x62666D, dark: 0x9AA2AF)
    static let line = Color(light: 0xE0DACD, dark: 0x252D38)

    // Stone: the hero surface. Dark in both modes; content on it renders as dark mode.
    static let stone = Color(light: 0x1B2127, dark: 0x1A222C)
    static let stoneEdge = Color(light: 0x2C343D, dark: 0x2E3946)

    // Accent: amber chalk-bag light. A fill and a mark in both modes; text uses accentText.
    static let accent = Color(light: 0xE9A23B, dark: 0xEFAA45)
    static let onAccent = Color(light: 0x1A1205, dark: 0x1A1205)
    /// The accent as readable text and links: bronze on paper, amber at night.
    static let accentText = Color(light: 0x8A5A00, dark: 0xF0B35A)

    // States
    static let good = Color(light: 0x2A7347, dark: 0x6FD39A)
    static let goodTint = Color(light: 0xDCEBDD, dark: 0x183427)
    static let warn = Color(light: 0x8F5E00, dark: 0xF0B35A)
    static let warnTint = Color(light: 0xF6E6C4, dark: 0x3A2E19)
    static let bad = Color(light: 0xB0391F, dark: 0xFF8A70)
    static let badTint = Color(light: 0xF6DDD5, dark: 0x3E2224)

    /// Session kinds. Text-safe on paper in both modes, vivid enough to fill a mark.
    static let lift = Color(light: 0x6A4BD8, dark: 0xA890FF)
    static let climb = Color(light: 0x08766A, dark: 0x3CCDB8)
    static let mobility = Color(light: 0x776033, dark: 0xCDB78A)
    static let swim = Color(light: 0x2B5FD9, dark: 0x7AA2FF)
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

    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// The glow inside a stone surface, one per session kind. Fixed values: stone is dark in
/// both modes, so the glow is too.
enum Glow {
    static let lift = Color(hex: 0x7B5CFF)
    static let climb = Color(hex: 0x17B6A0)
    static let swim = Color(hex: 0x2F6BFF)
    static let mobility = Color(hex: 0xB89A5E)
    static let rest = Color(hex: 0x4D5C78)
    static let amber = Color(hex: 0xEFAA45)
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
