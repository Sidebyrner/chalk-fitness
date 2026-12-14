import SwiftUI
import ChalkKit
#if canImport(UIKit)
import UIKit
#endif

// Colour tokens live in App/Shared/Palette.swift, shared with the widgets.

// Fonts are in App/Shared/Typography.swift, surfaces in Surfaces.swift, controls in
// Controls.swift and motion in Motion.swift.

// MARK: Formatting

enum Format {
    /// "a moment ago", "14 minutes ago", "1 h 5 min ago": whole minutes, no ticking seconds.
    static func startedAgo(_ start: Date, now: Date) -> String {
        let m = max(0, Int(now.timeIntervalSince(start) / 60))
        switch m {
        case 0: return "a moment ago"
        case 1: return "a minute ago"
        case ..<60: return "\(m) minutes ago"
        default: return "\(hoursMinutes(Double(m) / 60)) ago"
        }
    }

    static func weight(_ lb: Double) -> String {
        lb == lb.rounded() ? String(Int(lb)) : String(format: "%.1f", lb)
    }

    /// Added load for an exercise: "+25 lb", "Bodyweight", "-10 lb".
    static func load(_ lb: Double, bodyweight: Bool) -> String {
        if bodyweight {
            if lb == 0 { return "Bodyweight" }
            return (lb > 0 ? "+" : "") + weight(lb) + " lb"
        }
        return weight(lb) + " lb"
    }

    static func rpe(_ value: Double?) -> String {
        guard let value else { return "–" }
        return value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }

    static func range(_ min: Int, _ max: Int) -> String {
        min == max ? "\(min)" : "\(min) to \(max)"
    }

    static func duration(seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) sec" }
        if seconds % 60 == 0 { return "\(seconds / 60) min" }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    static func hoursMinutes(_ hours: Double) -> String {
        let total = Int((hours * 60).rounded())
        return "\(total / 60) h \(String(format: "%02d", total % 60))"
    }

    static func minutes(_ m: Int) -> String {
        m >= 60 ? "\(m / 60) h \(String(format: "%02d", m % 60))" : "\(m) min"
    }
}

extension Exercise {
    /// Exercises whose load is added to bodyweight.
    var isBodyweight: Bool {
        category == .climbStrength || equipment.isEmpty || equipment.contains("Pull-up bar") || equipment.contains("Dip bars")
    }

    /// What the weight goes on, for the picture in the weight picker.
    var loadTool: LoadTool {
        guard isBodyweight else { return LoadTool(equipment: equipment) }
        return hangsFromBelt ? .belt : .plain
    }

    /// Weight on these is added with a dip belt: pull-ups, chin-ups and dips.
    var hangsFromBelt: Bool {
        if equipment.contains("Pull-up bar") || equipment.contains("Dip bars") { return true }
        let n = name.lowercased()
        return ["pull-up", "chin-up", "dip"].contains { n.contains($0) } && !n.contains("hip")
    }

    /// Mobility and stretches carry no weight.
    var takesWeight: Bool { defaultIncrement > 0 }
}

extension View {
    /// The inline navigation title on iOS; the Mac has no such mode.
    /// The decimal keypad on iOS; the Mac types numbers from the keyboard.
    @ViewBuilder func decimalKeyboard() -> some View {
        #if os(iOS)
        keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

extension View {
    /// Forms on Chalk's paper background. On the Mac also the grouped style, so rows sit
    /// in rounded sections as on the phone instead of the Mac's label-column layout.
    @ViewBuilder func formSurface() -> some View {
        #if os(macOS)
        scrollContentBackground(.hidden).formStyle(.grouped)
        #else
        scrollContentBackground(.hidden)
        #endif
    }
}

extension View {
    /// The 44 pt touch height on iOS; the Mac's pointer needs no padding, and form rows
    /// keep their native height there.
    @ViewBuilder func touchHeight() -> some View {
        #if os(iOS)
        frame(minHeight: 44)
        #else
        self
        #endif
    }
}


// MARK: - Session kinds

extension SessionKind {
    /// Violet for lifting, teal for climbing, blue for swimming, sand for prehab and the minimum.
    var color: Color {
        switch self {
        case .lift: .lift
        case .climb: .climb
        case .swim: .swim
        case .prehab, .minimum: .mobility
        }
    }

    /// The glow inside a stone surface showing this kind.
    var glow: Color {
        switch self {
        case .lift: Glow.lift
        case .climb: Glow.climb
        case .swim: Glow.swim
        case .prehab, .minimum: Glow.mobility
        }
    }

    /// The SF Symbol for the kind, where no move figure fits.
    var symbol: String {
        switch self {
        case .lift: "dumbbell.fill"
        case .climb: "figure.climbing"
        case .swim: "figure.pool.swim"
        case .prehab, .minimum: "figure.flexibility"
        }
    }
}
