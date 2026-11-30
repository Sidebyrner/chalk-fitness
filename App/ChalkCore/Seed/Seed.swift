import Foundation
import SwiftData
import ChalkKit

/// First-launch data: the exercise library, a five-day split, the minimum workout
/// and the shoulder prehab track. Claude replaces the plan through MCP from Phase 3;
/// until then this is the plan.
///
/// Loads are left empty on purpose: the first session asks for them, and from then
/// on progression suggests them.
@MainActor
enum Seed {
    static func runIfNeeded(_ context: ModelContext, now: Date = .now) {
        let existing = (try? context.fetchCount(FetchDescriptor<Plan>())) ?? 0
        guard existing == 0 else { return }
        var builder = Builder(context: context)
        builder.build(now: now)
        try? context.save()
    }

    struct Builder {
        let context: ModelContext
        var byName: [String: Exercise] = [:]

        mutating func build(now: Date) {
            library()
            context.insert(AppSettings())

            let calendar = WeekMath.calendar()
            let plan = Plan(name: "Base block", goal: "Consistency, climbing progression, strength",
                            startDate: WeekMath.weekStart(for: now, calendar: calendar))
            context.insert(plan)
            let week = PlanWeek(planId: plan.id, index: 0, focus: "Five days: three lifts, two climbs")
            context.insert(week)

            upperPull(week.id)
            limitClimb(week.id)
            lower(week.id)
            volumeClimb(week.id)
            upperPush(week.id)
            minimum(week.id)
            prehab()
        }

        // MARK: Library

        private mutating func add(_ name: String, _ category: ExerciseCategory, equipment: String = "",
                                  muscles: [String] = [], risk: ShoulderRisk = .none, note: String = "",
                                  measure: Measure = .reps, increment: Double = 5, cue: String = "") {
            let exercise = Exercise(name: name, category: category, equipment: equipment, muscleGroups: muscles,
                                    shoulderRisk: risk, cautionNote: note, measure: measure, defaultIncrement: increment, cue: cue)
            context.insert(exercise)
            byName[name] = exercise
        }

        private func subs(_ name: String, _ substitutes: [String]) {
            byName[name]?.substitutionIds = substitutes.compactMap { byName[$0]?.id }
        }

        private func id(_ name: String) -> UUID {
            guard let exercise = byName[name] else { fatalError("Seed references unknown exercise \(name)") }
            return exercise.id
        }

        private mutating func library() {
            // Pull
            add("Weighted pull-up", .climbStrength, equipment: "Pull-up bar, belt", muscles: ["lats", "biceps"],
                cue: "Weight is added load. Full hang at the bottom, shoulders set before you pull.")
            add("Chest-supported row", .lift, equipment: "Bench, dumbbells", muscles: ["upper back"])
            add("Lat pulldown, neutral grip", .lift, equipment: "Cable", muscles: ["lats"])
            add("Wide-grip pulldown", .lift, equipment: "Cable", muscles: ["lats"], risk: .caution,
                note: "Wide grip loads the AC joint at the top. Try a neutral grip.")
            add("Hammer curl", .lift, equipment: "Dumbbells", muscles: ["biceps", "forearms"], increment: 2.5)

            // Push
            add("Overhead press", .lift, equipment: "Barbell", muscles: ["shoulders", "triceps"], risk: .caution,
                note: "Heavy overhead pressing is hard on an AC joint. Try landmine press.")
            add("Landmine press", .lift, equipment: "Landmine", muscles: ["shoulders", "chest"])
            add("Incline dumbbell press", .lift, equipment: "Bench, dumbbells", muscles: ["chest", "shoulders"])
            add("Dips", .lift, equipment: "Dip bars", muscles: ["chest", "triceps"], risk: .caution,
                note: "Deep dips load the AC joint. Try close-grip push-ups or a cable press.")
            add("Close-grip push-up", .lift, muscles: ["triceps", "chest"], increment: 0)
            add("Cable chest press", .lift, equipment: "Cable", muscles: ["chest"])
            add("Cable lateral raise", .lift, equipment: "Cable", muscles: ["shoulders"], increment: 2.5)
            add("Triceps pushdown", .lift, equipment: "Cable", muscles: ["triceps"], increment: 2.5)
            add("Push-up", .lift, muscles: ["chest", "triceps"], increment: 0)

            // Lower and trunk
            add("Back squat", .lift, equipment: "Barbell", muscles: ["quads", "glutes"], risk: .caution,
                note: "A low bar position strains the shoulder. Try a safety-bar or front squat.")
            add("Safety-bar squat", .lift, equipment: "Safety squat bar", muscles: ["quads", "glutes"])
            add("Romanian deadlift", .lift, equipment: "Barbell", muscles: ["hamstrings", "glutes"])
            add("Bulgarian split squat", .lift, equipment: "Dumbbells", muscles: ["quads", "glutes"], increment: 2.5)
            add("Hanging knee raise", .lift, equipment: "Pull-up bar", muscles: ["abs"], increment: 0)
            add("Pallof press", .lift, equipment: "Cable", muscles: ["obliques"], increment: 2.5)

            // Shoulder accessories and prehab
            add("Face pull", .prehab, equipment: "Cable, rope", muscles: ["rear delts", "rotator cuff"], increment: 2.5)
            add("Cable external rotation", .prehab, equipment: "Cable", muscles: ["rotator cuff"], increment: 2.5)
            add("Side-lying external rotation", .prehab, equipment: "Light dumbbell", muscles: ["rotator cuff"], increment: 2.5)
            add("Band pull-apart", .prehab, equipment: "Band", muscles: ["rear delts"], increment: 0)
            add("Scapular push-up", .prehab, muscles: ["serratus"], increment: 0)
            add("Scapular pull-up", .prehab, equipment: "Pull-up bar", muscles: ["lower traps"], increment: 0)
            add("Prone Y raise", .prehab, equipment: "Bench, light plates", muscles: ["lower traps"], increment: 2.5)
            add("Isometric external rotation hold", .prehab, equipment: "Band", muscles: ["rotator cuff"], measure: .seconds, increment: 0)
            add("Half-kneeling landmine press", .prehab, equipment: "Landmine", muscles: ["shoulders", "serratus"], increment: 2.5)
            add("Bottoms-up kettlebell carry", .prehab, equipment: "Kettlebell", muscles: ["rotator cuff"], measure: .seconds, increment: 4)

            // Mobility
            add("Thoracic opener", .mobility, measure: .seconds, increment: 0)
            add("Dead hang", .mobility, equipment: "Pull-up bar", measure: .seconds, increment: 0)
            add("Hip flexor stretch", .mobility, measure: .seconds, increment: 0)

            // Climbing strength
            add("Campus ladder", .climbStrength, equipment: "Campus board", muscles: ["fingers", "lats"], increment: 0,
                cue: "Log reps as rungs reached on the top move.")

            subs("Overhead press", ["Landmine press", "Half-kneeling landmine press"])
            subs("Dips", ["Close-grip push-up", "Cable chest press"])
            subs("Wide-grip pulldown", ["Lat pulldown, neutral grip"])
            subs("Back squat", ["Safety-bar squat"])
        }

        // MARK: Sessions

        private func session(_ weekId: UUID, day: Int?, _ name: String, detail: String, kind: SessionKind,
                             intensity: Intensity, priority: Int, minutes: Int, shoulder: Bool = false,
                             fingers: Bool = false, place: String) -> PlannedSession {
            let s = PlannedSession(weekId: weekId, dayOffset: day, order: day ?? 99, name: name, detail: detail,
                                   kind: kind, intensity: intensity, priority: priority, estimatedMinutes: minutes,
                                   stressesShoulder: shoulder, stressesFingers: fingers, place: place)
            context.insert(s)
            return s
        }

        private func block(_ session: PlannedSession, _ order: Int, _ type: BlockType, notes: String = "") -> PlannedBlock {
            let b = PlannedBlock(sessionId: session.id, order: order, type: type, notes: notes)
            context.insert(b)
            return b
        }

        private func ex(_ block: PlannedBlock, _ order: Int, _ name: String, sets: Int, reps: ClosedRange<Int>,
                        rpe: Double? = nil, rest: Int = 90, progression: ProgressionType = .doubleProgression) {
            context.insert(PlannedExercise(blockId: block.id, order: order, exerciseId: id(name), sets: sets,
                                           repMin: reps.lowerBound, repMax: reps.upperBound, rpeTarget: rpe,
                                           restSeconds: rest, progression: progression))
        }

        private func upperPull(_ weekId: UUID) {
            let s = session(weekId, day: 0, "Upper pull", detail: "with shoulder work", kind: .lift, intensity: .hard,
                            priority: 1, minutes: 55, shoulder: true, place: "Commercial gym")
            let main = block(s, 0, .mainLift)
            ex(main, 0, "Weighted pull-up", sets: 3, reps: 5...7, rpe: 8, rest: 150)
            ex(main, 1, "Overhead press", sets: 3, reps: 6...8, rpe: 8, rest: 150)
            let acc = block(s, 1, .accessory)
            ex(acc, 0, "Chest-supported row", sets: 3, reps: 8...10, rpe: 8)
            ex(acc, 1, "Hammer curl", sets: 2, reps: 10...12, rest: 60)
            let sh = block(s, 2, .shoulderAccessory)
            ex(sh, 0, "Face pull", sets: 3, reps: 12...15, rest: 60)
            ex(sh, 1, "Cable external rotation", sets: 3, reps: 12...15, rest: 60)
        }

        private func limitClimb(_ weekId: UUID) {
            let s = session(weekId, day: 1, "Limit climbing", detail: "boulders and hangboard", kind: .climb,
                            intensity: .hard, priority: 1, minutes: 100, fingers: true, place: "Climbing gym")
            let warm = block(s, 0, .warmup, notes: "15 minutes of easy climbing, building to two grades under max.")
            ex(warm, 0, "Scapular pull-up", sets: 2, reps: 8...10, rest: 60, progression: .none)
            let hang = block(s, 1, .hangboard, notes: "Fresh fingers: hang before you project.")
            hang.edgeMm = 20
            hang.gripRaw = Grip.halfCrimp.rawValue
            hang.loadLb = 0
            hang.hangSeconds = 7
            hang.restSeconds = 3
            hang.reps = 6
            hang.sets = 4
            hang.setRestSeconds = 180
            let limit = block(s, 2, .limitBoulder, notes: "Four to six problems at or near your max. Rest three minutes or more between goes.")
            limit.targetGrade = "V5"
            limit.targetMinutes = 45
            let cool = block(s, 3, .cooldown)
            ex(cool, 0, "Push-up", sets: 2, reps: 10...15, rest: 60)
            ex(cool, 1, "Band pull-apart", sets: 2, reps: 15...20, rest: 45, progression: .none)
        }

        private func lower(_ weekId: UUID) {
            let s = session(weekId, day: 3, "Lower body", detail: "and prehab", kind: .lift, intensity: .moderate,
                            priority: 2, minutes: 55, place: "Commercial gym")
            let main = block(s, 0, .mainLift)
            ex(main, 0, "Safety-bar squat", sets: 3, reps: 5...7, rpe: 8, rest: 180)
            ex(main, 1, "Romanian deadlift", sets: 3, reps: 6...8, rpe: 8, rest: 150)
            let acc = block(s, 1, .accessory)
            ex(acc, 0, "Bulgarian split squat", sets: 3, reps: 8...10, rpe: 8)
            ex(acc, 1, "Hanging knee raise", sets: 3, reps: 10...15, rest: 60)
            let sh = block(s, 2, .shoulderAccessory)
            ex(sh, 0, "Prone Y raise", sets: 3, reps: 10...12, rest: 60)
            ex(sh, 1, "Half-kneeling landmine press", sets: 3, reps: 8...10, rest: 60)
        }

        private func volumeClimb(_ weekId: UUID) {
            let s = session(weekId, day: 4, "Volume climbing", detail: "routes and mileage", kind: .climb,
                            intensity: .moderate, priority: 2, minutes: 90, fingers: true, place: "Climbing gym")
            let warm = block(s, 0, .warmup, notes: "Easy traversing, then two or three easy routes.")
            ex(warm, 0, "Scapular pull-up", sets: 2, reps: 8...10, rest: 60, progression: .none)
            let routes = block(s, 1, .routes, notes: "Eight to ten routes two grades under your max. Climb smooth, rest little.")
            routes.targetGrade = "5.10c"
            routes.targetMinutes = 50
            let volume = block(s, 2, .volume, notes: "Boulder mileage, flash-level problems.")
            volume.targetGrade = "V3"
            volume.targetMinutes = 20
            let campus = block(s, 3, .campus)
            ex(campus, 0, "Weighted pull-up", sets: 3, reps: 3...5, rpe: 7, rest: 150, progression: .none)
        }

        private func upperPush(_ weekId: UUID) {
            let s = session(weekId, day: 5, "Upper push", detail: "shoulder-safe", kind: .lift, intensity: .hard,
                            priority: 2, minutes: 55, shoulder: true, place: "Commercial gym")
            let main = block(s, 0, .mainLift)
            ex(main, 0, "Incline dumbbell press", sets: 3, reps: 8...10, rpe: 8, rest: 150)
            ex(main, 1, "Landmine press", sets: 3, reps: 8...10, rpe: 8, rest: 120)
            let acc = block(s, 1, .accessory)
            ex(acc, 0, "Dips", sets: 3, reps: 8...12, rpe: 8)
            ex(acc, 1, "Cable lateral raise", sets: 3, reps: 12...15, rest: 60)
            ex(acc, 2, "Triceps pushdown", sets: 2, reps: 10...12, rest: 60)
            let sh = block(s, 2, .shoulderAccessory)
            ex(sh, 0, "Scapular push-up", sets: 2, reps: 10...12, rest: 45, progression: .none)
            ex(sh, 1, "Side-lying external rotation", sets: 2, reps: 12...15, rest: 45)
        }

        private func minimum(_ weekId: UUID) {
            let s = session(weekId, day: nil, "The 12 minute version", detail: "shoulder prehab and mobility",
                            kind: .minimum, intensity: .easy, priority: 3, minutes: 12, place: "Anywhere")
            let b = block(s, 0, .shoulderAccessory)
            ex(b, 0, "Band pull-apart", sets: 2, reps: 15...15, rest: 30, progression: .none)
            ex(b, 1, "Scapular push-up", sets: 2, reps: 12...12, rest: 30, progression: .none)
            ex(b, 2, "Side-lying external rotation", sets: 2, reps: 12...12, rest: 30, progression: .none)
            let m = block(s, 1, .cooldown)
            ex(m, 0, "Dead hang", sets: 2, reps: 30...30, rest: 30, progression: .none)
            ex(m, 1, "Thoracic opener", sets: 1, reps: 120...120, rest: 0, progression: .none)
        }

        // MARK: Prehab track

        private func prehab() {
            // Pain-free but weak: start at the loading stage (index 1).
            let track = PrehabTrack(name: "Shoulder", currentStageIndex: 1)
            context.insert(track)
            func item(_ name: String, _ sets: Int, _ amount: Int) -> PrehabItem {
                PrehabItem(exerciseId: id(name), sets: sets, amount: amount)
            }
            let stages: [(String, [PrehabItem])] = [
                ("Control", [item("Isometric external rotation hold", 3, 30), item("Scapular push-up", 2, 12), item("Band pull-apart", 2, 15)]),
                ("Load", [item("Side-lying external rotation", 3, 12), item("Prone Y raise", 3, 10), item("Face pull", 3, 15)]),
                ("Strength", [item("Cable external rotation", 3, 10), item("Half-kneeling landmine press", 3, 8), item("Scapular pull-up", 3, 8)]),
                ("Capacity", [item("Bottoms-up kettlebell carry", 3, 40), item("Landmine press", 3, 8), item("Dead hang", 3, 30)])
            ]
            for (index, stage) in stages.enumerated() {
                context.insert(PrehabStage(trackId: track.id, index: index, name: stage.0, items: stage.1))
            }
        }
    }
}
