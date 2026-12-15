import SwiftUI
import SwiftData
import ChalkKit

/// One session of the plan: what it is, which day, and its blocks in order.
struct SessionEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PlannedBlock.order) private var allBlocks: [PlannedBlock]
    @Query(sort: \PlannedExercise.order) private var allPlanned: [PlannedExercise]
    let session: PlannedSession

    @State private var confirmDelete = false
    @State private var addingMoves = false

    private var store: Store { Store(context: context) }
    private var isMinimum: Bool { session.kind == .minimum }
    private var blocks: [PlannedBlock] {
        allBlocks.filter { $0.sessionId == session.id && $0.deletedAt == nil }
    }

    var body: some View {
        Form {
            detailsSection
            if !isMinimum { daySection }
            blocksSection
            if !isMinimum {
                Section {
                    Button("Delete this session", role: .destructive) { confirmDelete = true }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.bad)
                        .frame(maxWidth: .infinity)
                        .touchHeight()
                }
                .listRowBackground(Color.surface)
            }
        }
        .formSurface()
        .screenBackground()
        .navigationTitle(session.name.isEmpty ? "Session" : session.name)
        .inlineTitle()
        .toolbar {
            #if os(iOS)
            EditButton()
            #endif
        }
        .sheet(isPresented: $addingMoves) {
            NavigationStack {
                MovesView(mode: .pick(multiple: true, title: "Add moves", action: "Add") { picked in
                    store.addMoves(picked, to: session)
                })
            }
        }
        .confirmationDialog("Delete \(session.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete session", role: .destructive) {
                store.delete(session)
                rebuildReminders()
                dismiss()
            }
        } message: {
            Text("It comes off the plan and this week's schedule. Workouts you've logged stay in your history.")
        }
    }

    // MARK: Sections

    private var detailsSection: some View {
        Section {
            TextField("Name", text: store.binding(session, \.name))
                .font(.displayBold(20, relativeTo: .title3))
            TextField("Detail, such as \"with shoulder work\"", text: store.binding(session, \.detail))
            if !isMinimum {
                Picker("Kind", selection: store.binding(session, \.kindRaw)) {
                    ForEach([SessionKind.lift, .climb, .swim, .prehab], id: \.self) { kind in
                        Text(kind.label).tag(kind.rawValue)
                    }
                }
                Picker("Intensity", selection: store.binding(session, \.intensityRaw)) {
                    ForEach(Intensity.allCases, id: \.self) { value in
                        Text(PlanText.intensity(value)).tag(value.rawValue)
                    }
                }
            }
            Stepper(value: store.binding(session, \.estimatedMinutes), in: 5...240, step: 5) {
                LabeledContent("Length", value: Format.minutes(session.estimatedMinutes))
            }
            TextField("Place", text: store.binding(session, \.place))
            Toggle("Hard on the shoulder", isOn: store.binding(session, \.stressesShoulder))
            Toggle("Hard on the fingers", isOn: store.binding(session, \.stressesFingers))
        } header: {
            HStack(spacing: 10) {
                PlanFormHeader("Session")
                Spacer(minLength: 8)
                KindPill(kind: session.kind)
            }
        }
        .listRowBackground(Color.surface)
    }

    private var daySection: some View {
        Section {
            Picker("Day", selection: Binding(
                get: { session.dayOffset },
                set: { day in
                    store.assign(session, to: day)
                    rebuildReminders()
                })) {
                Text("Not on a day").tag(Int?.none)
                ForEach(0..<7, id: \.self) { day in
                    Text(PlanText.weekday(day)).tag(Int?.some(day))
                }
            }
            .touchHeight()
        } header: {
            PlanFormHeader("Day")
        } footer: {
            Text("A session already on that day swaps to this one's old day.")
        }
        .listRowBackground(Color.surface)
    }

    private var blocksSection: some View {
        Section {
            Button {
                addingMoves = true
            } label: {
                PlanAddLabel(text: "Add moves")
            }
            .buttonStyle(.plain)
            .touchHeight()
            ForEach(blocks) { block in
                NavigationLink(value: EditBlock(id: block.id)) {
                    HStack(spacing: 12) {
                        PlanKindTile(symbol: block.type.planSymbol, color: blockColor(block), size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(block.type.family.tag)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.mute)
                            Text(block.type.label).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                            Text(summary(block)).font(.footnote).foregroundStyle(Color.mute)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            }
            .onMove { from, to in
                var ordered = blocks
                ordered.move(fromOffsets: from, toOffset: to)
                store.reorder(ordered)
            }
            .onDelete { offsets in
                for i in offsets { store.delete(blocks[i]) }
            }
            Menu {
                // The kinds first, so swimming is never below the fold; each opens its types.
                ForEach(addFamilies, id: \.self) { family in
                    if let only = family.types.first, family.types.count == 1 {
                        Button(family.label, systemImage: family.symbol) {
                            store.addBlock(to: session, type: only)
                        }
                    } else {
                        Menu(family.label, systemImage: family.symbol) {
                            ForEach(family.types, id: \.self) { type in
                                Button(type.label, systemImage: type.planSymbol) {
                                    store.addBlock(to: session, type: type)
                                }
                            }
                        }
                    }
                }
            } label: {
                PlanAddLabel(text: "Add a block", symbol: "square.stack")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        } header: {
            PlanFormHeader("Blocks")
        } footer: {
            Text("Moves you add go to the right block with sets, reps and rest filled in. Tap a block to fine-tune it; tap Edit to reorder, or swipe one to delete it.")
        }
        .listRowBackground(Color.surface)
    }

    // MARK: Helpers

    /// The session's own kind of block first, then the rest in their usual order.
    private var addFamilies: [BlockFamily] {
        let first = BlockFamily.leading(for: session.kind)
        return [first] + BlockFamily.allCases.filter { $0 != first }
    }

    /// Climbing blocks in the climbing colour, the pool in swim, shoulder and mobility work in
    /// sand, the rest in the session's own colour.
    private func blockColor(_ block: PlannedBlock) -> Color {
        if block.type.isClimbing || block.type == .hangboard || block.type == .campus { return .climb }
        switch block.type {
        case .swim: return .swim
        case .shoulderAccessory, .warmup, .cooldown: return .mobility
        default: return session.kind.color
        }
    }

    private func summary(_ block: PlannedBlock) -> String {
        if block.type == .hangboard {
            return "\(block.edgeMm ?? 20) mm \(block.grip.label), \(block.sets ?? 0) sets of \(block.reps ?? 0)"
        }
        if block.type == .circuit {
            let line = block.circuitLine
            return block.targetGrade.map { "\(line), around \($0)" } ?? line
        }
        if block.type == .swim {
            guard let set = block.swimSet else { return "No set yet" }
            return "\(set.role.label): \(set.summary)"
        }
        if block.type.isClimbing {
            let grade = block.targetGrade.map { "Around \($0)" }
            let minutes = block.targetMinutes.map { Format.minutes($0) }
            let line = [grade, minutes].compactMap { $0 }.joined(separator: ", ")
            return line.isEmpty ? "Climbing" : line
        }
        let names = allPlanned
            .filter { $0.blockId == block.id && $0.deletedAt == nil }
            .compactMap { store.exercise($0.exerciseId)?.name }
        return names.isEmpty ? "No exercises yet" : names.joined(separator: ", ")
    }

    private func rebuildReminders() {
        let store = store
        Task { await Reminders.rebuild(store: store) }
    }
}

struct EditBlock: Hashable {
    let id: UUID
}
