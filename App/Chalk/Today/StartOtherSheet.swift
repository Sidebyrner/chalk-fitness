import SwiftUI
import SwiftData
import ChalkKit

/// "Start something else": a workout that isn't today's. Pick the moves, start empty and
/// add as you go, or do any session from the plan, saved ones included.
struct StartOtherSheet: View {
    enum Choice {
        case moves([Exercise])
        case empty
        case openClimbing
        case swim
        case session(PlannedSession)
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let onChoose: (Choice) -> Void

    @State private var picking = false

    private var store: Store { Store(context: context) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { picking = true } label: {
                        row("Pick the moves", "Sets and reps fill in from last time.", icon: "figure.strengthtraining.traditional", tint: Color.lift)
                    }
                    Button { onChoose(.empty) } label: {
                        row("Start empty", "Add moves as you go.", icon: "plus", tint: Color.ink)
                    }
                    Button { onChoose(.openClimbing) } label: {
                        row("Open climbing", "Climb what you like and log each climb.", icon: "figure.climbing", tint: Color.climb)
                    }
                    Button { onChoose(.swim) } label: {
                        row("Swim", "Log each set, or just the distance.", icon: "figure.pool.swim", tint: Color.swim)
                    }
                }
                .listRowBackground(Color.surface)

                let sessions = store.startableSessions()
                let days = sessions.filter { $0.dayOffset != nil }
                if !days.isEmpty {
                    Section {
                        ForEach(days) { session in
                            Button { onChoose(.session(session)) } label: {
                                row(session.name, when(session), icon: session.kind.symbol, tint: session.kind.color)
                            }
                        }
                    } header: {
                        header("This week")
                    }
                    .listRowBackground(Color.surface)
                }

                // Sessions with no day: the routine library and workouts you saved.
                let groups = Self.routineGroups(sessions.filter { $0.dayOffset == nil })
                ForEach(groups, id: \.place) { group in
                    Section {
                        ForEach(group.sessions) { session in
                            Button { onChoose(.session(session)) } label: {
                                row(session.name, routineLine(session), icon: session.kind.symbol, tint: session.kind.color, minutes: session.estimatedMinutes)
                            }
                        }
                    } header: {
                        header(Self.heading(for: group.place))
                    } footer: {
                        if group.place == groups.last?.place {
                            Text("Routines sit in your plan without a day. Give one a day in the plan editor to schedule it.")
                        }
                    }
                    .listRowBackground(Color.surface)
                }
            }
            .formSurface()
            .screenBackground()
            .navigationTitle("Start something else")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .navigationDestination(isPresented: $picking) {
                MovesView(mode: .pick(multiple: true, title: "Pick the moves", action: "Start") { picked in
                    onChoose(.moves(picked))
                }, showsCancel: false)
            }
        }
    }

    /// Routines grouped by where you do them, gym first, each group in the order written.
    static func routineGroups(_ sessions: [PlannedSession]) -> [(place: String, sessions: [PlannedSession])] {
        let known = ["Commercial gym", "Climbing gym", "Home", "Anywhere"]
        let byPlace = Dictionary(grouping: sessions) { $0.place.isEmpty ? "Anywhere" : $0.place }
        let places = byPlace.keys.sorted { a, b in
            (known.firstIndex(of: a) ?? known.count, a) < (known.firstIndex(of: b) ?? known.count, b)
        }
        return places.map { place in (place, (byPlace[place] ?? []).sorted { $0.order < $1.order }) }
    }

    static func heading(for place: String) -> String {
        switch place {
        case "Commercial gym": "Routines at the gym"
        case "Climbing gym": "Routines at the climbing gym"
        case "Home": "Routines at home"
        case "Anywhere": "Routines for anywhere"
        default: "Routines: \(place.lowercased())"
        }
    }

    /// "Weighted pull-ups and rows." The minutes sit on the right of the row.
    private func routineLine(_ session: PlannedSession) -> String {
        session.detail.isEmpty ? "Saved from a workout." : session.detail.prefix(1).uppercased() + session.detail.dropFirst() + "."
    }

    private func when(_ session: PlannedSession) -> String {
        let day = session.dayOffset.map { PlanText.weekday($0) } ?? "Not on a day"
        return "\(day), \(Format.minutes(session.estimatedMinutes))"
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(.displayBold(19, relativeTo: .headline))
            .foregroundStyle(Color.ink)
            .textCase(nil)
            .padding(.bottom, 2)
    }

    /// A tile in the kind's colour, the name, what it is, and the minutes in numerals.
    private func row(_ title: String, _ detail: String, icon: String, tint: Color, minutes: Int? = nil) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                Text(detail).font(.footnote).foregroundStyle(Color.mute)
            }
            Spacer(minLength: 8)
            if let minutes {
                Text(Format.minutes(minutes))
                    .font(.numerals(17, relativeTo: .subheadline))
                    .foregroundStyle(Color.ink.opacity(0.75))
            }
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
