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
    @State private var ticked = 0

    struct Editing: Identifiable {
        let id = UUID()
        let title: String
        let block: PlannedBlock?
        let existing: SwimLog?
        let draft: SwimDraft
        var asksForTime = false
    }

    private var buttons: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
    }

    var body: some View {
        let swims = model.swims()
        let ids = Set(blocks.map(\.id))
        let extras = swims.filter { swim in swim.plannedBlockId.map { !ids.contains($0) } ?? true }

        VStack(alignment: .leading, spacing: 0) {
            Text(step.note ?? "Swim").font(.subheadline).foregroundStyle(Color.mute)
            ScreenTitle(text: "Pool").padding(.top, 2)
            Text(intro)
                .font(.subheadline).foregroundStyle(Color.mute)
                .padding(.top, 6)
            if let change = step.change {
                Text(change)
                    .font(.subheadline).foregroundStyle(Color.ink)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) { Rectangle().fill(Color.swim).frame(width: 3) }
                    .padding(.top, 12)
            }

            if !blocks.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(blocks.enumerated()), id: \.element.id) { i, block in
                        if i > 0 { Divider().overlay(Color.line) }
                        row(block)
                            .padding(.vertical, 14)
                    }
                }
                .card()
                .padding(.top, 16)
            }

            if let css = model.css {
                Text("Your CSS from these tests: \(SwimPace.format(css)) per 100 m. CSS sets use this pace.")
                    .font(.subheadline).foregroundStyle(Color.ink)
                    .padding(.top, 12)
            }

            Group {
                if blocks.isEmpty {
                    Button("Add a swim") { add() }.buttonStyle(.primary)
                } else {
                    Button("Add another set") { add() }.buttonStyle(.secondary)
                }
            }
            .padding(.top, 16)

            if !extras.isEmpty {
                SectionTitle(text: blocks.isEmpty ? "This swim" : "Also swum")
                VStack(spacing: 0) {
                    ForEach(Array(extras.enumerated()), id: \.element.id) { i, swim in
                        if i > 0 { Divider().overlay(Color.line) }
                        Button { edit(swim, block: nil) } label: { SwimLogRow(swim: swim) }
                            .buttonStyle(.plain)
                            .padding(.vertical, 10)
                    }
                }
                .card()
                Text(blocks.isEmpty ? "Tap a set to change it. The total counts toward your week." : "Tap a set to change it.")
                    .font(.footnote).foregroundStyle(Color.mute)
                    .padding(.top, 8)
            }
        }
        .sensoryFeedback(.success, trigger: ticked)
        .sheet(item: $editing) { e in
            SwimEditorSheet(title: e.title, value: e.draft, asksForTime: e.asksForTime,
                            onSave: { draft in
                                model.saveSwim(draft, block: e.block, existing: e.existing)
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
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(set.role.label).font(.caption.weight(.semibold)).foregroundStyle(Color.mute)
                        Text(set.summary.prefix(1).uppercased() + set.summary.dropFirst())
                            .font(.title3.weight(.semibold)).foregroundStyle(Color.ink)
                        if let drill { Text(drill.name).font(.subheadline).foregroundStyle(Color.ink) }
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 4)
                    if logged != nil {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2).foregroundStyle(Color.good)
                            .accessibilityLabel("Done")
                    }
                }

                if let drill {
                    Button(openDrill == block.id ? "Hide how it's done" : "How it's done") {
                        withAnimation(.snappy) { openDrill = openDrill == block.id ? nil : block.id }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentText)
                    .frame(minHeight: 44)
                    if openDrill == block.id {
                        SwimDrillCard(drill: drill)
                            .padding(12)
                            .background(Color.tint, in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
                    }
                }

                if let logged {
                    Text("Done: \(logged.line).").font(.subheadline).foregroundStyle(Color.mute)
                    Button("Change") { edit(logged, block: block) }
                        .buttonStyle(.secondary)
                } else if set.role == .test {
                    Button("Enter time") {
                        editing = Editing(title: "\(set.distanceM) m test", block: block, existing: nil,
                                          draft: SwimDraft(set), asksForTime: true)
                    }
                    .buttonStyle(.primary)
                } else {
                    buttons {
                        Button("Done as planned") {
                            model.logSwimAsPlanned(block)
                            ticked += 1
                        }
                        .buttonStyle(.primary)
                        Button("Change") {
                            editing = Editing(title: set.role.label, block: block, existing: nil, draft: SwimDraft(set))
                        }
                        .buttonStyle(.secondary)
                        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 120)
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
