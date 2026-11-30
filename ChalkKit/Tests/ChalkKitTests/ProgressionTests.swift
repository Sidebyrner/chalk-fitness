import Testing
@testable import ChalkKit

struct ProgressionTests {
    let pullUp = Prescription(sets: 3, repMin: 5, repMax: 7, rpeTarget: 8, increment: 5, startingWeight: 10)

    func session(_ reps: [Int], at weight: Double, rpe: Double? = 7, adjusted: Bool = false) -> SessionSets {
        SessionSets(sets: reps.map { LoggedSet(reps: $0, weight: weight, rpe: rpe) }, wasAdjusted: adjusted)
    }

    @Test func firstTimeUsesStartingWeightAndBottomOfRange() {
        let s = Progression.suggest(history: [], prescription: pullUp)
        #expect(s == LoadSuggestion(weight: 10, reps: 5, reason: .firstTime))
    }

    // ADAPTATION.md vector 18
    @Test func topOfRangeAtTargetAddsIncrement() {
        let s = Progression.suggest(history: [session([7, 7, 7], at: 25)], prescription: pullUp)
        #expect(s == LoadSuggestion(weight: 30, reps: 5, reason: .increase(by: 5)))
    }

    @Test func topOfRangeOverRPETargetDoesNotAdd() {
        let s = Progression.suggest(history: [session([7, 7, 7], at: 25, rpe: 9)], prescription: pullUp)
        #expect(s.weight == 25)
    }

    @Test func fewerSetsThanPlannedDoesNotAdd() {
        let s = Progression.suggest(history: [session([7, 7], at: 25)], prescription: pullUp)
        #expect(s.weight == 25)
        #expect(s.reason == .repeatLoad)
    }

    @Test func midRangeRepeatsLoadAndAimsOneRepHigher() {
        let s = Progression.suggest(history: [session([6, 6, 5], at: 25)], prescription: pullUp)
        #expect(s == LoadSuggestion(weight: 25, reps: 6, reason: .repeatLoad))
    }

    @Test func twoMissesInARowHold() {
        let history = [session([5, 4, 4], at: 30), session([5, 5, 4], at: 30)]
        #expect(Progression.suggest(history: history, prescription: pullUp).reason == .hold)
    }

    @Test func threeMissesInARowDeloadTenPercentRoundedDown() {
        let history = [session([4, 4, 3], at: 35), session([5, 4, 4], at: 35), session([5, 5, 4], at: 35)]
        let s = Progression.suggest(history: history, prescription: pullUp)
        #expect(s == LoadSuggestion(weight: 30, reps: 5, reason: .deload(percent: 10)))
    }

    @Test func missStreakStopsAtACleanSession() {
        let history = [session([4, 4, 4], at: 30), session([6, 6, 6], at: 30), session([4, 4, 4], at: 30), session([4, 4, 4], at: 30)]
        #expect(Progression.suggest(history: history, prescription: pullUp).reason == .repeatLoad)
    }

    // ADAPTATION.md vector 19
    @Test func adjustedSessionsAreIgnored() {
        let history = [session([7, 7, 7], at: 25, adjusted: true), session([6, 6, 6], at: 25)]
        let s = Progression.suggest(history: history, prescription: pullUp)
        #expect(s.weight == 25)
        #expect(s.reason == .repeatLoad)
    }

    @Test func warmupsDoNotCount() {
        var last = session([7, 7, 7], at: 25)
        last.sets.insert(LoggedSet(reps: 3, weight: 0, isWarmup: true), at: 0)
        #expect(Progression.suggest(history: [last], prescription: pullUp).weight == 30)
    }
}
