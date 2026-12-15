import SwiftUI
import SwiftData
import ChalkKit

/// The weekly scorecard: planned against done, the four consistency measures,
/// every change the engine made and why, and records set (CLAUDE.md §6.5).
/// The week itself is the hero: its sentence, a chalk tally and the seven days, on stone.
struct WeekView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutLog.startedAt, order: .reverse) private var logs: [WorkoutLog]
    @Query(sort: \ScheduledSession.date) private var scheduledAll: [ScheduledSession]
    @Query(sort: \AdaptationEvent.createdAt) private var events: [AdaptationEvent]
    @Query(sort: \Activity.startAt) private var activities: [Activity]
    @Query private var sources: [ActivitySource]

    @State private var offset = 0

    private var store: Store { Store(context: context) }
    private var calendar: Calendar { store.calendar }
    private var anchor: Date { calendar.date(byAdding: .day, value: 7 * offset, to: .now) ?? .now }
    private var start: Date { WeekMath.weekStart(for: anchor, calendar: calendar) }
    private var end: Date { calendar.date(byAdding: .day, value: 7, to: start) ?? start }
    private var isCurrent: Bool { offset == 0 }

    private var streak: StreakStatus {
        _ = logs.count
        _ = scheduledAll.count
        return StreakStatus.make(store: store, now: .now)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                        .entrance(0)
                    hero
                        .padding(.top, 10)
                        .entrance(1)
                    if !isEmptySoFar {
                        figures
                            .padding(.top, 26)
                            .entrance(2)
                    }
                    if isCurrent {
                        StreakCard(status: streak)
                            .padding(.top, 26)
                            .entrance(2)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle(text: "Planned and done")
                        plannedAndDone
                    }
                    .entrance(3)
                    VStack(alignment: .leading, spacing: 0) {
                        otherSports
                        changes
                        records
                    }
                    .entrance(4)
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 8)
                .padding(.bottom, 32)
                // A readable column on the Mac and iPad; no effect on a phone.
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .screenBackground()
            .sensoryFeedback(.selection, trigger: offset)
            #if os(macOS)
            .navigationTitle("Week")
            #endif
        }
    }

    // MARK: Header

    private var score: Consistency.WeekScore {
        _ = logs.count + events.count + scheduledAll.count + activities.count + sources.count
        _ = activities.map(\.countsTowardConsistency)
        return Stats(store: store).week(containing: anchor)
    }

    /// The dates of the week, and the way to the weeks before.
    private var header: some View {
        let lastDay = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        return HStack(alignment: .center, spacing: 8) {
            Eyebrow(text: "\(start.formatted(.dateTime.day().month(.wide))) to \(lastDay.formatted(.dateTime.day().month(.wide)))")
                .contentTransition(.opacity)
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                weekButton("chevron.left", label: "Previous week") { offset -= 1 }
                weekButton("chevron.right", label: "Next week") { offset += 1 }
                    .disabled(isCurrent)
            }
        }
    }

    private func weekButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Motion.snappy, action)
        } label: {
            Image(systemName: symbol)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.ink)
                .frame(width: 36, height: 36)
                .background(Color.tint, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(label)
        .modifier(DisabledFade())
    }

    // MARK: Hero

    @Environment(\.dynamicTypeSize) private var typeSize

    /// The week on stone: the sentence, the tally beside what it means, and the seven days.
    private var hero: some View {
        let s = score
        let tallyAndWords = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 20))
        return VStack(alignment: .leading, spacing: 0) {
            Text(title(s))
                .font(.heroTitle)
                .tracking(-0.8)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)

            tallyAndWords {
                if s.target > 0 || s.done > 0 {
                    ChalkTally(done: s.done, target: s.target, color: .ink, ghost: Color.mute.opacity(0.32),
                               height: 58, lineWidth: 5)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(subtitle(s))
                        .font(.subheadline)
                        .foregroundStyle(Color.ink.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)
                    if !isEmptySoFar, let line = comparison(s) {
                        Text(line)
                            .font(.footnote)
                            .foregroundStyle(Color.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 18)

            WeekStrip(days: WeekStrip.days(store: store, scheduled: scheduledAll, now: anchor),
                      today: calendar.startOfDay(for: .now))
                .padding(.top, 24)
        }
        .stone(glow: heroGlow(s))
    }

    /// Green-lit once the week's target is met; otherwise the colour of what the week mostly holds.
    private func heroGlow(_ s: Consistency.WeekScore) -> Color {
        if s.metTarget { return Glow.climb.mix(with: Color.good, by: 0.5) }
        let kinds = WeekMath.days(ofWeekStarting: start, calendar: calendar).compactMap { day in
            scheduledAll.first { $0.date == day && $0.deletedAt == nil }
                .flatMap { store.plannedSession($0.plannedSessionId)?.kind }
        }
        let common = kinds.max { a, b in kinds.filter { $0 == a }.count < kinds.filter { $0 == b }.count }
        return common?.glow ?? Glow.rest
    }

    /// The week against the one before, in plain numbers: part of the review a finished
    /// week reads as. Says nothing when there is no week before to compare.
    private func comparison(_ s: Consistency.WeekScore) -> String? {
        guard let before = calendar.date(byAdding: .day, value: -7, to: anchor) else { return nil }
        let p = Stats(store: store).week(containing: before)
        guard p.target > 0 || p.minutes > 0 else { return nil }
        let diff = s.minutes - p.minutes
        let minutes: String
        if abs(diff) < 10 {
            minutes = "About the same time as the week before"
        } else {
            minutes = "\(Format.minutes(abs(diff))) \(diff > 0 ? "more" : "less") than the week before"
        }
        let sessions = s.done - p.done
        let tail: String
        switch sessions {
        case 0: tail = ", with the same number of planned sessions."
        case 1: tail = ", and one more planned session."
        case -1: tail = ", and one fewer planned session."
        default: tail = sessions > 0 ? ", and \(sessions) more planned sessions." : ", and \(-sessions) fewer planned sessions."
        }
        return (isCurrent ? "So far: " + minutes.prefix(1).lowercased() + minutes.dropFirst() : minutes) + tail
    }

    /// The current week before anything is logged: no numbers yet, just what's planned.
    private var isEmptySoFar: Bool {
        let s = score
        return isCurrent && s.done == 0 && s.minutes == 0 && s.imported == 0 && s.minimum == 0
    }

    private func title(_ s: Consistency.WeekScore) -> String {
        guard s.target > 0 else { return "No plan this week" }
        if isEmptySoFar { return "\(Words.number(s.target)) planned this week." }
        let text = "\(Words.number(s.done)) of \(Words.number(s.target).lowercased())"
        return isCurrent ? text + " so far" : text
    }

    private func subtitle(_ s: Consistency.WeekScore) -> String {
        var parts: [String] = []
        let rested = s.planned - s.target
        if rested > 0 {
            parts.append("\(Words.number(rested)) session\(rested == 1 ? "" : "s") came off the target after two low mornings. That doesn't count against you.")
        }
        if s.minimum > 0 {
            parts.append("\(Words.number(s.minimum)) of them \(s.minimum == 1 ? "was" : "were") the 12 minute version, and \(s.minimum == 1 ? "it counts" : "they count").")
        }
        if s.imported > 0 {
            parts.append("\(Words.number(s.imported)) other session\(s.imported == 1 ? "" : "s") as well, which count toward your days and minutes.")
        }
        if isEmptySoFar {
            // The title already says how many; the list below says which.
        } else if isCurrent, s.target > s.done {
            parts.append("\(s.target - s.done) to go.")
        } else if !isCurrent, s.target > s.done {
            parts.append("\(Words.number(s.target - s.done)) missed.")
        }
        if parts.isEmpty, isEmptySoFar { return "Nothing logged yet." }
        return parts.isEmpty ? (isCurrent ? "Nothing more planned this week." : "Every planned session done.") : parts.joined(separator: " ")
    }

    // MARK: Figures

    /// The other measures as big numerals with small labels, no boxes. Sessions done is
    /// the hero's title and tally, so it is not repeated here.
    private var figures: some View {
        let s = score
        let columns = typeSize.isAccessibilitySize ? 2 : 3
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .topLeading), count: columns),
                         alignment: .leading, spacing: 18) {
            StatTile(value: "\(Int((s.adherence * 100).rounded()))", suffix: "%",
                     label: s.target == s.planned ? "Of the plan" : "Of the eased plan")
            StatTile(value: "\(s.minutes)", suffix: nil, label: "Minutes")
            // The streak has its own card below, with Chip.
            StatTile(value: "\(s.trainingDays)", suffix: nil, label: "Days trained")
        }
    }

    // MARK: Planned and done

    private var plannedAndDone: some View {
        let days = WeekMath.days(ofWeekStarting: start, calendar: calendar)
        let today = calendar.startOfDay(for: .now)
        return VStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                if i > 0 { WeekHairline(inset: typeSize.isAccessibilitySize ? 0 : 76) }
                dayRow(day, today: today)
            }
        }
        .ruled()
    }

    /// A day: its date in numerals, a bar in the kind's colour, what was planned and what
    /// happened, and a chalk tick once something counted.
    private func dayRow(_ day: Date, today: Date) -> some View {
        let planned = scheduledAll.filter { $0.date == day && $0.deletedAt == nil }
        let done = logs.filter { $0.deletedAt == nil && $0.endedAt != nil && calendar.isDate($0.startedAt, inSameDayAs: day) }
        let other = weekImported.filter { calendar.isDate($0.startAt, inSameDayAs: day) }
        let kind = planned.compactMap { store.plannedSession($0.plannedSessionId)?.kind }.first
        let counted = !done.isEmpty || !other.isEmpty
        let status = doneText(done, other: other, planned: planned, isFuture: day > today)
        let isToday = day == today
        return HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                // Every day reads the same; today is marked by an amber dot and ink.
                HStack(spacing: 4) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isToday ? Color.ink : Color.mute)
                    if isToday { Circle().fill(Color.accent).frame(width: 5, height: 5) }
                }
                .accessibilityLabel(isToday ? "Today" : day.formatted(.dateTime.weekday(.wide)))
                Text(day.formatted(.dateTime.day()))
                    .font(.numerals(26, relativeTo: .title2).monospacedDigit())
                    .foregroundStyle(day > today ? Color.ink.opacity(0.55) : Color.ink)
            }
            // Never broken over two lines; at large sizes the column just gets wider.
            .fixedSize()
            .frame(minWidth: 44, alignment: .leading)
            Group {
                if let kind { KindMark(kind: kind, height: 34) }
                else { Capsule().fill(Color.line).frame(width: 4, height: 34) }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(plannedText(planned))
                    .font(.body.weight(kind == nil ? .regular : .semibold))
                    .foregroundStyle(kind == nil ? Color.mute : Color.ink)
                if !status.isEmpty {
                    Text(status)
                        .font(.footnote.weight(counted ? .semibold : .regular))
                        .foregroundStyle(counted ? Color.good : Color.mute)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if counted {
                DrawnTick(color: .good)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func plannedText(_ planned: [ScheduledSession]) -> String {
        let names = planned.compactMap { s -> String? in
            guard let p = store.plannedSession(s.plannedSessionId) else { return nil }
            return s.originRaw == SessionOrigin.engine.rawValue ? "\(p.name) (moved)" : p.name
        }
        return names.isEmpty ? "Rest" : names.joined(separator: ", ")
    }

    private var weekImported: [Stats.Imported] {
        _ = activities.count + sources.count
        return Stats(store: store).imported(from: start, to: end)
    }

    private func doneText(_ done: [WorkoutLog], other: [Stats.Imported], planned: [ScheduledSession], isFuture: Bool) -> String {
        if !done.isEmpty || !other.isEmpty {
            let plannedNames = Set(planned.compactMap { store.plannedSession($0.plannedSessionId)?.name })
            // What answered the plan leads; extras follow, and a log with no time
            // (a swim logged by distance) shows without "0 min".
            let answered: (WorkoutLog) -> Bool = { $0.isMinimum || plannedNames.contains($0.name) }
            let ordered = done.filter(answered) + done.filter { !answered($0) }
            let logged = ordered.map { log in
                let what = log.isMinimum ? "Minimum" : (plannedNames.contains(log.name) ? "Done" : log.name)
                return log.minutes > 0 ? "\(what), \(Format.minutes(log.minutes))" : what
            }
            let imported = other.map { $0.minutes > 0 ? "\(Sports.label($0.sport)), \(Format.minutes($0.minutes))" : Sports.label($0.sport) }
            let all = logged + imported
            var text = all.prefix(2).joined(separator: "; ")
            if all.count > 2 { text += ", and \(all.count - 2) more" }
            if done.isEmpty, planned.contains(where: { $0.status == .missed }) { text = "Missed. " + text }
            return text
        }
        if planned.contains(where: { $0.status == .dropped }) { return "Off the list" }
        if planned.contains(where: { $0.status == .missed }) { return "Missed" }
        return isFuture || planned.isEmpty ? "" : "Not yet"
    }

    // MARK: Other sports

    /// Workouts from Whoop, Strava and Health this week. Each can be left out of the count.
    @ViewBuilder private var otherSports: some View {
        let week = activities.filter { $0.deletedAt == nil && $0.startAt >= start && $0.startAt < end }
        let pending = weekImported.filter(\.provisional)
        if !week.isEmpty || !pending.isEmpty {
            SectionTitle(text: "Other sports")
            VStack(spacing: 0) {
                ForEach(Array(week.enumerated()), id: \.element.id) { i, activity in
                    if i > 0 { WeekHairline(inset: 58) }
                    ActivityRow(activity: activity)
                }
                ForEach(Array(pending.enumerated()), id: \.element.id) { i, item in
                    if i > 0 || !week.isEmpty { WeekHairline(inset: 58) }
                    HStack(alignment: .top, spacing: 14) {
                        SportTile(sport: item.sport)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(item.name), \(Format.minutes(item.minutes))")
                                .font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                            Text("\(item.startAt.formatted(.dateTime.weekday(.wide))), from Apple Health. Merges with Strava and Whoop on the next sync.")
                                .font(.footnote).foregroundStyle(Color.mute)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
            .ruled()
            if !week.isEmpty {
                Text("These count toward your days, minutes and streak. Switch one off to leave it out.")
                    .font(.footnote).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
    }

    // MARK: Changes

    @ViewBuilder private var changes: some View {
        let weekEvents = events.filter { $0.deletedAt == nil && $0.createdAt >= start && $0.createdAt < end }
        if !weekEvents.isEmpty {
            SectionTitle(text: "What changed, and why")
            VStack(spacing: 0) {
                ForEach(Array(weekEvents.enumerated()), id: \.element.id) { i, event in
                    if i > 0 { WeekHairline(inset: 15) }
                    HStack(alignment: .top, spacing: 12) {
                        Capsule()
                            .fill(event.isActive ? Color.ink.opacity(0.7) : Color.line)
                            .frame(width: 3)
                            .padding(.vertical, 3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.message)
                                .font(.subheadline)
                                .foregroundStyle(event.isActive ? Color.ink : Color.mute)
                                .strikethrough(!event.isActive)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("\(event.createdAt.formatted(.dateTime.weekday(.wide))), rule \(event.ruleId)\(event.isActive ? "" : ", undone")")
                                .font(.caption).foregroundStyle(Color.mute)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if event.isActive && isCurrent {
                            Button("Undo") {
                                withAnimation(Motion.snappy) { Adapter(store: store).undo(event) }
                            }
                            .buttonStyle(.textLink)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 12)
                }
            }
            .ruled()
        }
    }

    // MARK: Records

    private struct WeekRecord {
        let title: String
        let value: String
        let detail: String?
        /// The whole record as one sentence, for VoiceOver and ordering.
        let spoken: String
    }

    @ViewBuilder private var records: some View {
        let found = weekRecords()
        if !found.isEmpty {
            SectionTitle(text: "Records")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(found.enumerated()), id: \.offset) { i, record in
                    if i > 0 { WeekHairline(inset: 58) }
                    HStack(alignment: .center, spacing: 14) {
                        Image(systemName: "arrow.up.right")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Color.accentText)
                            .frame(width: 44, height: 44)
                            .background(Color.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.title).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                            if let detail = record.detail {
                                Text(detail).font(.footnote).foregroundStyle(Color.mute)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(record.value)
                            .font(.numerals(28, relativeTo: .title2).monospacedDigit())
                            .foregroundStyle(Color.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(record.spoken)
                }
            }
            .ruled()
        }
    }

    /// Lifting rep records, hardest sends and heaviest completed hangs, each
    /// against everything logged before this week.
    private func weekRecords() -> [WeekRecord] {
        let all = store.all(SetLog.self).filter { $0.deletedAt == nil && !$0.isWarmup }
        let liveLogs = Set(logs.filter { $0.deletedAt == nil }.map(\.id))
        var found: [WeekRecord] = []

        let thisWeek = all.filter { liveLogs.contains($0.workoutLogId) && $0.loggedAt >= start && $0.loggedAt < end }
        for (exerciseId, sets) in Dictionary(grouping: thisWeek, by: \.exerciseId) {
            guard let exercise = store.exercise(exerciseId), exercise.defaultIncrement > 0 || exercise.isBodyweight else { continue }
            let before = all.filter { $0.exerciseId == exerciseId && $0.loggedAt < start && liveLogs.contains($0.workoutLogId) }.map(\.asLogged)
            let best = sets.filter { Records.isRepRecord($0.asLogged, history: before) }
                .max { Records.estimatedOneRepMax(weight: $0.weightLb, reps: $0.reps) < Records.estimatedOneRepMax(weight: $1.weightLb, reps: $1.reps) }
            if let best {
                let load = Format.load(best.weightLb, bodyweight: exercise.isBodyweight).lowercased()
                found.append(WeekRecord(title: exercise.name, value: load,
                                        detail: "\(best.reps) rep\(best.reps == 1 ? "" : "s")",
                                        spoken: "\(exercise.name): \(best.reps) at \(load)."))
            }
        }

        let climbs = store.all(ClimbLog.self).filter { $0.deletedAt == nil && liveLogs.contains($0.workoutLogId) }
        for system in GradeSystem.allCases {
            let mine = climbs.filter { $0.gradeSystemRaw == system.rawValue }
            let weekBest = mine.filter { $0.loggedAt >= start && $0.loggedAt < end && $0.sent }.max { $0.gradeIndex < $1.gradeIndex }
            let previous = Records.hardestSend(mine.filter { $0.loggedAt < start }.map { ($0.gradeIndex, $0.sent) })
            if let weekBest, let previous, weekBest.gradeIndex > previous {
                let title = "Hardest \(system == .vScale ? "boulder" : "route") yet"
                found.append(WeekRecord(title: title, value: weekBest.gradeLabel,
                                        detail: weekBest.sendStyle.label,
                                        spoken: "\(title): \(weekBest.gradeLabel), \(weekBest.sendStyle.label.lowercased())."))
            }
        }

        let hangs = store.all(HangLog.self).filter { $0.deletedAt == nil && liveLogs.contains($0.workoutLogId) && $0.repsDone >= $0.repsPlanned }
        let weekHang = hangs.filter { $0.loggedAt >= start && $0.loggedAt < end }.max { $0.loadLb < $1.loadLb }
        if let weekHang {
            let previous = hangs.filter { $0.loggedAt < start && $0.edgeMm == weekHang.edgeMm && $0.gripRaw == weekHang.gripRaw }.map(\.loadLb).max()
            if previous.map({ weekHang.loadLb > $0 }) ?? false {
                let load = Format.load(weekHang.loadLb, bodyweight: true).lowercased()
                let title = "Heaviest full hang on \(weekHang.edgeMm) mm"
                found.append(WeekRecord(title: title, value: load, detail: nil, spoken: "\(title): \(load)."))
            }
        }
        return found.sorted { $0.spoken < $1.spoken }
    }
}

// MARK: - Pieces

/// A hairline between ruled rows, inset to where the text starts.
private struct WeekHairline: View {
    var inset: CGFloat
    var body: some View {
        Rectangle().fill(Color.line).frame(height: 1).padding(.leading, inset)
    }
}

/// Dims a control while it's disabled.
private struct DisabledFade: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    func body(content: Content) -> some View {
        content.opacity(isEnabled ? 1 : 0.35)
    }
}

/// A chalk tick that draws itself in when its row appears.
private struct DrawnTick: View {
    var color: Color
    @State private var on = false

    var body: some View {
        ChalkTick(on: on, color: color, size: 26, lineWidth: 3.5)
            .onAppear { on = true }
    }
}

/// One of the week's measures: a big numeral with a small label under it, no box.
struct StatTile: View {
    let value: String
    let suffix: String?
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            (Text(value).font(.numerals(40, relativeTo: .largeTitle).monospacedDigit()).foregroundColor(.ink)
             + Text(suffix ?? "").font(.displayMedium(17, relativeTo: .headline).monospacedDigit()).foregroundColor(.mute))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(label)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.mute)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

/// The sport as a symbol on a tile, tinted by its family where Chalk has a colour for it.
private struct SportTile: View {
    let sport: String

    var body: some View {
        Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(color)
            .frame(width: 44, height: 44)
            .background(background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityHidden(true)
    }

    private var symbol: String {
        switch sport {
        case "run": "figure.run"
        case "ride": "figure.outdoor.cycle"
        case "walk": "figure.walk"
        case "hike": "figure.hiking"
        case "swim": "figure.pool.swim"
        case "snowboard": "figure.snowboarding"
        case "ski": "figure.skiing.downhill"
        case "climb": "figure.climbing"
        case "strength": "dumbbell.fill"
        case "yoga": "figure.yoga"
        case "cardio": "heart.fill"
        default: "figure.mixed.cardio"
        }
    }

    private var tone: Color? {
        switch Sports.family(sport) {
        case "swim": .swim
        case "climb": .climb
        case "gym": .lift
        default: nil
        }
    }

    private var color: Color { tone ?? .ink }
    private var background: Color { tone.map { $0.opacity(0.12) } ?? .tint }
}

/// One imported activity, with a switch for whether it counts.
struct ActivityRow: View {
    @Environment(\.modelContext) private var context
    @Bindable var activity: Activity

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            SportTile(sport: activity.sport)
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: Binding(get: { activity.countsTowardConsistency }, set: { counts in
                    activity.countsTowardConsistency = counts
                    activity.updatedAt = .now
                    try? context.save()
                })) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                        Text(detail).font(.footnote).foregroundStyle(Color.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(Color.good)
                .disabled(activity.workoutLogId != nil)
                .sensoryFeedback(.selection, trigger: activity.countsTowardConsistency)
                if let zones = activity.hrZoneSeconds, zones.reduce(0, +) > 0 {
                    HeartZoneBar(seconds: zones)
                }
                if activity.workoutLogId != nil {
                    Text("Also logged in Chalk, so it counts once, as the log.")
                        .font(.footnote).foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
    }

    private var title: String {
        let label = Sports.label(activity.sport)
        let name = activity.name.isEmpty || activity.name == label ? label : "\(label): \(activity.name)"
        return "\(name), \(Format.minutes(activity.minutes))"
    }

    private var detail: String {
        var parts = [activity.startAt.formatted(.dateTime.weekday(.wide).hour().minute())]
        if let d = activity.distanceM, d > 0 { parts.append(Measurement(value: d / 1000, unit: UnitLength.kilometers).formatted(.measurement(width: .abbreviated, usage: .road))) }
        switch (activity.avgHR, activity.maxHR) {
        case let (avg?, max?): parts.append("\(Int(avg)) avg, \(Int(max)) max bpm")
        case let (avg?, nil): parts.append("\(Int(avg)) avg bpm")
        case let (nil, max?): parts.append("\(Int(max)) max bpm")
        default: break
        }
        if let s = activity.strain { parts.append("strain \(s.formatted(.number.precision(.fractionLength(1))))") }
        let from = activity.sources.map(Self.sourceName).formatted(.list(type: .and))
        if !from.isEmpty { parts.append("from \(from)") }
        return parts.joined(separator: ", ")
    }

    static func sourceName(_ s: String) -> String {
        switch s {
        case "health": "Apple Health"
        case "strava": "Strava"
        case "whoop": "Whoop"
        default: s
        }
    }
}

/// Time in Whoop's heart-rate zones 0 to 5, as one bar split by share of the workout.
/// Darker is harder. The caption names the zone with the most time.
struct HeartZoneBar: View {
    let seconds: [Int]

    private var total: Int { seconds.reduce(0, +) }
    private static let shades: [Double] = [0.14, 0.28, 0.45, 0.62, 0.8, 1]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(Array(seconds.enumerated()), id: \.offset) { zone, s in
                        if s > 0 {
                            Capsule()
                                .fill(shade(zone))
                                .frame(width: width(s, in: geo.size.width))
                        }
                    }
                }
            }
            .frame(height: 8)
            Text(caption).font(.footnote.monospacedDigit()).foregroundStyle(Color.mute)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
    }

    private var nonEmpty: Int { seconds.filter { $0 > 0 }.count }

    private func shade(_ zone: Int) -> Color {
        Color.accent.opacity(Self.shades[min(zone, Self.shades.count - 1)])
    }

    /// The zone's share of the bar, after the gaps between segments.
    private func width(_ s: Int, in full: CGFloat) -> CGFloat {
        let gaps = 2 * CGFloat(nonEmpty - 1)
        let share = CGFloat(s) / CGFloat(max(total, 1))
        return max(4, (full - gaps) * share)
    }

    private var caption: String {
        guard let top = seconds.indices.max(by: { seconds[$0] < seconds[$1] }) else { return "" }
        return "Most time in zone \(top), \(Format.minutes(seconds[top] / 60))"
    }

    private var accessibility: String {
        let parts = seconds.enumerated().filter { $0.element >= 60 }.map { "zone \($0.offset) \(Format.minutes($0.element / 60))" }
        return "Heart rate zones: " + parts.joined(separator: ", ")
    }
}
