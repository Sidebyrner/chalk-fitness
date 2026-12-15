import SwiftUI
import Charts
import ChalkKit

// Swimming in Trends (Phase 10, S4): metres each week, the longest swim without stopping,
// and CSS and 100 m times. The same numbers as the server's get_swim_summary, plus swims
// the watch recorded that were never logged in Chalk, which count toward the metres.

@MainActor
struct SwimTrends {
    struct Week: Identifiable {
        let start: Date
        /// Logged in Chalk.
        let loggedM: Int
        /// Imported swims not tied to a Chalk workout.
        let importedM: Int
        let longestM: Int
        var id: Date { start }
        var metres: Int { loggedM + importedM }
    }

    struct Time: Identifiable {
        let day: Date
        let series: String
        /// Seconds per 100 m.
        let seconds: Double
        var id: String { "\(series)\(day.timeIntervalSince1970)" }
    }

    static let css = "CSS"
    static let hundred = "100 m test"

    let weeks: [Week]
    let times: [Time]
    let xDomain: ClosedRange<Date>

    init(store: Store, starts: [Date], xDomain: ClosedRange<Date>) {
        let calendar = store.calendar
        self.xDomain = xDomain
        let first = starts.first ?? .now
        let liveLogs = Set(store.workoutLogs().filter { $0.endedAt != nil && $0.deletedAt == nil }.map(\.id))
        let swims = store.all(SwimLog.self).filter { $0.deletedAt == nil && $0.loggedAt >= first && liveLogs.contains($0.workoutLogId) }
        let imported = store.all(Activity.self).filter {
            $0.deletedAt == nil && $0.sportFamily == "swim" && $0.workoutLogId == nil && $0.startAt >= first
        }
        let weekOf: (Date) -> Date = { WeekMath.weekStart(for: $0, calendar: calendar) }
        let entry: (SwimLog) -> SwimEntry = { SwimEntry(day: "", reps: $0.reps, distanceM: $0.distanceM, continuous: $0.continuous) }

        weeks = starts.map { start in
            let entries = swims.filter { weekOf($0.loggedAt) == start }.map(entry)
            let watch = imported.filter { weekOf($0.startAt) == start }.reduce(0) { $0 + Int($1.distanceM ?? 0) }
            return Week(start: start, loggedM: SwimProgress.metres(entries), importedM: watch,
                        longestM: SwimProgress.longestContinuous(entries))
        }

        // Tests: a 400 and a 200 in one workout give CSS; a timed 100 test is the 100 m time.
        let isTest: (SwimLog) -> Bool = { $0.plannedBlockId.flatMap(store.block)?.swimSet?.role == .test }
        let tests = swims.filter { $0.seconds != nil && $0.reps <= 1 && isTest($0) }
        var times: [Time] = []
        for (_, group) in Dictionary(grouping: tests, by: \.workoutLogId) {
            let day = calendar.startOfDay(for: group[0].loggedAt)
            if let t400 = group.last(where: { $0.distanceM == 400 })?.seconds,
               let t200 = group.last(where: { $0.distanceM == 200 })?.seconds,
               let pace = SwimPace.css(seconds400: Double(t400), seconds200: Double(t200)) {
                times.append(Time(day: day, series: Self.css, seconds: pace))
            }
            if let t100 = group.last(where: { $0.distanceM == 100 })?.seconds {
                times.append(Time(day: day, series: Self.hundred, seconds: Double(t100)))
            }
        }
        self.times = times.sorted { $0.day < $1.day }
    }

    var isEmpty: Bool { weeks.allSatisfy { $0.metres == 0 } && times.isEmpty }

    func week(_ start: Date?) -> Week? {
        guard let start else { return nil }
        return weeks.first { $0.start == start }
    }
}

/// Swimming in three sections, each with its own finding: metres, the longest swim
/// without stopping, and CSS and 100 m times.
struct SwimSection: View {
    let swim: SwimTrends

    var body: some View {
        if swim.isEmpty {
            TrendSection(eyebrow: "Swimming",
                         finding: "Swims you log, and swims your watch records, show here: metres each week, your longest swim without stopping, and your CSS and 100 m times.",
                         waiting: true) { EmptyView() }
                .trendScrollFade()
        } else {
            VStack(alignment: .leading, spacing: 0) {
                SwimMetresChart(swim: swim).trendScrollFade()
                TrendRule()
                SwimLongestChart(swim: swim).trendScrollFade()
                TrendRule()
                SwimTimesChart(swim: swim).trendScrollFade()
                DrillsLink().padding(.top, 18)
            }
        }
    }
}

/// From the swim trends to the drills library, where each drill shows how it has felt.
struct DrillsLink: View {
    var body: some View {
        NavigationLink {
            SwimDrillsView()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "figure.pool.swim")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.swim)
                    .frame(width: 36, height: 36)
                    .background(Color.swim.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Swim drills").font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    Text("How each one is done, and how it has felt").font(.footnote).foregroundStyle(Color.mute)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.mute)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .ruled()
    }
}

struct SwimMetresChart: View {
    let swim: SwimTrends
    @State private var hovered: Date?

    var body: some View {
        TrendSection(eyebrow: "Swimming, metres each week", finding: finding) {
            Chart {
                ForEach(swim.weeks) { w in
                    BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Metres", w.loggedM), width: TrendStyle.barWidth)
                        .foregroundStyle(by: .value("Source", "Logged in Chalk"))
                        .cornerRadius(TrendStyle.barRadius)
                    BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Metres", w.importedM), width: TrendStyle.barWidth)
                        .foregroundStyle(by: .value("Source", "From the watch"))
                        .cornerRadius(TrendStyle.barRadius)
                }
                if let w = swim.week(hovered) {
                    HoverRule(week: w.start, lines: [
                        SwimText.metres(w.metres),
                        w.importedM > 0 ? "\(SwimText.metres(w.importedM)) from the watch" : nil,
                    ])
                }
            }
            .chartForegroundStyleScale(["Logged in Chalk": Color.swim, "From the watch": Color.swim.opacity(0.4)])
            .weekHover(swim.weeks.map(\.start), selected: $hovered)
            .chartXScale(domain: swim.xDomain)
            .chartXAxis { trendDateAxis }
            .chartYAxis { trendCountAxis }
            .chartLegend(position: .bottom, alignment: .leading, spacing: 12)
            .chartLegend(swim.weeks.contains { $0.importedM > 0 } ? .visible : .hidden)
            .frame(height: TrendStyle.height - 10)
            .accessibilityLabel("Metres swum each week")
        }
    }

    private var finding: String {
        let swum = swim.weeks.filter { $0.metres > 0 }
        guard let last = swim.weeks.dropLast().last else { return "" }
        let avg = swum.isEmpty ? 0 : swum.reduce(0) { $0 + $1.metres } / swum.count
        return "Last week: \(SwimText.metres(last.metres)). Your average across weeks you swam: \(SwimText.metres(avg))."
    }
}

struct SwimLongestChart: View {
    let swim: SwimTrends

    private var points: [SwimTrends.Week] { swim.weeks.filter { $0.longestM > 0 } }

    var body: some View {
        if points.isEmpty {
            TrendSection(eyebrow: "Longest without stopping",
                         finding: "A swim you log as one length of 100 m or more, without stopping, shows here.",
                         waiting: true) { EmptyView() }
        } else {
            TrendSection(eyebrow: "Longest without stopping", finding: finding) {
                Chart(points) { w in
                    LineMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Metres", w.longestM))
                        .foregroundStyle(Color.swim)
                        .lineStyle(TrendStyle.line)
                    PointMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Metres", w.longestM))
                        .foregroundStyle(Color.swim)
                        .symbolSize(36)
                }
                .chartXScale(domain: swim.xDomain)
                .chartXAxis { trendDateAxis }
                .chartYAxis { trendCountAxis }
                .frame(height: TrendStyle.height - 30)
                .accessibilityLabel("Longest swim without stopping each week")
            }
        }
    }

    private var finding: String {
        guard let best = points.map(\.longestM).max() else { return "" }
        let goal = 1500
        if best >= goal { return "Your longest swim without stopping is \(SwimText.metres(best)). That's the 1500 m goal." }
        return "Your longest swim without stopping is \(SwimText.metres(best)). The goal is 1500 m by June."
    }
}

struct SwimTimesChart: View {
    let swim: SwimTrends

    var body: some View {
        if swim.times.isEmpty {
            TrendSection(eyebrow: "CSS and 100 m",
                         finding: "Your first CSS test is in week 10: a 400 and a 200, timed. Your CSS and your 100 m times show here, per 100 m.",
                         waiting: true) { EmptyView() }
        } else {
            TrendSection(eyebrow: "CSS and 100 m", finding: finding) {
                Chart(swim.times) { t in
                    LineMark(x: .value("Day", t.day), y: .value("Per 100 m", t.seconds))
                        .foregroundStyle(by: .value("Series", t.series))
                        .lineStyle(TrendStyle.line)
                    PointMark(x: .value("Day", t.day), y: .value("Per 100 m", t.seconds))
                        .foregroundStyle(by: .value("Series", t.series))
                        .symbolSize(40)
                }
                .chartForegroundStyleScale([SwimTrends.css: Color.swim, SwimTrends.hundred: Color.ink])
                .chartYScale(domain: yDomain)
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in
                    AxisGridLine(stroke: TrendStyle.grid).foregroundStyle(TrendStyle.gridColor)
                    AxisValueLabel { TrendAxisNumber(text: SwimPace.format(v.as(Double.self) ?? 0)) }
                } }
                .chartXScale(domain: swim.xDomain)
                .chartXAxis { trendDateAxis }
                .chartLegend(position: .bottom, alignment: .leading, spacing: 12)
                .frame(height: TrendStyle.height - 10)
                .accessibilityLabel("CSS and 100 metre times, per 100 metres")
            }
        }
    }

    private var yDomain: ClosedRange<Double> {
        let values = swim.times.map(\.seconds)
        return max(0, (values.min() ?? 60) - 10)...((values.max() ?? 180) + 10)
    }

    private var finding: String {
        var parts: [String] = []
        let css = swim.times.filter { $0.series == SwimTrends.css }
        if let last = css.last {
            var text = "Your CSS is \(SwimPace.format(last.seconds)) per 100 m"
            if css.count > 1, let first = css.first, first.seconds - last.seconds >= 1 {
                text += ", \(Int((first.seconds - last.seconds).rounded())) s faster than your first test"
            }
            parts.append(text + ".")
        }
        if let best = swim.times.filter({ $0.series == SwimTrends.hundred }).map(\.seconds).min() {
            parts.append("Your best 100 m test is \(SwimPace.format(best)).")
        }
        return (parts + ["Lower is faster."]).joined(separator: " ")
    }
}
