import Testing
@testable import ChalkKit

struct WeekScoreTests {
    func week(planned: Int = 5, rested: Int = 0, done: Int, imported: Int = 0) -> Consistency.WeekScore {
        Consistency.week(planned: planned, engineRested: rested, done: done, imported: imported,
                         minimum: 0, minutes: 0, trainingDays: done + imported)
    }

    @Test func otherSportsCountTowardTheTarget() {
        let s = week(done: 4, imported: 1)
        #expect(s.sessions == 5)
        #expect(s.metTarget)
        // Adherence is against the plan only, so the run doesn't fill the missed session.
        #expect(abs(s.adherence - 0.8) < 0.0001)
    }

    @Test func shortOfTheTargetIsNotMet() {
        #expect(!week(done: 3, imported: 1).metTarget)
        #expect(week(done: 5).metTarget)
    }

    @Test func aWeekWithNoTargetIsNeverMet() {
        #expect(!week(planned: 0, done: 0, imported: 3).metTarget)
        #expect(!week(planned: 2, rested: 2, done: 0, imported: 1).metTarget)
    }

    @Test func engineRestLowersTheTarget() {
        #expect(week(rested: 1, done: 3, imported: 1).metTarget)
    }
}
