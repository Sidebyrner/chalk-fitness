import SwiftUI
import ChalkKit

/// The second phase of the finish sheet (Phase 11): Chip put back together, the streak
/// ticking up, this week's tally drawing in, and any records from the workout.
struct FinishCelebration: View {
    struct Content {
        /// The streak as it stood when the finish sheet opened.
        var before: StreakStatus
        var after: StreakStatus
        var weekDone: Int
        var weekTarget: Int
        var records: [String]
    }

    let content: Content
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var restored = false
    @State private var shownCount: Int

    init(content: Content, onDone: @escaping () -> Void) {
        self.content = content
        self.onDone = onDone
        _shownCount = State(initialValue: content.before.count)
    }

    private var after: StreakStatus { content.after }
    private var gained: Bool { !content.before.answered && after.count > content.before.count }
    private var milestone: Bool { gained && Consistency.isMilestone(after.count) }
    private var earnedFreeze: Bool { after.freezeHeld && !content.before.freezeHeld }

    /// Chip starts in the mood the day had and is restored to proud.
    private var startMood: ChipMood {
        switch content.before.mood {
        case .proud, .asleep: .ready
        default: content.before.mood
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero.entrance(0)
                if content.weekTarget > 0 {
                    week.entrance(1)
                }
                if !content.records.isEmpty {
                    records.entrance(2)
                }
                Button("Done", action: onDone)
                    .buttonStyle(.primary)
                    .padding(.top, 28)
                    .entrance(3)
            }
            .padding(Metrics.margin)
        }
        .screenBackground()
        .sensoryFeedback(.success, trigger: restored)
        .task { await play() }
    }

    // MARK: Parts

    private var hero: some View {
        VStack(alignment: typeSize.isAccessibilitySize ? .leading : .center, spacing: 0) {
            ZStack {
                ChipView(mood: restored ? .proud : startMood, size: 150)
                    .id(restored)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.86).combined(with: .opacity))
            }
            .frame(height: 160)
            .accessibilityHidden(true)

            (Text("\(shownCount)").font(.numerals(72, relativeTo: .largeTitle).monospacedDigit()).foregroundStyle(Color.ink)
             + Text(shownCount == 1 ? " day" : " day streak").font(.displayMedium(22, relativeTo: .title2)).foregroundStyle(Color.mute))
                .contentTransition(.numericText(value: Double(shownCount)))
                .padding(.top, 12)

            Text(line)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(Color.mute)
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .center)
        .padding(.top, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(after.count) day streak. \(line) \(detail)")
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "This week")
            WeekTally(done: content.weekDone, target: content.weekTarget)
                .card(padding: 18)
        }
    }

    private var records: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: content.records.count == 1 ? "Best yet" : "Bests yet")
            VStack(alignment: .leading, spacing: 10) {
                ForEach(content.records, id: \.self) { record in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "arrow.up.right")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.accentText)
                            .accessibilityHidden(true)
                        Text(record)
                            .font(.body.weight(.medium))
                            .foregroundStyle(Color.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 18)
        }
    }

    // MARK: Copy, in Chip's voice

    private var line: String {
        if !gained { return "Already counted today. Still \(StreakStatus.daysText(after.count))." }
        if milestone { return "\(StreakStatus.daysText(after.count)). I've never been this solid." }
        if after.count == 1 { return content.before.lost > 0 ? "Day one again. I'm back together." : "Day one. Chalked up." }
        return "Chalked up. \(StreakStatus.daysText(after.count))."
    }

    private var detail: String {
        if earnedFreeze { return "You hit this week's target and earned a freeze. It covers one missed day." }
        let next = Consistency.nextMilestone(after: after.count)
        let more = next - after.count
        return "\(more) more to reach \(next). Best is \(StreakStatus.daysText(max(after.longest, after.count)))."
    }

    // MARK: Motion

    private func play() async {
        guard !reduceMotion else {
            shownCount = after.count
            restored = true
            return
        }
        try? await Task.sleep(for: .milliseconds(450))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.62)) { restored = true }
        try? await Task.sleep(for: .milliseconds(250))
        withAnimation(Motion.snappy) { shownCount = after.count }
    }
}
