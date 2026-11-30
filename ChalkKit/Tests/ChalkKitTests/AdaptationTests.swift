import Foundation
import Testing
@testable import ChalkKit

/// The test vectors in docs/ADAPTATION.md section 10, numbered the same.
/// Standard week: Mon upper pull (hard, shoulder), Tue limit climb with max hangs
/// (hard, fingers), Wed rest, Thu lower (moderate), Fri volume climb (moderate,
/// fingers), Sat upper push (hard, shoulder), Sun rest.
struct StandardWeek {
    let mon = WeekSession(day: 0, kind: .lift, intensity: .hard, priority: 1, stressesShoulder: true)
    let tue = WeekSession(day: 1, kind: .climb, intensity: .hard, priority: 1, stressesFingers: true, hasMaxHangs: true, hasLimitBouldering: true)
    let thu = WeekSession(day: 3, kind: .lift, intensity: .moderate, priority: 2)
    let fri = WeekSession(day: 4, kind: .climb, intensity: .moderate, priority: 2, stressesFingers: true)
    let sat = WeekSession(day: 5, kind: .lift, intensity: .hard, priority: 2, stressesShoulder: true)

    var all: [WeekSession] { [mon, tue, thu, fri, sat] }

    func with(_ changes: [UUID: SessionStatus]) -> [WeekSession] {
        all.map { s in var s = s; if let status = changes[s.id] { s.status = status }; return s }
    }
}

struct RecoveryRuleTests {
    let w = StandardWeek()

    func decide(_ today: WeekSession, score: Int?, sleep: Double? = 7, yesterday: Band? = nil, week: [WeekSession]? = nil) -> RecoveryRules.Decision? {
        let reading = score.map { RecoveryReading(score: $0, sleepHours: sleep, source: .manual) }
        let week = week ?? w.all
        let current = week.first { $0.id == today.id } ?? today
        return RecoveryRules.decide(.init(today: current, week: week, reading: reading, yesterdayBand: yesterday))
    }

    @Test func v1_greenChangesNothing() {
        let d = decide(w.mon, score: 78, sleep: 7.2)
        #expect(d?.rule == "R1")
        #expect(d?.action == RecoveryRules.Action.none)
    }

    @Test func v2_yellowScalesLifting() throws {
        let d = try #require(decide(w.mon, score: 52, sleep: 6.2))
        #expect(d.rule == "R2")
        guard case .scale(let s) = d.action else { Issue.record("expected scaling"); return }
        #expect(s.adjust(sets: 3, rpe: 8, block: .mainLift) == (3, 7))
        #expect(s.adjust(sets: 3, rpe: 8, block: .accessory) == (2, 8))
        #expect(s.adjust(sets: 3, rpe: nil, block: .shoulderAccessory) == (2, nil))
        #expect(s.adjust(sets: 2, rpe: nil, block: .accessory) == (1, nil))
        #expect(s.adjust(sets: 1, rpe: nil, block: .accessory) == (1, nil))
        #expect(d.hangs == nil)
    }

    @Test func v3_yellowClimbMovesHangsToFriday() throws {
        let d = try #require(decide(w.tue, score: 41))
        guard case .scale(let s) = d.action else { Issue.record("expected scaling"); return }
        #expect(s.limitToVolume)
        #expect(!s.keeps(.hangboard))
        #expect(d.hangs == .attach(to: w.fri.id))
    }

    /// Corrected: the only later climbing days sit within 48 hours of a hard
    /// finger session, so the hangs are dropped for the week.
    @Test func v4_hangsDroppedWhenNoClimbingDayHasSpace() {
        let tue = WeekSession(day: 1, kind: .climb, intensity: .hard, stressesFingers: true, hasMaxHangs: true)
        let wed = WeekSession(day: 2, kind: .climb, intensity: .hard, stressesFingers: true)
        let thu = WeekSession(day: 3, kind: .climb, intensity: .moderate, stressesFingers: true)
        let d = decide(tue, score: 45, week: [tue, wed, thu])
        #expect(d?.hangs == .drop)
    }

    @Test func v5_redSwapsWithEasierLaterSession() {
        let d = decide(w.mon, score: 24, sleep: 4.8)
        #expect(d?.rule == "R3")
        #expect(d?.action == .swap(with: w.thu.id))
    }

    @Test func v6_redWithNothingEasierLeftBecomesMinimum() {
        let week = w.with([w.mon.id: .done, w.tue.id: .done, w.thu.id: .done, w.fri.id: .done])
        #expect(decide(w.sat, score: 24, week: week)?.action == .minimum)
    }

    @Test func v7_secondRedDayInARowIsRest() {
        #expect(decide(w.thu, score: 28)?.action == .minimum)
        let d = decide(w.fri, score: 31, yesterday: .red, week: w.with([w.thu.id: .minimum]))
        #expect(d?.rule == "R4")
        #expect(d?.action == .rest)
    }

    @Test func v8_shortSleepTurnsGreenIntoYellowWithCap() throws {
        let d = try #require(decide(w.mon, score: 81, sleep: 4.5))
        #expect(d.rule == "R5")
        #expect(d.band == .green)
        #expect(d.effectiveBand == .yellow)
        guard case .scale(let s) = d.action else { Issue.record("expected scaling"); return }
        #expect(s.capHighRPE)
        #expect(s.adjust(sets: 1, rpe: 10, block: .mainLift).rpe == 8)
        #expect(s.adjust(sets: 1, rpe: 9.5, block: .mainLift).rpe == 8.5)
        #expect(s.adjust(sets: 1, rpe: 9, block: .accessory).rpe == 8)
    }

    @Test func v9_noReadingLeavesThePlan() {
        let d = decide(w.mon, score: nil)
        #expect(d?.rule == "R6")
        #expect(d?.action == RecoveryRules.Action.none)
    }

    @Test func v20_sessionUnderWayIsLeftAlone() {
        #expect(decide(w.mon, score: 20, week: w.with([w.mon.id: .inProgress])) == nil)
    }

    @Test func redOnAnEasyDayScales() {
        let easy = WeekSession(day: 0, kind: .lift, intensity: .easy)
        guard case .scale = decide(easy, score: 20, week: [easy])?.action else { Issue.record("expected scaling"); return }
    }
}

struct MissedRuleTests {
    let w = StandardWeek()

    /// Corrected: Thursday missed, today Friday. Sunday is free and passes every
    /// spacing rule.
    @Test func v10_movesToTheNextDayThatFits() {
        let week = w.with([w.mon.id: .done, w.tue.id: .done, w.thu.id: .missed])
        var missed = w.thu; missed.status = .missed
        #expect(MissedRules.reshuffle(missed, week: week, today: 4, allowToday: true) == .move(toDay: 6))
    }

    /// Tuesday's climb missed, today Wednesday. Wednesday and Sunday each make four
    /// training days in a row, climbing does not merge, and Saturday (the least
    /// protected session) is within 48 hours of Friday's climb. It is dropped.
    @Test func v11_climbWithNowhereToGoIsDropped() {
        let week = w.with([w.mon.id: .done, w.tue.id: .missed])
        var missed = w.tue; missed.status = .missed
        #expect(MissedRules.reshuffle(missed, week: week, today: 2, allowToday: true) == .drop)
    }

    /// Monday missed, today Tuesday: Wednesday makes five in a row and Sunday
    /// puts two shoulder days back to back, so the main lifts fold into Thursday.
    @Test func v12_liftWithNoDayMergesIntoNextLift() {
        let week = w.with([w.mon.id: .missed])
        var missed = w.mon; missed.status = .missed
        #expect(MissedRules.reshuffle(missed, week: week, today: 1, allowToday: true) == .merge(into: w.thu.id))
    }

    @Test func v13_lastDayAfterNinePmDrops() {
        let week = w.with([w.mon.id: .done, w.tue.id: .done, w.thu.id: .done, w.fri.id: .done, w.sat.id: .missed])
        var missed = w.sat; missed.status = .missed
        #expect(MissedRules.reshuffle(missed, week: week, today: 6, allowToday: false) == .drop)
    }

    @Test func v13b_climbReplacesTheLeastProtectedSession() {
        let thu = WeekSession(day: 3, kind: .climb, intensity: .moderate, priority: 2, stressesFingers: true, status: .missed)
        let fri = WeekSession(day: 4, kind: .lift, intensity: .moderate, priority: 3)
        let sat = WeekSession(day: 5, kind: .lift, intensity: .hard, priority: 1)
        let sun = WeekSession(day: 6, kind: .lift, intensity: .moderate, priority: 2)
        #expect(MissedRules.reshuffle(thu, week: [thu, fri, sat, sun], today: 4, allowToday: true) == .replace(fri.id))
    }

    @Test func leastProtectedMissedSessionIsDropped() {
        let thu = WeekSession(day: 3, kind: .prehab, intensity: .easy, priority: 3, status: .missed)
        let fri = WeekSession(day: 4, kind: .climb, intensity: .moderate)
        let sat = WeekSession(day: 5, kind: .climb, intensity: .moderate)
        let sun = WeekSession(day: 6, kind: .climb, intensity: .moderate)
        #expect(MissedRules.reshuffle(thu, week: [thu, fri, sat, sun], today: 4, allowToday: true) == .drop)
    }

    @Test func mergeShedsAccessoriesFromTheEnd() {
        let a = UUID(), b = UUID(), c = UUID()
        #expect(MissedRules.shed(adding: 20, removable: [(a, 8), (b, 6), (c, 5)]) == [c, b])
        #expect(MissedRules.shed(adding: 8, removable: [(a, 8)]) == [])
    }
}

struct ShoulderTests {
    let cal = WeekMath.calendar(timeZone: TimeZone(identifier: "America/New_York")!)

    @Test func v14_painStepsBackAndSubstitutesForAWeek() {
        let monday = cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 15))!
        let result = Prehab.afterCheckIn(pain: 4, state: .init(stage: 1, cleanInARow: 1), on: monday, calendar: cal)
        #expect(result.state == .init(stage: 0, cleanInARow: 0))
        #expect(result.autoUntil == cal.date(from: DateComponents(year: 2026, month: 12, day: 7)))
    }

    @Test func lowPainChangesNothing() {
        let r = Prehab.afterCheckIn(pain: 2, state: .init(stage: 1, cleanInARow: 1), on: .now, calendar: cal)
        #expect(r.state == .init(stage: 1, cleanInARow: 1))
        #expect(r.autoUntil == nil)
    }

    @Test func v15_twoCleanSessionsAdvance() {
        var s = Prehab.State(stage: 1, cleanInARow: 0)
        s = Prehab.afterSession(hitAllTargets: true, pain: 0, state: s, stageCount: 4)
        #expect(s == .init(stage: 1, cleanInARow: 1))
        s = Prehab.afterSession(hitAllTargets: true, pain: nil, state: s, stageCount: 4)
        #expect(s == .init(stage: 2, cleanInARow: 0))
    }

    @Test func missedTargetOrPainResetsTheCount() {
        let s = Prehab.State(stage: 1, cleanInARow: 1)
        #expect(Prehab.afterSession(hitAllTargets: false, pain: 0, state: s, stageCount: 4).cleanInARow == 0)
        #expect(Prehab.afterSession(hitAllTargets: true, pain: 2, state: s, stageCount: 4).cleanInARow == 0)
    }

    @Test func lastStageHolds() {
        let s = Prehab.afterSession(hitAllTargets: true, pain: 0, state: .init(stage: 3, cleanInARow: 1), stageCount: 4)
        #expect(s.stage == 3)
    }
}

struct SpacingTests {
    @Test func fourInARowIsRefused() {
        let week = (0..<3).map { WeekSession(day: $0, kind: .lift, intensity: .moderate) }
        let extra = WeekSession(day: 3, kind: .lift, intensity: .moderate)
        #expect(!Spacing.allows(extra, on: 3, in: week))
        #expect(Spacing.allows(extra, on: 4, in: week))
    }

    @Test func minimumAndMissedDaysDoNotCountAsTraining() {
        let week = [WeekSession(day: 0, kind: .lift, intensity: .moderate, status: .missed),
                    WeekSession(day: 1, kind: .minimum, intensity: .easy, status: .minimum),
                    WeekSession(day: 2, kind: .lift, intensity: .moderate)]
        #expect(Spacing.allows(WeekSession(day: 3, kind: .lift, intensity: .moderate), on: 3, in: week))
    }
}

struct EstimateAndConsistencyTests {
    @Test func estimateNeedsAWeekOfBaseline() {
        let short = RecoveryEstimate.Inputs(hrv: 50, hrvHistory: [50, 50, 50], restingHR: nil, restingHRHistory: [], sleepHours: 7)
        #expect(RecoveryEstimate.score(short) == nil)
    }

    @Test func estimateAtBaselineWithFullSleepIsMiddling() {
        let i = RecoveryEstimate.Inputs(hrv: 50, hrvHistory: Array(repeating: 50, count: 10),
                                        restingHR: 55, restingHRHistory: Array(repeating: 55, count: 10), sleepHours: 7.5)
        // HRV at baseline: (1.0 - 0.7) / 0.5 = 0.6 × 0.6, sleep 1 × 0.25, RHR 1 × 0.15.
        #expect(RecoveryEstimate.score(i) == 76)
    }

    @Test func bands() {
        let t = Thresholds()
        #expect(t.band(67) == .green)
        #expect(t.band(66) == .yellow)
        #expect(t.band(34) == .yellow)
        #expect(t.band(33) == .red)
    }

    @Test func streakRules() {
        #expect(Consistency.streak([.open, .met, .rest, .met, .missed, .met]) == 3)
        #expect(Consistency.streak([.met, .met]) == 2)
        #expect(Consistency.streak([.open, .missed]) == 0)
        #expect(Consistency.streak([]) == 0)
    }

    @Test func adherenceUsesTheAdjustedTarget() {
        let s = Consistency.week(planned: 5, engineRested: 1, done: 4, minimum: 1, minutes: 262, trainingDays: 4)
        #expect(s.target == 4)
        #expect(s.adherence == 1)
        #expect(s.rawAdherence == 0.8)
    }
}
