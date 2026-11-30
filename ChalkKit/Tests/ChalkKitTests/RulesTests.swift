import Foundation
import Testing
@testable import ChalkKit

struct GradeTests {
    @Test func scalesHaveExpectedEnds() {
        #expect(Grades.vScale.first == "VB")
        #expect(Grades.vScale.last == "V12")
        #expect(Grades.yds.first == "5.6")
        #expect(Grades.yds.last == "5.13d")
        #expect(Grades.yds.contains("5.11a"))
    }

    @Test func stepClampsAtBothEnds() {
        #expect(Grades.step("V4", by: 1, in: .vScale) == "V5")
        #expect(Grades.step("VB", by: -1, in: .vScale) == "VB")
        #expect(Grades.step("V12", by: 3, in: .vScale) == "V12")
        #expect(Grades.step("5.9", by: 1, in: .yds) == "5.10a")
    }

    @Test func unknownLabelFallsBackToDefault() {
        #expect(Grades.step("V4", by: 0, in: .yds) == Grades.defaultLabel(.yds))
    }

    @Test func disciplineMapsToSystem() {
        #expect(ClimbDiscipline.sprayWall.gradeSystem == .vScale)
        #expect(ClimbDiscipline.lead.gradeSystem == .yds)
    }

    @Test func sendStyle() {
        #expect(SendStyle.from(sent: true, attempts: 1) == .flash)
        #expect(SendStyle.from(sent: true, attempts: 3) == .redpoint)
        #expect(SendStyle.from(sent: false, attempts: 1) == .none)
    }
}

struct RecordTests {
    @Test func epley() {
        #expect(Records.estimatedOneRepMax(weight: 100, reps: 1) == 100)
        #expect(abs(Records.estimatedOneRepMax(weight: 100, reps: 6) - 120) < 0.001)
    }

    @Test func repRecordNeedsToBeatEverySet() {
        let history = [LoggedSet(reps: 5, weight: 25), LoggedSet(reps: 7, weight: 20)]
        #expect(Records.isRepRecord(LoggedSet(reps: 6, weight: 25), history: history))
        #expect(!Records.isRepRecord(LoggedSet(reps: 5, weight: 25), history: history))
        #expect(!Records.isRepRecord(LoggedSet(reps: 6, weight: 20), history: history))
        #expect(!Records.isRepRecord(LoggedSet(reps: 6, weight: 25), history: []))
    }

    @Test func bestWeightIgnoresWarmups() {
        let sets = [LoggedSet(reps: 8, weight: 50, isWarmup: true), LoggedSet(reps: 6, weight: 40)]
        #expect(Records.bestWeight(atLeast: 6, in: sets) == 40)
    }

    @Test func hardestSend() {
        #expect(Records.hardestSend([(5, false), (4, true), (3, true)]) == 4)
        #expect(Records.hardestSend([(5, false)]) == nil)
    }
}

struct HangTests {
    let repeaters = HangProtocol(hangSeconds: 7, restSeconds: 3, reps: 6, prepSeconds: 5)

    @Test func totalLength() {
        #expect(repeaters.totalSeconds == 5 + 42 + 15)
    }

    @Test func phasesWalkThroughTheSet() {
        #expect(repeaters.phase(atElapsed: 0) == .prep(secondsLeft: 5))
        #expect(repeaters.phase(atElapsed: 4.2) == .prep(secondsLeft: 1))
        #expect(repeaters.phase(atElapsed: 5) == .hang(rep: 1, secondsLeft: 7))
        #expect(repeaters.phase(atElapsed: 11.5) == .hang(rep: 1, secondsLeft: 1))
        #expect(repeaters.phase(atElapsed: 12) == .rest(afterRep: 1, secondsLeft: 3))
        #expect(repeaters.phase(atElapsed: 15) == .hang(rep: 2, secondsLeft: 7))
        #expect(repeaters.phase(atElapsed: 5 + 50) == .hang(rep: 6, secondsLeft: 7))
        #expect(repeaters.phase(atElapsed: 5 + 57) == .done)
        #expect(repeaters.phase(atElapsed: 500) == .done)
    }

    @Test func completedReps() {
        #expect(repeaters.phase(atElapsed: 12).completedReps(of: 6) == 1)
        #expect(repeaters.phase(atElapsed: 16).completedReps(of: 6) == 1)
        #expect(HangProtocol.Phase.done.completedReps(of: 6) == 6)
    }

    @Test func nextLoad() {
        #expect(HangProtocol.nextLoad(current: 10, completedEverything: true) == 15)
        #expect(HangProtocol.nextLoad(current: 10, completedEverything: false) == 10)
    }
}

struct WeekMathTests {
    let cal = WeekMath.calendar(timeZone: TimeZone(identifier: "America/New_York")!)

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    @Test func weekStartsMonday() {
        #expect(WeekMath.weekStart(for: date(2026, 12, 3), calendar: cal) == date(2026, 11, 30, 0))
        #expect(WeekMath.weekStart(for: date(2026, 12, 6, 23), calendar: cal) == date(2026, 11, 30, 0))
        #expect(WeekMath.weekStart(for: date(2026, 11, 30, 0), calendar: cal) == date(2026, 11, 30, 0))
    }

    @Test func dayOffsets() {
        #expect(WeekMath.dayOffset(of: date(2026, 11, 30), calendar: cal) == 0)
        #expect(WeekMath.dayOffset(of: date(2026, 12, 6), calendar: cal) == 6)
    }

    @Test func templateWeekCycles() {
        let start = date(2026, 11, 30)
        #expect(WeekMath.templateWeekIndex(planStart: start, date: date(2026, 12, 2), weekCount: 3, calendar: cal) == 0)
        #expect(WeekMath.templateWeekIndex(planStart: start, date: date(2026, 12, 9), weekCount: 3, calendar: cal) == 1)
        #expect(WeekMath.templateWeekIndex(planStart: start, date: date(2026, 12, 21), weekCount: 3, calendar: cal) == 0)
        #expect(WeekMath.templateWeekIndex(planStart: start, date: date(2026, 11, 20), weekCount: 3, calendar: cal) == 0)
    }

    @Test func daylightSavingWeekStillHasSevenDays() {
        let start = WeekMath.weekStart(for: date(2026, 11, 3), calendar: cal)
        #expect(WeekMath.days(ofWeekStarting: start, calendar: cal).count == 7)
        #expect(WeekMath.templateWeekIndex(planStart: date(2026, 10, 26), date: date(2026, 11, 4), weekCount: 4, calendar: cal) == 1)
    }
}
