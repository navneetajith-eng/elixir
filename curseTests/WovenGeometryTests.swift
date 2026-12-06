import CoreGraphics
import Testing
@testable import curse

@Suite("Woven geometry")
struct WovenGeometryTests {
    @Test func aBandIsFilledByWholeRepeats() {
        let bands: [(length: CGFloat, pitch: CGFloat)] = [(361, 44), (174, 9.6), (20, 44), (393, 14), (361, 4)]
        for band in bands {
            let fit = WovenGeometry.fitted(length: band.length, pitch: band.pitch)
            #expect(fit.count >= 1)
            #expect(abs(CGFloat(fit.count) * fit.pitch - band.length) < 0.0001, "length \(band.length)")
            if band.length >= band.pitch {
                #expect(fit.pitch > band.pitch * 2 / 3 && fit.pitch < band.pitch * 2, "pitch \(fit.pitch) for \(band.pitch)")
            }
        }
    }

    @Test func anAlternatingBandEndsAsItStarts() {
        for length: CGFloat in [361, 349, 174.5, 20, 393] {
            let fit = WovenGeometry.fittedOdd(length: length, pitch: 14)
            #expect(!fit.count.isMultiple(of: 2))
            #expect(abs(CGFloat(fit.count) * fit.pitch - length) < 0.0001, "length \(length)")
        }
        #expect(WovenGeometry.fittedOdd(length: 0, pitch: 14).count == 0)
    }

    @Test func aBandWithNoLengthOrPitchHasNoRepeats() {
        #expect(WovenGeometry.fitted(length: 0, pitch: 10).count == 0)
        #expect(WovenGeometry.fitted(length: 100, pitch: 0).count == 0)
        #expect(WovenGeometry.latticeCentres(in: .zero, pitch: 44).isEmpty)
        #expect(WovenGeometry.latticeCentres(in: CGSize(width: 100, height: 100), pitch: 0).isEmpty)
    }

    @Test func latticeIsTheSameFromEitherEdgeAndCoversTheCard() {
        let size = CGSize(width: 361, height: 190)
        let pitch = WovenGeometry.fitted(length: size.width, pitch: 44).pitch
        let centres = WovenGeometry.latticeCentres(in: size, pitch: pitch)
        func has(_ point: CGPoint) -> Bool {
            centres.contains { abs($0.x - point.x) < 0.001 && abs($0.y - point.y) < 0.001 }
        }
        for centre in centres {
            #expect(centre.x >= -0.001 && centre.x <= size.width + 0.001)
            #expect(has(CGPoint(x: size.width - centre.x, y: centre.y)), "no mirror of \(centre)")
        }
        #expect(has(.zero))
        #expect(has(CGPoint(x: size.width, y: 0)))
        #expect((centres.map(\.y).max() ?? 0) >= size.height)
    }

    @Test func latticeRowsInterlock() {
        let centres = WovenGeometry.latticeCentres(in: CGSize(width: 200, height: 100), pitch: 40)
        let first = centres.filter { $0.y == 0 }.map(\.x)
        let second = centres.filter { $0.y == 20 }.map(\.x)
        #expect(first == [0, 40, 80, 120, 160, 200])
        #expect(second == [20, 60, 100, 140, 180])
    }

    @Test func plaitedCellsAlwaysCrossTheirNeighbours() {
        for row in -4...4 {
            for column in -4...4 {
                let across = WovenGeometry.plaitRunsAcross(column: column, row: row)
                #expect(WovenGeometry.plaitRunsAcross(column: column + 1, row: row) != across)
                #expect(WovenGeometry.plaitRunsAcross(column: column, row: row + 1) != across)
            }
        }
    }

    @Test func netBandStartsAndEndsOnARowOfKnots() {
        let bands: [(size: CGSize, mesh: CGFloat)] = [
            (CGSize(width: 352, height: 14), 7), (CGSize(width: 352, height: 10), 7), (CGSize(width: 174.5, height: 22), 11),
        ]
        for band in bands {
            let net = WovenGeometry.netKnots(in: band.size, mesh: band.mesh)
            let rows = Set(net.knots.map { ($0.y / (net.down / 2)).rounded() })
            #expect(net.knots.allSatisfy { abs($0.y / (net.down / 2) - ($0.y / (net.down / 2)).rounded()) < 0.0001 })
            #expect(rows.contains(0))
            #expect(abs((rows.max() ?? 0) * net.down / 2 - band.size.height) < 0.0001, "height \(band.size.height)")
            #expect(abs((band.size.width / net.across).rounded() * net.across - band.size.width) < 0.0001)
            #expect(net.down > band.mesh * 2 / 3 && net.down < band.mesh * 3 / 2)
        }
        #expect(WovenGeometry.netKnots(in: .zero, mesh: 7).knots.isEmpty)
        #expect(WovenGeometry.netKnots(in: CGSize(width: 100, height: 14), mesh: 0).knots.isEmpty)
    }

    @Test func archSidesStayUprightBelowTheShoulder() {
        #expect(WovenGeometry.archRise(width: 174, height: 136) == CGFloat(136) * 0.42)
        #expect(WovenGeometry.archRise(width: 20, height: 136) == 18)
        #expect(WovenGeometry.archRise(width: 174, height: 0) == 0)
    }
}

@Suite("Tatreez star")
struct TatreezStarTests {
    private let span = -TatreezStar.radius...TatreezStar.radius

    @Test func hasEightPoints() {
        for (dx, dy) in [(6, 0), (-6, 0), (0, 6), (0, -6), (4, 4), (-4, 4), (4, -4), (-4, -4)] {
            #expect(TatreezStar.isStitched(dx: dx, dy: dy), "point \(dx),\(dy)")
        }
        for (dx, dy) in [(5, 5), (6, 1), (1, 6), (5, 2), (7, 0), (4, 2), (2, 4), (-4, 2), (2, -4)] {
            #expect(!TatreezStar.isStitched(dx: dx, dy: dy), "notch \(dx),\(dy)")
        }
    }

    @Test func isTheSameTurnedOrMirrored() {
        for dy in span {
            for dx in span {
                let stitched = TatreezStar.isStitched(dx: dx, dy: dy)
                #expect(TatreezStar.isStitched(dx: -dx, dy: dy) == stitched)
                #expect(TatreezStar.isStitched(dx: dy, dy: dx) == stitched)
            }
        }
    }

    @Test func stitchCountIsASquarePlusFourPointsLessEightNotches() {
        let stitches = span.reduce(0) { total, dy in total + span.filter { TatreezStar.isStitched(dx: $0, dy: dy) }.count }
        #expect(stitches == 89)
    }

    @Test func ribbonStarIsTheSameStarOnNineStitches() {
        let reach = -TatreezStar.ribbonRadius...TatreezStar.ribbonRadius
        #expect(TatreezStar.ribbonSide == 9)
        for (dx, dy) in [(4, 0), (-4, 0), (0, 4), (0, -4), (3, 3), (-3, 3), (3, -3), (-3, -3), (0, 0)] {
            #expect(TatreezStar.isRibbonStitch(dx: dx, dy: dy), "point \(dx),\(dy)")
        }
        for (dx, dy) in [(3, 1), (1, 3), (-3, 1), (1, -3), (4, 1), (4, 4), (5, 0)] {
            #expect(!TatreezStar.isRibbonStitch(dx: dx, dy: dy), "notch \(dx),\(dy)")
        }
        for dy in reach {
            for dx in reach {
                let stitched = TatreezStar.isRibbonStitch(dx: dx, dy: dy)
                #expect(TatreezStar.isRibbonStitch(dx: -dx, dy: dy) == stitched)
                #expect(TatreezStar.isRibbonStitch(dx: dy, dy: dx) == stitched)
            }
        }
        let stitches = reach.reduce(0) { total, dy in total + reach.filter { TatreezStar.isRibbonStitch(dx: $0, dy: dy) }.count }
        #expect(stitches == 45)
    }

    @Test func rimIsWorkedStitchesBesideUnworkedOnes() {
        #expect(TatreezStar.isRim(dx: 6, dy: 0))
        #expect(TatreezStar.isRim(dx: 4, dy: 4))
        #expect(!TatreezStar.isRim(dx: 0, dy: 0))
        #expect(!TatreezStar.isRim(dx: 7, dy: 0))
        for dy in span {
            for dx in span where TatreezStar.isRim(dx: dx, dy: dy) {
                #expect(TatreezStar.isStitched(dx: dx, dy: dy))
            }
        }
    }
}

@Suite("Script lettering")
struct ScriptLetteringTests {
    @Test(arguments: Lexicon.allCases)
    func headWordIsTheStartOfTheTerm(_ term: Lexicon) {
        #expect(!term.headWord.isEmpty)
        #expect(term.arabic.hasPrefix(term.headWord))
        #expect(!term.headWord.contains(" "))
    }

    @Test(arguments: Lexicon.allCases)
    func initialIsOneLetterOfTheHeadWord(_ term: Lexicon) {
        #expect(term.initial.unicodeScalars.count == 1)
        #expect(term.headWord.precomposedStringWithCanonicalMapping.contains(term.initial))
    }

    @Test(arguments: Lexicon.allCases)
    func initialSkipsTheDefiniteArticle(_ term: Lexicon) {
        if term.headWord.hasPrefix("ال") {
            #expect(term.initial != "ا", "\(term) kept the article")
        }
    }

    @Test func homeBoxesSetTheirOwnTerms() {
        #expect(Lexicon.todaysWorkout.headWord == "تمرين")
        #expect(Lexicon.sessionInProgress.headWord == "جلسة")
        #expect(Lexicon.streak.headWord == "أسابيع")
        #expect(Lexicon.volume.initial == "\u{062D}")
        #expect(Lexicon.brand.initial == "\u{0625}")
        #expect(Lexicon.startSession.initial == "\u{0627}")
    }
}
