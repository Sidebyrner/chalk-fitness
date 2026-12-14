import SwiftUI

// docs/DESIGN.md section 2. Bricolage Grotesque for display and big numbers, cut from the
// variable font into static weights (App/Shared/Fonts); SF Pro for everything you read.
// Every size scales with Dynamic Type through `relativeTo:`.

extension Font {
    /// SemiBold display: small titles and labels set in the display face.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom("BricolageGrotesque-SemiBold", size: size, relativeTo: style)
    }

    /// Bold display: section titles and session names.
    static func displayBold(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom("BricolageGrotesque-Bold", size: size, relativeTo: style)
    }

    /// ExtraBold display: the one big title on a screen.
    static func displayHeavy(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom("BricolageGrotesque-ExtraBold", size: size, relativeTo: style)
    }

    /// Condensed ExtraBold: large numbers (scores, weights, timers, tallies).
    /// Pair with `.monospacedDigit()` where the number changes in place.
    static func numerals(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom("BricolageGrotesqueCondensed-ExtraBold", size: size, relativeTo: style)
    }

    /// Medium display: quiet display-face labels, like a pill's word.
    static func displayMedium(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom("BricolageGrotesque-Medium", size: size, relativeTo: style)
    }

    /// The hero's session name.
    static let heroTitle = displayHeavy(38, relativeTo: .largeTitle)
    /// A screen's own title: "Here's today."
    static let screenTitle = displayHeavy(36, relativeTo: .largeTitle)
    /// A session's name anywhere but the hero.
    static let sessionTitle = displayBold(26, relativeTo: .title)
    /// A section heading on a screen.
    static let sectionTitle = displayBold(21, relativeTo: .title3)
    /// A small line over a title: the date, the kind, the phase.
    static let eyebrow = Font.footnote.weight(.semibold)
}
