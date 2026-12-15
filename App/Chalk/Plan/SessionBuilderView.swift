import SwiftUI
import SwiftData
import ChalkKit

/// A session that doesn't exist yet: the builder opens on a draft, and it goes on the plan
/// (on `day`, if one is given) only once it has a name or something in it.
struct NewSession: Hashable {
    let weekId: UUID
    var day: Int? = nil
}

/// Holds the draft for a `NewSession` while its builder is open.
struct DraftSessionBuilder: View {
    @Environment(\.modelContext) private var context
    let target: NewSession
    /// Called once, when the draft goes on the plan.
    var onPlaced: ((UUID) -> Void)? = nil
    @State private var draft: PlannedSession?

    var body: some View {
        Group {
            if let draft {
                SessionBuilderView(session: draft, draftDay: target.day, onPlaced: onPlaced)
            } else {
                Color.paper.ignoresSafeArea()
            }
        }
        .onAppear {
            if draft == nil { draft = Store(context: context).draftSession(inWeek: target.weekId) }
        }
    }
}

/// One session, built on one screen. Every move is a row you open in place to set sets,
/// reps, effort and rest; drag a move to reorder it, even into another block; swipe to
/// duplicate or remove, with Undo. The bar at the bottom adds moves, climbing or a pool
/// set, and says how long the session comes to and what it works.
///
/// A new session can be a draft: nothing goes on the plan until it has a name or
/// something in it, so backing out of an empty one leaves nothing behind.
struct SessionBuilderView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(sort: \PlannedBlock.order) private var allBlocks: [PlannedBlock]
    @Query(sort: \PlannedExercise.order) private var allPlanned: [PlannedExercise]
    @Query(sort: \Exercise.name) private var library: [Exercise]

    let session: PlannedSession
    /// For a draft: the day it goes on once it is on the plan.
    var draftDay: Int? = nil
    /// For a draft: called when it goes on the plan.
    var onPlaced: ((UUID) -> Void)? = nil

    /// The row whose tray is open, or "details" for the session's details.
    @State private var open: String?
    @State private var removal: Removal?
    @State private var removalStamp = UUID()
    @State private var picking: PickTarget?
    @State private var confirmDelete = false
    @State private var pendingDay: Int?
    @State private var scrollTo: String?
    @State private var added = 0
    @State private var removed = 0
    /// Counts drops, for the haptic when a dragged row lands.
    @State private var dropped = 0
    /// A block whose notes field is showing though it has no notes yet.
    @State private var noting: UUID?

    private enum PickTarget: Identifiable {
        case session
        case block(UUID)
        var id: String {
            switch self {
            case .session: "session"
            case let .block(id): id.uuidString
            }
        }
    }

    private var store: Store { Store(context: context) }
    private var isMinimum: Bool { session.kind == .minimum }
    private var isDraft: Bool { !store.isOnPlan(session) }

    // MARK: Data

    private var blocks: [PlannedBlock] {
        allBlocks.filter { $0.sessionId == session.id && $0.deletedAt == nil }
    }

    private func moves(in block: PlannedBlock) -> [PlannedExercise] {
        allPlanned.filter { $0.blockId == block.id && $0.deletedAt == nil }
    }

    /// The swim sets in a row with this one: the pool they are part of.
    private func pool(of block: PlannedBlock) -> [PlannedBlock] {
        let all = blocks
        guard let i = all.firstIndex(where: { $0.id == block.id }), block.type == .swim else { return [block] }
        var start = i, end = i
        while start > 0, all[start - 1].type == .swim { start -= 1 }
        while end < all.count - 1, all[end + 1].type == .swim { end += 1 }
        return Array(all[start...end])
    }

    private var exercisesById: [UUID: Exercise] {
        Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var rows: [BuilderRow] {
        var rows: [BuilderRow] = []
        var previous: BlockType?
        for block in blocks {
            // Swim sets in a row are one pool, under one header.
            if !(block.type == .swim && previous == .swim) { rows.append(.header(blockId: block.id)) }
            previous = block.type
            if block.type.holdsMoves {
                let list = moves(in: block)
                if list.isEmpty {
                    rows.append(.empty(blockId: block.id))
                } else {
                    rows += list.map { .move(plannedId: $0.id, blockId: block.id) }
                }
            } else {
                rows.append(.body(blockId: block.id))
            }
        }
        return rows
    }

    // MARK: Body

    var body: some View {
        let byId = exercisesById
        let blocksById = Dictionary(blocks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let plannedById = Dictionary(allPlanned.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        ScrollViewReader { proxy in
            List {
                Section { titleRows }
                Section {
                    ForEach(rows) { row in
                        rowView(row, blocksById: blocksById, plannedById: plannedById, exercises: byId)
                    }
                    .onMove(perform: moveRows)
                }
                Section { footerRows }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .environment(\.defaultMinListRowHeight, 8)
            .onChange(of: scrollTo) { _, target in
                guard let target else { return }
                withAnimation(Motion.gentle) { proxy.scrollTo(target, anchor: .center) }
                scrollTo = nil
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(exercises: byId) }
        .navigationTitle(titleText)
        .inlineTitle()
        // The name is the screen's big title, so the bar stays quiet; the title still
        // names the screen for the back menu and VoiceOver.
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
            if !isDraft && !isMinimum {
                ToolbarItem(placement: .primaryAction) { sessionMenu }
            }
        }
        #if os(iOS)
        // The add bar takes the bottom of the screen while you build.
        .toolbar(.hidden, for: .tabBar)
        #endif
        .sheet(item: $picking) { target in
            NavigationStack {
                MovesView(mode: .pick(multiple: true, title: "Add moves", action: "Add") { picked in
                    add(picked, to: target)
                }, suggestions: store.moveSuggestions(for: session))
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
        .task(id: removalStamp) {
            guard removal != nil else { return }
            try? await Task.sleep(for: .seconds(8))
            withAnimation(Motion.gentle) { removal = nil }
        }
        .onAppear { if pendingDay == nil { pendingDay = draftDay } }
        .onDisappear {
            // A draft you named but left empty still goes on the plan: the name is something.
            if isDraft, !session.name.trimmingCharacters(in: .whitespaces).isEmpty { putOnPlan() }
        }
        .sensoryFeedback(.success, trigger: added)
        .sensoryFeedback(.impact(weight: .light), trigger: removed)
        // A tray opening or closing, and a dragged row landing, tick like a picker.
        .sensoryFeedback(.selection, trigger: open)
        .sensoryFeedback(.selection, trigger: dropped)
    }

    /// Copies of the whole session. Both land in routines, off the week, ready to put on
    /// a day from the Plan tab; Undo takes the copy away again.
    private var sessionMenu: some View {
        Menu {
            if session.dayOffset != nil {
                Button("Save as a routine", systemImage: "square.stack.3d.up") { copySession(name: session.name) }
            }
            Button("Duplicate", systemImage: "plus.square.on.square") { copySession(name: "\(session.name) copy") }
        } label: {
            Label("Session options", systemImage: "ellipsis")
                .frame(minWidth: 44, minHeight: 44)
        }
    }

    private func copySession(name: String) {
        let copy = store.duplicate(session, name: name)
        added += 1
        withAnimation(Motion.gentle) {
            removal = Removal(label: "\u{201C}\(name)\u{201D} saved to routines", copy: copy)
            removalStamp = UUID()
        }
    }

    private var titleText: String {
        let name = session.name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty || (isDraft && name == Store.newSessionName) { return "New session" }
        return name
    }

    // MARK: Title and details

    @ViewBuilder private var titleRows: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Name this session", text: Binding(
                // The default name shows as the prompt, so naming it never means deleting text first.
                get: { session.name == Store.newSessionName ? "" : session.name },
                set: { value in
                    // Cleared on the plan, it goes back to the default rather than to no name.
                    let value = value.isEmpty && !isDraft ? Store.newSessionName : value
                    guard session.name != value else { return }
                    session.name = value
                    store.touch(session)
                }), axis: .vertical)
                .font(.displayBold(28, relativeTo: .title))
                .foregroundStyle(Color.ink)
                .submitLabel(.done)
                .onSubmit { if isDraft, !session.name.isEmpty { putOnPlan() } }
            TextField("Add a detail, such as \u{201C}with shoulder work\u{201D}", text: store.binding(session, \.detail), axis: .vertical)
                .font(.subheadline)
                .foregroundStyle(Color.mute)
        }
        .padding(.top, 8)
        .builderRow(card: false)

        detailsRow
    }

    private var detailsRow: some View {
        let isOpen = open == "details"
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                toggle("details")
            } label: {
                // At the largest sizes the kind goes over the line, so the line can wrap in full.
                let stacked = typeSize.isAccessibilitySize
                let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
                HStack(spacing: 8) {
                    layout {
                        KindPill(kind: session.kind)
                        Text(detailsLine)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.ink.opacity(0.8))
                            .lineLimit(stacked ? nil : 2)
                            .fixedSize(horizontal: false, vertical: stacked)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.mute)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Details: \(session.kind.label), \(detailsLine)")
            .accessibilityHint(isOpen ? "Double-tap to close" : "Double-tap to change the day, kind, length and place")
            if isOpen {
                SessionDetailsTray(session: session, day: currentDay, derived: store.derived(for: session),
                                   setDay: setDay, edit: { change in editSession(change) })
                    .padding(.top, 8)
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
        }
        .builderRow(card: true, highlighted: isOpen)
        .padding(.bottom, 6)
    }

    /// "Thursday · 45 min · Commercial gym".
    private var detailsLine: String {
        var parts: [String] = []
        if !isMinimum { parts.append(currentDay.map { PlanText.weekday($0) } ?? "Not on a day") }
        parts.append(Format.minutes(session.estimatedMinutes))
        if !session.place.isEmpty { parts.append(session.place) }
        return parts.joined(separator: " · ")
    }

    private var currentDay: Int? { isDraft ? pendingDay : session.dayOffset }

    private func setDay(_ day: Int?) {
        if isDraft {
            pendingDay = day
        } else {
            store.assign(session, to: day)
            rebuildReminders()
        }
    }

    // MARK: Rows

    @ViewBuilder
    private func rowView(_ row: BuilderRow, blocksById: [UUID: PlannedBlock], plannedById: [UUID: PlannedExercise],
                         exercises: [UUID: Exercise]) -> some View {
        if let block = blocksById[row.blockId] {
            switch row {
            case .header:
                headerRow(block)
            case let .move(plannedId, _):
                if let planned = plannedById[plannedId] {
                    moveRow(planned, row: row, exercise: exercises[planned.exerciseId])
                }
            case .body:
                bodyRow(block)
            case .empty:
                Button {
                    picking = .block(block.id)
                } label: {
                    PlanAddLabel(text: "Add moves to \(block.type.label.lowercased())")
                        .frame(minHeight: 48)
                }
                .buttonStyle(.plain)
                .builderRow(card: true)
                .moveDisabled(true)
            }
        }
    }

    @ViewBuilder private func headerRow(_ block: PlannedBlock) -> some View {
        if block.type == .swim { poolHeaderRow(pool(of: block)) } else { blockHeaderRow(block) }
    }

    private func poolHeaderRow(_ sets: [PlannedBlock]) -> some View {
        let metres = sets.compactMap(\.swimSet).reduce(0) { $0 + $1.metres }
        let minutes = SessionEstimate.minutes(sets.flatMap { store.estimateItems(for: $0) })
        let count = "\(sets.count) \(sets.count == 1 ? "set" : "sets"), \(SwimText.metres(metres)), about \(Format.minutes(max(1, minutes)))"
        return HStack(spacing: 4) {
            PoolHeaderView(sessionKind: session.kind, count: count)
            Menu {
                Button("Add a set", systemImage: "plus") { addSwimSet() }
                Menu("Add a whole swim", systemImage: "figure.pool.swim") { swimShapeButtons }
                Divider()
                Button("Remove the pool", systemImage: "trash", role: .destructive) {
                    var taken: Removal?
                    editContents { taken = store.remove(sets, label: "Pool removed") }
                    if let taken { showRemoval(taken) }
                }
            } label: {
                BlockMenuLabel()
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel("Pool options")
        }
        .padding(.top, 18)
        .padding(.bottom, 4)
        .builderRow(card: false)
        .moveDisabled(true)
    }

    @ViewBuilder private var swimShapeButtons: some View {
        ForEach(SwimShape.all) { shape in
            Button("\(shape.name), \(SwimText.metres(shape.metres))") { addSwimShape(shape) }
        }
    }

    private func blockHeaderRow(_ block: PlannedBlock) -> some View {
        let list = moves(in: block)
        let count = block.type.holdsMoves
            ? (list.isEmpty ? "" : "\(list.count) \(list.count == 1 ? "move" : "moves"), \(list.reduce(0) { $0 + $1.sets }) sets")
            : "About \(Format.minutes(max(1, SessionEstimate.minutes(store.estimateItems(for: block)))))"
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                BlockHeaderView(block: block, sessionKind: session.kind, count: count)
                blockMenu(block)
            }
            if !block.notes.isEmpty || noting == block.id {
                TextField("A note for this block", text: store.binding(block, \.notes), axis: .vertical)
                    .font(.subheadline)
                    .foregroundStyle(Color.ink.opacity(0.75))
                    .padding(.leading, 46)
            }
        }
        .padding(.top, 18)
        .padding(.bottom, 4)
        .builderRow(card: false)
        .moveDisabled(true)
    }

    private func blockMenu(_ block: PlannedBlock) -> some View {
        let ordered = blocks
        let index = ordered.firstIndex { $0.id == block.id } ?? 0
        return Menu {
            if block.type.holdsMoves {
                Button("Add moves", systemImage: "plus") { picking = .block(block.id) }
            }
            if block.notes.isEmpty {
                Button("Add a note", systemImage: "text.alignleft") { noting = block.id }
            }
            let mates = block.type.shapeMates.filter { $0 != block.type }
            if !mates.isEmpty {
                Menu("Make it", systemImage: "arrow.triangle.swap") {
                    ForEach(mates, id: \.self) { type in
                        Button(type.label, systemImage: type.planSymbol) {
                            editContents { store.change(block, to: type) }
                        }
                    }
                }
            }
            Button("Duplicate block", systemImage: "plus.square.on.square") {
                editContents { _ = store.duplicate(block) }
                added += 1
            }
            if index > 0 {
                Button("Move up", systemImage: "arrow.up") { swapBlocks(index, index - 1) }
            }
            if index < ordered.count - 1 {
                Button("Move down", systemImage: "arrow.down") { swapBlocks(index, index + 1) }
            }
            Divider()
            Button("Remove block", systemImage: "trash", role: .destructive) {
                var taken: Removal?
                editContents { taken = store.remove(block) }
                if let taken { showRemoval(taken) }
            }
        } label: {
            BlockMenuLabel()
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("\(block.type.label) options")
    }

    private func moveRow(_ planned: PlannedExercise, row: BuilderRow, exercise: Exercise?) -> some View {
        let isOpen = open == row.id
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                toggle(row.id)
            } label: {
                BuilderMoveSummary(planned: planned, exercise: exercise, open: isOpen)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Double-tap to close" : "Double-tap to change sets, reps and rest")
            if isOpen {
                MoveTray(planned: planned, exercise: exercise,
                         edit: { change in editMove(planned, change) },
                         duplicate: { duplicate(planned) },
                         remove: { remove(planned) })
                    .padding(.top, 14)
                    .padding(.bottom, 8)
                    .transition(.opacity)
            }
        }
        .builderRow(card: true, highlighted: isOpen)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { duplicate(planned) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                .tint(Color.lift)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { remove(planned) } label: { Label("Remove", systemImage: "trash") }
                .tint(Color.bad)
        }
        #if os(macOS)
        .contextMenu {
            Button("Duplicate") { duplicate(planned) }
            Button("Remove", role: .destructive) { remove(planned) }
        }
        #endif
        .accessibilityAction(named: "Duplicate") { duplicate(planned) }
        .accessibilityAction(named: "Remove") { remove(planned) }
    }

    private func bodyRow(_ block: PlannedBlock) -> some View {
        let id = BuilderRow.body(blockId: block.id).id
        let isOpen = open == id
        let isSwim = block.type == .swim
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                toggle(id)
            } label: {
                if isSwim, let set = block.swimSet {
                    SwimSetSummary(set: set, open: isOpen)
                } else {
                    BlockBodySummary(block: block, open: isOpen)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Double-tap to close" : "Double-tap to change it")
            if isOpen {
                blockTray(block)
                    .padding(.top, 14)
                    .padding(.bottom, 8)
                    .transition(.opacity)
            }
        }
        .builderRow(card: true, highlighted: isOpen)
        // Swim sets reorder within their pool; other blocks move from their menu.
        .moveDisabled(!isSwim || pool(of: block).count < 2)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { duplicate(block) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                .tint(Color.lift)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { remove(block) } label: { Label("Remove", systemImage: "trash") }
                .tint(Color.bad)
        }
        #if os(macOS)
        .contextMenu {
            Button("Duplicate") { duplicate(block) }
            Button("Remove", role: .destructive) { remove(block) }
        }
        #endif
        .accessibilityAction(named: "Duplicate") { duplicate(block) }
        .accessibilityAction(named: "Remove") { remove(block) }
    }

    @ViewBuilder private func blockTray(_ block: PlannedBlock) -> some View {
        let edit: (() -> Void) -> Void = { change in editBlock(block, change) }
        switch block.type {
        case .swim:
            SwimSetTray(block: block, edit: edit, duplicate: { duplicate(block) }, remove: { remove(block) })
        case .hangboard:
            HangTray(block: block, edit: edit, apply: { preset in editBlock(block) { store.apply(preset, to: block) } },
                     duplicate: { duplicate(block) }, remove: { remove(block) })
        case .circuit:
            CircuitTray(block: block, edit: edit, apply: { preset in editBlock(block) { store.apply(preset, to: block) } },
                        duplicate: { duplicate(block) }, remove: { remove(block) })
        default:
            ClimbTray(block: block, edit: edit, duplicate: { duplicate(block) }, remove: { remove(block) })
        }
    }

    @ViewBuilder private var footerRows: some View {
        if blocks.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Start with moves, a climb or a swim.")
                    .font(.display(19, relativeTo: .headline))
                    .foregroundStyle(Color.ink)
                Text(isDraft
                     ? "Nothing goes on the plan until it has a name or something in it. Length, kind and place fill in as you add."
                     : "Length, kind and place fill in as you add.")
                    .font(.subheadline)
                    .foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 20)
            .builderRow(card: false)
        } else if blocks.contains(where: { $0.type.holdsMoves && !moves(in: $0).isEmpty }) {
            Text("Open a move to change it. Hold and drag to reorder, even into another block. Swipe to duplicate or remove.")
                .font(.footnote)
                .foregroundStyle(Color.mute)
                .padding(.top, 14)
                .builderRow(card: false)
        }
        if !isDraft && !isMinimum {
            Button("Delete this session", role: .destructive) { confirmDelete = true }
                .buttonStyle(.plain)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.bad)
                .frame(maxWidth: .infinity, minHeight: 48)
                .padding(.top, 18)
                .padding(.bottom, 12)
                .builderRow(card: false)
        }
    }

    // MARK: Bottom bar

    private func bottomBar(exercises: [UUID: Exercise]) -> some View {
        let items = store.estimateItems(for: session)
        let minutes = SessionEstimate.minutes(items)
        let coverage = SessionEstimate.coverage(items)
        let gaps = SessionEstimate.gaps(items)
        let moveCount = blocks.filter(\.type.holdsMoves).reduce(0) { $0 + moves(in: $1).count }
        let setCount = blocks.filter(\.type.holdsMoves).reduce(0) { $0 + moves(in: $1).reduce(0) { $0 + $1.sets } }
        return VStack(spacing: 10) {
            if let removal {
                UndoBanner(text: removal.label) { undo() }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if !items.isEmpty {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("About \(Format.minutes(minutes))")
                            .font(.numerals(22, relativeTo: .title3))
                            .foregroundStyle(Color.ink)
                            .contentTransition(.numericText())
                            .animation(Motion.snappy, value: minutes)
                        if moveCount > 0 {
                            Text("\(moveCount) \(moveCount == 1 ? "move" : "moves"), \(setCount) sets")
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(Color.mute)
                        }
                    }
                    .fixedSize()
                    .accessibilityElement(children: .combine)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(coverage, id: \.area) { entry in
                                CoverageChip(text: "\(entry.area.label) \(entry.count)")
                            }
                            ForEach(gaps, id: \.self) { area in
                                CoverageChip(text: "No \(area.label.lowercased())", faint: true)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(coverageLabel(coverage, gaps: gaps))
                }
                // The bar stays one line high; the list above takes the larger text.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            HStack(spacing: 8) {
                Button { picking = .session } label: {
                    AddBarLabel(title: "Moves", symbol: "plus", prominent: true)
                }
                Menu {
                    ForEach(BlockFamily.climbing.types, id: \.self) { type in
                        Button(type.label, systemImage: type.planSymbol) { addBlock(type) }
                    }
                } label: {
                    AddBarLabel(title: "Climbing", symbol: "figure.climbing")
                }
                Menu {
                    Button("One set", systemImage: "plus") { addSwimSet() }
                    Section("A whole swim") { swimShapeButtons }
                } label: {
                    AddBarLabel(title: "Pool", symbol: "figure.pool.swim")
                }
                Menu {
                    Button("Warm-up", systemImage: BlockType.warmup.planSymbol) { addBlock(.warmup) }
                    Button("Main lifts", systemImage: BlockType.mainLift.planSymbol) { addBlock(.mainLift) }
                    Button("Accessories", systemImage: BlockType.accessory.planSymbol) { addBlock(.accessory) }
                    Button("Shoulder work", systemImage: BlockType.shoulderAccessory.planSymbol) { addBlock(.shoulderAccessory) }
                    Button("Cool-down", systemImage: BlockType.cooldown.planSymbol) { addBlock(.cooldown) }
                } label: {
                    AddBarLabel(title: "Block", symbol: "square.stack")
                }
            }
            .buttonStyle(.plain)
            .menuStyle(.button)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background {
            Color.paper
                .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
                .ignoresSafeArea()
        }
        .animation(Motion.gentle, value: removal?.label)
    }

    private func coverageLabel(_ coverage: [(area: BodyArea, count: Int)], gaps: [BodyArea]) -> String {
        let has = coverage.map { "\($0.area.label) \($0.count)" }.joined(separator: ", ")
        let missing = gaps.isEmpty ? "" : ". No \(gaps.map { $0.label.lowercased() }.joined(separator: " or ")) yet"
        return "Works: \(has)\(missing)"
    }

    // MARK: Actions

    private func toggle(_ id: String) {
        withAnimation(Motion.snappy) { open = open == id ? nil : id }
    }

    /// Puts a draft on the plan, on the day picked for it.
    private func putOnPlan() {
        guard isDraft else { return }
        store.materialize(session, day: pendingDay)
        rebuildReminders()
        onPlaced?(session.id)
    }

    /// A change to what's in the session; the details that follow the contents move with it.
    private func editContents(_ change: () -> Void) {
        putOnPlan()
        withAnimation(Motion.snappy) {
            store.editContents(of: session, change)
        }
    }

    private func editMove(_ planned: PlannedExercise, _ change: () -> Void) {
        editContents {
            change()
            store.touch(planned)
        }
    }

    private func editSession(_ change: () -> Void) {
        change()
        store.touch(session)
    }

    private func add(_ picked: [Exercise], to target: PickTarget) {
        guard !picked.isEmpty else { return }
        var new: [PlannedExercise] = []
        editContents {
            switch target {
            case .session:
                new = store.addMoves(picked, to: session)
            case let .block(id):
                if let block = store.block(id) { new = picked.map { store.add($0, to: block) } }
            }
        }
        added += 1
        if let last = new.last {
            let id = BuilderRow.move(plannedId: last.id, blockId: last.blockId).id
            if new.count == 1 { open = id }
            scrollTo = id
        }
    }

    private func addBlock(_ type: BlockType) {
        var block: PlannedBlock?
        editContents { block = store.addBlockInOrder(type, in: session) }
        added += 1
        guard let block else { return }
        if type.holdsMoves {
            scrollTo = BuilderRow.header(blockId: block.id).id
            picking = .block(block.id)
        } else {
            openTray(of: block)
        }
    }

    private func editBlock(_ block: PlannedBlock, _ change: () -> Void) {
        editContents {
            change()
            store.touch(block)
        }
    }

    private func addSwimSet() {
        var block: PlannedBlock?
        editContents { block = store.addSwimSet(to: session) }
        added += 1
        if let block { openTray(of: block) }
    }

    private func addSwimShape(_ shape: SwimShape) {
        var added: [PlannedBlock] = []
        editContents { added = store.addSwimShape(shape, to: session) }
        self.added += 1
        if let first = added.first { scrollTo = BuilderRow.body(blockId: first.id).id }
    }

    /// Opens a block's tray and brings it into view.
    private func openTray(of block: PlannedBlock) {
        let id = BuilderRow.body(blockId: block.id).id
        withAnimation(Motion.snappy) { open = id }
        scrollTo = id
    }

    private func duplicate(_ block: PlannedBlock) {
        var copy: PlannedBlock?
        editContents { copy = store.duplicate(block) }
        added += 1
        if let copy { scrollTo = BuilderRow.body(blockId: copy.id).id }
    }

    private func remove(_ block: PlannedBlock) {
        var taken: Removal?
        let label = block.type == .swim ? "\(block.swimSet?.role.label ?? "Swim set") removed" : "\(block.type.label) removed"
        editContents {
            taken = store.remove(block)
            taken?.label = label
        }
        if let taken {
            if open == BuilderRow.body(blockId: block.id).id { open = nil }
            showRemoval(taken)
        }
    }

    private func duplicate(_ planned: PlannedExercise) {
        var copy: PlannedExercise?
        editContents { copy = store.duplicate(planned) }
        added += 1
        if let copy { scrollTo = BuilderRow.move(plannedId: copy.id, blockId: copy.blockId).id }
    }

    private func remove(_ planned: PlannedExercise) {
        var taken: Removal?
        editContents { taken = store.remove(planned) }
        if let taken { showRemoval(taken) }
    }

    private func showRemoval(_ taken: Removal) {
        removed += 1
        withAnimation(Motion.gentle) {
            removal = taken
            removalStamp = UUID()
            if let id = open, taken.exercises.contains(where: { id.contains($0.id.uuidString) }) { open = nil }
        }
    }

    private func undo() {
        guard let removal else { return }
        if removal.copy != nil {
            store.restore(removal)
            removed += 1
        } else {
            editContents { store.restore(removal) }
            added += 1
        }
        withAnimation(Motion.gentle) { self.removal = nil }
    }

    private func swapBlocks(_ a: Int, _ b: Int) {
        var ordered = blocks
        ordered.swapAt(a, b)
        withAnimation(Motion.snappy) { store.reorder(ordered) }
    }

    /// A move dropped somewhere in the list goes into the block above where it landed.
    /// Dropped above every block, or into a block that holds no moves, it stays put.
    private func moveRows(from source: IndexSet, to destination: Int) {
        let rows = rows
        guard let from = source.first else { return }
        if case let .body(blockId) = rows[from] {
            moveSwimSet(blockId, rows: rows, from: from, to: destination)
            return
        }
        guard case let .move(plannedId, _) = rows[from],
              let planned = store.plannedExercise(plannedId) else { return }
        var rest = rows
        rest.remove(at: from)
        let landing = destination > from ? destination - 1 : destination
        var index = 0
        var target: UUID?
        var i = landing - 1
        while i >= 0 {
            switch rest[i] {
            case .move: index += 1
            case let .empty(blockId): target = blockId
            case let .header(blockId): target = blockId
            case .body: break
            }
            if target != nil { break }
            i -= 1
        }
        guard let target, let block = store.block(target), block.type.holdsMoves else { return }
        editContents { store.move(planned, to: block, at: index) }
        dropped += 1
    }

    /// A swim set dropped among its pool's sets takes that place; dropped anywhere else it stays.
    private func moveSwimSet(_ blockId: UUID, rows: [BuilderRow], from: Int, to destination: Int) {
        guard let block = store.block(blockId), block.type == .swim else { return }
        let sets = pool(of: block).map(\.id)
        // Where the pool's rows are, header included.
        let indices = rows.indices.filter { sets.contains(rows[$0].blockId) }
        guard let first = indices.first, let last = indices.last,
              destination > first, destination <= last + 1 else { return }
        var reordered = rows
        reordered.move(fromOffsets: IndexSet(integer: from), toOffset: destination)
        // The pool's header belongs to whichever set is first, so it doesn't count here.
        var seen = Set<UUID>()
        let order = reordered.filter { row in
            if case let .header(id) = row, sets.contains(id) { return false }
            return true
        }.map(\.blockId).filter { seen.insert($0).inserted }
        let byId = Dictionary(blocks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let ordered = order.compactMap { byId[$0] }
        guard ordered.count == blocks.count else { return }
        withAnimation(Motion.snappy) { store.reorder(ordered) }
        dropped += 1
    }

    private func rebuildReminders() {
        let store = store
        Task { await Reminders.rebuild(store: store) }
    }
}
