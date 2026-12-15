import Foundation
import Testing
@testable import ChalkKit

/// Swimming: pace and progress against shared/vectors/swim.json, the drill cards, and the
/// swim rules W1 to W8 (ADAPTATION.md section 14, vectors W-1 to W-12).
struct SwimTests {
    // MARK: Shared vectors

    func vectors() throws -> [String: Any] {
        let data = try Data(contentsOf: SharedVectorTests.root.appendingPathComponent("shared/vectors/swim.json"))
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func css() throws {
        let cases = try #require(try vectors()["css"] as? [[String: Any]])
        #expect(cases.count >= 4)
        for c in cases {
            let got = SwimPace.css(seconds400: try #require(c["t400"] as? Double), seconds200: try #require(c["t200"] as? Double))
            #expect(got == c["expect"] as? Double, "\(c)")
        }
    }

    @Test func per100() throws {
        let cases = try #require(try vectors()["per100"] as? [[String: Any]])
        for c in cases {
            let got = SwimPace.per100(distanceM: try #require(c["distanceM"] as? Double), seconds: try #require(c["seconds"] as? Double))
            #expect(got == c["expect"] as? Double, "\(c)")
        }
    }

    @Test func format() throws {
        let cases = try #require(try vectors()["format"] as? [[String: Any]])
        for c in cases {
            #expect(SwimPace.format(try #require(c["seconds"] as? Double)) == c["expect"] as? String)
        }
    }

    @Test func progress() throws {
        let cases = try #require(try vectors()["progress"] as? [[String: Any]])
        for c in cases {
            let entries = (c["entries"] as? [[String: Any]] ?? []).map {
                SwimEntry(day: $0["day"] as! String, reps: $0["reps"] as! Int, distanceM: $0["distanceM"] as! Int,
                          continuous: $0["continuous"] as? Bool)
            }
            #expect(SwimProgress.metres(entries) == c["expectMetres"] as? Int)
            #expect(SwimProgress.longestContinuous(entries) == c["expectLongest"] as? Int)
        }
    }

    // MARK: Drills and templates

    /// The ten ids written to plans and logs before the catalogue grew. Never rename one.
    static let firstDrills = ["kick-on-side", "six-kick-switch", "catch-up", "fingertip-drag", "snorkel-swim",
                              "single-arm", "fist-swim", "backstroke-kick", "breaststroke-arms", "board-kick"]

    @Test func drillCards() {
        let ids = SwimDrill.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        for id in Self.firstDrills { #expect(ids.contains(id), "\(id) was renamed or removed") }
        for drill in SwimDrill.all {
            #expect(drill.cues.count == 3, "\(drill.name)")
            #expect(!drill.stopIf.isEmpty && !drill.purpose.isEmpty && !drill.feel.isEmpty, "\(drill.name)")
            #expect(!drill.faults.isEmpty, "\(drill.name)")
            #expect(["S", "M", "C", "O"].contains(drill.evidence), "\(drill.name)")
            #expect(!drill.phases.isEmpty && drill.phases.allSatisfy { SwimPhase(rawValue: $0) != nil }, "\(drill.name)")
            for neighbour in [drill.easier, drill.harder].compactMap({ $0 }) {
                #expect(SwimDrill.named(neighbour) != nil, "\(drill.name) points at \(neighbour)")
            }
        }
        for set in SwimTemplates.shortSwim where set.drill != nil {
            #expect(SwimDrill.named(set.drill!) != nil)
        }
    }

    @Test func feelScale() {
        #expect(SwimDrill.feelLabel(1) == "Fell apart")
        #expect(SwimDrill.feelLabel(5) == "Clicked")
        #expect(SwimDrill.feelLabel(0) == nil && SwimDrill.feelLabel(6) == nil)
    }

    /// shared/swim-drills.json is the catalogue the server and routines.py read; ChalkKit's copy is
    /// generated from it by tools/make-swim-drills.py.
    @Test func drillsMatchSharedCatalogue() throws {
        struct File: Decodable { var drills: [SwimDrill] }
        let url = SharedVectorTests.root.appendingPathComponent("shared/swim-drills.json")
        let shared = try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).drills
        #expect(shared == SwimDrill.all, "Run python3 tools/make-swim-drills.py")
    }

    @Test func shortSwimIs400Metres() {
        #expect(SwimTemplates.shortSwim.reduce(0) { $0 + $1.metres } == 400)
    }

    @Test func setSummary() {
        let set = SwimSet(role: .main, stroke: .pull, reps: 6, distanceM: 100, restSeconds: 20, effort: .steady, gear: [.pullBuoy])
        #expect(set.summary == "6 × 100 pull steady with pull buoy, 20 s rest")
        #expect(SwimSet(role: .main, distanceM: 400, effort: .steady).summary == "400 freestyle steady")
        let drill = SwimSet(role: .drill, stroke: .drill, reps: 6, distanceM: 50, restSeconds: 20, drill: "catch-up")
        #expect(drill.summary == "6 × 50 drill (catch-up), 20 s rest")
        #expect(SwimSet(role: .drill, stroke: .drill, reps: 4, distanceM: 25, drill: "six-kick-switch").summary == "4 × 25 drill (6-kick switch)")
        #expect(SwimSet(role: .drill, stroke: .drill, distanceM: 50).summary == "50 drill")
    }

    @Test func phaseGuide() {
        #expect(SwimPhase.guide(week: 1) == .settle)
        #expect(SwimPhase.guide(week: 10) == .aerobicBase)
        #expect(SwimPhase.guide(week: 11) == .threshold)
        #expect(SwimPhase.guide(week: 22) == .distanceAndSpeed)
        #expect(SwimPhase.guide(week: 26) == .consolidate)
    }

    // MARK: Swim rules

    let warmup = SwimSet(role: .warmup, distanceM: 200)
    let build = SwimSet(role: .drill, stroke: .free, reps: 4, distanceM: 50, restSeconds: 15, effort: .steady)
    let cooldown = SwimSet(role: .cooldown, distanceM: 100)

    /// The CSS swim after a leg day: 8 × 100 at CSS.
    var cssSwim: [SwimSet] {
        [warmup, build, SwimSet(role: .main, reps: 8, distanceM: 100, restSeconds: 15, effort: .css), cooldown]
    }

    func main(_ result: SwimRules.Result) -> SwimSet? { result.sets.first { $0.role == .main } }

    @Test func w1GreenChangesNothing() {
        let r = SwimRules.apply(.init(sets: cssSwim, band: .green, phase: .threshold))
        #expect(r.rules.isEmpty)
        #expect(r.sets == cssSwim)
        #expect(r.messages.isEmpty)
    }

    @Test func w2YellowCutsAQuarterAndSteadies() {
        let r = SwimRules.apply(.init(sets: cssSwim, host: .scaled, band: .yellow, recoveryScore: 52, phase: .threshold))
        #expect(r.rules == ["W2"])
        #expect(main(r)?.reps == 6)
        #expect(main(r)?.effort == .steady)
        #expect(r.sets[0] == warmup)
        #expect(r.sets[1].reps == 4)
        #expect(r.messages == ["Eased back a little: main set 6 × 100 freestyle steady, 15 s rest, not 8 × 100 freestyle at CSS, 15 s rest. Recovery is 52%."])
    }

    @Test func w3MinimumOffersTheShortSwim() {
        let r = SwimRules.apply(.init(sets: cssSwim, host: .minimum, band: .red, recoveryScore: 24, phase: .threshold))
        #expect(r.rules == ["W3"])
        #expect(r.shortSwimOffered)
        #expect(r.sets == SwimTemplates.shortSwim)
    }

    @Test func w3RestDropsTheSwim() {
        let r = SwimRules.apply(.init(sets: cssSwim, host: .rest, band: .red))
        #expect(r.dropped)
        #expect(r.sets.isEmpty)
    }

    @Test func w4ShortSleepWithR5() {
        // Green but 4.5 h of sleep: R5 makes the band yellow, so W4 and W2 both apply.
        let r = SwimRules.apply(.init(sets: cssSwim, host: .scaled, band: .yellow, sleepHours: 4.5, phase: .threshold))
        #expect(r.rules == ["W4", "W2"])
        #expect(main(r)?.reps == 6)
        #expect(main(r)?.effort == .steady)
    }

    @Test func w4TestsBecomeSteadySwims() {
        let tests = [warmup, SwimSet(role: .test, distanceM: 400, effort: .test), SwimSet(role: .test, distanceM: 200, effort: .test), cooldown]
        let r = SwimRules.apply(.init(sets: tests, band: .green, sleepHours: 4, phase: .aerobicBase))
        #expect(r.rules.first == "W4")
        #expect(r.sets.filter { $0.role == .test }.isEmpty)
        #expect(r.sets.filter { $0.role == .main }.map(\.distanceM) == [400, 200])
        #expect(r.sets.allSatisfy { !$0.effort.isHard })
    }

    @Test func w5UpperBodyHost() {
        var sets = cssSwim
        sets[2].stroke = .pull
        sets[2].gear = [.pullBuoy]
        let r = SwimRules.apply(.init(sets: sets, band: .green, hostLoadsUpperBody: true, phase: .threshold))
        #expect(r.rules == ["W5"])
        #expect(SwimRules.mainLine(r.sets, was: sets) == "main set 8 × 100 freestyle steady, 15 s rest, not 8 × 100 pull at CSS with pull buoy, 15 s rest")
        #expect(main(r)?.gear == [])
        #expect(main(r)?.stroke == .free)
        #expect(main(r)?.effort == .steady)
        #expect(main(r)?.reps == 8)
        #expect(r.messages == ["Easy on the shoulders after an upper-body session: no paddles or pull buoy, hard sets swum steady."])
    }

    @Test func w6ShoulderFlagHalvesAndEases() {
        let aerobic = [warmup, SwimSet(role: .main, stroke: .pull, reps: 6, distanceM: 100, restSeconds: 20, effort: .steady, gear: [.pullBuoy]), cooldown]
        let r = SwimRules.apply(.init(sets: aerobic, band: .green, shoulderFlag: true, phase: .aerobicBase))
        #expect(r.rules == ["W6"])
        #expect(main(r) == SwimSet(role: .main, stroke: .free, reps: 3, distanceM: 100, restSeconds: 20, effort: .easy))
        #expect(r.messages.first?.contains("Stop the swim if the shoulder hurts.") == true)
    }

    @Test func w6SwapsDrillsThatLoadTheShoulder() {
        let sets = [warmup, SwimSet(role: .drill, stroke: .drill, reps: 4, distanceM: 25, restSeconds: 20, drill: "single-arm"),
                    SwimSet(role: .main, reps: 6, distanceM: 100, restSeconds: 15, effort: .steady),
                    SwimSet(role: .kick, stroke: .drill, reps: 4, distanceM: 25, restSeconds: 20, gear: [.kickboard], drill: "board-kick"),
                    cooldown]
        let r = SwimRules.apply(.init(sets: sets, band: .green, shoulderFlag: true, phase: .aerobicBase))
        #expect(r.rules == ["W6"])
        #expect(r.sets[1] == SwimSet(role: .drill, stroke: .drill, reps: 4, distanceM: 25, restSeconds: 20, drill: "doggy-paddle"))
        #expect(r.sets[3] == SwimSet(role: .kick, stroke: .drill, reps: 4, distanceM: 25, restSeconds: 20, drill: "snorkel-kick"))
        #expect(r.messages == ["Shoulder flagged: easy swimming, half the main set, no paddles or pull buoy, and doggy paddle instead of single arm and kick with the snorkel instead of kick with the board. Stop the swim if the shoulder hurts."])
    }

    @Test func w6TakesTheBoardFromAPlainKick() {
        let sets = [warmup, SwimSet(role: .kick, stroke: .kick, reps: 4, distanceM: 25, restSeconds: 20, gear: [.kickboard]), cooldown]
        let r = SwimRules.apply(.init(sets: sets, band: .green, shoulderFlag: true, phase: .aerobicBase))
        #expect(r.rules == ["W6"])
        #expect(r.sets[1] == SwimSet(role: .kick, stroke: .drill, reps: 4, distanceM: 25, restSeconds: 20, drill: "snorkel-kick"))
        #expect(r.sets[1].summary == "4 × 25 drill (kick with the snorkel), 20 s rest")
    }

    @Test func w6KeepsDrillsThatSpareTheShoulder() {
        for drill in SwimDrill.all where drill.shoulderLoad != .high && !drill.gear.contains(.kickboard) {
            #expect(SwimRules.shoulderSwap(SwimSet(role: .drill, stroke: .drill, distanceM: 25, drill: drill.id)) == nil, "\(drill.id)")
        }
        for drill in SwimDrill.all where drill.shoulderLoad == .high || drill.gear.contains(.kickboard) {
            let swap = SwimRules.shoulderSwap(SwimSet(role: .drill, stroke: .drill, distanceM: 25, drill: drill.id))
            #expect(swap?.shoulderLoad == .low && swap?.gear.contains(.kickboard) == false, "\(drill.id)")
        }
        // Without the flag nothing changes.
        let sets = [SwimSet(role: .drill, stroke: .drill, reps: 4, distanceM: 25, drill: "single-arm")]
        #expect(SwimRules.apply(.init(sets: sets, band: .green, phase: .aerobicBase)).sets == sets)
    }

    var speedWithPaddles: [SwimSet] {
        [warmup, SwimSet(role: .main, reps: 8, distanceM: 50, restSeconds: 20, effort: .steady, gear: [.paddles]), cooldown]
    }

    @Test func w7PaddlesWaitAfterACheckIn() {
        let r = SwimRules.apply(.init(sets: speedWithPaddles, band: .green, phase: .distanceAndSpeed, daysSinceShoulderPain: 40))
        #expect(r.rules == ["W7"])
        #expect(main(r)?.gear == [])
        #expect(main(r)?.reps == 8)
        #expect(r.messages == ["Same set without paddles: a shoulder check-in of 3 or more was 40 days ago, and they wait 56."])
    }

    @Test func w7PaddlesStayAfterFiftySixCleanDays() {
        let r = SwimRules.apply(.init(sets: speedWithPaddles, band: .green, phase: .distanceAndSpeed, daysSinceShoulderPain: 70))
        #expect(r.rules.isEmpty)
        #expect(main(r)?.gear == [.paddles])
        let never = SwimRules.apply(.init(sets: speedWithPaddles, band: .green, phase: .consolidate))
        #expect(never.rules.isEmpty)
    }

    @Test func w7NoPaddlesBeforePhaseFour() {
        let r = SwimRules.apply(.init(sets: speedWithPaddles, band: .green, phase: .threshold))
        #expect(r.rules == ["W7"])
        #expect(r.messages == ["Same set without paddles: they come in from phase 4."])
    }

    @Test func w8DeloadCutsVolumeAndTests() {
        let sets = [warmup, SwimSet(role: .main, reps: 10, distanceM: 100, restSeconds: 15, effort: .steady),
                    SwimSet(role: .kick, stroke: .kick, reps: 4, distanceM: 25, gear: [.kickboard]),
                    SwimSet(role: .test, distanceM: 100, effort: .test), cooldown]
        let r = SwimRules.apply(.init(sets: sets, band: .green, phase: .aerobicBase, deload: true))
        #expect(r.rules == ["W8"])
        #expect(main(r)?.reps == 6)
        #expect(r.sets.first { $0.role == .kick }?.reps == 3)
        #expect(!r.sets.contains { $0.role == .test })
        #expect(r.sets.first == warmup)
    }

    @Test func noReadingLeavesTheSwim() {
        let r = SwimRules.apply(.init(sets: cssSwim, band: nil, phase: .threshold))
        #expect(r.rules.isEmpty)
    }

    @Test func sameInputsSameSwim() {
        let context = SwimRules.Context(sets: cssSwim, host: .scaled, band: .yellow, recoveryScore: 52, sleepHours: 4.5,
                                        hostLoadsUpperBody: true, shoulderFlag: true, phase: .threshold, deload: true)
        #expect(SwimRules.apply(context) == SwimRules.apply(context))
    }

    @Test func hostFollowsTheRecoveryAction() {
        #expect(SwimRules.Host(.none) == .asWritten)
        #expect(SwimRules.Host(.scale(Scaling())) == .scaled)
        #expect(SwimRules.Host(.minimum) == .minimum)
        #expect(SwimRules.Host(.rest) == .rest)
    }

    // MARK: Swim-only days (DECISIONS.md, Swimming, item 3)

    @Test func easySwimDayIsNotATrainingDay() {
        let easy = WeekSession(day: 3, kind: .swim, intensity: .easy)
        let hard = WeekSession(day: 3, kind: .swim, intensity: .hard)
        #expect(!easy.isTrainingDay)
        #expect(easy.occupiesDay)
        #expect(hard.isTrainingDay)
        let week = [WeekSession(day: 0, kind: .lift, intensity: .hard), WeekSession(day: 1, kind: .climb, intensity: .hard),
                    WeekSession(day: 2, kind: .lift, intensity: .hard)]
        // Three training days, then an easy swim: still three in a row.
        #expect(Spacing.allows(easy, on: 3, in: week + [easy]))
        #expect(Spacing.conflict(hard, on: 3, in: week + [hard]) == .tooManyInARow(4))
    }
}
