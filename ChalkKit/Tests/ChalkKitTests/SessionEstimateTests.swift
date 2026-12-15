import Testing
@testable import ChalkKit

@Suite struct SessionEstimateTests {
    @Test func emptySessionIsZero() {
        #expect(SessionEstimate.minutes([]) == 0)
    }

    @Test func moveSetsCountWorkAndRest() {
        // 3 sets × (40 + 120) s = 480 s.
        #expect(SessionEstimate.seconds(.move(sets: 3, restSeconds: 120)) == 480)
        // A 30 s plank held for 2 sets with 60 s rest: 2 × 90.
        #expect(SessionEstimate.seconds(.move(sets: 2, restSeconds: 60, workSeconds: 30)) == 180)
    }

    @Test func hangboardCountsHangsRestsAndSetRest() {
        // 4 sets of 6 × 7 s on, 3 s off: each set 6×7 + 5×3 = 57 s; 3 rests of 180 s.
        let s = SessionEstimate.seconds(.hang(sets: 4, reps: 6, hangSeconds: 7, restSeconds: 3, setRestSeconds: 180))
        #expect(s == 4 * 57 + 3 * 180)
    }

    @Test func circuitUsesItsOwnEstimate() {
        let c = Circuit(style: .rounds, rounds: 4, perRound: 4, roundRestSeconds: 240)
        #expect(SessionEstimate.seconds(.circuit(c)) == c.estimatedMinutes * 60)
    }

    @Test func swimUsesPaceAndRest() {
        // 4 × 100 steady at 2:30 per 100 = 600 s, plus 3 rests of 20 s.
        let set = SwimSet(role: .main, reps: 4, distanceM: 100, restSeconds: 20, effort: .steady)
        #expect(SessionEstimate.seconds(.swim(set)) == 660)
        // A faster swimmer is quicker.
        #expect(SessionEstimate.seconds(.swim(set), pacePer100: 120) == 540)
        // Drills are slower than the same distance swum.
        let drill = SwimSet(role: .drill, stroke: .drill, reps: 4, distanceM: 100, restSeconds: 20, drill: "catch-up")
        #expect(SessionEstimate.seconds(.swim(drill)) > SessionEstimate.seconds(.swim(set)))
    }

    @Test func minutesRoundToFivesPastTen() {
        // Six moves of 3 × (40 + 90) s = 390 s each, 2340 s, plus 5 changeovers = 2640 s = 44 min → 45.
        let items = Array(repeating: SessionEstimate.Item.move(sets: 3, restSeconds: 90), count: 6)
        #expect(SessionEstimate.minutes(items) == 45)
        // Short things stay exact.
        #expect(SessionEstimate.minutes([.move(sets: 2, restSeconds: 30)]) == 3)
    }

    @Test func coverageCountsAreasInOrder() {
        let items: [SessionEstimate.Item] = [
            .move(sets: 3, restSeconds: 90, pattern: .squat),
            .move(sets: 3, restSeconds: 90, pattern: .horizontalPull),
            .move(sets: 3, restSeconds: 90, pattern: .verticalPull),
            .climb(minutes: 20),
        ]
        let coverage = SessionEstimate.coverage(items)
        #expect(coverage.map(\.area) == [.legs, .pull, .climbing])
        #expect(coverage.first { $0.area == .pull }?.count == 2)
    }

    @Test func gapsOnlyForLiftingSessions() {
        let lifting: [SessionEstimate.Item] = [.move(sets: 3, restSeconds: 90, pattern: .squat)]
        #expect(SessionEstimate.gaps(lifting) == [.push, .pull])
        let climbing: [SessionEstimate.Item] = [.climb(minutes: 45), .move(sets: 2, restSeconds: 60, pattern: .stretch)]
        #expect(SessionEstimate.gaps(climbing).isEmpty)
    }
}
