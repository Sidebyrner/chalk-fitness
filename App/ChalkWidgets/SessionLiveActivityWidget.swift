import ActivityKit
import SwiftUI
import WidgetKit

// DESIGN.md section 7: exercise name, "Set 2 of 3", rest timer counting down.
// Dynamic Island compact shows the timer; expanded shows the exercise and set.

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
                        }
                        Spacer(minLength: 8)
                        if let end = context.state.restEndsAt, end > .now {
                            Text(timerInterval: Date.now...end, countsDown: true)
                                .font(.title2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Color.accent)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 90, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(Color.accent)
                    .accessibilityLabel(context.attributes.sessionName)
            } compactTrailing: {
                RestTimer(state: context.state, startedAt: context.attributes.startedAt)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.accent)
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: context.state.restEndsAt == nil ? "figure.strengthtraining.traditional" : "timer")
                    .foregroundStyle(Color.accent)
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
        VStack(alignment: .leading, spacing: 8) {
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
                    Text(state.title).font(.title3.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1)
                    if !state.progress.isEmpty {
                        Text(state.progress).font(.subheadline).foregroundStyle(Color.ink)
                    }
                }
                Spacer()
                if let end = state.restEndsAt, end > .now {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("Rest").font(.caption.weight(.semibold)).foregroundStyle(Color.mute)
                        Text(timerInterval: Date.now...end, countsDown: true)
                            .font(.title.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.accent)
                            .multilineTextAlignment(.trailing)
                            .frame(minWidth: 80, alignment: .trailing)
                    }
                }
            }
            if let start = state.restStartedAt, let end = state.restEndsAt, end > .now {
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
