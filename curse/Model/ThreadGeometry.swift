import CoreGraphics
import Foundation

// Pure geometry and timing for patterns that are worked in front of the lifter: threads whose tips travel, laid
// over and under each other, with loose leads pulled through once the work is done. Times are milliseconds from
// the moment the work starts. The views in `ThreadMotion.swift` only draw what these return at a given time.

/// A path a thread follows: its points, and the running length at each.
struct ThreadPath: Equatable, Sendable {
    let points: [CGPoint]
    let lengths: [CGFloat]

    init(_ points: [CGPoint]) {
        self.points = points
        var running: [CGFloat] = []
        running.reserveCapacity(points.count)
        var total: CGFloat = 0
        for (index, point) in points.enumerated() {
            if index > 0 { total += hypot(point.x - points[index - 1].x, point.y - points[index - 1].y) }
            running.append(total)
        }
        lengths = running
    }

    var length: CGFloat { lengths.last ?? 0 }

    /// The stretch of the path between two shares (0...1) of its length.
    func slice(from start: CGFloat, to end: CGFloat) -> [CGPoint] {
        guard points.count > 1, length > 0 else { return [] }
        let low = max(0, min(start, end)) * length, high = min(1, max(start, end)) * length
        guard high > low else { return [] }
        var stretch = [locate(low).point]
        for (index, run) in lengths.enumerated() where run > low && run < high { stretch.append(points[index]) }
        stretch.append(locate(high).point)
        return stretch
    }

    /// Where the path is `distance` along, and its heading there in radians.
    func locate(_ distance: CGFloat) -> (point: CGPoint, angle: CGFloat) {
        guard points.count > 1 else { return (points.first ?? .zero, 0) }
        let along = max(0, min(distance, length))
        var index = 1
        while index < points.count - 1 && lengths[index] < along { index += 1 }
        let from = points[index - 1], to = points[index]
        let span = lengths[index] - lengths[index - 1]
        let share = span > 0 ? (along - lengths[index - 1]) / span : 0
        return (CGPoint(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share),
                atan2(to.y - from.y, to.x - from.x))
    }

    /// `steps` + 1 points along a cubic Bézier curve.
    static func bezier(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, steps: Int) -> [CGPoint] {
        let count = max(1, steps)
        return (0...count).map { step in
            let t = CGFloat(step) / CGFloat(count), u = 1 - t
            let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
            return CGPoint(x: a * p0.x + b * p1.x + c * p2.x + d * p3.x, y: a * p0.y + b * p1.y + c * p2.y + d * p3.y)
        }
    }

    /// Straight runs through `corners`, with a point at least every `step` along each, so timing and layering can
    /// change along a run and not only at its corners.
    static func straight(_ corners: [CGPoint], step: CGFloat = .infinity) -> [CGPoint] {
        guard let first = corners.first else { return [] }
        var points = [first]
        for (from, to) in zip(corners, corners.dropFirst()) {
            let pieces = step.isFinite ? max(1, Int((hypot(to.x - from.x, to.y - from.y) / step).rounded(.up))) : 1
            for piece in 1...pieces {
                let t = CGFloat(piece) / CGFloat(pieces)
                points.append(CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
            }
        }
        return points
    }
}

/// One run of a thread: where it goes, when its tip travels it, and what it does.
struct ThreadPart {
    enum Kind: Sendable {
        /// A loose end that runs in to where the work starts, then is pulled through after it.
        case lead
        /// Thread that stays: the work itself.
        case keep
        /// Thread out of sight, under the cloth: takes time, draws nothing.
        case hide
    }

    var points: [CGPoint]
    var kind: Kind
    var start: Double
    var end: Double
    /// Starts quickly and slows as the tip nears the end of the run.
    var eased = false
    /// Which layer each stretch lies in; a higher layer passes over a lower one. Nil keeps the kind's own layer.
    var layer: (@Sendable (CGPoint) -> Int)?
}

/// A stretch of thread in one layer, ready to draw at any time.
struct ThreadSegment: Equatable, Sendable {
    let path: ThreadPath
    let layer: Int
    /// Index into the colours the view draws with.
    let tone: Int
    let width: CGFloat
    /// Whether an over-stretch is edged in the ground's colour, so it reads as lying on the thread beneath.
    let halo: Bool
    /// When the tip enters and leaves this stretch.
    let laid: ClosedRange<Double>
    /// For a lead: when its tail passes the stretch's start and end as it is pulled through.
    let pulled: ClosedRange<Double>?

    /// The shares of the stretch that show at time `t`, or nil when none does.
    func visible(at t: Double) -> (from: CGFloat, to: CGFloat)? {
        let to = Self.share(t, of: laid)
        let from = pulled.map { Self.share(t, of: $0) } ?? 0
        return to > from ? (from, to) : nil
    }

    /// How far `t` is through `range`, 0...1; a time past the end (infinity included) is 1.
    static func share(_ t: Double, of range: ClosedRange<Double>) -> CGFloat {
        if t >= range.upperBound { return 1 }
        if t <= range.lowerBound { return 0 }
        return CGFloat((t - range.lowerBound) / (range.upperBound - range.lowerBound))
    }
}

enum Threadwork {
    /// Layer of a lead, above all the work.
    static let leadLayer = 9

    /// A thread's parts as stretches, each in one layer. Hidden parts take time and draw nothing.
    static func strand(_ parts: [ThreadPart], tone: Int, width: CGFloat, halo: Bool = false) -> [ThreadSegment] {
        var segments: [ThreadSegment] = []
        for part in parts where part.kind != .hide && part.points.count > 1 {
            let path = ThreadPath(part.points)
            let total = path.length > 0 ? path.length : 1
            let duration = part.end - part.start
            let time = { (run: CGFloat) -> Double in
                var share = Double(run / total)
                if part.eased { share = 1 - (max(0, 1 - share)).squareRoot() }
                return part.start + duration * share
            }
            let layer = { (index: Int) -> Int in
                part.layer?(part.points[index]) ?? (part.kind == .lead ? leadLayer : 1)
            }
            var first = 0
            // An eased run is cut at every point, so its tip keeps to the ease along the whole run.
            for index in 1..<part.points.count
            where part.eased || index == part.points.count - 1 || layer(index) != layer(first) {
                let from = path.lengths[first], to = path.lengths[index]
                let laid = time(from)...max(time(from), time(to))
                let pulled = part.kind == .lead
                    ? (part.end + duration * Double(from / total))...(part.end + duration * Double(to / total)) : nil
                segments.append(ThreadSegment(path: ThreadPath(Array(part.points[first...index])), layer: layer(first),
                                              tone: tone, width: width, halo: halo, laid: laid, pulled: pulled))
                first = index
            }
        }
        return segments
    }

    /// Segments in drawing order: lower layers first, each layer in the order it was made.
    static func layered(_ segments: [ThreadSegment]) -> [ThreadSegment] {
        segments.enumerated().sorted { ($0.element.layer, $0.offset) < ($1.element.layer, $1.offset) }.map(\.element)
    }

    /// When the last thread of `segments` is done, leads pulled through included.
    static func finish(of segments: [ThreadSegment]) -> Double {
        segments.map { $0.pulled?.upperBound ?? $0.laid.upperBound }.max() ?? 0
    }
}

/// Over or under, for a plait of three cords: the cord at phase `θ` lies over its neighbours where it crosses
/// the middle going one way, and under them going the other, so the plait chevrons instead of twisting.
enum Plait {
    static func layer(phase: Double) -> Int {
        sin(phase) * cos(phase) < 0 ? 2 : 1
    }
}

/// A needle running along a thread: its path and when it travels it. It fades out over the last stretch.
struct NeedleRun: Equatable, Sendable {
    let path: ThreadPath
    let time: ClosedRange<Double>
    /// Share of the time spent fading out at the end.
    var fade: Double = 0.15

    /// Where the needle is at `t`, its heading, and how strongly it shows; nil before it starts and after it ends.
    func pose(at t: Double) -> (point: CGPoint, angle: CGFloat, opacity: Double)? {
        guard t >= time.lowerBound, t < time.upperBound, path.points.count > 1 else { return nil }
        let share = (t - time.lowerBound) / (time.upperBound - time.lowerBound)
        let travel = min(1, share / (1 - fade))
        let place = path.locate(path.length * CGFloat(travel))
        let opacity = share < 1 - fade ? 1 : max(0, (1 - share) / fade)
        return (place.point, place.angle, opacity)
    }
}

// MARK: - Moments

/// Thread to the mark (Log a set): two cords in the star's own colours leave the Log set button, run to the set's
/// mark and are pulled through as the eight-point star is stitched from its heart out.
struct MarkThreads: Sendable {
    static let leadStart: Double = 20
    static let leadTime: Double = 200
    static let secondLead: Double = 24
    static let stitchFade: Double = 24
    /// When the star's heart is stitched: as the first cord reaches it.
    static let stitchStart = leadStart + leadTime - 20
    /// Gap between one stitch starting and the next, so the whole star takes a quarter of a second.
    static let stitchStep = 250 / Double(TatreezStar.workOrder.count)

    let segments: [ThreadSegment]
    let needle: NeedleRun

    init(from start: CGPoint, to mark: CGPoint) {
        var segments: [ThreadSegment] = []
        var firstLead: [CGPoint] = []
        for index in 0..<2 {
            let i = CGFloat(index)
            let origin = CGPoint(x: start.x + i * 10, y: start.y - i * 2)
            // Out to the margin beside the marks, up it, and in to the mark from its leading side, so the cords
            // cross no other set's star on the way.
            let margin = mark.x - 22 - i * 3
            let points = ThreadPath.bezier(origin, CGPoint(x: margin, y: origin.y - 6),
                                           CGPoint(x: margin, y: mark.y + 2 + i * 3), mark, steps: 48)
            if index == 0 { firstLead = points }
            let begin = Self.leadStart + Double(index) * Self.secondLead
            segments += Threadwork.strand([ThreadPart(points: points, kind: .lead, start: begin, end: begin + Self.leadTime)],
                                          tone: index, width: 2)
        }
        self.segments = Threadwork.layered(segments)
        needle = NeedleRun(path: ThreadPath(firstLead),
                           time: Self.leadStart...(Self.leadStart + Self.leadTime / 0.85))
    }

    /// When the last stitch is in and both leads are through.
    static var duration: Double {
        max(leadStart + secondLead + leadTime * 2,
            stitchStart + stitchStep * Double(TatreezStar.workOrder.count) + stitchFade)
    }

    /// How strongly the star's stitch of rank `rank` in `TatreezStar.workOrder` shows at `t`.
    static func stitchOpacity(rank: Int, at t: Double) -> Double {
        let begin = stitchStart + Double(rank) * stitchStep
        return Double(ThreadSegment.share(t, of: begin...(begin + stitchFade)))
    }
}

/// Plaited ribbon (New best): three cords, maroon, gold and maroon, run in from inside the card's trailing edge
/// and plait into a flat braid from right to left between two gold cords, on a ground that runs in behind them.
/// The fringe drops last. Coordinates are the band's own: `top` is its upper edge, room above it for the leads.
struct PlaitThreads: Sendable {
    static let band: CGFloat = 16
    static let fringe: CGFloat = 6
    static let leadTime: Double = 160
    static let plaitTime: Double = 520
    static let fringePitch: CGFloat = 4
    static let fringeTime: Double = 100
    static let fringeStep: Double = 3

    let segments: [ThreadSegment]
    /// When the ground runs in, from the trailing edge.
    let ground: ClosedRange<Double>
    /// Each fringe thread: where it hangs and when it drops.
    let fringe: [(x: CGFloat, time: ClosedRange<Double>)]
    let duration: Double
    private let omega = 2 * Double.pi / 18, amplitude: Double = 3.6
    private let middle: Double
    private let right: CGFloat, left: CGFloat = 2
    private let plaiting: ClosedRange<Double>

    init(width: CGFloat, top: CGFloat, start: Double) {
        let omega = self.omega, amplitude = self.amplitude
        let middle = Double(top + Self.band / 2)
        let right = width - 2, left = self.left
        self.middle = middle
        self.right = right
        let starts = [CGPoint(x: width - 4, y: top - 12), CGPoint(x: width - 2, y: top + 2),
                      CGPoint(x: width - 4, y: top + 18)]
        let plaitStart = start + Self.leadTime, plaitEnd = plaitStart + Self.plaitTime
        var segments: [ThreadSegment] = []
        for (index, tone) in [0, 1, 0].enumerated() {
            let phase = Double(index) * 2 * .pi / 3
            let height = { (x: CGFloat) in CGFloat(middle + amplitude * sin(omega * Double(x) + phase)) }
            let entry = CGPoint(x: right, y: height(right))
            let lead = ThreadPath.bezier(starts[index], CGPoint(x: starts[index].x - 18, y: starts[index].y),
                                         CGPoint(x: right + 6, y: entry.y), entry, steps: 40)
            let body = stride(from: right, through: left, by: -1).map { CGPoint(x: $0, y: height($0)) }
            segments += Threadwork.strand([
                ThreadPart(points: lead, kind: .lead, start: start, end: plaitStart),
                ThreadPart(points: body, kind: .keep, start: plaitStart, end: plaitEnd, eased: true,
                           layer: { Plait.layer(phase: omega * Double($0.x) + phase) }),
            ], tone: tone, width: 3.4, halo: true)
        }
        for y in [top + 1, top + Self.band - 1] {
            let rule = ThreadPath.straight([CGPoint(x: width, y: y), CGPoint(x: 0, y: y)], step: 2)
            segments += Threadwork.strand([ThreadPart(points: rule, kind: .keep, start: plaitStart, end: plaitEnd,
                                                      eased: true)], tone: 2, width: 1.1)
        }
        self.segments = Threadwork.layered(segments)
        ground = plaitStart...plaitEnd
        plaiting = plaitStart...plaitEnd
        // The fringe threads drop one by one in a scattered order, each on its own, never as a front.
        let drop = plaitEnd - 120
        let xs = Array(stride(from: CGFloat(3), to: width, by: Self.fringePitch))
        let spread = 300 / Double(max(1, xs.count))
        fringe = xs.enumerated().map { index, x in
            let begin = drop + Double((index * 37) % xs.count) * spread
            return (x, begin...(begin + Self.fringeTime))
        }
        duration = max(Threadwork.finish(of: self.segments), fringe.map(\.time.upperBound).max() ?? plaitEnd)
    }

    /// The cords not yet plaited at `t`: three loose ends fanning out ahead of the braid's working point, as
    /// tone and points. None before the plait starts or once it is done.
    func looseCords(at t: Double) -> [(tone: Int, points: [CGPoint])] {
        guard t > plaiting.lowerBound, t < plaiting.upperBound else { return [] }
        let share = (t - plaiting.lowerBound) / (plaiting.upperBound - plaiting.lowerBound)
        // The tip's timing eases as `Threadwork.strand` eases it: the run covered is 1 - (1 - share)².
        let run = 1 - pow(1 - share, 2)
        let front = right - (right - left) * CGFloat(run)
        let reach: CGFloat = 30, fan: [CGFloat] = [-8, 0, 8]
        return [0, 1, 0].enumerated().map { index, tone in
            let phase = Double(index) * 2 * .pi / 3
            let from = CGPoint(x: front, y: CGFloat(middle + amplitude * sin(omega * Double(front) + phase)))
            let to = CGPoint(x: front - reach, y: CGFloat(middle) + fan[index])
            return (tone, ThreadPath.bezier(from, CGPoint(x: front - reach * 0.35, y: from.y),
                                            CGPoint(x: front - reach * 0.7, y: to.y), to, steps: 16))
        }
    }
}

/// Woven net (Cards arrive): the keffiyeh net's strands laid one diagonal thread at a time, the second family
/// crossing over the first in the opposite order, then a knot tied at every crossing.
struct NetThreads: Sendable {
    static let threadTime: Double = 150
    static let threadStep: Double = 16
    static let knotTime: Double = 160
    static let knotStep: Double = 4

    let segments: [ThreadSegment]
    /// Each knot: where it is and when it is tied.
    let knots: [(centre: CGPoint, time: ClosedRange<Double>)]
    let knotRadius: CGFloat
    let duration: Double

    /// The net of `KeffiyehNet` with the same `size` and `mesh`.
    init(size: CGSize, mesh: CGFloat, start: Double) {
        let net = WovenGeometry.netKnots(in: size, mesh: mesh)
        knotRadius = net.across * 0.2
        let threads = { (side: CGFloat) -> [[CGPoint]] in Self.threads(knots: net.knots, across: net.across,
                                                                         down: net.down, side: side) }
        let first = threads(1), second = threads(-1)
        var segments: [ThreadSegment] = []
        for (index, points) in first.enumerated() {
            let begin = start + Double(index) * Self.threadStep
            segments += Threadwork.strand([ThreadPart(points: points, kind: .keep, start: begin,
                                                      end: begin + Self.threadTime)], tone: 0, width: 1)
        }
        // The second family starts at the far end, so the two meet in the middle of the band.
        for (index, points) in second.enumerated() {
            let begin = start + Self.threadTime + Double(second.count - 1 - index) * Self.threadStep
            segments += Threadwork.strand([ThreadPart(points: points, kind: .keep, start: begin,
                                                      end: begin + Self.threadTime, layer: { _ in 2 })],
                                          tone: 0, width: 1)
        }
        self.segments = Threadwork.layered(segments)
        let tying = Threadwork.finish(of: self.segments) - 40
        knots = net.knots.sorted { ($0.x, $0.y) < ($1.x, $1.y) }.enumerated().map { index, centre in
            let begin = tying + Double(index) * Self.knotStep
            return (centre, begin...(begin + Self.knotTime))
        }
        duration = knots.last?.time.upperBound ?? tying
    }

    /// How far a knot is tied at share `x` of its time: it overshoots a little before settling, like a knot
    /// pulled tight.
    static func knotEase(_ x: Double) -> Double {
        guard x > 0 else { return 0 }
        guard x < 1 else { return 1 }
        let c1 = 1.70158, c3 = c1 + 1
        return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
    }

    /// The net's strands on one diagonal (`side` 1 runs down to the right, -1 down to the left), joined into
    /// whole threads and ordered from the leading edge. Each strand runs from a knot to the next row down, as
    /// `KeffiyehNet` draws them.
    static func threads(knots: [CGPoint], across: CGFloat, down: CGFloat, side: CGFloat) -> [[CGPoint]] {
        guard down > 0 else { return [] }
        let slope = across / down
        // Every point of one thread shares this value.
        let key = { (point: CGPoint) in Int(((point.x - side * point.y * slope) * 8).rounded()) }
        let strands = knots.map { ($0, CGPoint(x: $0.x + side * across / 2, y: $0.y + down / 2)) }
        let grouped = Dictionary(grouping: strands) { key($0.0) }
        let ordered = grouped.keys.sorted { side > 0 ? $0 < $1 : $0 > $1 }
        var threads: [[CGPoint]] = []
        for group in ordered {
            var points: [CGPoint] = []
            for (from, to) in (grouped[group] ?? []).sorted(by: { $0.0.y < $1.0.y }) {
                if let last = points.last, hypot(last.x - from.x, last.y - from.y) > 0.01 {
                    threads.append(points)
                    points = []
                }
                if points.isEmpty { points.append(from) }
                points.append(to)
            }
            if points.count > 1 { threads.append(points) }
        }
        return threads
    }
}

/// Weft rows (Cards arrive): a band woven one row at a time, the shuttle running back and forth, top row first.
struct WeftRow: Equatable, Sendable {
    let y: CGFloat
    let height: CGFloat
    let leftToRight: Bool
    let time: ClosedRange<Double>

    static func rows(band: CGFloat, pitch: CGFloat, start: Double, rowTime: Double) -> [WeftRow] {
        guard band > 0, pitch > 0 else { return [] }
        let count = Int((band / pitch).rounded(.up))
        return (0..<count).map { row in
            let y = CGFloat(row) * pitch
            let begin = start + Double(row) * rowTime
            return WeftRow(y: y, height: min(pitch, band - y), leftToRight: row.isMultiple(of: 2),
                           time: begin...(begin + rowTime))
        }
    }

    /// The part of the row woven at `t`, across a band `width` wide.
    func woven(at t: Double, width: CGFloat) -> CGRect? {
        let share = ThreadSegment.share(t, of: time)
        guard share > 0 else { return nil }
        let run = width * share
        return CGRect(x: leftToRight ? 0 : width - run, y: y, width: run, height: height)
    }
}

/// Sewn corners (Scan): a gold thread runs in from below and sews each corner mark in turn, top left, top right,
/// bottom right, bottom left, passing under the cloth between them. A needle leads it.
struct SewnThreads: Sendable {
    static let leadTime: Double = 150
    static let sewTime: Double = 380
    static let underTime: Double = 400

    let segments: [ThreadSegment]
    /// Each run under the cloth, glimpsed as it passes.
    let under: [(from: CGPoint, to: CGPoint, start: Double)]
    let needle: NeedleRun
    let duration: Double

    /// Marks of `arm` length and `thickness` at the corners of `box`, as `CornerMarks` draws them.
    init(box: CGRect, arm: CGFloat, thickness: CGFloat, start: Double) {
        let inset = thickness / 2
        let left = box.minX + inset, right = box.maxX - inset, top = box.minY + inset, bottom = box.maxY - inset
        let reach = min(arm, box.width / 2, box.height / 2)
        let entry = CGPoint(x: left, y: box.minY + reach)
        let lead = ThreadPath.bezier(CGPoint(x: box.minX - 100, y: box.maxY + 68),
                                     CGPoint(x: box.minX - 58, y: box.maxY + 42),
                                     CGPoint(x: left, y: box.maxY + 2), entry, steps: 40)
        let pieces: [(ThreadPart.Kind, [CGPoint])] = [
            (.keep, [entry, CGPoint(x: left, y: top), CGPoint(x: box.minX + reach, y: top)]),
            (.hide, [CGPoint(x: box.minX + reach, y: top), CGPoint(x: box.maxX - reach, y: top)]),
            (.keep, [CGPoint(x: box.maxX - reach, y: top), CGPoint(x: right, y: top), CGPoint(x: right, y: box.minY + reach)]),
            (.hide, [CGPoint(x: right, y: box.minY + reach), CGPoint(x: right, y: box.maxY - reach)]),
            (.keep, [CGPoint(x: right, y: box.maxY - reach), CGPoint(x: right, y: bottom),
                     CGPoint(x: box.maxX - reach, y: bottom)]),
            (.hide, [CGPoint(x: box.maxX - reach, y: bottom), CGPoint(x: box.minX + reach, y: bottom)]),
            (.keep, [CGPoint(x: box.minX + reach, y: bottom), CGPoint(x: left, y: bottom),
                     CGPoint(x: left, y: box.maxY - reach)]),
        ]
        let sewStart = start + Self.leadTime
        var parts = [ThreadPart(points: lead, kind: .lead, start: start, end: sewStart)]
        let total = pieces.reduce(0) { $0 + ThreadPath($1.1).length }
        var clock = sewStart
        var under: [(CGPoint, CGPoint, Double)] = []
        for (kind, points) in pieces {
            let span = total > 0 ? Self.sewTime * Double(ThreadPath(points).length / total) : 0
            parts.append(ThreadPart(points: points, kind: kind, start: clock, end: clock + span))
            if kind == .hide, let from = points.first, let to = points.last { under.append((from, to, clock)) }
            clock += span
        }
        segments = Threadwork.layered(Threadwork.strand(parts, tone: 0, width: thickness))
        self.under = under
        needle = NeedleRun(path: ThreadPath(parts.flatMap(\.points)), time: start...(clock + 120),
                           fade: 120 / (clock + 120 - start))
        duration = max(Threadwork.finish(of: segments), clock + 120,
                       (under.last?.2 ?? clock) + Self.underTime)
    }

    /// How strongly a run under the cloth that starts at `start` shows at `t`: up to a fifth, then gone.
    static func underOpacity(start: Double, at t: Double) -> Double {
        let share = (t - start) / underTime
        switch share {
        case ..<0, 1...: return 0
        case ..<0.12: return 0.2 * share / 0.12
        case ..<0.6: return 0.2
        default: return 0.2 * (1 - share) / 0.4
        }
    }
}

extension TatreezStar {
    struct Stitch: Hashable, Sendable {
        let dx: Int
        let dy: Int
    }

    /// Every stitch of the marker star, from the heart out, round each ring in turn: the order a needle works it.
    static let workOrder: [Stitch] = {
        var stitches: [Stitch] = []
        for dy in -radius...radius {
            for dx in -radius...radius where isStitched(dx: dx, dy: dy) { stitches.append(Stitch(dx: dx, dy: dy)) }
        }
        return stitches.sorted {
            let ring = (abs($0.dx) + abs($0.dy), abs($1.dx) + abs($1.dy))
            if ring.0 != ring.1 { return ring.0 < ring.1 }
            return atan2(Double($0.dy), Double($0.dx)) < atan2(Double($1.dy), Double($1.dx))
        }
    }()

    /// Each stitch's place in `workOrder`.
    static let workRank: [Stitch: Int] = Dictionary(uniqueKeysWithValues: workOrder.enumerated().map { ($1, $0) })

    /// The star's heart: the centre stitch and the four around it, worked in the second colour.
    static func isHeart(dx: Int, dy: Int) -> Bool {
        abs(dx) + abs(dy) <= 1
    }
}
