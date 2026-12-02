import SwiftUI
import ChalkKit

// Rows and sheets shared by live logging and the log editor, so History works
// on the Mac without the live logger.

/// A pending set in the live logger, prefilled from progression.
struct SetDraft: Equatable {
    var weight: Double
    var reps: Int
    var rpe: Double?
}

struct ClimbRow: View {
    let climb: ClimbLog

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(climb.gradeLabel) \(climb.discipline.label.lowercased())")
                    .font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                Text("\(climb.attempts) attempt\(climb.attempts == 1 ? "" : "s")")
                    .font(.footnote).foregroundStyle(Color.mute)
            }
            Spacer()
            Chip(text: climb.sendStyle.label, tone: climb.sent ? .good : .neutral)
        }
        .accessibilityElement(children: .combine)
    }
}

struct SetEditorSheet: View {
    let exercise: Exercise
    @State var value: SetDraft
    /// Last time's working weight, offered as a one-tap jump.
    var lastWeight: Double?
    let onSave: (SetDraft) -> Void
    var onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    if exercise.takesWeight || value.weight != 0 {
                        WeightPicker(weight: $value.weight, tool: exercise.loadTool,
                                     step: PlateMath.step(increment: exercise.defaultIncrement),
                                     bodyweight: exercise.isBodyweight, lastWeight: lastWeight)
                        Divider().overlay(Color.line)
                    }
                    BigStepper(value: "\(value.reps)", caption: exercise.measure == .seconds ? "Seconds" : "Reps",
                               decrement: { value.reps = max(0, value.reps - repStep) }, increment: { value.reps += repStep },
                               decrementLabel: "Fewer", incrementLabel: "More")
                    BigStepper(value: Format.rpe(value.rpe), caption: "RPE",
                               decrement: { value.rpe = max(5, (value.rpe ?? 8) - 0.5) },
                               increment: { value.rpe = min(10, (value.rpe ?? 7) + 0.5) },
                               decrementLabel: "Lower RPE", incrementLabel: "Higher RPE")
                }
                .padding(Metrics.margin)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 4) {
                    Button("Save") { onSave(value); dismiss() }
                        .buttonStyle(.primary)
                    if let onDelete {
                        Button("Remove this set", role: .destructive) { onDelete(); dismiss() }
                            .foregroundStyle(Color.bad)
                            .frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 8)
                .background(Color.paper)
            }
            .navigationTitle(exercise.name)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .screenBackground()
        }
        .presentationDetents(exercise.takesWeight || value.weight != 0 ? [.large] : [.medium, .large])
    }

    private var repStep: Int { exercise.measure == .seconds ? 5 : 1 }
}
