import SwiftUI
import SwiftData
import ChalkKit

// Pieces of Today shared with the Mac app.

struct RecoveryDial: View {
    let score: Int
    let band: Band

    var body: some View {
        ZStack {
            Circle().stroke(Color.line, lineWidth: 6)
            Circle()
                .trim(from: 0, to: CGFloat(score) / 100)
                .stroke(band.color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)")
                .font(.system(size: 19, weight: .bold).monospacedDigit())
                .foregroundStyle(Color.ink)
        }
        .frame(width: 58, height: 58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Recovery \(score) percent, \(band.rawValue)")
    }
}

extension Band {
    var color: Color {
        switch self {
        case .green: .good
        case .yellow: .warn
        case .red: .bad
        }
    }
}

/// What changed and why (DESIGN.md section 5): a bar in the band colour, the
/// message, and the way back.
struct ChangeNote: View {
    let event: AdaptationEvent
    let band: Band?
    let onUndo: (() -> Void)?

    var body: some View {
        let parts = split(event.message)
        VStack(alignment: .leading, spacing: 3) {
            if event.kind == .swim {
                Text("Pool").font(.caption.weight(.semibold)).textCase(.uppercase).tracking(0.6)
                    .foregroundStyle(Color.swim)
            }
            Text(parts.head).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
            if !parts.rest.isEmpty {
                Text(parts.rest).font(.subheadline).foregroundStyle(Color.ink)
            }
            if let onUndo {
                Button("Do it as planned", action: onUndo)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accent)
                    .frame(minHeight: 36)
            }
        }
        .padding(.leading, 12)
        .overlay(alignment: .leading) {
            Rectangle().fill(event.kind == .swim ? Color.swim : band?.color ?? Color.line).frame(width: 3)
        }
        .padding(.bottom, 16)
    }

    /// The first sentence is the headline.
    private func split(_ text: String) -> (head: String, rest: String) {
        guard let range = text.range(of: ". ") else { return (text, "") }
        return (String(text[..<range.lowerBound]) + ".", String(text[range.upperBound...]))
    }
}
