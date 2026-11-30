import Foundation
import ChalkKit

/// A starting week to build from when Claude is not writing the plan.
enum PlanTemplate: String, CaseIterable, Identifiable, Sendable {
    case fiveDay, fourDay, threeDay

    var id: String { rawValue }

    var name: String {
        switch self {
        case .fiveDay: "Five days"
        case .fourDay: "Four days"
        case .threeDay: "Three days"
        }
    }

    /// One line on what the week is.
    var summary: String {
        switch self {
        case .fiveDay: "Three lifts and two climbs. The split you started with."
        case .fourDay: "Two lifts and two climbs, upper body in one session."
        case .threeDay: "Two climbs and one full-body lift."
        }
    }

    var dayCount: Int { sessions.count }

    /// Days suggested when the template is picked, 0 Monday to 6 Sunday.
    var defaultWeekdays: [Int] {
        switch self {
        case .fiveDay: [0, 1, 3, 4, 5]
        case .fourDay: [0, 1, 3, 4]
        case .threeDay: [0, 2, 4]
        }
    }

    var planName: String {
        switch self {
        case .fiveDay: "Five-day block"
        case .fourDay: "Four-day block"
        case .threeDay: "Three-day block"
        }
    }

    var focus: String {
        switch self {
        case .fiveDay: "Five days: three lifts, two climbs"
        case .fourDay: "Four days: two lifts, two climbs"
        case .threeDay: "Three days: one lift, two climbs"
        }
    }

    /// Training sessions in the order they fill the chosen days. Hard finger days sit
    /// apart in the order, so any choice of days keeps at least 48 hours between them
    /// within the week (across the weekend it depends on the days picked).
    var sessions: [SessionDraft] {
        switch self {
        case .fiveDay: [T.upperPull, T.limitClimb, T.lower, T.volumeClimb, T.upperPush]
        case .fourDay: [T.limitClimb, T.lower, T.upperBody, T.volumeClimb]
        case .threeDay: [T.limitClimb, T.fullBody, T.volumeClimb]
        }
    }
}

/// The template conformer of `PlanAuthor`: no inference, only the week a template holds,
/// laid on the days the user trains.
struct TemplateAuthor: PlanAuthor {
    let template: PlanTemplate

    func proposeWeek(context: PlanContext) async throws -> WeekDraft {
        let days = Array(Set(context.weekdays.filter { (0...6).contains($0) })).sorted()
        guard days.count == template.dayCount else {
            throw PlanningError.wrongDayCount(needed: template.dayCount, got: days.count)
        }
        var sessions = zip(template.sessions, days).map { session, day in
            var s = session
            s.dayOffset = day
            return s
        }
        sessions.append(T.minimum)

        if !context.libraryNames.isEmpty {
            let used = sessions.flatMap { $0.blocks.flatMap { $0.exercises.map(\.name) } }
            let missing = Array(Set(used.filter { !context.libraryNames.contains($0) })).sorted()
            if !missing.isEmpty { throw PlanningError.unknownExercises(missing) }
        }

        return WeekDraft(planName: template.planName, goal: "Consistency, climbing progression, strength",
                         focus: template.focus, sessions: sessions)
    }
}

// MARK: - Sessions

/// The sessions templates are made of. The five-day ones match `Seed` exactly.
private enum T {
    typealias E = ExerciseDraft

    static let upperPull = SessionDraft(
        name: "Upper pull", detail: "with shoulder work", kind: .lift, intensity: .hard, priority: 1,
        estimatedMinutes: 55, stressesShoulder: true, place: "Commercial gym",
        blocks: [
            BlockDraft(type: .mainLift, exercises: [
                E("Weighted pull-up", sets: 3, reps: 5...7, rpe: 8, rest: 150),
                E("Overhead press", sets: 3, reps: 6...8, rpe: 8, rest: 150)
            ]),
            BlockDraft(type: .accessory, exercises: [
                E("Chest-supported row", sets: 3, reps: 8...10, rpe: 8),
                E("Hammer curl", sets: 2, reps: 10...12, rest: 60)
            ]),
            BlockDraft(type: .shoulderAccessory, exercises: [
                E("Face pull", sets: 3, reps: 12...15, rest: 60),
                E("Cable external rotation", sets: 3, reps: 12...15, rest: 60)
            ])
        ])

    static let limitClimb = SessionDraft(
        name: "Limit climbing", detail: "boulders and hangboard", kind: .climb, intensity: .hard, priority: 1,
        estimatedMinutes: 100, stressesFingers: true, place: "Climbing gym",
        blocks: [
            BlockDraft(type: .warmup, notes: "15 minutes of easy climbing, building to two grades under max.", exercises: [
                E("Scapular pull-up", sets: 2, reps: 8...10, rest: 60, progression: .none)
            ]),
            BlockDraft(type: .hangboard, notes: "Fresh fingers: hang before you project.",
                       edgeMm: 20, grip: .halfCrimp, loadLb: 0, hangSeconds: 7, restSeconds: 3, reps: 6, sets: 4,
                       setRestSeconds: 180),
            BlockDraft(type: .limitBoulder, notes: "Four to six problems at or near your max. Rest three minutes or more between goes.",
                       targetGrade: "V5", targetMinutes: 45),
            BlockDraft(type: .cooldown, exercises: [
                E("Push-up", sets: 2, reps: 10...15, rest: 60),
                E("Band pull-apart", sets: 2, reps: 15...20, rest: 45, progression: .none)
            ])
        ])

    static let lower = SessionDraft(
        name: "Lower body", detail: "and prehab", kind: .lift, intensity: .moderate, priority: 2,
        estimatedMinutes: 55, place: "Commercial gym",
        blocks: [
            BlockDraft(type: .mainLift, exercises: [
                E("Safety-bar squat", sets: 3, reps: 5...7, rpe: 8, rest: 180),
                E("Romanian deadlift", sets: 3, reps: 6...8, rpe: 8, rest: 150)
            ]),
            BlockDraft(type: .accessory, exercises: [
                E("Bulgarian split squat", sets: 3, reps: 8...10, rpe: 8),
                E("Hanging knee raise", sets: 3, reps: 10...15, rest: 60)
            ]),
            BlockDraft(type: .shoulderAccessory, exercises: [
                E("Prone Y raise", sets: 3, reps: 10...12, rest: 60),
                E("Half-kneeling landmine press", sets: 3, reps: 8...10, rest: 60)
            ])
        ])

    static let volumeClimb = SessionDraft(
        name: "Volume climbing", detail: "routes and mileage", kind: .climb, intensity: .moderate, priority: 2,
        estimatedMinutes: 90, stressesFingers: true, place: "Climbing gym",
        blocks: [
            BlockDraft(type: .warmup, notes: "Easy traversing, then two or three easy routes.", exercises: [
                E("Scapular pull-up", sets: 2, reps: 8...10, rest: 60, progression: .none)
            ]),
            BlockDraft(type: .routes, notes: "Eight to ten routes two grades under your max. Climb smooth, rest little.",
                       targetGrade: "5.10c", targetMinutes: 50),
            BlockDraft(type: .volume, notes: "Boulder mileage, flash-level problems.", targetGrade: "V3", targetMinutes: 20),
            BlockDraft(type: .campus, exercises: [
                E("Weighted pull-up", sets: 3, reps: 3...5, rpe: 7, rest: 150, progression: .none)
            ])
        ])

    static let upperPush = SessionDraft(
        name: "Upper push", detail: "shoulder-safe", kind: .lift, intensity: .hard, priority: 2,
        estimatedMinutes: 55, stressesShoulder: true, place: "Commercial gym",
        blocks: [
            BlockDraft(type: .mainLift, exercises: [
                E("Incline dumbbell press", sets: 3, reps: 8...10, rpe: 8, rest: 150),
                E("Landmine press", sets: 3, reps: 8...10, rpe: 8, rest: 120)
            ]),
            BlockDraft(type: .accessory, exercises: [
                E("Dips", sets: 3, reps: 8...12, rpe: 8),
                E("Cable lateral raise", sets: 3, reps: 12...15, rest: 60),
                E("Triceps pushdown", sets: 2, reps: 10...12, rest: 60)
            ]),
            BlockDraft(type: .shoulderAccessory, exercises: [
                E("Scapular push-up", sets: 2, reps: 10...12, rest: 45, progression: .none),
                E("Side-lying external rotation", sets: 2, reps: 12...15, rest: 45)
            ])
        ])

    /// Four days: pull and push in one session, pressing kept shoulder-safe.
    static let upperBody = SessionDraft(
        name: "Upper body", detail: "pull and push, shoulder-safe", kind: .lift, intensity: .hard, priority: 1,
        estimatedMinutes: 60, stressesShoulder: true, place: "Commercial gym",
        blocks: [
            BlockDraft(type: .mainLift, exercises: [
                E("Weighted pull-up", sets: 3, reps: 5...7, rpe: 8, rest: 150),
                E("Incline dumbbell press", sets: 3, reps: 8...10, rpe: 8, rest: 150)
            ]),
            BlockDraft(type: .accessory, exercises: [
                E("Chest-supported row", sets: 3, reps: 8...10, rpe: 8),
                E("Landmine press", sets: 2, reps: 8...10, rpe: 8, rest: 120),
                E("Cable lateral raise", sets: 2, reps: 12...15, rest: 60)
            ]),
            BlockDraft(type: .shoulderAccessory, exercises: [
                E("Face pull", sets: 3, reps: 12...15, rest: 60),
                E("Cable external rotation", sets: 3, reps: 12...15, rest: 60)
            ])
        ])

    /// Three days: the one lift covers squat, hinge, pull and press.
    static let fullBody = SessionDraft(
        name: "Full body", detail: "strength and shoulder work", kind: .lift, intensity: .hard, priority: 1,
        estimatedMinutes: 65, stressesShoulder: true, place: "Commercial gym",
        blocks: [
            BlockDraft(type: .mainLift, exercises: [
                E("Safety-bar squat", sets: 3, reps: 5...7, rpe: 8, rest: 180),
                E("Weighted pull-up", sets: 3, reps: 5...7, rpe: 8, rest: 150),
                E("Incline dumbbell press", sets: 3, reps: 8...10, rpe: 8, rest: 150)
            ]),
            BlockDraft(type: .accessory, exercises: [
                E("Romanian deadlift", sets: 2, reps: 8...10, rpe: 8, rest: 120),
                E("Chest-supported row", sets: 2, reps: 8...10, rpe: 8)
            ]),
            BlockDraft(type: .shoulderAccessory, exercises: [
                E("Face pull", sets: 3, reps: 12...15, rest: 60),
                E("Side-lying external rotation", sets: 2, reps: 12...15, rest: 45)
            ])
        ])

    static let minimum = SessionDraft(
        name: "The 12 minute version", detail: "shoulder prehab and mobility", kind: .minimum, intensity: .easy,
        priority: 3, estimatedMinutes: 12, place: "Anywhere", dayOffset: nil,
        blocks: [
            BlockDraft(type: .shoulderAccessory, exercises: [
                E("Band pull-apart", sets: 2, reps: 15...15, rest: 30, progression: .none),
                E("Scapular push-up", sets: 2, reps: 12...12, rest: 30, progression: .none),
                E("Side-lying external rotation", sets: 2, reps: 12...12, rest: 30, progression: .none)
            ]),
            BlockDraft(type: .cooldown, exercises: [
                E("Dead hang", sets: 2, reps: 30...30, rest: 30, progression: .none),
                E("Thoracic opener", sets: 1, reps: 120...120, rest: 0, progression: .none)
            ])
        ])
}
