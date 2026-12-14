import SwiftUI

// docs/DESIGN.md section 4. Motion answers an action, or brings a screen in once.
// Reduce Motion turns every movement into a fade.

enum Motion {
    /// State changes: a pill picked, a row expanded, a value changed.
    static let snappy = Animation.spring(response: 0.32, dampingFraction: 0.86)
    /// Things arriving: a card, a sheet's content, a screen's sections.
    static let gentle = Animation.spring(response: 0.55, dampingFraction: 0.9)
    /// A button held down.
    static let press = Animation.spring(response: 0.22, dampingFraction: 0.75)
}

/// Brings a section in once, rising a little, a beat after the one before it.
struct Entrance: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 16)
            .onAppear {
                guard !shown else { return }
                withAnimation(Motion.gentle.delay(Double(index) * 0.06)) { shown = true }
            }
    }
}

extension View {
    /// Rise in on first appearance, `index` beats after the screen opens.
    func entrance(_ index: Int) -> some View {
        modifier(Entrance(index: index))
    }
}
