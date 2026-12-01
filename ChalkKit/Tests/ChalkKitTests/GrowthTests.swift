import Foundation
import Testing
@testable import ChalkKit

/// Phase 8: P5 overload, B1 to B4 phases, G1 and G2 ladders (ADAPTATION.md vectors 21 to 32).
struct GrowthTests {
    let squat = Prescription(sets: 3, repMin: 5, repMax: 7, rpeTarget: 8, increment: 5, startingWeight: 135, progression: .overload)

    func session(_ reps: [Int], at weight: Double, rpe: Double? = 8, adjusted: Bool = false) -> SessionSets {
        SessionSets(sets: reps.map { LoggedSet(reps: $0, weight: weight, rpe: rpe) }, wasAdjusted: adjusted)
    }

    // MARK: P5

    // Vector 21: every set at the target reps, at the RPE target: one increment, reps hold.
    @Test func overloadAddsOneIncrementWhenTargetHit() {
        let s = Progression.suggest(history: [session([5, 5, 5], at: 185)], prescription: squat)
        #expect(s == LoadSuggestion(weight: 190, reps: 5, reason: .increase(by: 5)))
    }

    // Vector 22: beating the target by two or more reps: a bigger step, capped at 5%.
    @Test func overloadBeatingRepsStepsFurther() {
        let s = Progression.suggest(history: [session([8, 8, 8], at: 185)], prescription: squat)
        // e1RM at RPE 8 for 8 reps = 185 x (1 + 10/30) = 246.7; 5 reps at RPE 8 = 246.7 / (1 + 7/30) = 200,
        // capped at 185 x 1.05 = 194.25, rounded down to 190... which equals one step, so use a lighter set.
        #expect(s.weight >= 190 && s.weight <= 194.25)
        let light = Progression.suggest(history: [session([10, 10, 10], at: 100)], prescription: squat)
        #expect(light == LoadSuggestion(weight: 105, reps: 5, reason: .increase(by: 5)))
        let heavy = Progression.suggest(history: [session([9, 9, 9], at: 300)], prescription: squat)
        #expect(heavy == LoadSuggestion(weight: 315, reps: 5, reason: .overload(by: 15, reps: 9, weight: 300)))
    }

    // Vector 23: well under the RPE target at the target reps also earns the bigger step.
    @Test func overloadEasySetsStepFurther() {
        let s = Progression.suggest(history: [session([5, 5, 5], at: 300, rpe: 6)], prescription: squat)
        #expect(s == LoadSuggestion(weight: 315, reps: 5, reason: .overload(by: 15, reps: 5, weight: 300)))
    }

    // Vector 24: a short set holds the load; three short sessions in a row deload 10%.
    @Test func overloadMissesHoldThenDeload() {
        let short = session([5, 5, 4], at: 200)
        #expect(Progression.suggest(history: [short], prescription: squat).weight == 200)
        let s = Progression.suggest(history: [short, short, short], prescription: squat)
        #expect(s == LoadSuggestion(weight: 180, reps: 5, reason: .deload(percent: 10)))
    }

    // Vector 25: over the RPE target holds; adjusted days are skipped (P4).
    @Test func overloadRespectsRPEAndAdjustedDays() {
        #expect(Progression.suggest(history: [session([5, 5, 5], at: 200, rpe: 9)], prescription: squat).weight == 200)
        let s = Progression.suggest(history: [session([5, 5, 5], at: 150, adjusted: true), session([5, 5, 5], at: 200)],
                                    prescription: squat)
        #expect(s.weight == 205)
    }

    @Test func bodyweightOverloadFallsBackToReps() {
        let p = Prescription(sets: 3, repMin: 6, repMax: 10, rpeTarget: 8, increment: 0, progression: .overload)
        let s = Progression.suggest(history: [session([7, 7, 7], at: 0)], prescription: p)
        #expect(s.reps == 8 && s.weight == 0)
    }

    @Test func estimatedMaxCountsReserve() {
        #expect(abs(Progression.estimatedMax(LoggedSet(reps: 5, weight: 100, rpe: 8)) - 123.33) < 0.01)
        #expect(abs(Progression.loadFor(reps: 5, rpe: 8, estimatedMax: 123.333) - 100) < 0.01)
    }

    // MARK: B1 to B4

    let cal = WeekMath.calendar(timeZone: TimeZone(identifier: "America/New_York")!)
    func day(_ s: String) -> Date {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = cal.timeZone
        return f.date(from: s)!
    }

    // Vector 26: the default block is build, build, intensify, deload, repeating.
    @Test func phasesCycleFromBlockStart() {
        let start = day("2026-11-30")
        let phases = ["2026-11-30", "2026-12-09", "2026-12-14", "2026-12-21", "2026-12-28", "2026-11-20"].map {
            Periodization.position(on: day($0), blockStart: start, pattern: [], calendar: cal)
        }
        #expect(phases.map(\.phase) == [.build, .build, .intensify, .deload, .build, .build])
        #expect(phases[3].isLastWeek && phases[3].week == 3 && phases[3].length == 4)
    }

    // Vector 27: what each phase does.
    @Test func phaseEffects() {
        #expect(Periodization.adjust(.build, sets: 4, rpe: 8, block: .mainLift, area: .legs) == (4, 8))
        #expect(Periodization.adjust(.intensify, sets: 4, rpe: 8.5, block: .mainLift, area: .pull) == (4, 9))
        #expect(Periodization.adjust(.intensify, sets: 3, rpe: 8, block: .accessory, area: .pull) == (3, 8))
        #expect(Periodization.adjust(.deload, sets: 4, rpe: 8.5, block: .mainLift, area: .pull) == (2, 6.5))
        #expect(Periodization.adjust(.deload, sets: 3, rpe: nil, block: .accessory, area: .core) == (2, nil))
        #expect(Periodization.adjust(.deload, sets: 3, rpe: nil, block: .shoulderAccessory, area: .shoulders) == (3, nil))
        #expect(Periodization.adjust(.maintain, sets: 3, rpe: 8, block: .accessory, area: .legs) == (2, 8))
        #expect(Periodization.adjust(.maintain, sets: 4, rpe: 8.5, block: .mainLift, area: .legs) == (4, 8.5))
        #expect(Periodization.adjust(.maintain, sets: 2, rpe: nil, block: .cooldown, area: .mobility) == (2, nil))
    }

    // Vector 28: five red days in the last seven force a deload.
    @Test func autoDeload() {
        #expect(Periodization.needsDeload(lastSevenDays: [.red, .red, .yellow, .red, .red, .red, .green]))
        #expect(!Periodization.needsDeload(lastSevenDays: [.red, .red, .yellow, .red, nil, .red, .green]))
    }

    // MARK: G1, G2

    let pushUp = Prescription(sets: 3, repMin: 10, repMax: 15, rpeTarget: 8, increment: 0)

    // Vector 29: three sessions in a row at the top of the range suggest the harder version.
    @Test func stepUpAfterThreeTopSessions() {
        let top = session([15, 15, 15], at: 0, rpe: 7)
        #expect(Ladder.evaluate(history: [top, top, top], prescription: pushUp) == .stepUp(sessions: 3, sets: 3, reps: 15, rpe: 7))
        #expect(Ladder.evaluate(history: [top, top], prescription: pushUp) == nil)
    }

    // Vector 30: one session short of the top, or over the RPE target, resets it.
    @Test func stepUpNeedsCleanSessions() {
        let top = session([15, 15, 15], at: 0, rpe: 7)
        #expect(Ladder.evaluate(history: [top, session([15, 15, 14], at: 0), top], prescription: pushUp) == nil)
        #expect(Ladder.evaluate(history: [top, session([15, 15, 15], at: 0, rpe: 9), top], prescription: pushUp) == nil)
    }

    // Vector 31: adjusted days don't count toward it.
    @Test func stepUpSkipsAdjustedDays() {
        let top = session([15, 15, 15], at: 0, rpe: 7)
        let easy = session([8, 8], at: 0, adjusted: true)
        #expect(Ladder.evaluate(history: [top, easy, top, top], prescription: pushUp) != nil)
    }

    // Vector 32: four short sessions in the last six on a loaded move suggest a change.
    @Test func stalledLoadedMove() {
        let short = session([5, 4, 4], at: 200)
        let ok = session([5, 5, 5], at: 195)
        #expect(Ladder.evaluate(history: [short, ok, short, short, ok, short], prescription: squat) == .stalled(short: 4, of: 6))
        #expect(Ladder.evaluate(history: [short, ok, short, ok, ok, short], prescription: squat) == nil)
        #expect(Ladder.evaluate(history: [short, short, short, short], prescription: squat) == nil)
    }
}
