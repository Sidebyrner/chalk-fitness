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
    /// When picking for a session: moves to offer first, above the whole library.
    var suggestions: MoveSuggestions?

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
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 10, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if showsSuggestions, let suggestions {
                suggestionSection(suggestions.usual, title: "Usually with \(suggestions.sessionName)")
                suggestionSection(suggestions.recent, title: "Recent")
            }
            Section {
                if showsSuggestions { titleRow("All moves") }
                ForEach(filtered) { exercise in
                    row(exercise)
                        .listRowInsets(EdgeInsets(top: 0, leading: Metrics.margin, bottom: 0, trailing: Metrics.margin))
                        .listRowBackground(rowBackground(exercise))
                        .listRowSeparatorTint(Color.line)
                        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] + MoveRow.textInset }
                }
                if filtered.isEmpty {
                    Text(search.isEmpty ? "No moves in this group yet." : "No move called \u{201C}\(search)\u{201D}. Add it as a new move.")
                        .font(.subheadline)
                        .foregroundStyle(Color.mute)
                        .padding(.vertical, 14)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                // A row, not a section footer: a plain list's footer sits on a white band.
                if isPicking {
                    Text("Sets, reps and rest fill in from the last time you did each move, or from what suits the move. You can change them after.")
                        .font(.footnote)
                        .foregroundStyle(Color.mute)
                        .padding(.top, 10)
                        .padding(.bottom, 16)
                        .listRowInsets(EdgeInsets(top: 0, leading: Metrics.margin, bottom: 0, trailing: Metrics.margin))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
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

    /// Suggestions show only on the unfiltered list: once you search or pick an area,
    /// the list is the answer.
    private var showsSuggestions: Bool {
        isPicking && search.isEmpty && area == nil && !(suggestions?.isEmpty ?? true)
    }

    @ViewBuilder private func suggestionSection(_ ids: [UUID], title: String) -> some View {
        let moves = ids.compactMap { id in exercises.first { $0.id == id } }
        if !moves.isEmpty {
            Section {
                titleRow(title)
                ForEach(moves) { exercise in
                    row(exercise)
                        .id("\(title)-\(exercise.id)")
                        .listRowInsets(EdgeInsets(top: 0, leading: Metrics.margin, bottom: 0, trailing: Metrics.margin))
                        .listRowBackground(Color.clear)
                        .listRowSeparatorTint(Color.line)
                        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] + MoveRow.textInset }
                }
            }
        }
    }

    /// A section's title as a row: a plain list pins headers over the rows with no
    /// background, so these scroll with the list instead.
    private func titleRow(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.mute)
            .padding(.top, 14)
            .padding(.bottom, 2)
            .listRowInsets(EdgeInsets(top: 0, leading: Metrics.margin, bottom: 0, trailing: Metrics.margin))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .accessibilityAddTraits(.isHeader)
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

    /// Body areas as pills in one scrolling row (the PillPicker look: ink when chosen,
    /// tint otherwise). Tapping the chosen area again goes back to all.
    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("All", selected: area == nil) { area = nil }
                ForEach(BodyArea.allCases, id: \.self) { a in
                    chip(a.label, selected: area == a) { area = area == a ? nil : a }
                }
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.vertical, 3)
        }
        .scrollClipDisabled()
        .sensoryFeedback(.selection, trigger: area)
    }

    private func chip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Motion.snappy, action)
        } label: {
            Text(text)
                .font(.subheadline.weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.paper : Color.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(selected ? Color.ink : Color.tint, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func rowBackground(_ exercise: Exercise) -> Color {
        if onSelect != nil, exercise.id == selectedId { return Color.tint }
        return Color.clear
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
                .accessibilityAddTraits(exercise.id == selectedId ? .isSelected : [])
            } else {
                // By value, so a detail is built only when opened, not one per row.
                NavigationLink(value: MoveRoute(id: exercise.id)) { MoveRow(exercise: exercise) }
            }
        case .pick(let multiple, _, _, let onPick):
            HStack(spacing: 8) {
                Button {
                    if multiple { toggle(exercise) } else { onPick([exercise]); dismiss() }
                } label: {
                    HStack(spacing: 10) {
                        MoveRow(exercise: exercise)
                        if let n = picked.firstIndex(of: exercise.id) {
                            Text("\(n + 1)")
                                .font(.numerals(17, relativeTo: .body).monospacedDigit())
                                .foregroundStyle(Color.onAccent)
                                .frame(width: 30, height: 30)
                                .background(Color.accent, in: Circle())
                                .shadow(color: Color.accent.opacity(0.35), radius: 6, y: 2)
                                .transition(.scale(scale: 0.4).combined(with: .opacity))
                                .accessibilityLabel("Picked, number \(n + 1)")
                        }
                    }
                    .animation(Motion.snappy, value: picked)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: picked.contains(exercise.id))
                Button { detail = exercise } label: {
                    Image(systemName: "info.circle").font(.title3).foregroundStyle(Color.accentText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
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
    @Environment(\.dynamicTypeSize) private var typeSize

    static let thumbnail: CGFloat = 52
    static let gap: CGFloat = 14
    /// Where the row's text starts, for the hairline under it.
    static let textInset: CGFloat = thumbnail + gap

    var body: some View {
        HStack(alignment: .center, spacing: Self.gap) {
            MoveThumbnail(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups, size: Self.thumbnail)
            VStack(alignment: .leading, spacing: 3) {
                // At accessibility sizes the chip goes under the name instead of beside it.
                let nameLayout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
                nameLayout {
                    Text(exercise.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if exercise.shoulderRisk != .none { ShoulderChip() }
                }
                Text(exercise.subtitle)
                    .font(.footnote)
                    .foregroundStyle(Color.mute)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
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
