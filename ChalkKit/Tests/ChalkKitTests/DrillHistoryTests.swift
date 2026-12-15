import Foundation
import Testing
@testable import ChalkKit

struct DrillHistoryTests {
    let catchUp = SwimDrill.named("catch-up")!
    let day: TimeInterval = 86_400

    func entry(_ n: Int, feel: Int?, reps: Int = 4, distance: Int = 25, workout: UUID? = nil) -> DrillHistory.Entry {
        DrillHistory.Entry(workoutId: workout ?? UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!,
                           date: Date(timeIntervalSince1970: Double(n) * day), reps: reps, distanceM: distance, feel: feel)
    }

    @Test func emptyHasNoLine() {
        let h = DrillHistory(drill: catchUp, entries: [])
        #expect(h.timesSwum == 0)
        #expect(h.line == nil)
        #expect(h.suggestion == nil)
    }

    @Test func groupsSetsByWorkoutNewestFirst() {
        let w = UUID()
        let h = DrillHistory(drill: catchUp, entries: [
            entry(1, feel: 3), entry(5, feel: 4, workout: w), entry(5, feel: 2, reps: 2, distance: 50, workout: w),
        ])
        #expect(h.timesSwum == 2)
        #expect(h.metres == 100 + 100 + 100)
        #expect(h.sessions[0].workoutId == w)
        #expect(h.sessions[0].feel == 3)
        #expect(h.sessions[0].shape == "4 × 25, 2 × 50")
    }

    @Test func fewRatingsNameTheLastFeel() {
        let h = DrillHistory(drill: catchUp, entries: [entry(1, feel: 2), entry(2, feel: 4)])
        #expect(h.feelChange == nil)
        #expect(h.line == "Swum 2 times, 200 m in all. Last time it felt smooth.")
    }

    @Test func unratedSaysOnlyHowMuch() {
        let h = DrillHistory(drill: catchUp, entries: [entry(1, feel: nil)])
        #expect(h.line == "Swum once, 100 m in all.")
    }

    @Test func improvingTrend() {
        let h = DrillHistory(drill: catchUp, entries: [entry(1, feel: 2), entry(2, feel: 2), entry(3, feel: 4), entry(4, feel: 4)])
        #expect(h.feelChange?.from == 2)
        #expect(h.feelChange?.to == 4)
        #expect(h.line == "Swum 4 times, 400 m in all. It's coming together: from shaky to smooth over your last 4 times.")
    }

    @Test func worseningAndSteadyTrends() {
        let worse = DrillHistory(drill: catchUp, entries: [entry(1, feel: 4), entry(2, feel: 4), entry(3, feel: 2), entry(4, feel: 3)])
        #expect(worse.line?.hasSuffix("It has felt rougher lately: from smooth to getting there over your last 4 times.") == true)
        let steady = DrillHistory(drill: catchUp, entries: [entry(1, feel: 3), entry(2, feel: 3), entry(3, feel: 3), entry(4, feel: 3)])
        #expect(steady.line?.hasSuffix("Steady at getting there over your last 4 times.") == true)
    }

    @Test func trendUsesTheLastSixRated() {
        let entries = (1...9).map { entry($0, feel: $0 <= 3 ? 1 : 5) }
        let h = DrillHistory(drill: catchUp, entries: entries)
        #expect(h.ratedTrend.count == DrillHistory.window)
        #expect(h.ratedTrend.first?.date == Date(timeIntervalSince1970: 4 * day))
        #expect(h.feelChange?.from == 5)
    }

    @Test func suggestsNeighbours() {
        let smooth = DrillHistory(drill: catchUp, entries: [entry(1, feel: 1), entry(2, feel: 4), entry(3, feel: 5)])
        #expect(smooth.suggestion == .harder("three-three-three"))
        let shaky = DrillHistory(drill: catchUp, entries: [entry(1, feel: 5), entry(2, feel: 2), entry(3, feel: 1)])
        #expect(shaky.suggestion == .easier("six-kick-switch"))
        let mixed = DrillHistory(drill: catchUp, entries: [entry(2, feel: 2), entry(3, feel: 5)])
        #expect(mixed.suggestion == nil)
    }
}
