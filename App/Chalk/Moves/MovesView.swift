import SwiftUI
import SwiftData
import ChalkKit

/// The moves library: every exercise with its figure, searchable and filtered by body
/// area. Browsing opens a move; picking (from the plan editor, a live workout or a
/// workout started from nothing) returns the moves chosen, in the order tapped.
struct MovesView: View {
    enum Mode {
        case browse
        /// Pick one or several; `title` names the screen, `action` the confirm button.
        case pick(multiple: Bool, title: String, action: String, onPick: ([Exercise]) -> Void)
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    var mode: Mode = .browse
    /// Off when pushed onto a stack that already has a back button.
    var showsCancel = true
    /// The body area the list opens on, such as the one of a move being swapped.
    var startArea: BodyArea?
    /// On the Mac, browsing shows the move beside the list: a click selects it here
    /// instead of pushing it.
    var onSelect: ((UUID) -> Void)?
    var selectedId: UUID?

    @State private var search = ""
    @State private var area: BodyArea?
    @State private var picked: [UUID] = []
    @State private var detail: Exercise?
    @State private var adding = false
    @State private var appliedStart = false

    var body: some View {
        List {
            Section {
                chips
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section {
                ForEach(filtered) { exercise in
                    row(exercise)
                        .listRowBackground(Color.surface)
                }
                if filtered.isEmpty {
                    Text(search.isEmpty ? "No moves in this group yet." : "No move called \u{201C}\(search)\u{201D}. Add it as a new move.")
                        .foregroundStyle(Color.mute)
                        .listRowBackground(Color.surface)
                }
            } footer: {
                if isPicking {
                    Text("Sets, reps and rest fill in from the last time you did each move, or from what suits the move. You can change them after.")
                }
            }
        }
        .formSurface()
        .screenBackground()
        .searchable(text: $search, prompt: "Find a move")
        .navigationTitle(title)
        .inlineTitle()
        .toolbar { toolbar }
        .onAppear {
            guard !appliedStart else { return }
            appliedStart = true
            area = startArea
        }
        .navigationDestination(for: MoveRoute.self) { route in
            if let exercise = exercises.first(where: { $0.id == route.id }) { MoveDetailView(exercise: exercise) }
        }
        .sheet(item: $detail) { exercise in
            NavigationStack { MoveDetailView(exercise: exercise, showsDone: true) }
        }
        .sheet(isPresented: $adding) {
            NavigationStack {
                AddMoveView(name: search) { exercise in
                    if case .pick = mode { toggle(exercise) }
                }
            }
        }
    }

    private var title: String {
        if case .pick(_, let title, _, _) = mode { return title }
        return "Moves"
    }

    private var isPicking: Bool {
        if case .pick = mode { return true }
        return false
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if case .pick(let multiple, _, let action, let onPick) = mode {
            if showsCancel {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            if multiple {
                ToolbarItem(placement: .confirmationAction) {
                    Button(picked.isEmpty ? action : "\(action) (\(picked.count))") {
                        let chosen = picked.compactMap { id in exercises.first { $0.id == id } }
                        onPick(chosen)
                        dismiss()
                    }
                    .disabled(picked.isEmpty)
                }
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Button { adding = true } label: { Label("New move", systemImage: "plus") }
        }
    }

    // MARK: Filters

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", selected: area == nil) { area = nil }
                ForEach(BodyArea.allCases, id: \.self) { a in
                    chip(a.label, selected: area == a) { area = area == a ? nil : a }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func chip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.onAccent : Color.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .background(selected ? Color.accent : Color.surface, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var filtered: [Exercise] {
        exercises.filter { e in
            e.deletedAt == nil
                && (area == nil || e.pattern.area == area)
                && (search.isEmpty || e.name.localizedCaseInsensitiveContains(search)
                    || e.muscleGroups.contains { $0.localizedCaseInsensitiveContains(search) }
                    || e.equipment.localizedCaseInsensitiveContains(search))
        }
    }

    // MARK: Rows

    @ViewBuilder private func row(_ exercise: Exercise) -> some View {
        switch mode {
        case .browse:
            if let onSelect {
                Button { onSelect(exercise.id) } label: {
                    MoveRow(exercise: exercise).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowBackground(exercise.id == selectedId ? Color.tint : Color.surface)
            } else {
                // By value, so a detail is built only when opened, not one per row.
                NavigationLink(value: MoveRoute(id: exercise.id)) { MoveRow(exercise: exercise) }
            }
        case .pick(let multiple, _, _, let onPick):
            HStack(spacing: 8) {
                Button {
                    if multiple { toggle(exercise) } else { onPick([exercise]); dismiss() }
                } label: {
                    HStack {
                        MoveRow(exercise: exercise)
                        if let n = picked.firstIndex(of: exercise.id) {
                            Text("\(n + 1)")
                                .font(.footnote.weight(.bold).monospacedDigit())
                                .foregroundStyle(Color.onAccent)
                                .frame(width: 26, height: 26)
                                .background(Color.accent, in: Circle())
                                .accessibilityLabel("Picked, number \(n + 1)")
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button { detail = exercise } label: {
                    Image(systemName: "info.circle").font(.title3).foregroundStyle(Color.accentText)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("How to do \(exercise.name)")
            }
        }
    }

    private func toggle(_ exercise: Exercise) {
        if let i = picked.firstIndex(of: exercise.id) { picked.remove(at: i) } else { picked.append(exercise.id) }
    }
}

struct MoveRoute: Hashable { let id: UUID }

/// A move in a list: its figure, name, and what it works.
struct MoveRow: View {
    let exercise: Exercise

    var body: some View {
        HStack(spacing: 12) {
            MoveThumbnail(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(exercise.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    if exercise.shoulderRisk != .none { ShoulderChip() }
                }
                Text(exercise.subtitle).font(.footnote).foregroundStyle(Color.mute).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

extension Exercise {
    /// "Squat, barbell. Quads, glutes."
    var subtitle: String {
        var first = pattern.label
        if !equipment.isEmpty { first += ", " + equipment.lowercased() }
        let muscles = muscleGroups.joined(separator: ", ")
        return muscles.isEmpty ? first + "." : first + ". " + muscles.prefix(1).uppercased() + muscles.dropFirst() + "."
    }

    /// "7, 7, 7 at 55 lb." for a past session.
    func describe(_ session: SessionSets) -> String {
        let working = session.working
        let reps = working.map { measure == .seconds ? "\($0.reps)s" : "\($0.reps)" }.joined(separator: ", ")
        let weights = Set(working.map(\.weight))
        if weights.count == 1, let w = weights.first {
            // "60s, 60s." for a hold with no weight; "8, 8 at bodyweight." mid-sentence.
            if w == 0 && isBodyweight { return measure == .seconds ? "\(reps)." : "\(reps) at bodyweight." }
            return "\(reps) at \(Format.load(w, bodyweight: isBodyweight))."
        }
        return working.map { "\($0.reps) at \(Format.weight($0.weight))" }.joined(separator: ", ") + " lb."
    }
}
