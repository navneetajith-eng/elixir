import CoreGraphics
import Testing
@testable import curse

@Suite("Thread geometry")
struct ThreadGeometryTests {
    private func near(_ a: CGPoint, _ b: CGPoint, _ tolerance: CGFloat = 0.001) -> Bool {
        abs(a.x - b.x) < tolerance && abs(a.y - b.y) < tolerance
    }

    // MARK: Paths

    @Test func aPathKnowsItsLengthAndWhereAlongItAPointIs() {
        let path = ThreadPath([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10)])
        #expect(path.length == 20)
        #expect(near(path.locate(15).point, CGPoint(x: 10, y: 5)))
        #expect(abs(path.locate(15).angle - .pi / 2) < 0.0001)
        #expect(near(path.locate(-4).point, CGPoint(x: 0, y: 0)))
        #expect(near(path.locate(99).point, CGPoint(x: 10, y: 10)))
    }

    @Test func aSliceRunsBetweenItsSharesAndKeepsTheCornersInside() {
        let path = ThreadPath([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10)])
        let slice = path.slice(from: 0.25, to: 0.75)
        #expect(slice.count == 3)
        #expect(near(slice[0], CGPoint(x: 5, y: 0)))
        #expect(near(slice[1], CGPoint(x: 10, y: 0)))
        #expect(near(slice[2], CGPoint(x: 10, y: 5)))
        #expect(path.slice(from: 0.5, to: 0.5).isEmpty)
        #expect(ThreadPath([CGPoint(x: 1, y: 1)]).slice(from: 0, to: 1).isEmpty)
    }

    @Test func curvesAndStraightRunsEndWhereTheyAreAimed() {
        let curve = ThreadPath.bezier(CGPoint(x: 0, y: 0), CGPoint(x: 5, y: 9), CGPoint(x: 20, y: 9),
                                      CGPoint(x: 30, y: 2), steps: 12)
        #expect(curve.count == 13)
        #expect(near(curve[0], CGPoint(x: 0, y: 0)) && near(curve[12], CGPoint(x: 30, y: 2)))
        let run = ThreadPath.straight([CGPoint(x: 0, y: 0), CGPoint(x: 9, y: 0)], step: 2)
        #expect(run.count == 6)
        #expect(near(run.last ?? .zero, CGPoint(x: 9, y: 0)))
        #expect(ThreadPath.straight([CGPoint(x: 0, y: 0), CGPoint(x: 9, y: 0)]).count == 2)
    }

    // MARK: Strands

    @Test func aKeptThreadIsLaidTipFirstAndStays() {
        let segments = Threadwork.strand([ThreadPart(points: [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)], kind: .keep,
                                                     start: 100, end: 200)], tone: 0, width: 1)
        #expect(segments.count == 1)
        let thread = segments[0]
        #expect(thread.visible(at: 50) == nil)
        #expect(thread.visible(at: 150)?.to == 0.5)
        #expect(thread.visible(at: 150)?.from == 0)
        #expect(thread.visible(at: .infinity)?.to == 1)
    }

    @Test func aLeadIsPulledThroughAndGoneAtRest() {
        let segments = Threadwork.strand([ThreadPart(points: [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)], kind: .lead,
                                                     start: 0, end: 100)], tone: 0, width: 1)
        let lead = segments[0]
        #expect(lead.layer == Threadwork.leadLayer)
        #expect(lead.visible(at: 100).map { $0.from == 0 && $0.to == 1 } == true)
        #expect(lead.visible(at: 150).map { $0.from == 0.5 && $0.to == 1 } == true)
        #expect(lead.visible(at: .infinity) == nil)
        #expect(Threadwork.finish(of: segments) == 200)
    }

    @Test func aHiddenRunTakesTimeAndDrawsNothing() {
        let parts = [
            ThreadPart(points: [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)], kind: .keep, start: 0, end: 10),
            ThreadPart(points: [CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 0)], kind: .hide, start: 10, end: 20),
            ThreadPart(points: [CGPoint(x: 20, y: 0), CGPoint(x: 30, y: 0)], kind: .keep, start: 20, end: 30),
        ]
        let segments = Threadwork.strand(parts, tone: 0, width: 1)
        #expect(segments.count == 2)
        #expect(segments.allSatisfy { $0.path.points.allSatisfy { $0.x <= 10 || $0.x >= 20 } })
    }

    @Test func aThreadSplitsWhereItsLayerChangesAndOverDrawsLast() {
        let points = (0...20).map { CGPoint(x: CGFloat($0), y: 0) }
        let segments = Threadwork.strand([ThreadPart(points: points, kind: .keep, start: 0, end: 100,
                                                     layer: { $0.x < 10 ? 1 : 2 })], tone: 0, width: 1)
        #expect(segments.map(\.layer) == [1, 2])
        // Each stretch picks up where the last one ended, in time and place.
        #expect(segments[0].laid.upperBound == segments[1].laid.lowerBound)
        #expect(segments[0].path.points.last == segments[1].path.points.first)
        let layered = Threadwork.layered([segments[1], segments[0]])
        #expect(layered.map(\.layer) == [1, 2])
    }

    @Test func anEasedRunStartsQuicklyAndSlowsAtTheEnd() {
        let points = (0...10).map { CGPoint(x: CGFloat($0), y: 0) }
        let segments = Threadwork.strand([ThreadPart(points: points, kind: .keep, start: 0, end: 100, eased: true,
                                                     layer: { Int($0.x) })], tone: 0, width: 1)
        #expect(segments.count == 10)
        let first = segments[0].laid, last = segments[9].laid
        #expect(first.upperBound - first.lowerBound < last.upperBound - last.lowerBound)
        #expect(abs(last.upperBound - 100) < 0.0001)
        // In one layer too, so a gold rule laid with the plait keeps pace with its front.
        let rule = Threadwork.strand([ThreadPart(points: points, kind: .keep, start: 0, end: 100, eased: true)],
                                     tone: 0, width: 1)
        #expect(rule.map(\.laid) == segments.map(\.laid))
    }

    @Test func aPlaitChevronsRatherThanTwists() {
        // Over and under alternate every quarter turn, so a cord passes over, then under, its neighbours.
        let quarters = (0..<8).map { Plait.layer(phase: Double($0) * .pi / 2 + .pi / 4) }
        #expect(quarters == [1, 2, 1, 2, 1, 2, 1, 2])
    }

    @Test func aNeedleTravelsItsThreadAndFadesAtTheEnd() {
        let run = NeedleRun(path: ThreadPath([CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0)]), time: 0...100, fade: 0.2)
        #expect(run.pose(at: -1) == nil)
        #expect(run.pose(at: 100) == nil)
        #expect(run.pose(at: 40).map { near($0.point, CGPoint(x: 50, y: 0)) && $0.opacity == 1 } == true)
        #expect(run.pose(at: 90).map { near($0.point, CGPoint(x: 100, y: 0)) && abs($0.opacity - 0.5) < 0.0001 } == true)
    }

    // MARK: Moments

    @Test func markThreadsLeaveTheButtonAndEndOnTheMarkWithNothingLeftBehind() {
        let button = CGPoint(x: 120, y: 700), mark = CGPoint(x: 40, y: 320)
        let threads = MarkThreads(from: button, to: mark)
        let ends = threads.segments.compactMap(\.path.points.last)
        #expect(ends.contains { near($0, mark) })
        #expect(threads.segments.contains { near($0.path.points[0], button) })
        #expect(threads.segments.allSatisfy { $0.visible(at: .infinity) == nil })
        // Logging stays quick: everything is done in about half a second.
        #expect(MarkThreads.duration <= 500)
        #expect(Threadwork.finish(of: threads.segments) <= MarkThreads.duration)
    }

    @Test func theStarIsWorkedFromItsHeartOutAndEveryStitchInTime() {
        let order = TatreezStar.workOrder
        #expect(order.first == TatreezStar.Stitch(dx: 0, dy: 0))
        let rings = order.map { abs($0.dx) + abs($0.dy) }
        #expect(rings == rings.sorted())
        #expect(Set(order).count == order.count)
        #expect(order.allSatisfy { TatreezStar.isStitched(dx: $0.dx, dy: $0.dy) })
        #expect(TatreezStar.workRank.count == order.count)
        #expect(MarkThreads.stitchOpacity(rank: 0, at: 0) == 0)
        #expect(MarkThreads.stitchOpacity(rank: order.count - 1, at: MarkThreads.duration) == 1)
    }

    @Test func thePlaitFillsTheBandAndRestsWithNoLooseEnds() {
        let width: CGFloat = 333
        let threads = PlaitThreads(width: width, top: 14, start: 560)
        let kept = threads.segments.filter { $0.layer != Threadwork.leadLayer }
        let xs = kept.flatMap(\.path.points).map(\.x), ys = kept.filter { $0.tone != 2 }.flatMap(\.path.points).map(\.y)
        #expect((xs.min() ?? 99) <= 2 && (xs.max() ?? 0) >= width - 2)
        // The cords stay between the gold cords at the band's edges.
        #expect((ys.min() ?? 0) > 14 + 1 && (ys.max() ?? 99) < 14 + PlaitThreads.band - 1)
        #expect(threads.segments.contains { $0.layer == 2 } && threads.segments.contains { $0.layer == 1 })
        #expect(threads.segments.filter { $0.layer == Threadwork.leadLayer }.allSatisfy { $0.visible(at: .infinity) == nil })
        #expect(threads.fringe.count == Int(((width - 3) / PlaitThreads.fringePitch).rounded(.up)))
        #expect(threads.fringe.allSatisfy { threads.duration >= $0.time.upperBound })
        // Loose cords run ahead of the plait only while it is being worked.
        #expect(threads.looseCords(at: 1000).count == 3)
        #expect(threads.looseCords(at: 600).isEmpty && threads.looseCords(at: .infinity).isEmpty)
    }

    @Test func theWovenNetLaysEveryStrandOfTheStaticNet() {
        let size = CGSize(width: 165, height: 22)
        let net = WovenGeometry.netKnots(in: size, mesh: 11)
        let threads = NetThreads(size: size, mesh: 11, start: 360)
        // Every strand `KeffiyehNet` draws, knot to knot, lies on one of the woven threads.
        for knot in net.knots {
            for side: CGFloat in [-1, 1] {
                let end = CGPoint(x: knot.x + side * net.across / 2, y: knot.y + net.down / 2)
                let laid = threads.segments.contains { segment in
                    zip(segment.path.points, segment.path.points.dropFirst()).contains { near($0, knot) && near($1, end) }
                }
                #expect(laid, "strand from \(knot)")
            }
        }
        #expect(threads.knots.count == net.knots.count)
        #expect(threads.knots.allSatisfy { $0.time.lowerBound >= Threadwork.finish(of: threads.segments) - 40 })
        #expect(NetThreads.knotEase(0) == 0 && NetThreads.knotEase(1) == 1)
        #expect(NetThreads.knotEase(0.7) > 1)
    }

    @Test func weftRowsCoverTheBandBackAndForth() {
        let rows = WeftRow.rows(band: 22, pitch: 1.6, start: 420, rowTime: 36)
        #expect(rows.count == 14)
        #expect(abs((rows.last.map { $0.y + $0.height } ?? 0) - 22) < 0.0001)
        #expect(rows[0].leftToRight && !rows[1].leftToRight)
        #expect(rows[1].woven(at: rows[1].time.lowerBound + 18, width: 100) == CGRect(x: 50, y: 1.6, width: 50, height: 1.6))
        #expect(rows[0].woven(at: 0, width: 100) == nil)
        #expect(WeftRow.rows(band: 0, pitch: 1.6, start: 0, rowTime: 36).isEmpty)
    }

    @Test func sewnCornersCoverEachMarkAndPassUnderBetweenThem() {
        let box = CGRect(x: 40, y: 30, width: 137, height: 72)
        let threads = SewnThreads(box: box, arm: 16, thickness: 3, start: 280)
        let kept = threads.segments.filter { $0.layer != Threadwork.leadLayer }
        let corners = [CGPoint(x: box.minX + 1.5, y: box.minY + 1.5), CGPoint(x: box.maxX - 1.5, y: box.minY + 1.5),
                       CGPoint(x: box.maxX - 1.5, y: box.maxY - 1.5), CGPoint(x: box.minX + 1.5, y: box.maxY - 1.5)]
        for corner in corners {
            #expect(kept.contains { $0.path.points.contains { near($0, corner) } }, "corner \(corner)")
        }
        // Nothing of the kept thread runs along the middle of an edge: that stretch is under the cloth.
        #expect(!kept.contains { $0.path.points.contains { near($0, CGPoint(x: box.midX, y: box.minY + 1.5), 20) } })
        #expect(threads.under.count == 3)
        #expect(SewnThreads.underOpacity(start: 0, at: 150) == 0.2)
        #expect(SewnThreads.underOpacity(start: 0, at: 500) == 0)
        // Done before the viewfinder lets go of the barcode, 1.2 s after the catch.
        #expect(threads.duration < 1200)
    }
}
