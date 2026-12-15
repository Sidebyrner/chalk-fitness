import Testing
@testable import ChalkKit

struct PressureTests {
    typealias M = Pressure.Moment

    @Test func eveningSession() {
        let day = Pressure.Day(start: 18 * 60)
        #expect(Pressure.moments(for: day) == [M(0, .ready), M(1095, .waiting), M(1200, .worried), M(1440, .crumbling), M(1680, .wrecked)])
        #expect(Pressure.mood(at: 9 * 60, day: day) == .ready)
        #expect(Pressure.mood(at: 25 * 60, day: day) == .crumbling)
        #expect(Pressure.mood(at: 1680, day: day) == .wrecked)
    }

    @Test func noSessionTime() {
        #expect(Pressure.moments(for: Pressure.Day()) == [M(0, .ready), M(780, .waiting), M(1200, .worried), M(1440, .crumbling), M(1680, .wrecked)])
    }

    @Test func lateSessionsSkipMoodsButNeverImprove() {
        #expect(Pressure.moments(for: Pressure.Day(start: 23 * 60 + 30)) == [M(0, .ready), M(1425, .waiting), M(1455, .crumbling), M(1680, .wrecked)])
        // 1 am is the small hours after the day.
        #expect(Pressure.moments(for: Pressure.Day(start: 60)) == [M(0, .ready), M(1515, .waiting), M(1545, .crumbling), M(1680, .wrecked)])
    }

    @Test func gentleStopsAtWorried() {
        let day = Pressure.Day(start: 18 * 60, gentle: true)
        #expect(Pressure.moments(for: day) == [M(0, .ready), M(1095, .waiting), M(1200, .worried)])
        #expect(Pressure.mood(at: 1700, day: day) == .worried)
        #expect(Pressure.nudges(for: day).allSatisfy { $0.mood <= .worried })
    }

    @Test func answeredAndRest() {
        #expect(Pressure.mood(at: 1500, day: Pressure.Day(answered: true)) == .proud)
        #expect(Pressure.mood(at: 1500, day: Pressure.Day(rest: true)) == .asleep)
        #expect(Pressure.nudges(for: Pressure.Day(answered: true)).isEmpty)
        #expect(Pressure.nudges(for: Pressure.Day(rest: true)).isEmpty)
    }

    @Test func morningAfterALoss() {
        let moments = Pressure.moments(for: Pressure.Day(start: 18 * 60, lostYesterday: true))
        #expect(moments.first == M(0, .wrecked))
        #expect(moments.dropFirst().first == M(1095, .waiting))
    }

    @Test func nudgesEscalate() {
        #expect(Pressure.nudges(for: Pressure.Day(start: 18 * 60)) == [
            Pressure.Nudge(1110, level: 1, mood: .waiting),
            Pressure.Nudge(1230, level: 2, mood: .worried),
            Pressure.Nudge(1470, level: 3, mood: .crumbling),
        ])
        #expect(Pressure.nudges(for: Pressure.Day()).map(\.minute) == [780, 1230, 1470])
    }

    @Test func nudgesStayOutOfAShift() {
        // A shift from 5 pm to 2:30 am.
        let nudges = Pressure.nudges(for: Pressure.Day(), quiet: 1020..<1590)
        #expect(nudges.map(\.minute) == [780, 1005, 1595])
        #expect(nudges.map(\.level) == [1, 2, 3])
        #expect(nudges.allSatisfy { $0.minute <= Pressure.latestNudge })
    }

    @Test func aShiftToTheEndDropsWhatDoesNotFit() {
        // Working from 6 pm until 4 am: only the afternoon is left.
        let nudges = Pressure.nudges(for: Pressure.Day(), quiet: 1080..<1700)
        #expect(nudges.map(\.minute) == [780, 1065])
    }
}
