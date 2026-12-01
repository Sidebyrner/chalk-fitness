import SwiftUI
import ChalkKit

// Small pieces the plan builder's screens share.

extension Store {
    /// A binding that writes straight to a synced record, bumps `updatedAt` and saves.
    func binding<M: Syncable, V: Equatable>(_ record: M, _ keyPath: ReferenceWritableKeyPath<M, V>) -> Binding<V> {
        Binding(
            get: { record[keyPath: keyPath] },
            set: { value in
                guard record[keyPath: keyPath] != value else { return }
                record[keyPath: keyPath] = value
                touch(record)
            })
    }
}

enum PlanText {
    /// 0 Monday to 6 Sunday.
    static func weekday(_ offset: Int, short: Bool = false) -> String {
        let calendar = Calendar.current
        let symbols = short ? calendar.shortWeekdaySymbols : calendar.weekdaySymbols
        return symbols[(offset + 1) % 7]
    }

    static func intensity(_ value: Intensity) -> String {
        switch value {
        case .hard: "Hard"
        case .moderate: "Moderate"
        case .easy: "Easy"
        }
    }

    static let progressions: [ProgressionType] = [.overload, .doubleProgression, .linear, .rpeAutoregulated, .hangLoadStep, .prehabStage, .none]

    static func progression(_ value: ProgressionType) -> String {
        switch value {
        case .overload: "Same reps, add load"
        case .doubleProgression: "Add reps, then load"
        case .linear: "Add load each session"
        case .rpeAutoregulated: "Load by RPE"
        case .hangLoadStep: "Hang load steps"
        case .prehabStage: "Follows the prehab stage"
        case .none: "Stays the same"
        }
    }

    /// "3 × 8 to 10, RPE 8" or "2 × 30 sec".
    static func prescription(_ planned: PlannedExercise, _ exercise: Exercise?) -> String {
        let amount = exercise?.measure == .seconds
            ? (planned.repMin == planned.repMax ? Format.duration(seconds: planned.repMin)
                : "\(Format.duration(seconds: planned.repMin)) to \(Format.duration(seconds: planned.repMax))")
            : Format.range(planned.repMin, planned.repMax)
        let rpe = planned.rpeTarget.map { ", RPE \(Format.rpe($0))" } ?? ""
        return "\(planned.sets) × \(amount)\(rpe)"
    }

    static func sessionLine(_ session: PlannedSession) -> String {
        let parts = [session.detail, Format.minutes(session.estimatedMinutes), session.place.lowercased()].filter { !$0.isEmpty }
        let text = parts.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
