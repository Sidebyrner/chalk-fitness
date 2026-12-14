import SwiftUI
import ChalkKit

// Small pieces of the Mac's own screens, in the "Chalk on stone" tokens (DESIGN.md §5, §8).
// Kept here rather than in the shared design system; see the redesign notes for which
// could be promoted.

/// A section heading without the phone's built-in top gap, so the Mac's columns can
/// line their titles up themselves.
struct MacSectionTitle: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.sectionTitle)
                .tracking(-0.4)
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing).font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute)
            }
        }
        .padding(.bottom, 12)
    }
}

/// A quiet fact on the stone hero: the time, the length.
struct MacHeroPill: View {
    let text: String
    let symbol: String
    var highlighted = false

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.semibold).monospacedDigit())
            .labelStyle(.titleAndIcon)
            .foregroundStyle(highlighted ? Color.accentText : Color.ink.opacity(0.85))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.ink.opacity(0.08), in: Capsule())
            .fixedSize()
    }
}

/// An empty detail column: a symbol on a tint tile, a sentence and a quieter one.
struct MacEmptyState: View {
    let title: String
    let symbol: String
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(Color.mute)
                .frame(width: 72, height: 72)
                .background(Color.tint, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(.sessionTitle)
                .foregroundStyle(Color.ink)
            Text(message)
                .font(.body)
                .foregroundStyle(Color.mute)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screenBackground()
        .accessibilityElement(children: .combine)
    }
}

/// "Chalk" in the display face over a short chalk stroke, at the top of the sidebar.
struct SidebarWordmark: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Chalk")
                .font(.displayHeavy(24, relativeTo: .title2))
                .tracking(-0.6)
                .foregroundStyle(Color.ink)
            ChalkStroke(start: CGPoint(x: 0.02, y: 0.5), end: CGPoint(x: 0.98, y: 0.4), seed: 11, bow: 0.06)
                .stroke(Color.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 52, height: 6)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chalk")
        .accessibilityAddTraits(.isHeader)
    }
}

/// The sidebar's footer: a dot in the state's colour and one line about the last sync.
struct SyncStatusLine: View {
    let sync: SyncEngine

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(dot)
                .frame(width: 7, height: 7)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                .accessibilityHidden(true)
            message
                .font(.caption)
                .foregroundStyle(sync.lastError != nil && sync.phase != .syncing ? Color.bad : Color.mute)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1).padding(.horizontal, 14) }
        .accessibilityElement(children: .combine)
    }

    private var dot: Color {
        if !sync.isConfigured { return Color.mute.opacity(0.6) }
        if sync.phase == .syncing { return Color.accent }
        if sync.lastError != nil { return Color.bad }
        return sync.lastSyncAt == nil ? Color.mute.opacity(0.6) : Color.good
    }

    @ViewBuilder private var message: some View {
        if !sync.isConfigured {
            Text("Not connected. Add your server in Settings (⌘,).")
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
}
