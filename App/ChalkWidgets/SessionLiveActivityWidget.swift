import ActivityKit
import SwiftUI
import WidgetKit

// DESIGN.md section 7: exercise name, "Set 2 of 3", what to load for it, rest timer
// counting down. Stone with an amber glow on the Lock Screen; the Dynamic Island compact
// shows the timer in amber numerals, expanded shows the exercise, set and load.

struct SessionLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            LockScreenView(context: context)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .environment(\.colorScheme, .dark)
                .background { WidgetStone(glow: Glow.amber, strength: 0.7) }
                .activityBackgroundTint(Color.stone)
                .activitySystemActionForegroundColor(Color(hex: 0xF1ECE0))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.attributes.sessionName)
                        .font(.footnote.weight(.semibold)).foregroundStyle(Color.mute)
                        .lineLimit(1)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Step \(context.state.step) of \(context.state.stepCount)")
                        .font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(Color.mute)
                        .padding(.trailing, 4)
                }
                // The exercise gets the full width; the timer sits beside it.
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(alignment: .bottom, spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            if !context.state.progress.isEmpty {
                                Text(context.state.progress)
                                    .font(.eyebrow).foregroundStyle(Color.mute)
                            }
                            Text(context.state.title)
                                .font(.displayBold(20, relativeTo: .headline))
                                .foregroundStyle(Color.ink)
                                .lineLimit(1).minimumScaleFactor(0.75)
                            if let next = context.state.next {
                                SetLine(next: next, plates: context.state.plates, size: 18)
                            }
                        }
                        Spacer(minLength: 8)
                        if let end = context.state.restEndsAt, end > .now {
                            Text(timerInterval: Date.now...end, countsDown: true)
                                .font(.numerals(32, relativeTo: .title).monospacedDigit())
                                .foregroundStyle(Color.ink)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 96, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal, 4)
                    ActivityButtons(context: context, compact: true)
                        .padding(.horizontal, 4)
                        .padding(.top, 6)
                        .padding(.bottom, 2)
                }
            } compactLeading: {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(Glow.amber)
                    .accessibilityLabel(context.attributes.sessionName)
            } compactTrailing: {
                RestTimer(state: context.state, startedAt: context.attributes.startedAt)
                    .font(.numerals(16, relativeTo: .caption).monospacedDigit())
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: context.state.restEndsAt == nil ? "figure.strengthtraining.traditional" : "timer")
                    .foregroundStyle(Glow.amber)
            }
            .keylineTint(Glow.amber)
        }
    }
}

/// Rest counts down to its end date in amber; with no rest running it shows how long the
/// session has run, quieter.
private struct RestTimer: View {
    let state: SessionActivityAttributes.ContentState
    let startedAt: Date

    var body: some View {
        if let minutes = state.finishedMinutes {
            Text("\(minutes) min")
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Glow.amber.opacity(0.7))
        } else if let end = state.restEndsAt, end > .now {
            Text(timerInterval: Date.now...end, countsDown: true)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Glow.amber)
        } else {
            Text(startedAt, style: .timer)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Glow.amber.opacity(0.7))
        }
    }
}

/// The set to load, big in amber numerals, with the plates beside it in mute.
private struct SetLine: View {
    let next: String
    let plates: String?
    var size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(next)
                .font(.numerals(size, relativeTo: .title2).monospacedDigit())
                .foregroundStyle(Color.accent)
                .lineLimit(1).minimumScaleFactor(0.6)
                .layoutPriority(1)
            if let plates {
                Text(plates)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.mute)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<SessionActivityAttributes>

    var body: some View {
        let state = context.state
        // The Lock Screen gives a Live Activity about 160 pt; with buttons showing, the
        // progress bar goes (the timer and "Set 2 of 3" say the same) and lines stay single.
        let buttons = ActivityButtons.anyShown(state)
        let resting = state.restEndsAt.map { $0 > .now } ?? false
        VStack(alignment: .leading, spacing: buttons ? 8 : 10) {
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    // Eyebrow: where you are, then the session and how long it has run.
                    HStack(spacing: 6) {
                        if !state.progress.isEmpty {
                            Text(state.progress).foregroundStyle(Color.ink.opacity(0.8))
                            Text("·").foregroundStyle(Color.mute)
                        }
                        Text(context.attributes.sessionName).foregroundStyle(Color.mute).lineLimit(1)
                        (Text(context.attributes.startedAt, style: .timer) + Text(" in"))
                            .foregroundStyle(Color.mute)
                            .monospacedDigit()
                            .fixedSize()
                    }
                    .font(.eyebrow)
                    .lineLimit(1)
                    Text(state.title)
                        .font(.displayBold(23, relativeTo: .title2))
                        .tracking(-0.3)
                        .foregroundStyle(Color.ink)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    if let next = state.next {
                        SetLine(next: next, plates: state.plates, size: 26)
                    } else if let plates = state.plates {
                        Text(plates).font(.footnote.weight(.medium)).foregroundStyle(Color.mute).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if resting, let end = state.restEndsAt {
                    VStack(alignment: .trailing, spacing: -2) {
                        Text("Rest").font(.eyebrow).foregroundStyle(Color.mute)
                        Text(timerInterval: Date.now...end, countsDown: true)
                            .font(.numerals(44, relativeTo: .largeTitle).monospacedDigit())
                            .foregroundStyle(Color.ink)
                            .multilineTextAlignment(.trailing)
                            .frame(minWidth: 84, alignment: .trailing)
                    }
                }
            }
            if buttons {
                ActivityButtons(context: context, compact: false)
            } else if let start = state.restStartedAt, let end = state.restEndsAt, end > .now {
                ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(Color.accent)
            } else if state.stepCount > 0 {
                ProgressView(value: Double(state.step), total: Double(state.stepCount))
                    .tint(Color.accent)
                    .accessibilityLabel("Step \(state.step) of \(state.stepCount)")
            }
        }
    }
}

/// Done, Skip rest and Next move (SessionActivityIntents.swift). At most two show:
/// Done when a set is waiting, Skip rest while resting, Next move once the move is done.
/// Done and Next move are amber capsules; Skip rest is outlined in chalk.
private struct ActivityButtons: View {
    let context: ActivityViewContext<SessionActivityAttributes>
    let compact: Bool

    static func anyShown(_ state: SessionActivityAttributes.ContentState) -> Bool {
        let resting = state.restEndsAt.map { $0 > .now } ?? false
        return resting || (state.stepId != nil && state.setWeight != nil && state.setReps != nil) || state.canAdvance
    }

    var body: some View {
        let state = context.state
        let logId = context.attributes.logId
        let resting = state.restEndsAt.map { $0 > .now } ?? false
        HStack(spacing: 8) {
            if resting {
                Button(intent: SkipRestIntent(logId: logId)) {
                    label("Skip rest", filled: false)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Skip rest")
            }
            if let stepId = state.stepId, let weight = state.setWeight, let reps = state.setReps {
                Button(intent: LogSetIntent(logId: logId, stepId: stepId, weight: weight, reps: reps,
                                            rpe: state.setRPE, doneCount: state.doneCount)) {
                    label("Done", filled: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Log set \(state.doneCount + 1), \(reps) at \(weight == weight.rounded() ? String(Int(weight)) : String(weight)) pounds")
            } else if state.canAdvance, let stepId = state.stepId {
                Button(intent: NextMoveIntent(logId: logId, stepId: stepId)) {
                    label("Next move", filled: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Go to the next move")
            }
        }
    }

    private func label(_ text: String, filled: Bool) -> some View {
        Text(text)
            .font((compact ? Font.subheadline : .body).weight(.semibold))
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: compact ? 34 : 44)
            .foregroundStyle(filled ? Color.onAccent : Color.ink)
            .background {
                if filled {
                    Capsule()
                        .fill(Color.accent)
                        .overlay(Capsule().strokeBorder(
                            LinearGradient(colors: [Color.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center),
                            lineWidth: 1))
                }
            }
            .overlay {
                if !filled {
                    Capsule().strokeBorder(Color.ink.opacity(0.28), lineWidth: 1.2)
                }
            }
            .contentShape(Capsule())
    }
}

// MARK: - Previews

extension SessionActivityAttributes {
    static let preview = SessionActivityAttributes(logId: "preview", sessionName: "Upper pull",
                                                   startedAt: .now.addingTimeInterval(-1260))
}

extension SessionActivityAttributes.ContentState {
    /// A set waiting to be logged.
    static let setWaiting = Self(title: "Weighted pull-up", progress: "Set 2 of 3", step: 2, stepCount: 6,
                                 restStartedAt: nil, restEndsAt: nil, next: "6 × 95 lb", plates: "25 + 20 a side",
                                 stepId: "s2", setWeight: 95, setReps: 6, setRPE: 8, doneCount: 1)
    /// Resting, with the next set shown.
    static let resting = Self(title: "Weighted pull-up", progress: "Set 2 of 3", step: 2, stepCount: 6,
                              restStartedAt: .now, restEndsAt: .now.addingTimeInterval(150),
                              next: "6 × 95 lb", plates: "25 + 20 a side",
                              stepId: "s2", setWeight: 95, setReps: 6, setRPE: 8, doneCount: 1)
    /// The move is done; the next one waits.
    static let moveDone = Self(title: "Weighted pull-up", progress: "3 of 3 sets", step: 2, stepCount: 6,
                               restStartedAt: nil, restEndsAt: nil,
                               next: "Next: Romanian deadlift, 8 × 95 lb", plates: nil,
                               stepId: "s2", doneCount: 3, canAdvance: true)
    /// A climbing block: no set, no buttons.
    static let climbing = Self(title: "Limit boulders", progress: "3 climbs logged", step: 3, stepCount: 5)
}

#Preview("Lock Screen", as: .content, using: SessionActivityAttributes.preview) {
    SessionLiveActivityWidget()
} contentStates: {
    SessionActivityAttributes.ContentState.setWaiting
    SessionActivityAttributes.ContentState.resting
    SessionActivityAttributes.ContentState.moveDone
    SessionActivityAttributes.ContentState.climbing
}

#Preview("Island expanded", as: .dynamicIsland(.expanded), using: SessionActivityAttributes.preview) {
    SessionLiveActivityWidget()
} contentStates: {
    SessionActivityAttributes.ContentState.resting
    SessionActivityAttributes.ContentState.setWaiting
}

#Preview("Island compact", as: .dynamicIsland(.compact), using: SessionActivityAttributes.preview) {
    SessionLiveActivityWidget()
} contentStates: {
    SessionActivityAttributes.ContentState.resting
    SessionActivityAttributes.ContentState.setWaiting
}

#Preview("Island minimal", as: .dynamicIsland(.minimal), using: SessionActivityAttributes.preview) {
    SessionLiveActivityWidget()
} contentStates: {
    SessionActivityAttributes.ContentState.resting
}
