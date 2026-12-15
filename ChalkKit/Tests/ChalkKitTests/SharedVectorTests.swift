import Foundation
import Testing
@testable import ChalkKit

/// shared/vectors: the same cases the server's tests run, so phone and server agree.
struct SharedVectorTests {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func load(_ name: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.root.appendingPathComponent("shared/vectors/\(name).json"))
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func streak() throws {
        let cases = try #require(try load("consistency")["streak"] as? [[String: Any]])
        #expect(!cases.isEmpty)
        for c in cases {
            let states = (c["states"] as? [String] ?? []).map { s -> Consistency.DayState in
                switch s {
                case "met": .met
                case "rest": .rest
                case "missed": .missed
                default: .open
                }
            }
            #expect(Consistency.streak(states) == c["expect"] as? Int, "\(states)")
        }
    }

    static func state(_ s: String) -> Consistency.DayState {
        switch s {
        case "met": .met
        case "rest": .rest
        case "missed": .missed
        default: .open
        }
    }

    @Test func lateWorkouts() throws {
        let cases = try #require(try load("consistency")["credit"] as? [[String: Any]])
        #expect(!cases.isEmpty)
        for c in cases {
            let states = (c["states"] as? [String] ?? []).map(Self.state)
            let late = c["late"] as? [Bool] ?? []
            let expect = (c["expect"] as? [String] ?? []).map(Self.state)
            #expect(Consistency.credit(states, late: late) == expect, "\(c["note"] ?? "")")
        }
    }

    @Test func streakRun() throws {
        let cases = try #require(try load("consistency")["run"] as? [[String: Any]])
        #expect(!cases.isEmpty)
        for c in cases {
            let days = (c["days"] as? [[String: Any]] ?? []).map {
                Consistency.StreakDay(Self.state($0["state"] as? String ?? ""), earnsFreeze: $0["earnsFreeze"] as? Bool ?? false)
            }
            let e = try #require(c["expect"] as? [String: Any])
            let run = Consistency.run(days)
            let note = "\(c["note"] ?? "")"
            #expect(run.current == e["current"] as? Int, "\(note)")
            #expect(run.longest == e["longest"] as? Int, "\(note)")
            #expect(run.freezeHeld == e["freezeHeld"] as? Bool, "\(note)")
            #expect(run.frozen == e["frozen"] as? [Int], "\(note)")
            #expect(run.lost == e["lost"] as? Int, "\(note)")
        }
    }

    @Test func freezeEarnedOn() throws {
        let cases = try #require(try load("consistency")["targetReached"] as? [[String: Any]])
        for c in cases {
            let got = Consistency.targetReached(target: c["target"] as? Int ?? 0, sessionsByDay: c["sessionsByDay"] as? [Int] ?? [])
            #expect(got == c["expect"] as? Int)
        }
    }

    @Test func milestones() throws {
        let cases = try #require(try load("consistency")["milestones"] as? [[String: Any]])
        for c in cases {
            let n = c["streak"] as? Int ?? -1
            #expect(Consistency.isMilestone(n) == c["is"] as? Bool, "\(n)")
            #expect(Consistency.nextMilestone(after: n) == c["next"] as? Int, "\(n)")
        }
    }

    @Test func weekScore() throws {
        let cases = try #require(try load("consistency")["week"] as? [[String: Any]])
        for c in cases {
            let i = try #require(c["input"] as? [String: Int])
            let e = try #require(c["expect"] as? [String: Double])
            let s = Consistency.week(planned: i["planned"]!, engineRested: i["engineRested"]!, done: i["done"]!,
                                     imported: i["imported"] ?? 0, minimum: i["minimum"]!, minutes: i["minutes"]!, trainingDays: i["trainingDays"]!)
            #expect(Double(s.target) == e["target"])
            #expect(abs(s.adherence - e["adherence"]!) < 0.0001)
            #expect(abs(s.rawAdherence - e["rawAdherence"]!) < 0.0001)
        }
    }

    @Test func importedSessions() throws {
        let cases = try #require(try load("consistency")["imported"] as? [[String: Any]])
        #expect(!cases.isEmpty)
        for c in cases {
            let items = (c["items"] as? [[String: String]] ?? []).map { (day: $0["day"]!, family: $0["family"]!) }
            #expect(Consistency.importedSessions(items) == c["expect"] as? Int)
        }
    }

    @Test func sportFamilies() {
        #expect(Sports.family("hike") == "foot")
        #expect(Sports.family("snowboard") == Sports.family("ski"))
        #expect(Sports.family("strength") == "gym")
        #expect(Sports.family("made up") == "other")
    }

    @Test func namedIds() throws {
        let cases = try #require(try load("ids")["named"] as? [[String: String]])
        #expect(!cases.isEmpty)
        for c in cases { #expect(StableId.named(c["key"]!).uuidString == c["expect"]) }
    }

    @Test func scheduledIds() throws {
        let cases = try #require(try load("ids")["scheduled"] as? [[String: String]])
        #expect(!cases.isEmpty)
        for c in cases {
            #expect(StableId.scheduled(plannedSessionId: c["plannedSessionId"]!, day: c["day"]!).uuidString == c["expect"])
        }
    }

    @Test func dayKeyUsesTheCalendarZone() {
        let cal = WeekMath.calendar(timeZone: TimeZone(identifier: "America/New_York")!)
        // 03:30 UTC on 1 December is still 30 November in New York.
        let date = Date(timeIntervalSince1970: 1_796_095_800)
        #expect(StableId.dayKey(date, calendar: cal) == "2026-11-30")
    }

    @Test func strengthEstimatedMax() throws {
        let cases = try #require(try load("strength")["estimatedMax"] as? [[String: Any]])
        for c in cases {
            let set = try #require(c["set"] as? [String: Any])
            let logged = LoggedSet(reps: set["reps"] as! Int, weight: (set["weight"] as! NSNumber).doubleValue,
                                   rpe: (set["rpe"] as? NSNumber)?.doubleValue)
            #expect(StrengthTrend.round(Progression.estimatedMax(logged)) == (c["expect"] as! NSNumber).doubleValue, "\(set)")
        }
    }

    @Test func strengthByPattern() throws {
        let cases = try #require(try load("strength")["byPattern"] as? [[String: Any]])
        for c in cases {
            let samples = (c["samples"] as! [[String: Any]]).map { s in
                StrengthTrend.Sample(week: s["week"] as! Int, pattern: MovementPattern(rawValue: s["pattern"] as! String)!,
                                     set: LoggedSet(reps: s["reps"] as! Int, weight: (s["weight"] as! NSNumber).doubleValue,
                                                    rpe: (s["rpe"] as? NSNumber)?.doubleValue,
                                                    isWarmup: s["isWarmup"] as? Bool ?? false))
            }
            let got = StrengthTrend.byPattern(samples, weeks: c["weeks"] as! Int)
            let want = c["expect"] as! [[String: Any]]
            #expect(got.map(\.pattern.rawValue) == want.map { $0["pattern"] as! String }, "\(c["name"]!)")
            for (g, w) in zip(got, want) {
                #expect(g.change4 == (w["change4"] as? NSNumber)?.doubleValue, "\(g.pattern) change4")
                #expect(g.change8 == (w["change8"] as? NSNumber)?.doubleValue, "\(g.pattern) change8")
                #expect(g.stalled == w["stalled"] as? Bool, "\(g.pattern) stalled")
            }
        }
    }
}
