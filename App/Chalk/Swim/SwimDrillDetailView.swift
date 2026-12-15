import SwiftUI
import SwiftData
import Charts
import ChalkKit

/// One drill: what it's for, how it's done, what goes wrong and the fix, the shoulder,
/// your history with it and how it has felt, its easier and harder neighbours, and a way
/// to add it to a session. Laid out like a move's detail.
struct SwimDrillDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let drill: SwimDrill
    var showsDone = false
    /// Off inside a live workout, where how it's done and your history are what matter.
    var showsActions = true

    @State private var history: DrillHistory?
    @State private var choosingSession = false
    @State private var planSessions: [PlannedSession] = []
    @State private var notice: String?
    @State private var addedCount = 0
    @State private var titleScrolledAway = false

    private var store: Store { Store(context: context) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero.entrance(0)

                VStack(alignment: .leading, spacing: 6) {
                    Eyebrow(text: [drill.phaseText, drill.gearText].compactMap { $0 }.joined(separator: ". "))
                        .fixedSize(horizontal: false, vertical: true)
                    ScreenTitle(text: drill.name)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 26)
                .entrance(1)

                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(text: "How it's done")
                    cues
                    feel.padding(.top, 18)

                    if !drill.faults.isEmpty {
                        SectionTitle(text: "If it goes wrong")
                        faults
                    }

                    shoulder.padding(.top, Metrics.sectionGap)

                    SectionTitle(text: "Your history", trailing: historyTrailing)
                    historySection

                    if drill.easier != nil || drill.harder != nil {
                        SectionTitle(text: "Easier and harder")
                        neighbours
                    }

                    if showsActions { actions.padding(.top, Metrics.sectionGap) }

                    Text("Evidence. \(drill.evidenceText)")
                        .font(.footnote)
                        .foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 24)
                }
                .entrance(2)
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
            #if os(macOS)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            #endif
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 260
        } action: { _, away in
            withAnimation(Motion.snappy) { titleScrolledAway = away }
        }
        .screenBackground()
        #if os(macOS)
        .navigationTitle(drill.name)
        #else
        .navigationTitle(titleScrolledAway ? drill.name : "")
        #endif
        .inlineTitle()
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .onAppear { history = store.drillHistory(drill) }
        .confirmationDialog("Add \(drill.name) to which session?", isPresented: $choosingSession, titleVisibility: .visible) {
            ForEach(planSessions) { session in
                Button(session.name) { add(to: session) }
            }
        } message: {
            Text("It goes in the session's pool sets as four 25s with 15 seconds' rest. You can change it in the session.")
        }
    }

    // MARK: Hero

    /// The swimmer doing the drill, and what it is for, on stone lit in the pool's blue.
    static let figureHeight: CGFloat = 170

    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Circle().fill(Glow.swim).frame(width: 7, height: 7)
                    Text("Swim drill").font(.caption.weight(.semibold)).foregroundStyle(Color.ink)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.ink.opacity(0.1), in: Capsule())
                Text(drill.shoulderLoad.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ink.opacity(0.8))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.ink.opacity(0.06), in: Capsule())
            }
            .accessibilityElement(children: .combine)

            SwimmerFigure(drill: drill)
                .frame(maxWidth: .infinity, maxHeight: Self.figureHeight)
                .padding(.top, 4)

            Text(drill.purpose)
                .font(.display(26, relativeTo: .title2))
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .stone(glow: Glow.swim, padding: 20)
    }

    // MARK: How it's done

    private var cues: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(drill.cues.enumerated()), id: \.offset) { i, cue in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(i + 1)")
                        .font(.numerals(15, relativeTo: .body).monospacedDigit())
                        .foregroundStyle(Color.swim)
                        .frame(width: 28, height: 28)
                        .background(Color.swim.opacity(0.14), in: Circle())
                        .accessibilityHidden(true)
                    Text(cue)
                        .font(.body)
                        .foregroundStyle(Color.ink)
                        .padding(.top, 3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Step \(i + 1). \(cue)")
            }
        }
    }

    private var feel: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("It should feel").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
            Text(drill.feel).font(.subheadline).foregroundStyle(Color.ink.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 14)
        .overlay(alignment: .leading) { Capsule().fill(Color.swim).frame(width: 3) }
        .accessibilityElement(children: .combine)
    }

    private var faults: some View {
        VStack(spacing: 0) {
            ForEach(Array(drill.faults.enumerated()), id: \.offset) { i, fault in
                if i > 0 { Rectangle().fill(Color.line).frame(height: 1) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(fault.fault)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(fault.fix)
                        .font(.subheadline)
                        .foregroundStyle(Color.ink.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
            }
        }
        .ruled()
    }

    /// The shoulder load and why, then when to stop. Amber for the high-load drill.
    private var shoulder: some View {
        let high = drill.shoulderLoad == .high
        return HStack(alignment: .top, spacing: 12) {
            Capsule().fill(high ? Color.warn : Color.swim).frame(width: 3)
            VStack(alignment: .leading, spacing: 8) {
                if high { ShoulderChip() }
                Text("\(drill.shoulderLoad.label). \(drill.shoulderNote)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Stop the drill if \(drill.stopIf.prefix(1).lowercased() + drill.stopIf.dropFirst())")
                    .font(.subheadline)
                    .foregroundStyle(Color.ink.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .background((high ? Color.warnTint.opacity(0.55) : Color.tint),
                    in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: History

    private var historyTrailing: String? {
        guard let history, history.timesSwum > 0 else { return nil }
        return history.timesSwum == 1 ? "1 time" : "\(history.timesSwum) times"
    }

    @ViewBuilder private var historySection: some View {
        if let history, let line = history.line {
            VStack(alignment: .leading, spacing: 14) {
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if history.ratedTrend.count >= 2 { FeelChart(sessions: history.ratedTrend) }
                if let suggestion = history.suggestion { suggestionView(suggestion) }
                recent(history)
            }
        } else {
            Text("You haven't swum this one yet. Log a drill set at the pool and say how it felt; this fills in from there.")
                .font(.subheadline).foregroundStyle(Color.mute)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 14)
                .ruled()
        }
    }

    private func recent(_ history: DrillHistory) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(history.sessions.prefix(3).enumerated()), id: \.element.id) { i, session in
                if i > 0 { Rectangle().fill(Color.line).frame(height: 1) }
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(i == 0 ? "Last time" : "Before that")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(i == 0 ? Color.ink : Color.ink.opacity(0.8))
                        Text("\(session.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())). \(session.shape).")
                            .font(.footnote).foregroundStyle(Color.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if let feel = session.feel, let label = SwimDrill.feelLabel(Int(feel.rounded())) {
                        Text(label)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(i == 0 ? Color.ink : Color.ink.opacity(0.8))
                            .multilineTextAlignment(.trailing)
                    }
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
            }
        }
        .ruled()
    }

    @ViewBuilder private func suggestionView(_ suggestion: DrillHistory.Suggestion) -> some View {
        let (id, text): (String, String) = switch suggestion {
        case .harder(let id): (id, "The last two felt smooth or better. Try the harder version next.")
        case .easier(let id): (id, "The last two were rough. The easier version builds the same feel.")
        }
        if let next = SwimDrill.named(id) {
            VStack(alignment: .leading, spacing: 6) {
                Text(text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                NavigationLink {
                    SwimDrillDetailView(drill: next, showsActions: showsActions)
                } label: {
                    Text("Open \(next.name)")
                }
                .buttonStyle(.textLink)
            }
            .padding(.leading, 14)
            .overlay(alignment: .leading) { Capsule().fill(Color.good).frame(width: 3) }
        }
    }

    // MARK: Neighbours and actions

    private var neighbours: some View {
        VStack(spacing: 0) {
            let pairs: [(String, String?)] = [("Easier", drill.easier), ("Harder", drill.harder)]
            ForEach(Array(pairs.compactMap { label, id in id.flatMap(SwimDrill.named).map { (label, $0) } }.enumerated()),
                    id: \.offset) { i, pair in
                if i > 0 { Rectangle().fill(Color.line).frame(height: 1).padding(.leading, SwimDrillRow.textInset) }
                NavigationLink {
                    SwimDrillDetailView(drill: pair.1, showsActions: showsActions)
                } label: {
                    HStack(spacing: SwimDrillRow.gap) {
                        SwimDrillThumbnail(drill: pair.1, size: SwimDrillRow.thumbnail)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pair.0).font(.caption.weight(.semibold)).foregroundStyle(Color.mute)
                            Text(pair.1.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                            Text(pair.1.purpose).font(.footnote).foregroundStyle(Color.ink.opacity(0.75))
                                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.mute)
                    }
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            }
        }
        .ruled()
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button("Add to a session") {
                planSessions = loadPlanSessions()
                choosingSession = true
            }
            .buttonStyle(.primary)
            if let notice {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.good)
                    Text(notice)
                }
                .font(.footnote)
                .foregroundStyle(Color.ink.opacity(0.8))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Motion.gentle, value: notice)
        .sensoryFeedback(.success, trigger: addedCount)
    }

    private func loadPlanSessions() -> [PlannedSession] {
        guard let week = store.editableWeek() else { return [] }
        return store.trainingSessions(inWeek: week.id)
    }

    private func add(to session: PlannedSession) {
        let block = store.addDrill(drill, to: session)
        if let set = block.swimSet {
            notice = "Added to \(session.name): \(set.summary)."
            addedCount += 1
        }
    }
}

/// How the drill has felt over the recent rated sessions: one point each, on the five
/// step scale, oldest on the left.
struct FeelChart: View {
    let sessions: [DrillHistory.Session]

    var body: some View {
        Chart {
            ForEach(Array(sessions.enumerated()), id: \.element.id) { i, session in
                if let feel = session.feel {
                    LineMark(x: .value("Time", i), y: .value("Feel", feel))
                        .foregroundStyle(Color.swim)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Time", i), y: .value("Feel", feel))
                        .foregroundStyle(Color.swim)
                        .symbolSize(60)
                }
            }
        }
        .chartYScale(domain: 0.6...5.4)
        .chartXScale(domain: -0.3...(Double(max(1, sessions.count - 1)) + 0.3))
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [1, 3, 5]) { value in
                AxisGridLine().foregroundStyle(Color.line)
                AxisValueLabel {
                    if let n = value.as(Int.self), let label = SwimDrill.feelLabel(n) {
                        Text(label).font(.caption2).foregroundStyle(Color.mute)
                    }
                }
            }
        }
        .frame(height: 130)
        .accessibilityElement()
        .accessibilityLabel("How it felt, last \(sessions.count) times")
        .accessibilityValue(sessions.compactMap { $0.feel.flatMap { SwimDrill.feelLabel(Int($0.rounded())) } }.joined(separator: ", "))
    }
}
