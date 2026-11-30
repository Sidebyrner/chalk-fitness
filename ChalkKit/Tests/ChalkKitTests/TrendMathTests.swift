import Testing
@testable import ChalkKit

struct TrendMathTests {
    @Test func adherenceSplitsByRecovery() {
        let weeks = [
            TrendMath.WeekPoint(adherence: 1.0, target: 5, averageRecovery: 72),
            TrendMath.WeekPoint(adherence: 0.8, target: 5, averageRecovery: 67),
            TrendMath.WeekPoint(adherence: 0.6, target: 5, averageRecovery: 50),
            TrendMath.WeekPoint(adherence: 0.4, target: 5, averageRecovery: 41),
            TrendMath.WeekPoint(adherence: 0.0, target: 0, averageRecovery: 30),   // nothing planned
            TrendMath.WeekPoint(adherence: 0.2, target: 5, averageRecovery: nil),  // no readings
        ]
        let split = TrendMath.adherenceByRecovery(weeks, threshold: 67)
        #expect(split.aboveWeeks == 2 && split.belowWeeks == 2)
        #expect(abs(split.above! - 0.9) < 0.0001)
        #expect(abs(split.below! - 0.5) < 0.0001)
        #expect(split.isComparable)
        #expect(!TrendMath.adherenceByRecovery(Array(weeks.prefix(3)), threshold: 67).isComparable)
    }

    @Test func changeUsesFirstAndLastPresent() {
        #expect(TrendMath.change([nil, 200, nil, 215, nil]) == 15)
        #expect(TrendMath.change([nil, 200]) == nil)
        #expect(TrendMath.mean([]) == nil)
    }

    @Test func weeklyBestLeavesGaps() {
        let items: [(week: Int, value: Double, item: Int)] = [(0, 3, 0), (0, 5, 0), (2, 4, 0)]
        #expect(TrendMath.weeklyBest(items, weeks: 3) == [5, nil, 4])
    }
}
