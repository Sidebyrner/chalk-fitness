import SwiftUI
import ChalkKit

// What opens under a row in the session builder. Every change saves straight away,
// through `edit`, so the session's length and flags follow along.

/// Sets, reps or seconds, effort, rest and progression for one move: the common choices
/// as pills, and a stepper you can type into for anything else.
struct MoveTray: View {
    let planned: PlannedExercise
    let exercise: Exercise?
    /// Runs a change to the move and saves it.
    let edit: (() -> Void) -> Void
    let duplicate: () -> Void
    let remove: () -> Void

    private var timed: Bool { exercise?.measure == .seconds }

    /// Common rep ranges, from strength to endurance.
    private static let repRanges: [ClosedRange<Int>] = [3...5, 5...5, 6...8, 8...10, 10...12, 12...15, 15...20]
    private static let holds: [Int] = [20, 30, 45, 60, 90]
    private static let rests: [Int] = [45, 60, 90, 120, 180]
    private static let efforts: [Double?] = [nil, 6, 7, 7.5, 8, 8.5, 9]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let exercise, exercise.shoulderRisk != .none {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    ShoulderChip()
                    Text(exercise.cautionNote.isEmpty ? "Hard on an AC joint. A pain check-in of 3 or more swaps it for 7 days."
                         : "\(exercise.cautionNote) A pain check-in of 3 or more swaps it for 7 days.")
                        .font(.footnote)
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            TrayStepper(title: "Sets", value: binding(\.sets), range: 1...10)

            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: timed ? "Hold" : "Reps")
                if timed {
                    TrayPills(options: Self.holds, selection: planned.repMin == planned.repMax ? planned.repMin : nil,
                              label: { Format.duration(seconds: $0) }) { value in
                        edit { planned.repMin = value; planned.repMax = value }
                    }
                } else {
                    TrayPills(options: Self.repRanges, selection: planned.repMin...planned.repMax,
                              label: { Format.range($0.lowerBound, $0.upperBound) }) { range in
                        edit { planned.repMin = range.lowerBound; planned.repMax = range.upperBound }
                    }
                }
                TrayStepper(title: timed ? "From" : "At least", value: Binding(
                    get: { planned.repMin },
                    set: { value in edit { planned.repMin = value; planned.repMax = max(planned.repMax, value) } }),
                            range: 1...600, step: timed ? 5 : 1, format: timed ? { Format.duration(seconds: $0) } : nil)
                TrayStepper(title: timed ? "Up to" : "Up to", value: Binding(
                    get: { planned.repMax },
                    set: { value in edit { planned.repMax = max(value, planned.repMin) } }),
                            range: 1...600, step: timed ? 5 : 1, format: timed ? { Format.duration(seconds: $0) } : nil)
            }

            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Effort, as RPE", trailing: planned.rpeTarget.map(Self.inTheTank))
                TrayPills(options: Self.efforts, selection: Self.efforts.contains(planned.rpeTarget) ? planned.rpeTarget : .some(-1),
                          label: { $0.map { Format.rpe($0) } ?? "No target" }) { value in
                    edit { planned.rpeTarget = value }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Rest between sets")
                TrayPills(options: Self.rests, selection: planned.restSeconds,
                          label: { Format.duration(seconds: $0) }) { value in
                    edit { planned.restSeconds = value }
                }
                TrayStepper(title: "Exactly", value: binding(\.restSeconds), range: 0...600, step: 15,
                            format: { Format.duration(seconds: $0) })
            }

            HStack {
                Text("Next time").font(.subheadline.weight(.medium)).foregroundStyle(Color.ink)
                Spacer(minLength: 8)
                Picker("Next time", selection: Binding(
                    get: { planned.progression },
                    set: { value in edit { planned.progressionRaw = value.rawValue } })) {
                    ForEach(PlanText.progressions, id: \.self) { Text(PlanText.progression($0)).tag($0) }
                }
                .labelsHidden()
                .tint(Color.accentText)
            }
            .touchHeight()

            HStack(spacing: 10) {
                Button(action: duplicate) {
                    Label("Duplicate", systemImage: "plus.square.on.square")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.ink)
                .background(Color.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button(role: .destructive, action: remove) {
                    Label("Remove", systemImage: "trash")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.bad)
                .background(Color.badTint.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    /// RPE 8 is "2 reps in the tank"; 7.5 is "2 to 3".
    static func inTheTank(_ rpe: Double) -> String {
        let left = max(0, 10 - rpe)
        let low = Int(left.rounded(.down)), high = Int(left.rounded(.up))
        if low == high { return low == 0 ? "Nothing left in the tank" : "\(low) \(low == 1 ? "rep" : "reps") in the tank" }
        return "\(low) to \(high) reps in the tank"
    }

    private func binding(_ keyPath: ReferenceWritableKeyPath<PlannedExercise, Int>) -> Binding<Int> {
        Binding(get: { planned[keyPath: keyPath] },
                set: { value in edit { planned[keyPath: keyPath] = value } })
    }
}

/// A session's day, kind, effort, length, place and flags. Kind, place, length and flags
/// follow what's in the session until you change them here.
struct SessionDetailsTray: View {
    let session: PlannedSession
    /// The day it is on, or would be on once it has something in it.
    let day: Int?
    let derived: DerivedDetails?
    let setDay: (Int?) -> Void
    let edit: (() -> Void) -> Void

    private static let places = ["Commercial gym", "Climbing gym", "Pool", "Home", "Anywhere"]
    /// The minimum workout has no day and is always the minimum.
    private var isMinimum: Bool { session.kind == .minimum }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !isMinimum { dayAndKind }


            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "How hard")
                TrayPills(options: Intensity.allCases, selection: session.intensity,
                          label: { PlanText.intensity($0) }) { value in edit { session.intensityRaw = value.rawValue } }
            }

            VStack(alignment: .leading, spacing: 4) {
                TrayStepper(title: "Length", value: Binding(
                    get: { session.estimatedMinutes },
                    set: { value in edit { session.estimatedMinutes = value } }),
                            range: 5...240, step: 5, format: { Format.minutes($0) })
                if let derived {
                    Text(session.estimatedMinutes == derived.minutes
                         ? "About \(Format.minutes(derived.minutes)) by what's in it. It follows as you add or change things."
                         : "What's in it comes to about \(Format.minutes(derived.minutes)).")
                        .font(.footnote).foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Place", trailing: followNote(session.place == derived?.place))
                let places = Self.places.contains(session.place) || session.place.isEmpty
                    ? Self.places : Self.places + [session.place]
                TrayPills(options: places, selection: session.place, label: { $0 }) { value in
                    edit { session.place = value }
                }
            }

            VStack(spacing: 0) {
                Toggle("Hard on the shoulder", isOn: Binding(
                    get: { session.stressesShoulder },
                    set: { value in edit { session.stressesShoulder = value } }))
                    .touchHeight()
                Toggle("Hard on the fingers", isOn: Binding(
                    get: { session.stressesFingers },
                    set: { value in edit { session.stressesFingers = value } }))
                    .touchHeight()
            }
            .font(.subheadline.weight(.medium))
            .tint(Color.accent)
        }
    }

    private var dayAndKind: some View {
        Group {
            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Day")
                TrayPills(options: Array(-1...6), selection: day ?? -1,
                          label: { $0 < 0 ? "Not on a day" : PlanText.weekday($0, short: true) }) { value in
                    setDay(value < 0 ? nil : value)
                }
                Text("A session already on that day swaps to this one's old day.")
                    .font(.footnote).foregroundStyle(Color.mute)
            }

            VStack(alignment: .leading, spacing: 8) {
                TrayLabel(text: "Kind", trailing: followNote(session.kind == derived?.kind))
                TrayPills(options: [SessionKind.lift, .climb, .swim, .prehab], selection: session.kind,
                          label: { $0.label }) { value in edit { session.kindRaw = value.rawValue } }
            }
        }
    }

    private func followNote(_ follows: Bool) -> String? {
        derived == nil ? nil : follows ? "From what's in it" : "Set by you"
    }
}
