import CoreGraphics
import Testing
@testable import curse

@Suite("Splash geometry")
struct SplashGeometryTests {
    // MARK: Plans

    @Test func theFirstOpenPlaysInFullAndLaterColdLaunchesAreQuickerAndSkippable() {
        let first = SplashPlan.forLaunch(seen: false, reduceMotion: false, arguments: [])
        #expect(first == .firstOpen)
        #expect(first?.skippable == false)
        let later = SplashPlan.forLaunch(seen: true, reduceMotion: false, arguments: [])
        #expect(later == .coldLaunch)
        #expect(later?.skippable == true)
        #expect(SplashPlan.coldLaunch.settled < SplashPlan.firstOpen.settled)
    }

    @Test func theWeaveFinishesHalfASecondBeforeTheHandOff() {
        for plan in [SplashPlan.firstOpen, .coldLaunch] {
            #expect(plan.settled - plan.build == 0.5)
            #expect(plan.total == plan.settled + plan.exit)
        }
    }

    @Test func reduceMotionShowsTheFinishedWallpaperAndTheSkipArgumentShowsNone() {
        #expect(SplashPlan.forLaunch(seen: false, reduceMotion: true, arguments: []) == .restful)
        #expect(SplashPlan.restful.still)
        #expect(SplashPlan.forLaunch(seen: false, reduceMotion: false, arguments: [SplashPlan.skipArgument]) == nil)
    }

    // MARK: Easing

    @Test func sharesClampAndEasingKeepsItsEnds() {
        #expect(SplashEase.share(-1, 0, 2) == 0)
        #expect(SplashEase.share(1, 0, 2) == 0.5)
        #expect(SplashEase.share(5, 0, 2) == 1)
        #expect(SplashEase.share(1, 1, 1) == 1)
        for ease in [SplashEase.inOut, SplashEase.out] {
            #expect(ease(0) == 0)
            #expect(abs(ease(1) - 1) < 1e-9)
        }
    }

    // MARK: The woven border

    @Test func theMotifIsTheIconsRosetteMirroredAcrossTheColumn() {
        #expect(SplashLoom.motif.count == SplashLoom.across)
        for row in SplashLoom.motif { #expect(row.count == SplashLoom.repeatLength) }
        for across in 0..<SplashLoom.across {
            #expect(SplashLoom.motif[across] == SplashLoom.motif[SplashLoom.across - 1 - across])
        }
        // Petals on the axes, an open centre, pale diagonals between the petals.
        #expect(SplashLoom.motif[4][0] && SplashLoom.motif[4][8] && SplashLoom.motif[0][4] && SplashLoom.motif[8][4])
        #expect(!SplashLoom.motif[4][4])
        #expect(!SplashLoom.motif[3][3] && !SplashLoom.motif[5][5])
    }

    @Test func aRosetteSitsOnTheMiddleOfEveryScreen() {
        for height: CGFloat in [667, 844, 874, 956] {
            let loom = SplashLoom(height: height)
            #expect(loom.firstRowY <= 0 && loom.firstRowY > -SplashLoom.cell * CGFloat(SplashLoom.repeatLength))
            // The rosette's centre row (along index 4) is centred on the screen's middle.
            let centred = (0..<loom.rows).contains { row in
                row % SplashLoom.repeatLength == 4 && abs(loom.rowY(row) + SplashLoom.cell / 2 - height / 2) < 0.001
            }
            #expect(centred)
            #expect(loom.rowY(loom.rows - 1) >= height - SplashLoom.cell)
        }
    }

    @Test func theRightColumnMirrorsTheLeft() {
        let width: CGFloat = 402
        for across in 0..<SplashLoom.across {
            let left = SplashLoom.cellX(across, right: false, screenWidth: width)
            let right = SplashLoom.cellX(across, right: true, screenWidth: width)
            #expect(abs(left + right + SplashLoom.cell - width) < 0.001)
        }
    }

    @Test func rowsAreWovenTopToBottomAndAllFinishBeforeTheBuildEnds() {
        let loom = SplashLoom(height: 874)
        #expect(loom.weft(row: 0, at: 0) == 0)
        let midway = 0.3
        let first = loom.weft(row: 0, at: midway), last = loom.weft(row: loom.rows - 1, at: midway)
        #expect(first == 1 && last == 0)
        for row in 0..<loom.rows { #expect(loom.weft(row: row, at: 1) == 1) }
        for across in 0..<SplashLoom.across { #expect(SplashLoom.warp(across, at: 1) == 1) }
        for index in SplashLoom.stripes.indices { #expect(SplashLoom.stripe(index, at: 1) == 1) }
        #expect(loom.leadingRow(at: 1) == nil)
        if let leading = loom.leadingRow(at: midway) {
            #expect(loom.weft(row: leading, at: midway) > 0 && loom.weft(row: leading, at: midway) < 1)
        } else {
            Issue.record("A row should be on the loom halfway through")
        }
    }

    // MARK: The centre

    @Test func theBranchIsStitchedFromTheFootUpAndFinishesWithTheWeave() {
        let early = EmblemStitching(at: 0.45)
        #expect(early.foot == 1)
        #expect(early.stem > 0 && early.stem < 1)
        #expect(early.leaves[6] > early.leaves[0])
        #expect(EmblemStitching(at: 1) == .finished)
        #expect(EmblemStitching(at: 0) == EmblemStitching(foot: 0, stem: 0, crown: [0, 0, 0, 0],
                                                         leaves: Array(repeating: 0, count: 7)))
    }

    @Test func theLettersRiseInOrderAndEverythingIsShownByTheEnd() {
        let rising = SplashReveal(at: 0.78)
        #expect(rising.letters == rising.letters.sorted(by: >))
        let done = SplashReveal(at: 1)
        #expect(done.letters.allSatisfy { $0 == 1 })
        #expect(done.diamonds == 1 && done.crosses == 1 && done.thread == 1 && done.arabic == 1)
    }

    @Test func theHandOffClearsTheMarksFirstAndHomeOnlyAfterTheBranchHasLanded() {
        let start = SplashHandoffMotion(at: 0)
        #expect(start.marks == 1 && start.ground == 1 && start.flight == 0 && start.borderShift == 0)
        let early = SplashHandoffMotion(at: 0.2)
        #expect(early.marks == 0 && early.ground == 1)
        let landed = SplashHandoffMotion(at: 0.75)
        #expect(landed.flight == 1 && landed.ground < 1 && landed.borderOpacity == 0)
        let end = SplashHandoffMotion(at: 1)
        #expect(end.ground == 0 && end.borderShift == 1)
        // Home's header never shows while the wordmark is still moving.
        for step in 0...100 {
            let motion = SplashHandoffMotion(at: Double(step) / 100)
            if motion.ground < 1 { #expect(motion.flight == 1 && motion.wordmarkFlight == 1) }
            #expect(motion.wordmarkFlight <= motion.flight)
        }
    }

    @Test func withNowhereToLandTheArtworkFadesBeforeTheGroundClears() {
        for step in 0...100 {
            let motion = SplashHandoffMotion(fadingAt: Double(step) / 100)
            #expect(motion.flight == 0 && motion.wordmarkFlight == 0 && motion.borderShift == 0)
            if motion.ground < 1 { #expect(motion.centre == 0 && motion.marks == 0 && motion.borderOpacity == 0) }
        }
        #expect(SplashHandoffMotion(fadingAt: 1).ground == 0)
    }

    @Test func theCentreScalesToTheScreenAndStaysInsideTheBorders() {
        let design = SplashLayout(size: SplashLayout.design)
        #expect(design.scale == 1)
        #expect(design.emblemTop == 215)
        let small = SplashLayout(size: CGSize(width: 375, height: 667))
        #expect(small.scale < 1)
        #expect(small.point(195, 110).y > 0)
        for size in [CGSize(width: 375, height: 667), CGSize(width: 402, height: 874), CGSize(width: 440, height: 956)] {
            let layout = SplashLayout(size: size)
            for mark in layout.diamonds {
                #expect(mark.centre.x - mark.side / 2 > SplashLoom.width)
                #expect(mark.centre.x + mark.side / 2 < size.width - SplashLoom.width)
            }
            #expect(layout.wordmarkRoom > 0)
        }
    }

    @Test func theMarksAreStitchedFromTheCentreOut() {
        #expect(SplashMarks.checker.count == 9)
        #expect(SplashMarks.checker.first.map { $0.x == 2 && $0.y == 2 } == true)
        #expect(SplashMarks.ring.count == 16)
        #expect(!SplashMarks.ring.contains { $0.x == 3 && $0.y == 3 })
    }
}
