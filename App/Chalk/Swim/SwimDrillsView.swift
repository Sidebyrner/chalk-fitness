import SwiftUI
import SwiftData
import ChalkKit

/// The drills library: every drill card, searchable, with filters for this phase of the
/// swim plan, the shoulder and gear. Opens a drill's detail; on the Mac a click selects it
/// beside the list instead.
struct SwimDrillsView: View {
    enum Filter: CaseIterable {
        case all, thisPhase, gentle, noGear

        var label: String {
            switch self {
            case .all: "All"
            case .thisPhase: "This phase"
            case .gentle: "Easy on the shoulder"
            case .noGear: "No gear"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// On when presented as a sheet of its own.
    var showsDone = false
    var onSelect: ((String) -> Void)?
    var selectedId: String?

    @State private var search = ""
    @State private var filter: Filter = .all
    @State private var counts: [String: Int] = [:]
    @State private var phase: SwimPhase = .settle

    private var store: Store { Store(context: context) }

    var body: some View {
        List {
            Section {
                chips
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 10, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                if filter == .thisPhase {
                    Text("Week \(SwimPlan.week(on: .now, calendar: store.calendar)) of the swim plan: \(phase.label.lowercased()).")
                        .font(.footnote)
                        .foregroundStyle(Color.mute)
                        .listRowInsets(EdgeInsets(top: 0, leading: Metrics.margin, bottom: 6, trailing: Metrics.margin))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            Section {
                ForEach(filtered) { drill in
                    row(drill)
                        .listRowInsets(EdgeInsets(top: 0, leading: Metrics.margin, bottom: 0, trailing: Metrics.margin))
                        .listRowBackground(onSelect != nil && drill.id == selectedId ? Color.tint : Color.clear)
                        .listRowSeparatorTint(Color.line)
                        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] + SwimDrillRow.textInset }
                }
                if filtered.isEmpty {
                    Text(search.isEmpty ? "No drills here." : "No drill matches \u{201C}\(search)\u{201D}.")
                        .font(.subheadline)
                        .foregroundStyle(Color.mute)
                        .padding(.vertical, 14)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                Text("Drills fix one part of the stroke at a time. A few lengths of one, swum well, beat many swum badly. Stop any drill that hurts.")
                    .font(.footnote)
                    .foregroundStyle(Color.mute)
                    .padding(.top, 10)
                    .padding(.bottom, 16)
                    .listRowInsets(EdgeInsets(top: 0, leading: Metrics.margin, bottom: 0, trailing: Metrics.margin))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .screenBackground()
        .searchable(text: $search, prompt: "Find a drill")
        .navigationTitle("Swim drills")
        .inlineTitle()
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .navigationDestination(for: DrillRoute.self) { route in
            if let drill = SwimDrill.named(route.id) { SwimDrillDetailView(drill: drill) }
        }
        .onAppear {
            counts = store.drillCounts()
            phase = SwimPlan.phase(on: .now, calendar: store.calendar)
        }
    }

    private var filtered: [SwimDrill] {
        SwimDrill.all.filter { d in
            let fits: Bool = switch filter {
            case .all: true
            case .thisPhase: d.phases.contains(phase.rawValue)
            case .gentle: d.shoulderLoad == .low
            case .noGear: d.gear.isEmpty
            }
            return fits && (search.isEmpty
                || d.name.localizedCaseInsensitiveContains(search)
                || d.purpose.localizedCaseInsensitiveContains(search))
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Filter.allCases, id: \.self) { f in
                    Button {
                        withAnimation(Motion.snappy) { filter = filter == f && f != .all ? .all : f }
                    } label: {
                        Text(f.label)
                            .font(.subheadline.weight(filter == f ? .semibold : .medium))
                            .foregroundStyle(filter == f ? Color.paper : Color.ink)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(filter == f ? Color.ink : Color.tint, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityAddTraits(filter == f ? .isSelected : [])
                }
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.vertical, 3)
        }
        .scrollClipDisabled()
        .sensoryFeedback(.selection, trigger: filter)
    }

    @ViewBuilder private func row(_ drill: SwimDrill) -> some View {
        if let onSelect {
            Button { onSelect(drill.id) } label: {
                SwimDrillRow(drill: drill, timesSwum: counts[drill.id] ?? 0).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(drill.id == selectedId ? .isSelected : [])
        } else {
            NavigationLink(value: DrillRoute(id: drill.id)) {
                SwimDrillRow(drill: drill, timesSwum: counts[drill.id] ?? 0)
            }
        }
    }
}

struct DrillRoute: Hashable { let id: String }

/// A drill in a list: its mark, name, what it's for, and when it fits.
struct SwimDrillRow: View {
    let drill: SwimDrill
    var timesSwum = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    static let thumbnail: CGFloat = 52
    static let gap: CGFloat = 14
    static let textInset: CGFloat = thumbnail + gap

    var body: some View {
        HStack(alignment: .center, spacing: Self.gap) {
            SwimDrillThumbnail(drill: drill, size: Self.thumbnail)
            VStack(alignment: .leading, spacing: 3) {
                let nameLayout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
                nameLayout {
                    Text(drill.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if drill.shoulderLoad == .high { ShoulderChip() }
                }
                Text(drill.purpose)
                    .font(.footnote)
                    .foregroundStyle(Color.ink.opacity(0.8))
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                Text(drill.meta(timesSwum: timesSwum))
                    .font(.caption)
                    .foregroundStyle(Color.mute)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

/// The drill's swimmer, still, in a small rounded tile, for lists.
struct SwimDrillThumbnail: View {
    let drill: SwimDrill
    var size: CGFloat = 52

    var body: some View {
        SwimmerFigure(drill: drill, animated: false, stroke: 1.6, closeUp: true)
            .frame(width: size, height: size)
            .background(Color.tint, in: RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension SwimDrill {
    /// "Phases 1 and 2", "Every phase", "Phase 3".
    var phaseText: String {
        let sorted = phases.sorted()
        if sorted == Array(1...5) { return "Every phase" }
        guard let last = sorted.last else { return "Any phase" }
        if sorted.count == 1 { return "Phase \(last)" }
        let head = sorted.dropLast().map(String.init).joined(separator: ", ")
        return "Phases \(head) and \(last)"
    }

    /// "Snorkel and kickboard", or nil with no gear.
    var gearText: String? {
        guard !gear.isEmpty else { return nil }
        let names = gear.map(\.label)
        let text = names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " and " + names.last!
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// The row's last line: "Phases 1 and 2. Snorkel. Swum 3 times."
    func meta(timesSwum: Int) -> String {
        var parts = [phaseText]
        if let gearText { parts.append(gearText) }
        if timesSwum > 0 { parts.append(timesSwum == 1 ? "Swum once" : "Swum \(timesSwum) times") }
        return parts.joined(separator: ". ") + "."
    }

    /// The evidence label in words (SWIMMING.md's scale).
    var evidenceText: String {
        switch evidence {
        case "S": "Strong evidence: several trials agree."
        case "M": "Moderate evidence: a trial or consistent studies."
        case "C": "Coaching consensus: USMS, Swim Smooth and national swimming bodies agree on it. Drills have little direct trial evidence."
        default: "Opinion: Chalk's own reasoning."
        }
    }
}
