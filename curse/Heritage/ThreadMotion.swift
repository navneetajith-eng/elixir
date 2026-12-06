import SwiftUI

// Views for patterns worked in front of the lifter (DESIGN_LANGUAGE.md, section 7): each draws the geometry of
// `ThreadGeometry.swift` at the time its clock gives, and at rest draws the finished work. All are decorative:
// hidden from VoiceOver, never in the way of a tap. With Reduce Motion their owners pass no start, so they rest.

/// Milliseconds since `start`, redrawn every frame while the work is under way. With no start, or once
/// `duration` has passed, the content is drawn once at rest (infinity) and nothing ticks.
struct ThreadClock<Content: View>: View {
    let start: Date?
    let duration: Double
    @ViewBuilder let content: (Double) -> Content

    @State private var finished: Date?

    var body: some View {
        Group {
            if let start, finished != start {
                TimelineView(.animation) { timeline in
                    content(timeline.date.timeIntervalSince(start) * 1000)
                }
            } else {
                content(.infinity)
            }
        }
        .task(id: start) {
            guard let start else { return }
            let remaining = duration / 1000 - Date().timeIntervalSince(start)
            if remaining > 0 {
                do {
                    try await Task.sleep(for: .seconds(remaining))
                } catch {
                    // A new start replaced this one, or the view went away: there is nothing to finish.
                    return
                }
            }
            finished = start
        }
    }
}

extension GraphicsContext {
    /// Strokes the parts of `segments` that show at `t`, layer by layer. Each layer's stretches are stroked as one
    /// path per colour, the over-stretches first edged in `halo`, so no seam shows where one stretch meets the next.
    func drawThreads(_ segments: [ThreadSegment], at t: Double, tones: [Color], halo: Color? = nil,
                     cap: CGLineCap = .round, join: CGLineJoin = .round) {
        var layers: [Int: (halo: [Path], tones: [Int: [Path]], width: [Int: CGFloat])] = [:]
        var order: [Int] = []
        for segment in segments {
            guard let shown = segment.visible(at: t), tones.indices.contains(segment.tone) else { continue }
            let points = segment.path.slice(from: shown.from, to: shown.to)
            guard points.count > 1 else { continue }
            var path = Path()
            path.addLines(points)
            if layers[segment.layer] == nil {
                layers[segment.layer] = ([], [:], [:])
                order.append(segment.layer)
            }
            if segment.halo, segment.layer == 2 { layers[segment.layer]?.halo.append(path) }
            layers[segment.layer]?.tones[segment.tone, default: []].append(path)
            layers[segment.layer]?.width[segment.tone] = segment.width
        }
        for layer in order.sorted() {
            guard let content = layers[layer] else { continue }
            if let halo, !content.halo.isEmpty {
                var edge = Path()
                content.halo.forEach { edge.addPath($0) }
                let width = (content.width.values.max() ?? 1) + 1.6
                stroke(edge, with: .color(halo), style: StrokeStyle(lineWidth: width, lineCap: cap, lineJoin: join))
            }
            for tone in content.tones.keys.sorted() {
                let width = content.width[tone] ?? 1
                var thread = Path()
                content.tones[tone]?.forEach { thread.addPath($0) }
                stroke(thread, with: .color(tones[tone]), style: StrokeStyle(lineWidth: width, lineCap: cap, lineJoin: join))
            }
        }
    }

    /// A needle at `pose`: a short bright shaft with its eye at the trailing end.
    func drawNeedle(_ pose: (point: CGPoint, angle: CGFloat, opacity: Double), length: CGFloat, width: CGFloat,
                    tone: Color) {
        var layer = self
        layer.opacity = pose.opacity
        layer.translateBy(x: pose.point.x, y: pose.point.y)
        layer.rotate(by: .radians(Double(pose.angle)))
        var shaft = Path()
        shaft.move(to: CGPoint(x: -length * 0.7, y: 0))
        shaft.addLine(to: CGPoint(x: length * 0.3, y: 0))
        layer.stroke(shaft, with: .color(tone), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

// MARK: - Log a set

/// Thread to the mark: the cords running from the Log set button to the set's star. Drawn over the whole tracker;
/// `from` and `to` are in its space.
struct ThreadToMark: View {
    @Environment(\.palette) private var palette
    let from: CGPoint
    let to: CGPoint
    let start: Date

    var body: some View {
        let threads = MarkThreads(from: from, to: to)
        let tones = [palette.accent.color, StitchedSetMark.heart(palette).color]
        ThreadClock(start: start, duration: MarkThreads.duration) { t in
            Canvas { context, _ in
                guard t.isFinite else { return }
                context.drawThreads(threads.segments, at: t, tones: tones)
                if let pose = threads.needle.pose(at: t) {
                    context.drawNeedle(pose, length: 13, width: 1.4, tone: palette.hardware.color)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A set's mark in the check-off list: the tatreez star, its rim alone while the set is to come, every stitch
/// worked once it is done. While `stitching` it is worked from the heart out, in time with `ThreadToMark`.
struct StitchedSetMark: View {
    @Environment(\.palette) private var palette
    let done: Bool
    /// The next set to log: its rim takes the accent.
    var isNext = false
    var stitching: Date?
    var size: CGFloat = 24

    /// The heart's colour: gold on ivory, parchment on charcoal, where gold is already the star's own.
    static func heart(_ palette: Palette) -> RGBA {
        palette.logoNeedsEdge ? palette.inkPrimary : palette.hardware
    }

    var body: some View {
        let tone = done || isNext ? palette.accent : palette.inkMuted.alpha(0.6)
        if done, let stitching {
            ThreadClock(start: stitching, duration: MarkThreads.duration) { t in
                TatreezStarMark(tone: tone, size: size, heart: Self.heart(palette),
                                worked: { MarkThreads.stitchOpacity(rank: $0, at: t) })
            }
        } else {
            TatreezStarMark(tone: tone, filled: done, size: size, heart: done ? Self.heart(palette) : nil)
        }
    }
}

/// Where the Log set button and each set's mark sit, for drawing the thread between them.
struct StitchAnchors: PreferenceKey {
    struct Value {
        var button: Anchor<CGRect>?
        var marks: [Int: Anchor<CGRect>] = [:]
    }

    static let defaultValue = Value()

    static func reduce(value: inout Value, nextValue: () -> Value) {
        let next = nextValue()
        value.button = next.button ?? value.button
        value.marks.merge(next.marks) { _, new in new }
    }
}

// MARK: - New best

/// The plaited ribbon closing the New best card: maroon, gold and maroon cords plaited between gold cords on a
/// deep maroon ground, with a fringe. Worked from right to left when `start` is given; at rest otherwise.
struct PlaitedRibbon: View {
    @Environment(\.palette) private var palette
    var start: Date?
    /// When, after `start`, the cords run in.
    var delay: Double = 560

    /// Room above the band for the cords to run in from.
    static let headroom: CGFloat = 14
    static var height: CGFloat { headroom + PlaitThreads.band + PlaitThreads.fringe }

    var body: some View {
        GeometryReader { geo in
            let threads = PlaitThreads(width: geo.size.width, top: Self.headroom, start: delay)
            let ground = palette.ctaFill.mixed(with: palette.deepFill, 0.45).color
            let tones = [palette.ctaFill.color, palette.hardware.color, palette.hardware.color]
            let fringeTones = [palette.hardware.color, palette.ctaInk.alpha(0.55).color]
            ThreadClock(start: start, duration: threads.duration) { t in
                Canvas { context, size in
                    let top = Self.headroom
                    let run = ThreadSegment.share(t, of: threads.ground)
                    // The ground runs in behind the plait's front, easing out as the plait does.
                    let reach = size.width * (1 - pow(1 - run, 2))
                    context.fill(Path(CGRect(x: size.width - reach, y: top + 1, width: reach, height: PlaitThreads.band - 2)),
                                 with: .color(ground))
                    context.drawThreads(threads.segments, at: t, tones: tones, halo: ground, cap: .butt)
                    for cord in threads.looseCords(at: t) {
                        var loose = Path()
                        loose.addLines(cord.points)
                        context.stroke(loose, with: .color(tones[cord.tone]),
                                       style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
                    }
                    for (index, thread) in threads.fringe.enumerated() {
                        let drop = ThreadSegment.share(t, of: thread.time)
                        guard drop > 0 else { continue }
                        var line = Path()
                        line.move(to: CGPoint(x: thread.x, y: top + PlaitThreads.band))
                        line.addLine(to: CGPoint(x: thread.x, y: top + PlaitThreads.band + PlaitThreads.fringe * drop))
                        context.stroke(line, with: .color(fringeTones[index % 2]), lineWidth: 1.1)
                    }
                }
            }
        }
        .frame(height: Self.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A gold shine passing once across `content`, inside its own shape, from `delay` after `start`.
struct GoldShine<Content: View>: View {
    @Environment(\.palette) private var palette
    let start: Date?
    var delay: Double = 500
    var duration: Double = 900
    @ViewBuilder let content: Content

    var body: some View {
        content.overlay {
            if let start {
                ThreadClock(start: start, duration: delay + duration) { t in
                    GeometryReader { geo in
                        let share = (t - delay) / duration
                        if share > 0, share < 1 {
                            LinearGradient(colors: [palette.hardware.alpha(0).color, palette.hardware.color,
                                                    palette.hardware.alpha(0).color],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: 60)
                                .offset(x: -60 + (geo.size.width + 120) * share)
                        }
                    }
                }
                .mask { content }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - Cards arrive

/// The keffiyeh net hem laid thread by thread, then knotted. At rest it is `KeffiyehNet` exactly.
struct WovenKeffiyehNet: View {
    let ink: RGBA
    let ground: RGBA
    var mesh: CGFloat = 11
    var start: Date?
    /// When, after `start`, the first thread is laid.
    var delay: Double = 360

    var body: some View {
        if let start {
            GeometryReader { geo in
                let net = NetThreads(size: geo.size, mesh: mesh, start: delay)
                ThreadClock(start: start, duration: net.duration) { t in
                    if t.isFinite {
                        Canvas { context, size in
                            // The cloth is there as the tile arrives; only the threads are worked.
                            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ground.color))
                            context.drawThreads(net.segments, at: t, tones: [ink.color], cap: .butt)
                            var knots = Path()
                            for knot in net.knots {
                                let tied = NetThreads.knotEase(Double(ThreadSegment.share(t, of: knot.time)))
                                guard tied > 0 else { continue }
                                knots.addDiamond(centre: knot.centre, radius: net.knotRadius * CGFloat(tied))
                            }
                            context.fill(knots, with: .color(ink.color))
                        }
                    } else {
                        KeffiyehNet(ink: ink, ground: ground, mesh: mesh)
                    }
                }
            }
            .accessibilityHidden(true)
        } else {
            KeffiyehNet(ink: ink, ground: ground, mesh: mesh)
        }
    }
}

/// Shows a band row by row as it is woven, the shuttle running back and forth, then lets its fringe threads drop
/// one after another. A mask for `TatreezRibbon`, with the same band, fringe and lean.
struct WeftMask: View {
    let band: CGFloat
    let fringe: CGFloat
    var fringeLean: CGFloat = 0
    let t: Double
    var start: Double = 420
    var pitch: CGFloat = 1.6
    var rowTime: Double = 36

    static func duration(band: CGFloat, start: Double = 420, pitch: CGFloat = 1.6, rowTime: Double = 36,
                         width: CGFloat) -> Double {
        let rows = Double((band / pitch).rounded(.up))
        return start + rows * rowTime + Double(width / 3.2) * 3 + 100
    }

    var body: some View {
        Canvas { context, size in
            let rows = WeftRow.rows(band: band, pitch: pitch, start: start, rowTime: rowTime)
            var woven = Path()
            for row in rows {
                if let rect = row.woven(at: t, width: size.width) { woven.addRect(rect) }
            }
            // The fringe threads, as `TatreezRibbon` lays them, each dropping in turn once the band is done.
            let dropAt = (rows.last?.time.upperBound ?? start)
            var x: CGFloat = 1, index = 0.0
            while x < size.width, fringe > 0 {
                let drop = ThreadSegment.share(t, of: (dropAt + index * 3)...(dropAt + index * 3 + 100))
                if drop > 0 {
                    let length = fringe * drop, drift = fringeLean * length
                    woven.move(to: CGPoint(x: x - 0.5, y: band))
                    woven.addLine(to: CGPoint(x: x + 1.7, y: band))
                    woven.addLine(to: CGPoint(x: x + 1.7 + drift, y: band + length))
                    woven.addLine(to: CGPoint(x: x - 0.5 + drift, y: band + length))
                    woven.closeSubpath()
                }
                x += 3.2
                index += 1
            }
            context.fill(woven, with: .color(.black))
        }
    }
}

// MARK: - Scan

/// Sewn corners: a gold thread, led by a needle, sews each Corners mark of `box` in turn. Drawn in the
/// viewfinder's own space; the canvas runs past it so the thread can run in from below.
struct SewnCorners: View {
    @Environment(\.palette) private var palette
    let box: CGRect
    let arm: CGFloat
    let thickness: CGFloat
    let start: Date
    /// When, after `start`, the thread runs in: once the marks have closed on the barcode.
    var delay: Double = 280

    private static let margin: CGFloat = 140

    var body: some View {
        let threads = SewnThreads(box: box, arm: arm, thickness: thickness, start: delay)
        let gold = palette.hardware.color
        ThreadClock(start: start, duration: threads.duration) { t in
            Canvas { context, _ in
                var layer = context
                layer.translateBy(x: Self.margin, y: Self.margin)
                for run in threads.under {
                    // A glimpse of gold under the cloth, strong enough to see on the dimmed picture.
                    let opacity = t.isFinite ? SewnThreads.underOpacity(start: run.start, at: t) * 1.75 : 0
                    guard opacity > 0 else { continue }
                    var path = Path()
                    path.move(to: run.from)
                    path.addLine(to: run.to)
                    layer.stroke(path, with: .color(gold.opacity(opacity)),
                                 style: StrokeStyle(lineWidth: 1.4, dash: [2.5, 2.5]))
                }
                layer.drawThreads(threads.segments, at: t, tones: [gold], cap: .butt, join: .miter)
                if t.isFinite, let pose = threads.needle.pose(at: t) {
                    layer.drawNeedle(pose, length: 16, width: 1.6, tone: palette.deepInk.color)
                }
            }
            .padding(-Self.margin)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
