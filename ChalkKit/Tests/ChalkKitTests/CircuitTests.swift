import Foundation
import Testing
@testable import ChalkKit

/// Climbing circuits (ADAPTATION.md section 13) and spacing reasons.
struct CircuitTests {
    // 4x4: four rounds of four problems, self-paced, four minutes between rounds.
    let fourByFour = Circuit(style: .rounds, rounds: 4, perRound: 4, roundRestSeconds: 240)

    @Test func selfPacedPositionFollowsLoggedProblems() {
        #expect(fourByFour.position(logged: 0) == (1, 1, false, false))
        #expect(fourByFour.position(logged: 3) == (1, 4, false, false))
        #expect(fourByFour.position(logged: 4) == (2, 1, true, false))
        #expect(fourByFour.position(logged: 16) == (4, 4, true, true))
        #expect(fourByFour.position(logged: 20).finished)
        #expect(fourByFour.totalSeconds == nil)
        #expect(fourByFour.estimatedMinutes == 28)
    }

    // On the minute: a problem every 60 s, 6 a round, 2 rounds, 3 minutes between.
    @Test func everyIntervalClock() {
        let emom = Circuit(style: .everyInterval, rounds: 2, perRound: 6, workSeconds: 60, roundRestSeconds: 180, prepSeconds: 10)
        #expect(emom.totalSeconds == 10 + 2 * 360 + 180)
        #expect(emom.phase(atElapsed: 3) == .prep(secondsLeft: 7))
        #expect(emom.phase(atElapsed: 10) == .work(round: 1, item: 1, secondsLeft: 60))
        #expect(emom.phase(atElapsed: 75) == .work(round: 1, item: 2, secondsLeft: 55))
        #expect(emom.phase(atElapsed: 370) == .roundRest(afterRound: 1, secondsLeft: 180))
        #expect(emom.phase(atElapsed: 550) == .work(round: 2, item: 1, secondsLeft: 60))
        #expect(emom.phase(atElapsed: 910) == .done)
    }

    // Timed: 1 minute on, 1 minute off, 8 a round, 2 rounds, 5 minutes between.
    @Test func timedClock() {
        let intervals = Circuit(style: .timed, rounds: 2, perRound: 8, workSeconds: 60, restSeconds: 60, roundRestSeconds: 300, prepSeconds: 0)
        #expect(intervals.roundSeconds == 8 * 60 + 7 * 60)
        #expect(intervals.phase(atElapsed: 30) == .work(round: 1, item: 1, secondsLeft: 30))
        #expect(intervals.phase(atElapsed: 90) == .rest(round: 1, afterItem: 1, secondsLeft: 30))
        #expect(intervals.phase(atElapsed: 900) == .roundRest(afterRound: 1, secondsLeft: 300))
        #expect(intervals.phase(atElapsed: 1200) == .work(round: 2, item: 1, secondsLeft: 60))
        #expect(intervals.phase(atElapsed: 2200) == .done)
        #expect(intervals.estimatedMinutes == 35)
    }

    // ARC: two 20 minute bouts with 10 minutes between.
    @Test func continuousBouts() {
        let arc = Circuit(style: .timed, rounds: 2, perRound: 1, workSeconds: 1200, roundRestSeconds: 600, prepSeconds: 0)
        #expect(arc.phase(atElapsed: 600) == .work(round: 1, item: 1, secondsLeft: 600))
        #expect(arc.phase(atElapsed: 1500) == .roundRest(afterRound: 1, secondsLeft: 300))
        #expect(arc.estimatedMinutes == 50)
    }

    @Test func spacingSaysWhy() {
        let limit = WeekSession(day: 0, kind: .climb, intensity: .hard, stressesFingers: true)
        let fourByFour = WeekSession(day: 3, kind: .climb, intensity: .hard, stressesFingers: true)
        #expect(Spacing.conflict(fourByFour, on: 1, in: [limit]) == .fingers(with: 0))
        #expect(Spacing.conflict(fourByFour, on: 2, in: [limit]) == nil)
        let press = WeekSession(day: 2, kind: .lift, intensity: .hard, stressesShoulder: true)
        let push = WeekSession(day: 5, kind: .lift, intensity: .hard, stressesShoulder: true)
        #expect(Spacing.conflict(push, on: 3, in: [press]) == .shoulder(with: 2))
        let a = WeekSession(day: 0, kind: .lift, intensity: .moderate)
        let b = WeekSession(day: 1, kind: .lift, intensity: .moderate)
        let c = WeekSession(day: 2, kind: .lift, intensity: .moderate)
        let d = WeekSession(day: 6, kind: .lift, intensity: .moderate)
        #expect(Spacing.conflict(d, on: 3, in: [a, b, c]) == .tooManyInARow(4))
        #expect(Spacing.allows(d, on: 4, in: [a, b, c]))
    }
}
