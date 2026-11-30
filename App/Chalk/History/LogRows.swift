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
    let onSave: (SetDraft) -> Void
    var onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                BigStepper(value: Format.load(value.weight, bodyweight: exercise.isBodyweight), caption: exercise.isBodyweight ? "Added load" : "Weight",
                           decrement: { value.weight -= weightStep }, increment: { value.weight += weightStep },
                           decrementLabel: "Less weight", incrementLabel: "More weight")
                HStack {
                    Text("Or type it").font(.subheadline).foregroundStyle(Color.mute)
                    Spacer()
                    TextField("0", value: $value.weight, format: .number)
                        .decimalKeyboard()
                        .multilineTextAlignment(.trailing)
                        .font(.body.monospacedDigit())
                        .frame(width: 90)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 40)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Text("lb").foregroundStyle(Color.mute)
                }
                .padding(.top, -10)
                BigStepper(value: "\(value.reps)", caption: exercise.measure == .seconds ? "Seconds" : "Reps",
                           decrement: { value.reps = max(0, value.reps - repStep) }, increment: { value.reps += repStep },
                           decrementLabel: "Fewer", incrementLabel: "More")
                BigStepper(value: Format.rpe(value.rpe), caption: "RPE",
                           decrement: { value.rpe = max(5, (value.rpe ?? 8) - 0.5) },
                           increment: { value.rpe = min(10, (value.rpe ?? 7) + 0.5) },
                           decrementLabel: "Lower RPE", incrementLabel: "Higher RPE")
                Spacer()
                Button("Save") { onSave(value); dismiss() }
                    .buttonStyle(.primary)
                if let onDelete {
                    Button("Remove this set", role: .destructive) { onDelete(); dismiss() }
                        .foregroundStyle(Color.bad)
                        .frame(minHeight: 44)
                }
            }
            .padding(Metrics.margin)
            .navigationTitle(exercise.name)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .screenBackground()
        }
        .presentationDetents([.medium, .large])
    }

    private var weightStep: Double { exercise.defaultIncrement > 0 ? exercise.defaultIncrement : 5 }
    private var repStep: Int { exercise.measure == .seconds ? 5 : 1 }
}
