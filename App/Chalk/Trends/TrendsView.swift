import SwiftUI
import SwiftData
import Charts
import ChalkKit

/// Trends (CLAUDE.md §6.5): sessions, adherence against recovery, minutes, climbing
/// grades and strength, week by week. Each chart carries one plain sentence saying what
/// it shows (DESIGN.md §5).
struct TrendsView: View {
    @Environment(\.modelContext) private var context
    @Query private var logs: [WorkoutLog]
    @Query private var activities: [Activity]
    @Query private var recovery: [RecoverySnapshot]
    @Query private var scheduled: [ScheduledSession]
    @Query private var swims: [SwimLog]
    @State private var span: Span = .quarter
    @State private var exerciseId: UUID?

    enum Span: Int, CaseIterable, Identifiable {
        case quarter = 12, half = 26
        var id: Int { rawValue }
        var label: String { self == .quarter ? "3 months" : "6 months" }
    }

    private var store: Store { Store(context: context) }

    var body: some View {
        NavigationStack {
            ScrollView {
                let data = TrendsData(store: store, weeks: span.rawValue, now: .now)
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Eyebrow(text: range(data))
                        #if os(iOS)
                        ScreenTitle(text: "Trends")
                            .padding(.top, 2)
                        #endif
                        PillPicker(options: Span.allCases, selection: $span) { $0.label }
                            .padding(.top, 14)
                            .accessibilityLabel("Range")
                    }
                    .entrance(0)

                    // The hero: how often you train, on stone.
                    // Stone only once the chart has weeks to show; before that it is a quiet card.
                    Group {
                        if SessionsChart.hasHistory(data) {
                            SessionsChart(data: data, onStone: true)
                                .stone(glow: Glow.rest)
                        } else {
                            SessionsChart(data: data).card()
                        }
                    }
                        .padding(.top, 24)
                        .entrance(1)

                    Group {
                        AdherenceChart(data: data).trendScrollFade().padding(.top, 40).entrance(2)
                        TrendRule()
                        MinutesChart(data: data).trendScrollFade().entrance(3)
                        TrendRule()
                        ClimbingChart(data: data).trendScrollFade().entrance(4)
                        TrendRule()
                        MovementChart(data: data).trendScrollFade().entrance(5)
                        TrendRule()
                        StrengthChart(data: data, selection: $exerciseId).trendScrollFade().entrance(6)
                        TrendRule()
                        SwimSection(swim: SwimTrends(store: store, starts: data.starts, xDomain: data.xDomain)).entrance(7)
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 8)
                .padding(.bottom, 32)
                // A readable column on the Mac and iPad; no effect on a phone.
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
                // Reads the queries so the screen redraws when anything they cover changes.
                .id(logs.count &+ activities.count &+ recovery.count &+ scheduled.count &+ swims.count)
            }
            .screenBackground()
            #if os(macOS)
            .navigationTitle("Trends")
            #endif
        }
    }

    /// The weeks the charts cover: "15 September to 14 December".
    private func range(_ data: TrendsData) -> String {
        let first = data.weeks.first?.start ?? .now
        return "\(first.formatted(.dateTime.day().month(.wide))) to \(Date.now.formatted(.dateTime.day().month(.wide)))"
    }
}

// MARK: - Data

@MainActor
struct TrendsData {
    struct Week: Identifiable {
        let start: Date
        let score: Consistency.WeekScore
        let averageRecovery: Double?
        let liftMinutes: Int
        let climbMinutes: Int
        let otherMinutes: Int
        var id: Date { start }
    }

    struct GradePoint: Identifiable {
        let week: Date
        let series: String
        let index: Int
        var id: String { "\(series)\(week.timeIntervalSince1970)" }
    }

    struct StrengthPoint: Identifiable {
        let week: Date
        let oneRepMax: Double
        var id: Date { week }
    }

    let weeks: [Week]
    let greenMin: Int
    let gradeSystem: GradeSystem
    let grades: [GradePoint]
    let lifts: [(exercise: Exercise, points: [StrengthPoint])]
    /// Weekly best estimated max per movement type (Phase 8), on the same weeks as the charts.
    let movements: [StrengthTrend.Pattern]
    let starts: [Date]

    init(store: Store, weeks count: Int, now: Date) {
        let calendar = store.calendar
        let stats = Stats(store: store)
        let thisWeek = WeekMath.weekStart(for: now, calendar: calendar)
        let starts = (0..<count).reversed().compactMap { calendar.date(byAdding: .day, value: -7 * $0, to: thisWeek) }
        let logs = store.workoutLogs().filter { $0.endedAt != nil }
        greenMin = store.all(AppSettings.self).first?.recoveryGreenMin ?? 67

        weeks = starts.map { start in
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let inWeek = logs.filter { $0.startedAt >= start && $0.startedAt < end }
            let readings = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
                .filter { $0 <= now }
                .compactMap { store.recovery(on: $0).map { Double($0.score) } }
            return Week(start: start, score: stats.week(containing: start), averageRecovery: TrendMath.mean(readings),
                        liftMinutes: inWeek.filter { $0.kind != .climb }.reduce(0) { $0 + $1.minutes },
                        climbMinutes: inWeek.filter { $0.kind == .climb }.reduce(0) { $0 + $1.minutes },
                        otherMinutes: stats.imported(from: start, to: end).reduce(0) { $0 + $1.minutes })
        }

        // Climbing: hardest send and hardest flash each week, in whichever system has more climbs.
        let first = starts.first ?? thisWeek
        let weekOf: (Date) -> Date = { WeekMath.weekStart(for: $0, calendar: calendar) }
        let climbs = store.all(ClimbLog.self).filter { $0.deletedAt == nil && $0.sent && $0.loggedAt >= first }
        let v = climbs.filter { $0.gradeSystemRaw == GradeSystem.vScale.rawValue }
        let yds = climbs.filter { $0.gradeSystemRaw != GradeSystem.vScale.rawValue }
        gradeSystem = yds.count > v.count ? .yds : .vScale
        let chosen = gradeSystem == .vScale ? v : yds
        var points: [GradePoint] = []
        for (week, group) in Dictionary(grouping: chosen, by: { weekOf($0.loggedAt) }) {
            if let top = group.map(\.gradeIndex).max() { points.append(GradePoint(week: week, series: "Hardest send", index: top)) }
            if let flash = group.filter({ $0.attempts == 1 }).map(\.gradeIndex).max() {
                points.append(GradePoint(week: week, series: "Hardest flash", index: flash))
            }
        }
        grades = points.sorted { $0.week < $1.week }

        // Strength: best estimated one-rep max each week, for lifts logged in at least two weeks.
        let liveLogIds = Set(logs.map(\.id))
        let sets = store.all(SetLog.self).filter { $0.deletedAt == nil && !$0.isWarmup && $0.weightLb > 0 && $0.loggedAt >= first && liveLogIds.contains($0.workoutLogId) }
        let exercises = Dictionary(store.all(Exercise.self).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        lifts = Dictionary(grouping: sets, by: \.exerciseId).compactMap { id, sets -> (Exercise, [StrengthPoint])? in
            guard let exercise = exercises[id] else { return nil }
            let byWeek = Dictionary(grouping: sets) { weekOf($0.loggedAt) }
            guard byWeek.count >= 2 else { return nil }
            let points = byWeek.map { week, sets in
                StrengthPoint(week: week, oneRepMax: sets.map { Records.estimatedOneRepMax(weight: $0.weightLb, reps: $0.reps) }.max() ?? 0)
            }.sorted { $0.week < $1.week }
            return (exercise, points)
        }
        // Main lifts first (prehab and mobility last), then the heaviest.
        .sorted { a, b in
            let rank = { (e: Exercise) in e.category == .lift || e.category == .climbStrength ? 0 : 1 }
            if rank(a.0) != rank(b.0) { return rank(a.0) < rank(b.0) }
            return (a.1.map(\.oneRepMax).max() ?? 0) > (b.1.map(\.oneRepMax).max() ?? 0)
        }
        .map { (exercise: $0.0, points: $0.1) }

        // Strength by movement: the same sets, grouped by pattern, reserve counted from RPE.
        self.starts = starts
        let index = Dictionary(uniqueKeysWithValues: starts.enumerated().map { ($1, $0) })
        movements = StrengthTrend.byPattern(sets.compactMap { set in
            guard let week = index[weekOf(set.loggedAt)], let exercise = exercises[set.exerciseId],
                  exercise.category == .lift || exercise.category == .climbStrength else { return nil }
            return StrengthTrend.Sample(week: week, pattern: exercise.pattern, set: set.asLogged)
        }, weeks: starts.count)
    }

    /// Every chart covers the same weeks, so they line up down the screen.
    var xDomain: ClosedRange<Date> {
        let first = weeks.first?.start ?? .now
        let last = weeks.last?.start ?? .now
        return first...last.addingTimeInterval(7 * 86_400 - 1)
    }
}

// MARK: - Section and chart style

/// One section of Trends (DESIGN.md §5): what it shows, the plain finding in display type,
/// then the chart. While there's nothing to chart, the sentence says what will show, quietly.
struct TrendSection<Content: View>: View {
    let eyebrow: String
    let finding: String?
    /// The sentence says what will show here rather than a finding: body text, not display.
    var waiting = false
    var hero = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: eyebrow)
                .accessibilityAddTraits(.isHeader)
            if let finding, !finding.isEmpty {
                Text(finding)
                    .font(waiting ? .body : hero ? .displayBold(24, relativeTo: .title2) : .displayBold(21, relativeTo: .title3))
                    .tracking(waiting ? 0 : hero ? -0.6 : -0.4)
                    .foregroundStyle(waiting ? Color.mute : Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            content
                .padding(.top, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The hairline between sections.
struct TrendRule: View {
    var body: some View {
        Rectangle().fill(Color.line).frame(height: 1)
            .padding(.vertical, 32)
            .accessibilityHidden(true)
    }
}

/// Sections fade back a little as they scroll off the edge.
private struct TrendScrollFade: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let shrink = reduceMotion ? 0 : 0.025
        return content.scrollTransition(.interactive, axis: .vertical) { view, phase in
            view
                .opacity(1 - abs(phase.value) * 0.45)
                .scaleEffect(1 - abs(phase.value) * shrink)
        }
    }
}

extension View {
    func trendScrollFade() -> some View { modifier(TrendScrollFade()) }
}

enum TrendStyle {
    /// Light dashed gridlines, quiet on paper and on stone.
    static let grid = StrokeStyle(lineWidth: 0.6, dash: [2, 4])
    static let gridColor = Color.ink.opacity(0.14)
    static let line = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
    static let barRadius: CGFloat = 4
    static let barWidth: MarkDimension = .ratio(0.62)
    static let height: CGFloat = 200
}

/// A y-axis value in the numerals face.
struct TrendAxisNumber: View {
    let text: String
    var body: some View {
        Text(text).font(.numerals(13, relativeTo: .caption).monospacedDigit()).foregroundStyle(Color.mute)
    }
}

/// Dates every four weeks along the bottom, no gridlines.
@MainActor @AxisContentBuilder var trendDateAxis: some AxisContent {
    // .aligned keeps a label that falls at the end of the range inside the chart.
    AxisMarks(preset: .aligned, values: .stride(by: .weekOfYear, count: 4)) { _ in
        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
            .font(.caption2.weight(.medium))
            .foregroundStyle(Color.mute)
    }
}

/// Counts up the side, on dashed gridlines.
@MainActor @AxisContentBuilder var trendCountAxis: some AxisContent {
    AxisMarks(values: .automatic(desiredCount: 4)) { v in
        AxisGridLine(stroke: TrendStyle.grid).foregroundStyle(TrendStyle.gridColor)
        AxisValueLabel { TrendAxisNumber(text: v.as(Int.self).map(String.init) ?? "") }
    }
}

// MARK: - Charts

struct SessionsChart: View {
    let data: TrendsData
    var onStone = false
    @State private var hovered: Date?

    var body: some View {
        TrendSection(eyebrow: "Sessions each week", finding: finding,
                     waiting: !Self.hasHistory(data), hero: onStone) {
            Chart {
                ForEach(data.weeks) { w in
                    BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Sessions", w.score.done), width: TrendStyle.barWidth)
                        .foregroundStyle(by: .value("Kind", "From the plan"))
                        .cornerRadius(TrendStyle.barRadius)
                    BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Sessions", w.score.imported), width: TrendStyle.barWidth)
                        .foregroundStyle(by: .value("Kind", "Other sports"))
                        .cornerRadius(TrendStyle.barRadius)
                    if w.score.target > 0 {
                        RuleMark(xStart: .value("Week", w.start.addingTimeInterval(0.6 * 86_400)),
                                 xEnd: .value("Week", w.start.addingTimeInterval(6.4 * 86_400)),
                                 y: .value("Target", w.score.target))
                            .foregroundStyle(Color.accent)
                            .lineStyle(TrendStyle.line)
                    }
                }
                if let w = data.week(hovered) {
                    HoverRule(week: w.start, lines: [
                        "\(w.score.done) of \(w.score.target) planned",
                        w.score.imported > 0 ? "\(w.score.imported) other" : nil,
                    ])
                }
            }
            .chartForegroundStyleScale(["From the plan": Color.ink, "Other sports": Color.mute.opacity(0.55)])
            .weekHover(data.weeks.map(\.start), selected: $hovered)
            .chartXScale(domain: data.xDomain)
            .chartXAxis { trendDateAxis }
            .chartYAxis { trendCountAxis }
            .chartLegend(position: .bottom, alignment: .leading, spacing: 12)
            .frame(height: TrendStyle.height + 10)
            .accessibilityLabel("Sessions each week against the target")
        }
    }

    static func pastWeeks(_ data: TrendsData) -> [TrendsData.Week] {
        Array(data.weeks.dropLast().filter { $0.score.target > 0 || $0.score.done + $0.score.imported > 0 })
    }

    static func hasHistory(_ data: TrendsData) -> Bool { pastWeeks(data).count >= 2 }

    private var finding: String {
        let past = Self.pastWeeks(data)
        guard past.count >= 2 else { return "Fills in after a couple of weeks. The amber line is each week's target." }
        let hit = past.filter { $0.score.metTarget }.count
        let days = past.map { Double($0.score.trainingDays) }
        let avg = (TrendMath.mean(days) ?? 0).formatted(.number.precision(.fractionLength(1)))
        return "You met the target in \(Words.number(hit).lowercased()) of the last \(Words.number(past.count).lowercased()) weeks, training \(avg) days a week on average."
    }
}

struct AdherenceChart: View {
    let data: TrendsData
    @State private var hovered: Date?

    var body: some View {
        TrendSection(eyebrow: "Adherence and recovery", finding: finding, waiting: !comparable) {
            Chart {
                ForEach(data.weeks.filter { $0.score.target > 0 }) { w in
                    BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Percent", (w.score.adherence * 100).rounded()), width: TrendStyle.barWidth)
                        .foregroundStyle(by: .value("Series", "Plan done"))
                        .cornerRadius(TrendStyle.barRadius)
                }
                ForEach(data.weeks.filter { $0.averageRecovery != nil }) { w in
                    LineMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Percent", w.averageRecovery!.rounded()))
                        .foregroundStyle(by: .value("Series", "Average recovery"))
                        .lineStyle(TrendStyle.line)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Percent", w.averageRecovery!.rounded()))
                        .foregroundStyle(by: .value("Series", "Average recovery"))
                        .symbolSize(30)
                }
                if let w = data.week(hovered) {
                    HoverRule(week: w.start, lines: [
                        w.score.target > 0 ? "\(Int((w.score.adherence * 100).rounded()))% of the plan" : nil,
                        w.averageRecovery.map { "Recovery \(Int($0.rounded()))" },
                    ])
                }
            }
            .chartForegroundStyleScale(["Plan done": Color.ink, "Average recovery": Color.accent])
            .weekHover(data.weeks.map(\.start), selected: $hovered)
            .chartXScale(domain: data.xDomain)
            .chartYScale(domain: 0...100)
            .chartYAxis { AxisMarks(values: [0, 50, 100]) { v in
                AxisGridLine(stroke: TrendStyle.grid).foregroundStyle(TrendStyle.gridColor)
                AxisValueLabel { TrendAxisNumber(text: "\(v.as(Int.self) ?? 0)%") }
            } }
            .chartXAxis { trendDateAxis }
            .chartLegend(position: .bottom, alignment: .leading, spacing: 12)
            .frame(height: TrendStyle.height)
            .accessibilityLabel("Share of the plan done each week, with average recovery")
        }
    }

    private var split: TrendMath.RecoverySplit {
        TrendMath.adherenceByRecovery(
            data.weeks.dropLast().map { .init(adherence: $0.score.adherence, target: $0.score.target, averageRecovery: $0.averageRecovery) },
            threshold: data.greenMin)
    }

    private var comparable: Bool { split.isComparable && split.above != nil && split.below != nil }

    private var finding: String {
        let split = self.split
        guard split.isComparable, let above = split.above, let below = split.below else {
            return "Fills in once you have a few weeks above and below \(data.greenMin)% recovery."
        }
        let a = Int((above * 100).rounded()), b = Int((below * 100).rounded())
        if abs(a - b) < 5 {
            return "You do about the same share of the plan whatever your recovery: \(a)% in weeks averaging \(data.greenMin) or more, \(b)% below."
        }
        return "In weeks your recovery averaged \(data.greenMin) or more you did \(a)% of the plan. Below that, \(b)%."
    }
}

struct MinutesChart: View {
    let data: TrendsData
    @State private var hovered: Date?

    var body: some View {
        TrendSection(eyebrow: "Minutes each week", finding: finding) {
            Chart {
                ForEach(data.weeks) { w in
                    BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Minutes", w.liftMinutes), width: TrendStyle.barWidth)
                        .foregroundStyle(by: .value("Kind", "Lifting"))
                        .cornerRadius(TrendStyle.barRadius)
                    BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Minutes", w.climbMinutes), width: TrendStyle.barWidth)
                        .foregroundStyle(by: .value("Kind", "Climbing"))
                        .cornerRadius(TrendStyle.barRadius)
                    BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Minutes", w.otherMinutes), width: TrendStyle.barWidth)
                        .foregroundStyle(by: .value("Kind", "Other sports"))
                        .cornerRadius(TrendStyle.barRadius)
                }
                if let w = data.week(hovered) {
                    HoverRule(week: w.start, lines: [
                        w.liftMinutes > 0 ? "Lifting \(Format.minutes(w.liftMinutes))" : nil,
                        w.climbMinutes > 0 ? "Climbing \(Format.minutes(w.climbMinutes))" : nil,
                        w.otherMinutes > 0 ? "Other \(Format.minutes(w.otherMinutes))" : nil,
                    ])
                }
            }
            .chartForegroundStyleScale(["Lifting": Color.lift, "Climbing": Color.climb, "Other sports": Color.mute.opacity(0.4)])
            .weekHover(data.weeks.map(\.start), selected: $hovered)
            .chartXScale(domain: data.xDomain)
            .chartXAxis { trendDateAxis }
            .chartYAxis { trendCountAxis }
            .chartLegend(position: .bottom, alignment: .leading, spacing: 12)
            .frame(height: TrendStyle.height)
            .accessibilityLabel("Minutes trained each week, by kind")
        }
    }

    private var finding: String {
        let total = { (w: TrendsData.Week) in w.liftMinutes + w.climbMinutes + w.otherMinutes }
        let past = data.weeks.dropLast().map(total).filter { $0 > 0 }
        guard let last = data.weeks.dropLast().last.map(total), !past.isEmpty else {
            return "Logged workouts and other sports, stacked. Other sports come from Whoop, Strava and Apple Health."
        }
        let avg = Int(TrendMath.mean(past.map(Double.init)) ?? 0)
        return "Last week: \(Format.minutes(last)). Your average across weeks you trained: \(Format.minutes(avg))."
    }
}

struct ClimbingChart: View {
    let data: TrendsData

    var body: some View {
        if data.grades.isEmpty {
            TrendSection(eyebrow: "Climbing", finding: "Sends you log show here, hardest each week.", waiting: true) { EmptyView() }
        } else {
            TrendSection(eyebrow: "Climbing", finding: finding) {
                Chart(data.grades) { p in
                    if p.series == "Hardest send" {
                        LineMark(x: .value("Week", p.week, unit: .weekOfYear), y: .value("Grade", p.index))
                            .foregroundStyle(by: .value("Series", p.series))
                            .lineStyle(TrendStyle.line)
                        PointMark(x: .value("Week", p.week, unit: .weekOfYear), y: .value("Grade", p.index))
                            .foregroundStyle(by: .value("Series", p.series))
                            .symbolSize(36)
                    } else {
                        // Flashes as rings, so they read on top of a send at the same grade.
                        PointMark(x: .value("Week", p.week, unit: .weekOfYear), y: .value("Grade", p.index))
                            .foregroundStyle(by: .value("Series", p.series))
                            .symbol(.circle.strokeBorder(lineWidth: 2))
                            .symbolSize(110)
                    }
                }
                .chartForegroundStyleScale(["Hardest send": Color.climb, "Hardest flash": Color.ink])
                .chartYScale(domain: yDomain)
                .chartYAxis { AxisMarks(values: .stride(by: 1)) { v in
                    AxisGridLine(stroke: TrendStyle.grid).foregroundStyle(TrendStyle.gridColor)
                    AxisValueLabel { TrendAxisNumber(text: Grades.label(at: v.as(Int.self) ?? 0, in: data.gradeSystem)) }
                } }
                .chartXScale(domain: data.xDomain)
                .chartXAxis { trendDateAxis }
                .chartLegend(position: .bottom, alignment: .leading, spacing: 12)
                .frame(height: TrendStyle.height)
                .accessibilityLabel("Hardest send and hardest flash each week")
            }
        }
    }

    private var yDomain: ClosedRange<Int> {
        let values = data.grades.map(\.index)
        return max(0, (values.min() ?? 0) - 1)...((values.max() ?? 1) + 1)
    }

    private var finding: String {
        let sends = data.grades.filter { $0.series == "Hardest send" }
        guard let best = sends.map(\.index).max() else { return "" }
        let label = Grades.label(at: best, in: data.gradeSystem)
        let recent = sends.suffix(4).map(\.index).max()
        if let recent, recent == best {
            return "Your hardest send in this range is \(label), and it's recent."
        }
        return "Your hardest send in this range is \(label). The last four climbing weeks topped out at \(Grades.label(at: recent ?? best, in: data.gradeSystem))."
    }
}

/// Each movement's weekly best estimated max as a change from its first week, so a
/// pull-up and a deadlift share one scale.
struct MovementChart: View {
    let data: TrendsData

    struct Point: Identifiable {
        let week: Date
        let movement: String
        let change: Double
        var id: String { "\(movement)\(week.timeIntervalSince1970)" }
    }

    private var points: [Point] {
        data.movements.prefix(5).flatMap { m -> [Point] in
            guard let base = m.weekly.compactMap({ $0 }).first, base > 0 else { return [] }
            return m.weekly.enumerated().compactMap { i, value in
                guard let value, data.starts.indices.contains(i) else { return nil }
                return Point(week: data.starts[i], movement: m.pattern.label, change: (value / base - 1) * 100)
            }
        }
    }

    var body: some View {
        if data.movements.isEmpty {
            TrendSection(eyebrow: "Strength by movement",
                         finding: "Once a movement has weighted sets in two different weeks, its estimated max shows here.",
                         waiting: true) { EmptyView() }
        } else {
            TrendSection(eyebrow: "Strength by movement", finding: finding) {
                Chart(points) { p in
                    LineMark(x: .value("Week", p.week, unit: .weekOfYear), y: .value("Change", p.change))
                        .foregroundStyle(by: .value("Movement", p.movement))
                        .lineStyle(TrendStyle.line)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Week", p.week, unit: .weekOfYear), y: .value("Change", p.change))
                        .foregroundStyle(by: .value("Movement", p.movement))
                        .symbolSize(28)
                }
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in
                    AxisGridLine(stroke: TrendStyle.grid).foregroundStyle(TrendStyle.gridColor)
                    AxisValueLabel { TrendAxisNumber(text: "\(Int(v.as(Double.self) ?? 0))%") }
                } }
                .chartXScale(domain: data.xDomain)
                .chartXAxis { trendDateAxis }
                // The app's own colours, distinct in light and dark (accent and warn match in dark).
                .chartForegroundStyleScale(domain: data.movements.prefix(5).map(\.pattern.label),
                                           range: [Color.accent, Color.good, Color.bad, Color.ink, Color.mute])
                .chartLegend(position: .bottom, alignment: .leading, spacing: 12)
                .frame(height: TrendStyle.height)
                .accessibilityLabel("Change in estimated max by movement since its first week")
            }
        }
    }

    private var finding: String {
        let parts = data.movements.prefix(3).compactMap { m -> String? in
            guard let c = m.change4 else { return nil }
            let percent = Int((abs(c) * 100).rounded())
            if m.stalled { return "\(m.pattern.label.lowercased()) is flat" }
            return "\(m.pattern.label.lowercased()) is \(c >= 0 ? "up" : "down") \(percent)%"
        }
        guard let first = parts.first else { return "Changes show after four weeks of a movement." }
        let line = ([first.prefix(1).uppercased() + first.dropFirst()] + parts.dropFirst()).joined(separator: "; ")
        return line + " over four weeks."
    }
}

struct StrengthChart: View {
    let data: TrendsData
    @Binding var selection: UUID?

    private var current: (exercise: Exercise, points: [TrendsData.StrengthPoint])? {
        data.lifts.first { $0.exercise.id == selection } ?? data.lifts.first
    }

    var body: some View {
        if let current {
            TrendSection(eyebrow: "Strength", finding: finding(current.points)) {
                VStack(alignment: .leading, spacing: 14) {
                    Menu {
                        Picker("Exercise", selection: Binding(get: { current.exercise.id }, set: { selection = $0 })) {
                            ForEach(data.lifts, id: \.exercise.id) { Text($0.exercise.name).tag($0.exercise.id) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(current.exercise.name).font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(Color.ink)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .background(Color.tint, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .accessibilityLabel("Exercise, \(current.exercise.name)")
                    .sensoryFeedback(.selection, trigger: selection)

                    Chart(current.points) { p in
                        LineMark(x: .value("Week", p.week, unit: .weekOfYear), y: .value("Estimated max", p.oneRepMax))
                            .foregroundStyle(Color.accent)
                            .lineStyle(TrendStyle.line)
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Week", p.week, unit: .weekOfYear), y: .value("Estimated max", p.oneRepMax))
                            .foregroundStyle(Color.accent)
                            .symbolSize(34)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in
                        AxisGridLine(stroke: TrendStyle.grid).foregroundStyle(TrendStyle.gridColor)
                        AxisValueLabel { TrendAxisNumber(text: "\(Int(v.as(Double.self) ?? 0)) lb") }
                    } }
                    .chartXScale(domain: data.xDomain)
                    .chartXAxis { trendDateAxis }
                    .frame(height: TrendStyle.height - 10)
                    .accessibilityLabel("Estimated one-rep max each week for \(current.exercise.name)")
                }
            }
        } else {
            TrendSection(eyebrow: "Strength",
                         finding: "Lifts you log in two or more weeks show here, as an estimated one-rep max.",
                         waiting: true) { EmptyView() }
        }
    }

    private func finding(_ points: [TrendsData.StrengthPoint]) -> String {
        guard let change = TrendMath.change(points.map(\.oneRepMax)), let first = points.first else { return "" }
        let weeks = max(1, Int((points.last!.week.timeIntervalSince(first.week) / (7 * 86_400)).rounded()))
        let amount = Int(abs(change).rounded())
        if amount < 3 { return "Estimated max is steady across \(weeks) weeks." }
        return "Estimated max is \(change > 0 ? "up" : "down") \(amount) lb across \(weeks) weeks, from the best set each week."
    }
}

// MARK: - Hover

extension TrendsData {
    func week(_ start: Date?) -> Week? {
        guard let start else { return nil }
        return weeks.first { $0.start == start }
    }
}

/// The week under the pointer: a rule through it with its numbers above.
struct HoverRule: ChartContent {
    let week: Date
    let lines: [String?]

    var body: some ChartContent {
        RuleMark(x: .value("Week", week, unit: .weekOfYear))
            .foregroundStyle(Color.mute.opacity(0.5))
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
            .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Week of \(week.formatted(.dateTime.day().month(.abbreviated)))")
                        .font(.caption.weight(.semibold)).foregroundStyle(Color.ink)
                    let shown = lines.compactMap { $0 }
                    ForEach(shown.isEmpty ? ["Nothing logged"] : shown, id: \.self) { line in
                        Text(line).font(.caption.monospacedDigit()).foregroundStyle(Color.mute)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.ink.opacity(0.08)))
                .shadow(color: Color.black.opacity(0.12), radius: 10, y: 4)
            }
    }
}

extension View {
    /// Tracks the week under the pointer, on the Mac and with a pointer on iPad.
    func weekHover(_ weeks: [Date], selected: Binding<Date?>) -> some View {
        chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            guard let plot = proxy.plotFrame else { return }
                            let x = location.x - geo[plot].origin.x
                            guard x >= 0, x <= geo[plot].width, let date: Date = proxy.value(atX: x) else {
                                selected.wrappedValue = nil
                                return
                            }
                            // Bars sit mid-week, so measure from the middle of each week.
                            selected.wrappedValue = weeks.min {
                                abs($0.addingTimeInterval(3.5 * 86_400).timeIntervalSince(date))
                                    < abs($1.addingTimeInterval(3.5 * 86_400).timeIntervalSince(date))
                            }
                        case .ended:
                            selected.wrappedValue = nil
                        }
                    }
            }
        }
    }
}
