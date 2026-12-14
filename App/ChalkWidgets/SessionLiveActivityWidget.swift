import ActivityKit
import SwiftUI
import WidgetKit

// DESIGN.md section 7: exercise name, "Set 2 of 3", what to load for it, rest timer
// counting down. Dynamic Island compact shows the timer; expanded shows the exercise,
// set and load.

struct SessionLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            LockScreenView(context: context)
                .padding(16)
                .activityBackgroundTint(Color.surface)
                .activitySystemActionForegroundColor(Color.ink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.attributes.sessionName).font(.subheadline).foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Step \(context.state.step) of \(context.state.stepCount)")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .padding(.trailing, 4)
                }
                // The exercise gets the full width; the timer sits beside it.
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(context.state.title).font(.headline).lineLimit(1)
                            if !context.state.progress.isEmpty {
                                Text(context.state.progress).font(.subheadline)
                            }
                            if let next = context.state.next {
                                Text([next, context.state.plates].compactMap { $0 }.joined(separator: " · "))
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentText)
                                    .lineLimit(1).minimumScaleFactor(0.75)
                            }
                        }
                        Spacer(minLength: 8)
                        if let end = context.state.restEndsAt, end > .now {
                            Text(timerInterval: Date.now...end, countsDown: true)
                                .font(.title2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Color.accentText)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 90, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal, 4)
                    ActivityButtons(context: context, compact: true)
                        .padding(.horizontal, 4)
                        .padding(.top, 4)
                        .padding(.bottom, 2)
                }
            } compactLeading: {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(Color.accentText)
                    .accessibilityLabel(context.attributes.sessionName)
            } compactTrailing: {
                RestTimer(state: context.state, startedAt: context.attributes.startedAt)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.accentText)
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: context.state.restEndsAt == nil ? "figure.strengthtraining.traditional" : "timer")
                    .foregroundStyle(Color.accentText)
            }
        }
    }
}

/// Rest counts down to its end date; with no rest running it shows how long the session has run.
private struct RestTimer: View {
    let state: SessionActivityAttributes.ContentState
    let startedAt: Date

    var body: some View {
        if let end = state.restEndsAt, end > .now {
            Text(timerInterval: Date.now...end, countsDown: true)
                .multilineTextAlignment(.trailing)
        } else {
            Text(startedAt, style: .timer)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(.secondary)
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
        VStack(alignment: .leading, spacing: buttons ? 6 : 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(context.attributes.sessionName)
                    .font(.subheadline).foregroundStyle(Color.mute)
                Spacer()
                (Text(context.attributes.startedAt, style: .timer) + Text(" in"))
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute)
                    .multilineTextAlignment(.trailing)
            }
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title).font(.title3.weight(.semibold)).foregroundStyle(Color.ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if !state.progress.isEmpty {
                        Text(state.progress).font(.subheadline).foregroundStyle(Color.ink)
                    }
                    if let next = state.next {
                        Text(next).font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentText)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    if let plates = state.plates {
                        Text(plates).font(.subheadline).foregroundStyle(Color.mute).lineLimit(1)
                    }
                }
                Spacer()
                if let end = state.restEndsAt, end > .now {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("Rest").font(.caption.weight(.semibold)).foregroundStyle(Color.mute)
                        Text(timerInterval: Date.now...end, countsDown: true)
                            .font(.title.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.accentText)
                            .multilineTextAlignment(.trailing)
                            .frame(minWidth: 80, alignment: .trailing)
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
            .frame(maxWidth: .infinity, minHeight: compact ? 30 : 44)
            .foregroundStyle(filled ? Color.onAccent : Color.ink)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(filled ? Color.accent : Color.clear)
            }
            .overlay {
                if !filled {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.line, lineWidth: 1)
                }
            }
    }
}
