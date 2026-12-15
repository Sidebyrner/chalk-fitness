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

    /// A session that mixes kinds of block (lifting then the pool, climbing then a
    /// cool-down) gets a heading where each kind starts, so you can tell them apart.
    private var mixed: Bool { Set(steps.map(\.block.type.family)).count > 1 }

    private func startsFamily(_ index: Int) -> Bool {
        mixed && (index == 0 || steps[index].block.type.family != steps[index - 1].block.type.family)
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if startsFamily(index) {
                    Text(step.block.type.family.label)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.mute)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, index == 0 ? 4 : 18)
                        .padding(.bottom, 2)
                        .accessibilityAddTraits(.isHeader)
                } else if index > 0 {
                    Rectangle().fill(Color.line).frame(height: 1).padding(.leading, accessible ? 0 : 58)
                }
                HStack(alignment: .center, spacing: 14) {
                    if !accessible { thumbnail(step) }
                    row(step)
                }
                .padding(.vertical, 12)
            }
        }
        .ruled()
    }

    @ViewBuilder private func thumbnail(_ step: SessionStep) -> some View {
        switch step.kind {
        case .exercise(_, let exercise):
            MoveThumbnail(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups, size: 44)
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
            .font(.title3)
            .foregroundStyle(color)
            .frame(width: 44, height: 44)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(Color.ink.opacity(0.8))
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

    /// The sets that carry the swim, main and test first, then the drills:
    /// "6 × 100 pull steady with pull buoy, 20 s rest. 4 × 25 drill (catch-up), 15 s rest".
    static func poolLine(_ sets: [SwimSet]) -> String? {
        let key = sets.filter { $0.role == .main || $0.role == .test } + sets.filter { $0.drill != nil }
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
        HStack(spacing: 6) {
            ForEach(days) { day in
                let isToday = day.date == today
                VStack(spacing: 7) {
                    Text(day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.caption.weight(isToday ? .heavy : .semibold))
                        .foregroundStyle(isToday ? Color.ink : Color.mute)
                    slot(day, isToday: isToday)
                    Text(kindLabel(day))
                        .font(.caption2.weight(day.kind == nil ? .regular : .semibold))
                        .foregroundStyle(day.kind?.color ?? Color.mute)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label(day, isToday: isToday))
            }
        }
        // Seven columns cannot grow past this; each day carries a full spoken label instead.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// A tile for the day: filled in the kind's colour with a chalk tick when done, outlined
    /// while planned, a short dash on a rest day. Today gets a ring.
    @ViewBuilder private func slot(_ day: Day, isToday: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        ZStack {
            switch day.state {
            case .done:
                shape.fill(day.kind?.color ?? Color.good)
                ChalkTick(on: true, color: .white, size: 18, lineWidth: 2.6)
            case .missed:
                shape.fill(Color.ink.opacity(0.05))
                Capsule().fill(Color.mute.opacity(0.6)).frame(width: 12, height: 2.5)
            case .off:
                shape.fill(Color.ink.opacity(0.04))
            case .pending:
                if let kind = day.kind {
                    shape.fill(kind.color.opacity(0.1))
                    shape.strokeBorder(kind.color.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                } else {
                    shape.fill(Color.ink.opacity(0.04))
                    Capsule().fill(Color.mute.opacity(0.35)).frame(width: 10, height: 2.5)
                }
            }
        }
        .frame(height: 40)
        .padding(3)
        .overlay {
            if isToday {
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ink, lineWidth: 1.5)
            }
        }
    }

    private func kindLabel(_ day: Day) -> String {
        if let kind = day.kind { return kind.label }
        switch day.state {
        case .missed: return "Missed"
        case .off: return "Off"
        default: return "Rest"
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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let p = state.position
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        VStack(alignment: .leading, spacing: 6) {
            layout {
                Text("Week \(p.week + 1) of \(p.length): \(p.phase.label.lowercased()).")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                HStack(spacing: 4) {
                    ForEach(0..<max(p.length, 1), id: \.self) { week in
                        Capsule()
                            .fill(week < p.week ? Color.ink.opacity(0.55) : week == p.week ? Color.accent : Color.line)
                            .frame(width: week == p.week ? 22 : 12, height: 5)
                    }
                }
                .accessibilityHidden(true)
            }
            if let event = state.forcedBy {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(event.message).font(.subheadline).foregroundStyle(Color.mute)
                    if let onUndo {
                        Button("Undo") { onUndo(event) }
                            .buttonStyle(.textLink)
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
