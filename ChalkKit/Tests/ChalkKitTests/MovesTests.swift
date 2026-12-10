import Testing
@testable import ChalkKit

struct MovesTests {
    // Every move in the seed library gets the figure a person would expect.
    @Test(arguments: [
        ("Weighted pull-up", MovementPattern.verticalPull), ("Chest-supported row", .horizontalPull),
        ("Lat pulldown, neutral grip", .verticalPull), ("Wide-grip pulldown", .verticalPull), ("Hammer curl", .curl),
        ("Overhead press", .verticalPush), ("Landmine press", .verticalPush), ("Incline dumbbell press", .horizontalPush),
        ("Dips", .horizontalPush), ("Close-grip push-up", .pushUp), ("Cable chest press", .horizontalPush),
        ("Cable lateral raise", .lateralRaise), ("Triceps pushdown", .tricepsExtension), ("Push-up", .pushUp),
        ("Back squat", .squat), ("Safety-bar squat", .squat), ("Romanian deadlift", .hinge),
        ("Bulgarian split squat", .lunge), ("Hanging knee raise", .trunkFlexion), ("Pallof press", .antiRotation),
        ("Face pull", .pullApart), ("Cable external rotation", .externalRotation), ("Side-lying external rotation", .externalRotation),
        ("Band pull-apart", .pullApart), ("Scapular push-up", .pushUp), ("Scapular pull-up", .hang),
        ("Prone Y raise", .lateralRaise), ("Isometric external rotation hold", .externalRotation),
        ("Half-kneeling landmine press", .verticalPush), ("Bottoms-up kettlebell carry", .carry),
        ("Thoracic opener", .stretch), ("Dead hang", .hang), ("Hip flexor stretch", .stretch), ("Campus ladder", .campus),
        ("Ankle dorsiflexion rock", .stretch), ("90/90 hip switch", .stretch), ("World's greatest stretch", .stretch),
        ("Lateral lunge", .lunge), ("Cossack squat", .lunge), ("Wall sit", .squat), ("Box jump", .squat),
        ("Single-leg Romanian deadlift", .hinge),
    ])
    func infersLibraryPatterns(name: String, expected: MovementPattern) {
        #expect(MovementPattern.infer(name: name) == expected)
    }

    @Test func fallsBackOnMusclesThenCategory() {
        #expect(MovementPattern.infer(name: "Mystery machine", muscles: ["hamstrings"]) == .hinge)
        #expect(MovementPattern.infer(name: "Something", category: .mobility) == .stretch)
        #expect(MovementPattern.infer(name: "Something") == .squat)
    }

    // Limbs never stretch or shrink between frames, and the figure stays in its box.
    @Test(arguments: MovementPattern.allCases)
    func figuresKeepTheirShape(pattern: MovementPattern) {
        let animation = MoveAnimation.for(pattern)
        var lengths: [Double]?
        for step in 0..<40 {
            let pose = animation.pose(at: Double(step) / 40)
            let j = animation.joints(pose)
            for p in j.all {
                #expect(p.x > -0.02 && p.x < 1.02 && p.y > 0 && p.y < 1.02, "\(pattern) leaves the frame at \(p)")
            }
            // Foreshortened front-view arms change length on purpose; legs and torso never do.
            let now = [j.hip.distance(to: j.knee), j.knee.distance(to: j.foot), j.hip2.distance(to: j.knee2),
                       j.knee2.distance(to: j.foot2), j.neck.distance(to: j.head)]
            if let lengths {
                for (a, b) in zip(lengths, now) { #expect(abs(a - b) < 1e-9) }
            } else {
                lengths = now
            }
        }
    }

    @Test func plantedFeetStayPut() {
        let squat = MoveAnimation.for(.squat)
        for t in stride(from: 0.0, to: 1.0, by: 0.05) {
            let j = squat.joints(squat.pose(at: t))
            #expect(abs(j.foot.x - 0.5) < 1e-9 && abs(j.foot.y - MoveAnimation.ground - MoveAnimation.ankleHeight) < 1e-9)
            // Flat on the floor: heel and toe both down.
            let sole = MoveAnimation.ground + MoveAnimation.soleHeight
            #expect(abs(j.heel.y - sole) < 1e-6 && abs(j.toe.y - sole) < 1e-6)
        }
    }

    @Test func repFollowsItsTempo() {
        let a = MoveAnimation.for(.hinge)
        #expect(a.pose(at: 0) == a.pose(at: 1))
        #expect(a.pose(at: 0) == a.keyframes[0])
        #expect(a.pose(at: a.endHold) == a.keyframes.last)
        // The lowering takes longer than the lift.
        #expect(a.tempo.out > a.tempo.back)
        #expect(abs(a.seconds - a.tempo.total) < 1e-12)
    }

    // A heel lifts when the ankle rises: the back foot of a lunge stands on its toes.
    @Test func backFootOfALungeIsOnItsToes() {
        let lunge = MoveAnimation.for(.lunge)
        let j = lunge.joints(lunge.keyframes[1])
        let sole = MoveAnimation.ground + MoveAnimation.soleHeight
        #expect(abs(j.toe2.y - sole) < 1e-6)
        #expect(j.heel2.y > sole + 0.01)
    }

    // Nothing sinks into the floor or the bench.
    @Test(arguments: MovementPattern.allCases)
    func nothingGoesThroughTheFloor(_ pattern: MovementPattern) {
        let a = MoveAnimation.for(pattern)
        for i in 0..<40 {
            let j = a.joints(a.pose(at: Double(i) / 40))
            for p in j.all {
                #expect(p.y > MoveAnimation.ground - 1e-6, "\(pattern) goes below the floor at \(p)")
            }
        }
    }

    // A loaded bar travels in a line over the middle of the foot, as it does when the lift is balanced.
    @Test(arguments: [MovementPattern.squat, .hinge, .verticalPush])
    func barStaysOverMidfoot(_ pattern: MovementPattern) {
        let a = MoveAnimation.for(pattern)
        for i in 0..<40 {
            let j = a.joints(a.pose(at: Double(i) / 40))
            #expect(abs(j.hand.x - j.midfoot.x) < 0.04, "\(pattern) bar is \(j.hand.x - j.midfoot.x) off midfoot at step \(i)")
        }
    }

    @Test func defaultsFitTheMove() {
        let squat = DefaultPrescription.for(pattern: .squat, category: .lift, measure: .reps)
        #expect(squat.sets == 3 && squat.repMin == 5 && squat.repMax == 7 && squat.rpeTarget == 8 && squat.role == .main)
        let curl = DefaultPrescription.for(pattern: .curl, category: .lift, measure: .reps)
        #expect(curl.repMin == 10 && curl.restSeconds == 60 && curl.role == .accessory)
        let er = DefaultPrescription.for(pattern: .externalRotation, category: .prehab, measure: .reps)
        #expect(er.role == .shoulder && er.repMax == 15)
        let stretch = DefaultPrescription.for(pattern: .stretch, category: .mobility, measure: .seconds)
        #expect(stretch.progression == .none && stretch.role == .mobility && stretch.repMin == 30)
        let hang = DefaultPrescription.for(pattern: .hang, category: .climbStrength, measure: .seconds)
        #expect(hang.role == .main)
    }

    @Test(arguments: MovementPattern.allCases)
    func boundsFrameTheWholeRep(_ pattern: MovementPattern) {
        let a = MoveAnimation.for(pattern)
        let b = a.bounds()
        #expect(abs((b.maxX - b.minX) - (b.maxY - b.minY)) < 1e-9)
        for i in 0..<12 {
            for p in a.joints(a.pose(at: Double(i) / 12)).all {
                #expect(p.x > b.minX && p.x < b.maxX && p.y > b.minY && p.y < b.maxY)
            }
        }
    }
    @Test func musclesLightTheRightParts() {
        #expect(MuscleRegion.regions(muscles: ["quads", "glutes"], pattern: .squat) == [.quads, .glutes])
        #expect(MuscleRegion.regions(muscles: ["Upper back", "lats"], pattern: .horizontalPull) == [.upperBack])
        #expect(MuscleRegion.regions(muscles: ["grip", "traps"], pattern: .carry) == [.forearms, .upperBack])
        // Nothing it can draw: the pattern's usual muscles.
        #expect(MuscleRegion.regions(muscles: [], pattern: .verticalPull) == [.upperBack, .biceps])
        #expect(MuscleRegion.regions(muscles: ["thoracic spine"], pattern: .stretch).isEmpty)
        #expect(MuscleRegion.triceps.isBack && !MuscleRegion.biceps.isBack)
    }

    @Test(arguments: MovementPattern.allCases.filter { $0 != .stretch })
    func everyWorkingPatternLightsSomething(_ pattern: MovementPattern) {
        #expect(!MuscleRegion.defaults(for: pattern).isEmpty)
    }

    @Test(arguments: MovementPattern.allCases)
    func effortPeaksAtTheHold(_ pattern: MovementPattern) {
        let a = MoveAnimation.for(pattern)
        #expect(a.effort(at: 0) == 0)
        #expect(a.effort(at: a.endHold) == 1)
        #expect(a.effort(at: 0.999) < 0.05)
        for i in 0...40 { let e = a.effort(at: Double(i) / 40); #expect(e >= 0 && e <= 1) }
    }
    // The 90/90 hip switch is seated on the floor, not the kneeling lunge the other stretches share.
    @Test func hipSwitchHasItsOwnSeatedFigure() {
        let a = MoveAnimation.for(.stretch, named: "90/90 hip switch")
        #expect(a.view == .front && a.keyframes.count == 5)
        #expect(MoveAnimation.for(.stretch, named: "Couch stretch").view == .side)
        #expect(MoveAnimation.for(.squat, named: "90/90 squat").view == .side)
        let b = a.bounds()
        for i in 0..<48 {
            let j = a.joints(a.pose(at: Double(i) / 48))
            // Seated: the hips sit low, the knees and ankles stay just clear of the floor.
            #expect(j.hip.y < MoveAnimation.ground + 0.06)
            for p in [j.knee, j.knee2, j.foot, j.foot2] {
                #expect(p.y >= MoveAnimation.ground + 0.012, "a leg sinks into the floor at step \(i): \(p)")
            }
            for p in j.all {
                #expect(p.y > MoveAnimation.ground - 1e-6)
                #expect(p.x > b.minX && p.x < b.maxX && p.y > b.minY && p.y < b.maxY)
            }
        }
        // It switches sides: the knees end up mirrored.
        let start = a.joints(a.keyframes[0]), end = a.joints(a.keyframes[4])
        #expect(abs((start.knee.x - 0.5) + (end.knee2.x - 0.5)) < 1e-9)
    }
    @Test(arguments: ["Cat-cow", "Pigeon stretch", "Couch stretch"])
    func namedStretchesStayOnTheFloor(_ name: String) {
        let a = MoveAnimation.for(.stretch, named: name)
        #expect(a.view == .side && a.keyframes != MoveAnimation.for(.stretch).keyframes)
        let b = a.bounds()
        for i in 0..<40 {
            let j = a.joints(a.pose(at: Double(i) / 40))
            for p in j.all {
                #expect(p.y > MoveAnimation.ground - 1e-6, "\(name) goes below the floor at \(p)")
                #expect(p.x > b.minX && p.x < b.maxX && p.y > b.minY && p.y < b.maxY)
            }
            if name == "Couch stretch" {
                // The back knee stays down by the wall, the front foot planted.
                #expect(abs(j.knee.y - (MoveAnimation.ground + 0.024)) < 0.004, "back knee lifts at step \(i): \(j.knee)")
                #expect(abs(j.knee.x - 0.30) < 0.006 && j.foot.x > 0.262, "back leg leaves the wall at step \(i)")
                #expect(abs(j.foot2.y - (MoveAnimation.ground + MoveAnimation.ankleHeight)) < 0.004, "front foot lifts at step \(i): \(j.foot2)")
                #expect(abs(j.foot2.x - 0.56) < 0.006, "front foot slides at step \(i): \(j.foot2)")
            }
            if name == "Cat-cow" {
                // Hands and knees stay planted while the back moves.
                #expect(abs(j.knee.y - (MoveAnimation.ground + 0.024)) < 0.002, "knee lifts at step \(i): \(j.knee)")
                #expect(abs(j.hand.x - j.shoulder.x) < 0.001)
            }
        }
    }

    @Test func stretchMusclesLightTheirParts() {
        #expect(MuscleRegion.regions(muscles: ["glutes", "hip flexors"], pattern: .stretch) == [.glutes, .quads])
        #expect(MuscleRegion.regions(muscles: ["back", "upper back"], pattern: .stretch) == [.lowerBack, .upperBack])
    }

    @Test func catCowRoundsAndArchesTheBack() {
        let a = MoveAnimation.catCow
        let cow = a.joints(a.keyframes[0]), cat = a.joints(a.keyframes[1])
        func lift(_ j: FigureJoints) -> Double { j.spineMid.y - (j.hip.y + j.neck.y) / 2 }
        #expect(lift(cow) < -0.01 && lift(cat) > 0.01)
        // The head comes up in the cow and drops in the cat.
        #expect(cow.head.y > cow.neck.y && cat.head.y < cat.neck.y)
    }
}
