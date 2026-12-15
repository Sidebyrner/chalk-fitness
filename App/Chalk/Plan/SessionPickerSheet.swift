import SwiftUI
import SwiftData
import ChalkKit

/// "Choose for Wednesday": every session in the plan, grouped by what it is, for one day of
/// the weekly split. Each row says how long it is and how hard, and warns, without blocking,
/// when the day would break a spacing rule (ADAPTATION.md section 6).
struct SessionPickerSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let day: Int
    let week: PlanWeek
    /// What's on the day now, if anything.
    let current: PlannedSession?
    let onEdit: (PlannedSession) -> Void
    let onNew: () -> Void

    @State private var search = ""

    private var store: Store { Store(context: context) }
    private var dayName: String { PlanText.weekday(day) }

    var body: some View {
        NavigationStack {
            List {
                if let current {
                    Section {
                        Button { dismiss(); onEdit(current) } label: {
                            SessionPickerRow(session: current, detail: "Edit its blocks and moves.", icon: "square.and.pencil")
                        }
                        .buttonStyle(.plain)
                        Button(role: .destructive) {
                            store.clear(day: day, inWeek: week.id)
                            rebuild()
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                PlanKindTile(symbol: "moon", color: .bad, size: 40)
                                Text("Make \(dayName) a rest day")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Color.bad)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } header: {
                        PlanFormHeader("On \(dayName) now")
                    }
                    .listRowBackground(Color.surface)
                }

                let all = store.trainingSessions(inWeek: week.id).filter { $0.id != current?.id && matches($0) }
                let onDays = all.filter { $0.dayOffset != nil }
                if !onDays.isEmpty {
                    Section {
                        ForEach(onDays) { row($0) }
                    } header: {
                        PlanFormHeader(current == nil ? "Move here from another day" : "Swap with another day")
                    } footer: {
                        Text(current == nil ? "Its old day becomes a rest day." : "\(current?.name ?? "") takes its old day.")
                    }
                    .listRowBackground(Color.surface)
                }

                ForEach(SessionGroup.groups(all.filter { $0.dayOffset == nil }), id: \.group) { entry in
                    Section {
                        ForEach(entry.sessions) { row($0) }
                    } header: {
                        PlanFormHeader(entry.group.title)
                    }
                    .listRowBackground(Color.surface)
                }

                Section {
                    Button { dismiss(); onNew() } label: {
                        PlanAddLabel(text: "New session on \(dayName)")
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                } footer: {
                    Text("Routines stay in your plan when they come off a day, ready to use again.")
                }
                .listRowBackground(Color.surface)
            }
            .formSurface()
            .screenBackground()
            .searchable(text: $search, prompt: "Find a session")
            .navigationTitle("Choose for \(dayName)")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private func matches(_ session: PlannedSession) -> Bool {
        search.isEmpty || session.name.localizedCaseInsensitiveContains(search) || session.detail.localizedCaseInsensitiveContains(search)
    }

    private func row(_ session: PlannedSession) -> some View {
        Button {
            store.assign(session, to: day)
            rebuild()
            dismiss()
        } label: {
            SessionPickerRow(session: session, detail: detail(session), icon: SessionGroup.icon(for: session),
                             warning: warning(for: session))
        }
        .buttonStyle(.plain)
    }

    private func detail(_ session: PlannedSession) -> String {
        let what = session.detail.isEmpty ? "" : session.detail.prefix(1).uppercased() + session.detail.dropFirst() + ". "
        let when = session.dayOffset.map { "On \(PlanText.weekday($0)) now." } ?? ""
        return (what + when).trimmingCharacters(in: .whitespaces)
    }

    /// What putting `session` on this day would break, in a sentence; nil when it fits.
    private func warning(for session: PlannedSession) -> String? {
        let others = store.trainingSessions(inWeek: week.id)
            .filter { $0.id != session.id && $0.id != current?.id && $0.dayOffset != nil }
        let week = others.compactMap { s in s.dayOffset.map { store.weekSession(for: s, day: $0) } }
        guard let conflict = Spacing.conflict(store.weekSession(for: session, day: day), on: day, in: week) else { return nil }
        switch conflict {
        case .fingers(let other):
            let name = others.first { $0.dayOffset == other && $0.stressesFingers }?.name ?? "another finger session"
            return "Within 48 hours of \(PlanText.weekday(other))'s \(name.lowercased()). Hard finger days need two days between them."
        case .shoulder(let other):
            let name = others.first { $0.dayOffset == other && $0.stressesShoulder }?.name ?? "another shoulder-heavy day"
            return "Next to \(PlanText.weekday(other))'s \(name.lowercased()): two shoulder-heavy days in a row."
        case .tooManyInARow(let n):
            return "Makes \(n) training days in a row."
        }
    }

    private func rebuild() {
        #if os(iOS)
        let store = store
        Task { await Reminders.rebuild(store: store) }
        #endif
    }
}

/// How routines and sessions are grouped when choosing one for a day.
enum SessionGroup: Int, CaseIterable {
    case climbing, afterClimbing, lifting, swimming, short, home, mobility

    var title: String {
        switch self {
        case .climbing: "Climbing"
        case .afterClimbing: "After climbing"
        case .lifting: "Lifting"
        case .swimming: "Swimming"
        case .short: "Short, for a tight day"
        case .home: "At home"
        case .mobility: "Mobility and recovery"
        }
    }

    static func of(_ s: PlannedSession) -> SessionGroup {
        if s.kind == .climb { return .climbing }
        if s.kind == .swim || s.place == "Pool" { return .swimming }
        if s.kind == .prehab || s.kind == .minimum { return .mobility }
        if s.place == "Home" { return .home }
        if s.place == "Climbing gym" { return .afterClimbing }
        return s.estimatedMinutes <= 30 ? .short : .lifting
    }

    static func groups(_ sessions: [PlannedSession]) -> [(group: SessionGroup, sessions: [PlannedSession])] {
        let byGroup = Dictionary(grouping: sessions, by: of)
        return allCases.compactMap { g in
            byGroup[g].map { (g, $0.sorted { ($0.order, $0.name) < ($1.order, $1.name) }) }
        }
    }

    static func icon(for s: PlannedSession) -> String {
        switch of(s) {
        case .climbing: "mountain.2"
        case .afterClimbing: "figure.climbing"
        case .lifting, .short: "dumbbell"
        case .swimming: "figure.pool.swim"
        case .home: "house"
        case .mobility: "figure.cooldown"
        }
    }
}

/// One session in the picker: an icon tile in the kind's colour, the name, what it is,
/// the minutes with a "Hard" tag under them, and any spacing warning on its own line.
struct SessionPickerRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let session: PlannedSession
    let detail: String
    let icon: String
    var warning: String? = nil

    private var accessible: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                if !accessible {
                    PlanKindTile(symbol: icon, color: session.kind.color, size: 40)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(session.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    if !detail.isEmpty {
                        Text(detail).font(.footnote).foregroundStyle(Color.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if accessible { effort(alignment: .leading).padding(.top, 3) }
                }
                .padding(.top, 1)
                Spacer(minLength: 8)
                if !accessible { effort(alignment: .trailing) }
            }
            if let warning {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                    Text(warning).fixedSize(horizontal: false, vertical: true)
                }
                .font(.footnote.weight(.medium)).foregroundStyle(Color.warn)
                .padding(.leading, accessible ? 0 : 52)
            }
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func effort(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 5) {
            Text(Format.minutes(session.estimatedMinutes))
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(Color.ink.opacity(0.8))
                .fixedSize()
            if session.intensity == .hard {
                Chip(text: session.stressesFingers ? "Hard on fingers" : "Hard", tone: .warn)
            }
        }
    }
}
