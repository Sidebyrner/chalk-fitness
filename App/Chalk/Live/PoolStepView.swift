import SwiftUI
import ChalkKit

/// The pool: the session's swim sets as a checklist. The phone stays in the locker and the
/// watch keeps the time, so each set is one tap afterwards, "Done as planned", or a change.
/// Tests ask for the time. A swim with no plan behind it adds sets as you go.
struct PoolStepView: View {
    let model: LiveSessionModel
    let step: SessionStep
    let blocks: [PlannedBlock]

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editing: Editing?
    @State private var openDrill: UUID?
    @State private var drillDetail: SwimDrill?
    @State private var ticked = 0

    struct Editing: Identifiable {
        let id = UUID()
        let title: String
        let block: PlannedBlock?
        let existing: SwimLog?
        let draft: SwimDraft
        var asksForTime = false
    }

    var body: some View {
        let swims = model.swims()
        let ids = Set(blocks.map(\.id))
        let extras = swims.filter { swim in swim.plannedBlockId.map { !ids.contains($0) } ?? true }
        let doneCount = blocks.filter { model.swim(for: $0) != nil }.count

        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                LiveTitle(eyebrow: step.note ?? "Swim", title: "Pool")
                Text(intro)
                    .font(.display(19, relativeTo: .title3))
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                if let change = step.change {
                    Text(change)
                        .font(.subheadline).foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 14)
                        .overlay(alignment: .leading) { Capsule().fill(Color.swim).frame(width: 3) }
                        .padding(.top, 14)
                }
                if !blocks.isEmpty {
                    HStack(spacing: 12) {
                        ChalkDashes(count: blocks.count, done: doneCount, width: 26, seed: 23)
                            .frame(maxWidth: CGFloat(blocks.count) * 32)
                        Text("\(doneCount) of \(blocks.count) sets")
                            .font(.footnote.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Color.mute)
                    }
                    .padding(.top, 16)
                    .accessibilityElement(children: .combine)
                }
            }
            .stone(glow: Glow.swim, padding: 20)

            if !blocks.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(blocks.enumerated()), id: \.element.id) { i, block in
                        if i > 0 { Rectangle().fill(Color.line).frame(height: 1) }
                        row(block)
                            .padding(.vertical, 16)
                    }
                }
                .card(padding: 16)
                .padding(.top, 18)
            }

            if let css = model.css {
                Text("Your CSS from these tests: \(SwimPace.format(css)) per 100 m. CSS sets use this pace.")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
                    .padding(.horizontal, 4)
            }

            Group {
                if blocks.isEmpty {
                    Button("Add a swim") { add() }.buttonStyle(.secondary)
                } else {
                    Button("Add another set") { add() }.buttonStyle(.secondary)
                }
            }
            .padding(.top, 16)

            if !extras.isEmpty {
                SectionTitle(text: blocks.isEmpty ? "This swim" : "Also swum")
                VStack(spacing: 0) {
                    ForEach(Array(extras.enumerated()), id: \.element.id) { i, swim in
                        if i > 0 { Rectangle().fill(Color.line).frame(height: 1) }
                        Button { edit(swim, block: nil) } label: { SwimLogRow(swim: swim) }
                            .buttonStyle(.plain)
                            .padding(.vertical, 12)
                    }
                }
                .card(padding: 16)
                Text(blocks.isEmpty ? "Tap a set to change it. The total counts toward your week." : "Tap a set to change it.")
                    .font(.footnote).foregroundStyle(Color.mute)
                    .padding(.top, 8)
            }
        }
        .sensoryFeedback(.success, trigger: ticked)
        .sheet(item: $drillDetail) { drill in
            NavigationStack { SwimDrillDetailView(drill: drill, showsDone: true, showsActions: false) }
        }
        .sheet(item: $editing) { e in
            SwimEditorSheet(title: e.title, value: e.draft, asksForTime: e.asksForTime,
                            onSave: { draft in
                                withAnimation(Motion.snappy) { model.saveSwim(draft, block: e.block, existing: e.existing) }
                                ticked += 1
                            },
                            onDelete: e.existing.map { existing in { model.delete(existing) } })
        }
    }

    private var intro: String {
        let metres = blocks.compactMap(\.swimSet).reduce(0) { $0 + $1.metres }
        guard metres > 0 else { return step.block.notes }
        return "\(SwimText.metres(metres)) planned. Your watch keeps the time; tick each set when you finish it."
    }

    // MARK: Rows

    @ViewBuilder private func row(_ block: PlannedBlock) -> some View {
        if let set = block.swimSet {
            let logged = model.swim(for: block)
            let drill = set.drill.flatMap(SwimDrill.named)
            HStack(alignment: .top, spacing: 14) {
                StatusMark(done: logged != nil)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(set.role.label).font(.eyebrow).foregroundStyle(Color.mute)
                        Text(set.summary.prefix(1).uppercased() + set.summary.dropFirst())
                            .font(.display(21, relativeTo: .title3))
                            .foregroundStyle(Color.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(logged != nil ? "Done" : "")

                    if let drill {
                        Button(openDrill == block.id ? "Hide how it's done" : "How it's done") {
                            withAnimation(Motion.snappy) { openDrill = openDrill == block.id ? nil : block.id }
                        }
                        .buttonStyle(.textLink)
                        if openDrill == block.id {
                            VStack(alignment: .leading, spacing: 12) {
                                SwimmerFigure(drill: drill)
                                    .frame(maxWidth: .infinity, maxHeight: 120)
                                SwimDrillCard(drill: drill)
                                Button("Faults, fixes and your history") { drillDetail = drill }
                                    .buttonStyle(.textLink)
                            }
                            .padding(14)
                            .background(Color.tint, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                            .transition(.opacity)
                        }
                    }

                    if let logged {
                        Text("Done: \(logged.line).").font(.subheadline).foregroundStyle(Color.mute)
                        if logged.drill != nil {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("How did it feel?").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                                FeelPicker(feel: Binding(get: { logged.feel }, set: { model.setFeel($0, on: logged) }))
                            }
                        }
                        Button("Change") { edit(logged, block: block) }
                            .buttonStyle(.secondary)
                    } else if set.role == .test {
                        Button("Enter time") {
                            editing = Editing(title: "\(set.distanceM) m test", block: block, existing: nil,
                                              draft: SwimDraft(set), asksForTime: true)
                        }
                        .buttonStyle(.primary)
                    } else {
                        ButtonPair {
                            Button("Done as planned") {
                                withAnimation(Motion.snappy) { model.logSwimAsPlanned(block) }
                                ticked += 1
                            }
                            .buttonStyle(.primary)
                            Button("Change") {
                                editing = Editing(title: set.role.label, block: block, existing: nil, draft: SwimDraft(set))
                            }
                            .buttonStyle(.secondary)
                            .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 110)
                        }
                    }
                }
            }
        }
    }

    // MARK: Actions

    private func add() {
        var draft = SwimDraft()
        if let last = model.swims().last {
            draft.stroke = last.stroke
            draft.distanceM = last.distanceM
            draft.reps = last.reps
            draft.continuous = last.reps <= 1
        }
        editing = Editing(title: "Add a swim", block: nil, existing: nil, draft: draft)
    }

    private func edit(_ swim: SwimLog, block: PlannedBlock?) {
        editing = Editing(title: block?.swimSet?.role.label ?? "Change swim", block: block, existing: swim,
                          draft: SwimDraft(swim), asksForTime: block?.swimSet?.role == .test)
    }
}
