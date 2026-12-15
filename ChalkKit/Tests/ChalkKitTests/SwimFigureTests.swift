import Foundation
import Testing
@testable import ChalkKit

struct SwimFigureTests {
    private func length(_ a: FigurePoint, _ b: FigurePoint) -> Double { hypot(a.x - b.x, a.y - b.y) }
    private let steps = (0..<60).map { Double($0) / 60 }

    @Test func everyDrillHasItsOwnFigure() {
        for drill in SwimDrill.all {
            #expect(!SwimFigure.for(drill.id).fallback, "\(drill.id) falls back to plain crawl")
        }
        #expect(SwimFigure.for("not-a-drill").fallback)
    }

    @Test func limbsKeepTheirLength() {
        let m = MoveAnimation.self
        for drill in SwimDrill.all {
            let figure = SwimFigure.for(drill.id)
            for u in steps {
                let j = figure.joints(at: u)
                #expect(abs(length(j.shoulder, j.elbow) - m.upperArmLength) < 1e-6, "\(drill.id) upper arm at \(u)")
                #expect(abs(length(j.elbow, j.hand) - m.forearmLength) < 1e-6, "\(drill.id) forearm at \(u)")
                #expect(abs(length(j.neck, j.elbow2) - m.upperArmLength) < 1e-6, "\(drill.id) far upper arm at \(u)")
                #expect(abs(length(j.hip, j.knee) - m.thighLength) < 1e-6, "\(drill.id) thigh at \(u)")
                #expect(abs(length(j.knee, j.ankle) - m.shinLength) < 1e-6, "\(drill.id) shin at \(u)")
            }
        }
    }

    /// The end of the loop runs into its start, so it doesn't jump. Push and glide fades
    /// out and back in instead.
    @Test func loopsWithoutAJump() {
        for drill in SwimDrill.all where drill.id != "streamline-glide" {
            let figure = SwimFigure.for(drill.id)
            let start = figure.joints(at: 0), end = figure.joints(at: 0.99999)
            for (a, b) in zip(start.all, end.all) {
                #expect(length(a, b) < 0.01, "\(drill.id) jumps at the loop at joint \(start.all.firstIndex(of: a) ?? -1)")
            }
        }
        let glide = SwimFigure.for("streamline-glide")
        #expect(glide.joints(at: 0.99).opacity < 0.2)
    }

    @Test func crawlPullsUnderAndRecoversOver() {
        let figure = SwimFigure.for("snorkel-swim")
        // The near arm's phase is the loop's position for plain crawl.
        let pull = figure.joints(at: 0.4)
        #expect(pull.hand.y < -0.1)
        let recovery = figure.joints(at: 0.8)
        #expect(recovery.elbow.y > 0.03)
        #expect(!recovery.snorkel.isEmpty && recovery.snorkel.last!.y > 0)
    }

    @Test func fingertipsTrailAtTheSurface() {
        let j = SwimFigure.for("fingertip-drag").joints(at: 0.8)
        #expect(j.elbow.y > 0.05)
        #expect(abs(j.hand.y) < 0.04)
    }

    @Test func catchUpKeepsAHandInFront() {
        let figure = SwimFigure.for("catch-up")
        for u in steps {
            let j = figure.joints(at: u)
            #expect(max(j.hand.x, j.hand2.x) > j.head.x, "no hand in front at \(u)")
        }
    }

    @Test func singleArmRestsTheOtherArm() {
        let figure = SwimFigure.for("single-arm")
        for u in steps {
            let j = figure.joints(at: u)
            #expect(j.hand2.y < 0 && abs(j.hand2.x - j.hip.x) < 0.08, "resting hand leaves the side at \(u)")
        }
    }

    @Test func zeroToSixStartsWithNoKick() {
        let figure = SwimFigure.for("zero-to-six")
        let a = figure.joints(at: 0.02), b = figure.joints(at: 0.2)
        #expect(length(a.ankle, b.ankle) < 0.01)
        let c = figure.joints(at: 0.8), d = figure.joints(at: 0.83)
        #expect(length(c.ankle, d.ankle) > 0.005)
    }

    @Test func bobsGoUnderAndComeUp() {
        let figure = SwimFigure.for("bobs")
        let under = figure.joints(at: 0.5)
        #expect(under.head.y + MoveAnimation.headRadius < 0)
        #expect(!under.bubbles.isEmpty)
        let up = figure.joints(at: 0.95)
        #expect(up.head.y > 0)
        #expect(up.bubbles.isEmpty)
        // Feet stay on the floor, hands on the wall.
        #expect(abs(under.ankle.y - up.ankle.y) < 1e-9)
        #expect(length(under.hand, up.hand) < 1e-9)
    }

    @Test func boardFloatsUnderTheForearms() {
        let j = SwimFigure.for("board-kick").joints(at: 0.3)
        #expect(j.board.count == 2)
        #expect(abs(j.board[0].y) < 0.02)
        #expect(j.board[0].x < j.elbow.x && j.board[1].x > j.hand.x)
    }

    @Test func boundsHoldTheWholeLoop() {
        for drill in SwimDrill.all {
            let figure = SwimFigure.for(drill.id)
            let box = figure.bounds()
            for u in steps {
                for p in figure.joints(at: u).all {
                    #expect(p.x > box.minX && p.x < box.maxX && p.y > box.minY && p.y < box.maxY, "\(drill.id) leaves its box")
                }
            }
            // The surface always shows.
            #expect(box.minY < 0 && box.maxY > 0)
        }
    }
}
