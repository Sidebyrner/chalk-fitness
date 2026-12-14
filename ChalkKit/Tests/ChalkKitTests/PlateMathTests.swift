import Testing
@testable import ChalkKit

struct PlateMathTests {
    @Test func toolFromEquipment() {
        #expect(LoadTool(equipment: "Barbell") == .bar(name: "bar", weight: 45))
        #expect(LoadTool(equipment: "Barbell, bench") == .bar(name: "bar", weight: 45))
        #expect(LoadTool(equipment: "Trap bar") == .bar(name: "trap bar", weight: 45))
        #expect(LoadTool(equipment: "Safety squat bar") == .bar(name: "safety bar", weight: 65))
        #expect(LoadTool(equipment: "EZ bar, bench") == .bar(name: "EZ bar", weight: 25))
        #expect(LoadTool(equipment: "Dumbbells or barbell") == .dumbbell)
        #expect(LoadTool(equipment: "Kettlebell") == .dumbbell)
        #expect(LoadTool(equipment: "Cable") == .plain)
        #expect(LoadTool(equipment: "") == .plain)
    }

    @Test func fewestPlates() {
        #expect(PlateMath.load(135, bar: 45).perSide == [45])
        #expect(PlateMath.load(225, bar: 45).perSide == [45, 45])
        #expect(PlateMath.load(105, bar: 45).perSide == [25, 5])
        #expect(PlateMath.load(185, bar: 45).perSide == [45, 25])
        #expect(PlateMath.load(155, bar: 65).perSide == [45])
        #expect(PlateMath.load(50, bar: 45).perSide == [2.5])
    }

    @Test func beltStack() {
        #expect(PlateMath.stack(0).isEmpty)
        #expect(PlateMath.stack(35) == [35])
        #expect(PlateMath.stack(45) == [45])
        #expect(PlateMath.stack(60) == [45, 10, 5])
        #expect(PlateMath.stack(72.5) == [45, 25, 2.5])
        // Rounds down to what plates can make.
        #expect(PlateMath.stack(13) == [10, 2.5])
    }

    @Test func justTheBar() {
        let load = PlateMath.load(45, bar: 45)
        #expect(load.perSide.isEmpty)
        #expect(load.loadable == 45)
        #expect(!load.underBar)
    }

    @Test func underTheBar() {
        let load = PlateMath.load(30, bar: 45)
        #expect(load.underBar)
        #expect(load.loadable == 45)
    }

    @Test func roundsDownToWhatLoads() {
        let load = PlateMath.load(137.5, bar: 45)
        #expect(load.perSide == [45])
        #expect(load.loadable == 135)
    }

    @Test func rulerStep() {
        #expect(PlateMath.step(increment: 10) == 5)
        #expect(PlateMath.step(increment: 2.5) == 2.5)
        #expect(PlateMath.step(increment: 0) == 5)
    }
}
