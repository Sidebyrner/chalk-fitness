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
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 14) {
                        MoveThumbnail(pattern: exercise.pattern, name: exercise.name, muscles: exercise.muscleGroups, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(exercise.name)
                                .font(.sessionTitle)
                                .tracking(-0.4)
                                .foregroundStyle(Color.ink)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                        }
                    }
                    .padding(.bottom, 22)

                    if exercise.takesWeight || value.weight != 0 {
                        WeightPicker(weight: $value.weight, tool: exercise.loadTool,
                                     step: PlateMath.step(increment: exercise.defaultIncrement),
                                     bodyweight: exercise.isBodyweight, lastWeight: lastWeight)
                            .padding(.bottom, 24)
                    }
                    VStack(spacing: 0) {
                        BigStepper(value: "\(value.reps)", caption: exercise.measure == .seconds ? "Seconds" : "Reps",
                                   decrement: { value.reps = max(0, value.reps - repStep) }, increment: { value.reps += repStep },
                                   decrementLabel: "Fewer", incrementLabel: "More")
                            .padding(.vertical, 6)
                        Rectangle().fill(Color.line).frame(height: 1).padding(.vertical, 8)
                        BigStepper(value: Format.rpe(value.rpe), caption: "RPE",
                                   decrement: { value.rpe = max(5, (value.rpe ?? 8) - 0.5) },
                                   increment: { value.rpe = min(10, (value.rpe ?? 7) + 0.5) },
                                   decrementLabel: "Lower RPE", incrementLabel: "Higher RPE")
                            .padding(.vertical, 6)
                    }
                    .card(padding: 14)
                }
                .padding(Metrics.margin)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 2) {
                    Button("Save") { onSave(value); dismiss() }
                        .buttonStyle(.primary)
                    if let onDelete {
                        Button("Remove this set", role: .destructive) { onDelete(); dismiss() }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.bad)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .background {
                    // Paper that fades in over the scrolling content, so the button floats.
                    LinearGradient(stops: [.init(color: Color.paper.opacity(0), location: 0),
                                           .init(color: Color.paper, location: 0.3)],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                }
            }
            .navigationTitle("")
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
