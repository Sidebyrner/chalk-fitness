import SwiftUI
import SwiftData
import ChalkKit

// MARK: - Step list

/// The session at a glance: each exercise or block with its target, and a still of
/// the move beside it. Rows sit on the screen background, not in a card.
struct StepList: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let steps: [SessionStep]

    /// At accessibility sizes the target moves under the name instead of beside it.
    private var accessible: Bool { typeSize.isAccessibilitySize }
    private var layout: AnyLayout {
        accessible
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if index > 0 { Divider().overlay(Color.line).padding(.leading, accessible ? 0 : 48) }
                HStack(alignment: .center, spacing: 12) {
                    if !accessible { thumbnail(step) }
                    row(step)
                }
                .padding(.vertical, 10)
            }
        }
        .ruled()
    }

    @ViewBuilder private func thumbnail(_ step: SessionStep) -> some View {
        switch step.kind {
        case .exercise(_, let exercise):
            MoveThumbnail(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups, size: 36)
        case .climb:
            symbol("figure.climbing")
        case .hang:
            symbol("hand.raised")
        case .swim:
            symbol("figure.pool.swim", color: .swim)
        }
    }

    private func symbol(_ name: String, color: Color = .climb) -> some View {
        Image(systemName: name)
            .font(.body)
            .foregroundStyle(color)
            .frame(width: 36, height: 36)
            .background(Color.tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder private func row(_ step: SessionStep) -> some View {
        switch step.kind {
        case .exercise(let planned, let exercise):
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    if let original = step.substitutedFrom {
                        Text("In place of \(original.name.lowercased()), while the shoulder settles.").font(.footnote).foregroundStyle(Color.mute)
                    } else if exercise.shoulderRisk != .none {
                        Text(exercise.cautionNote).font(.footnote).foregroundStyle(Color.mute)
                    } else if let note = step.note {
                        Text(note).font(.footnote).foregroundStyle(Color.mute)
                    } else if step.block.type == .shoulderAccessory {
                        Text("Shoulder accessory").font(.footnote).foregroundStyle(Color.mute)
                    }
                }
                if !accessible { Spacer(minLength: 8) }
                VStack(alignment: accessible ? .leading : .trailing, spacing: 4) {
                    if exercise.shoulderRisk != .none || step.substitutedFrom != nil { ShoulderChip() }
                    HStack(spacing: 4) {
                        if step.targetSets != step.plannedSets {
                            Text("\(step.plannedSets)").strikethrough().foregroundStyle(Color.mute.opacity(0.7))
                        }
                        Text("\(step.targetSets) × \(amount(planned, exercise))")
                        if let rpe = step.targetRPE, rpe != step.plannedRPE {
                            Text("@ \(Format.rpe(rpe))")
                        }
                    }
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.mute)
                    .fixedSize()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(setsLabel(step, planned, exercise))
                }
            }
        case .climb(let block):
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(block.type == .circuit ? block.circuitTitle : step.title).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    if block.type == .circuit {
                        Text(block.circuitLine).font(.footnote).foregroundStyle(Color.mute)
                    } else if let note = step.note ?? (block.notes.isEmpty ? nil : block.notes) {
                        Text(note).font(.footnote).foregroundStyle(Color.mute)
                    }
                }
                if !accessible { Spacer(minLength: 8) }
                Text(climbTarget(step, block))
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute).fixedSize()
            }
        case .hang(let block):
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hangboard").font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    Text(step.note ?? "\(block.edgeMm ?? 20) mm, \(block.grip.label), \(block.hangSeconds ?? 7) on \(block.restSeconds ?? 3) off")
                        .font(.footnote).foregroundStyle(Color.mute)
                }
                if !accessible { Spacer(minLength: 8) }
                Text("\(block.sets ?? 1) × \(block.reps ?? 1)")
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute).fixedSize()
            }
        case .swim(let blocks):
            let sets = blocks.compactMap(\.swimSet)
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(step.note == nil ? "Pool" : "After: pool").font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    Text(Self.poolLine(sets) ?? step.block.notes).font(.footnote).foregroundStyle(Color.mute)
                }
                if !accessible { Spacer(minLength: 8) }
                if !sets.isEmpty {
                    Text(SwimText.metres(sets.reduce(0) { $0 + $1.metres }))
                        .font(.subheadline.monospacedDigit()).foregroundStyle(Color.mute).fixedSize()
                }
            }
        }
    }

    /// The sets that carry the swim, main and test first: "6 × 100 pull steady with pull buoy, 20 s rest".
    static func poolLine(_ sets: [SwimSet]) -> String? {
        let key = sets.filter { $0.role == .main || $0.role == .test }
        let shown = key.isEmpty ? Array(sets.prefix(1)) : key
        guard !shown.isEmpty else { return nil }
        let text = shown.map(\.summary).joined(separator: ". ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private func amount(_ planned: PlannedExercise, _ exercise: Exercise) -> String {
        if exercise.measure == .seconds { return Format.duration(seconds: planned.repMax) }
        return Format.range(planned.repMin, planned.repMax)
    }

    private func setsLabel(_ step: SessionStep, _ planned: PlannedExercise, _ exercise: Exercise) -> String {
        var text = "\(step.targetSets) sets of \(amount(planned, exercise))"
        if step.targetSets != step.plannedSets { text += ", down from \(step.plannedSets)" }
        if let rpe = step.targetRPE { text += ", RPE \(Format.rpe(rpe))" }
        return text
    }

    private func climbTarget(_ step: SessionStep, _ block: PlannedBlock) -> String {
        if block.type == .circuit { return step.targetGrade.map { "around \($0)" } ?? "\(block.circuit.estimatedMinutes) min" }
        return [block.targetMinutes.map { "\($0) min" }, step.targetGrade.map { "around \($0)" }]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

// MARK: - Week strip

struct WeekStrip: View {
    struct Day: Identifiable {
        enum State { case pending, done, missed, off }
        let date: Date
        let kind: SessionKind?
        let state: State
        var id: Date { date }
    }

    let days: [Day]
    let today: Date

    var body: some View {
        HStack(spacing: 4) {
            ForEach(days) { day in
                let isToday = day.date == today
                VStack(spacing: 4) {
                    Text(day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.caption.weight(isToday ? .bold : .regular))
                        .foregroundStyle(isToday ? Color.ink : Color.mute)
                    Text(kindLabel(day))
                        .font(.caption2)
                        .fontWeight(day.kind == nil ? .regular : .semibold)
                        .foregroundStyle(day.kind?.color ?? Color.mute)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    icon(day)
                        .font(.caption2)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(isToday ? Color.surface : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label(day, isToday: isToday))
            }
        }
        // Seven columns cannot grow past this; each day carries a full spoken label instead.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func kindLabel(_ day: Day) -> String {
        if let kind = day.kind { return kind.label }
        switch day.state {
        case .missed: return "Missed"
        case .off: return "Off"
        default: return "Rest"
        }
    }

    @ViewBuilder private func icon(_ day: Day) -> some View {
        switch day.state {
        case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.good)
        case .missed: Image(systemName: "minus.circle").foregroundStyle(Color.mute)
        case .off: Image(systemName: "circle").foregroundStyle(Color.clear)
        case .pending: Image(systemName: "circle").foregroundStyle(day.kind.map { $0.color.opacity(0.5) } ?? Color.clear)
        }
    }

    private func label(_ day: Day, isToday: Bool) -> String {
        var parts = [day.date.formatted(.dateTime.weekday(.wide))]
        if isToday { parts.append("today") }
        parts.append(kindLabel(day).lowercased())
        switch day.state {
        case .done: parts.append("done")
        case .missed: parts.append("missed")
        default: break
        }
        return parts.joined(separator: ", ")
    }
}

extension WeekStrip {
    /// This week's days from the schedule: the kind planned, and whether it was done,
    /// missed or taken off by the engine.
    @MainActor static func days(store: Store, scheduled: [ScheduledSession], now: Date) -> [Day] {
        let calendar = store.calendar
        let start = WeekMath.weekStart(for: now, calendar: calendar)
        return WeekMath.days(ofWeekStarting: start, calendar: calendar).map { day in
            let entries = scheduled.filter { $0.date == day && $0.deletedAt == nil }
            let live = entries.filter { $0.status != .missed && $0.status != .dropped }
            let kind = live.compactMap { store.plannedSession($0.plannedSessionId)?.kind }.first
            let state: Day.State
            if entries.contains(where: { $0.status.counts }) { state = .done }
            else if entries.contains(where: { $0.status == .missed }) && live.isEmpty { state = .missed }
            else if entries.contains(where: { $0.status == .dropped }) && live.isEmpty { state = .off }
            else { state = .pending }
            return Day(date: day, kind: kind, state: state)
        }
    }
}

// MARK: - Block line

/// Where this week sits in the training block (Phase 8), in one or two lines. The
/// phone passes an undo for a forced deload; the Mac shows it read only.
struct BlockLine: View {
    let state: BlockState
    var onUndo: ((AdaptationEvent) -> Void)?

    var body: some View {
        let p = state.position
        VStack(alignment: .leading, spacing: 4) {
            Text("Week \(p.week + 1) of \(p.length): \(p.phase.label.lowercased()).")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
            if let event = state.forcedBy {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(event.message).font(.subheadline).foregroundStyle(Color.mute)
                    if let onUndo {
                        Button("Undo") { onUndo(event) }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.accent)
                    }
                }
            } else {
                Text(p.phase.summary).font(.subheadline).foregroundStyle(Color.mute)
            }
            if let focus = state.focus {
                Text(focus).font(.subheadline).foregroundStyle(Color.mute)
            }
            if p.isLastWeek {
                Text("This block ends Sunday. Claude can plan the next one.")
                    .font(.subheadline).foregroundStyle(Color.mute)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Log summary

/// One line describing what a workout contained: "18 sets", "9 climbs, 6 sends".
@MainActor
struct LogSummary {
    let store: Store

    func line(for log: WorkoutLog) -> String {
        let sets = store.sets(in: log).filter { !$0.isWarmup }.count
        let climbs = store.climbs(in: log)
        let hangs = store.hangs(in: log).count
        var parts: [String] = []
        if !climbs.isEmpty {
            let sends = climbs.filter(\.sent).count
            parts.append("\(climbs.count) climb\(climbs.count == 1 ? "" : "s"), \(sends) send\(sends == 1 ? "" : "s")")
        }
        if hangs > 0 { parts.append("\(hangs) hang set\(hangs == 1 ? "" : "s")") }
        let metres = store.swims(in: log).reduce(0) { $0 + $1.metres }
        if metres > 0 { parts.append("\(SwimText.metres(metres)) swum") }
        if sets > 0 { parts.append("\(sets) set\(sets == 1 ? "" : "s")") }
        return parts.isEmpty ? "Nothing logged" : parts.joined(separator: ", ")
    }
}
