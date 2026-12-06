import SwiftUI

// Woven and stitched patterns of the Script design language (DESIGN_LANGUAGE.md, section 3). All are vector
// drawings, decorative and hidden from VoiceOver. Fill patterns take one tone from the caller, who keeps it a step
// or two from the ground behind it.

extension Path {
    mutating func addDiamond(centre: CGPoint, radius: CGFloat) {
        move(to: CGPoint(x: centre.x, y: centre.y - radius))
        addLine(to: CGPoint(x: centre.x + radius, y: centre.y))
        addLine(to: CGPoint(x: centre.x, y: centre.y + radius))
        addLine(to: CGPoint(x: centre.x - radius, y: centre.y))
        closeSubpath()
    }
}

/// Rug lattice: interlocked diamonds, each around a smaller diamond with an eye and a hook above and below. A fill
/// for maroon cards.
struct RugLattice: View {
    let tone: RGBA
    /// Width of one diamond; adjusted so a whole number spans the card.
    var spacing: CGFloat = 44

    var body: some View {
        Canvas { context, size in
            let pitch = WovenGeometry.fitted(length: size.width, pitch: spacing).pitch
            guard pitch > 0 else { return }
            let inner = pitch * 0.24, hook = pitch * 0.09
            var lines = Path(), eyes = Path()
            for centre in WovenGeometry.latticeCentres(in: size, pitch: pitch) {
                lines.addDiamond(centre: centre, radius: pitch / 2)
                lines.addDiamond(centre: centre, radius: inner)
                eyes.addDiamond(centre: centre, radius: pitch * 0.08)
                for side: CGFloat in [-1, 1] {
                    let tip = CGPoint(x: centre.x, y: centre.y + side * inner)
                    lines.move(to: CGPoint(x: tip.x - hook, y: tip.y + side * hook))
                    lines.addLine(to: tip)
                    lines.addLine(to: CGPoint(x: tip.x + hook, y: tip.y + side * hook))
                }
            }
            context.stroke(lines, with: .color(tone.color), lineWidth: 1)
            context.fill(eyes, with: .color(tone.color))
        }
        .accessibilityHidden(true)
    }
}

/// Talli: a tight gold chevron braid, the thin trim along a primary card's top edge.
struct TalliBraid: View {
    @Environment(\.palette) private var palette
    var height: CGFloat = 5

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.hardware.color))
            let fit = WovenGeometry.fitted(length: size.width, pitch: size.height * 0.8)
            let half = size.height / 2
            var strands = Path()
            for index in 0...fit.count {
                let x = CGFloat(index) * fit.pitch
                strands.move(to: CGPoint(x: x - half, y: 0))
                strands.addLine(to: CGPoint(x: x, y: half))
                strands.addLine(to: CGPoint(x: x - half, y: size.height))
            }
            context.stroke(strands, with: .color(palette.ctaInk.alpha(0.7).color), lineWidth: 0.75)
            context.fill(Path(CGRect(x: 0, y: half - 0.3, width: size.width, height: 0.6)),
                         with: .color(palette.deepFill.alpha(0.3).color))
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// A sadu strip: a row of gold diamonds on navy, their eyes alternately pale and gold. Closes a primary card.
struct SaduDiamondBand: View {
    @Environment(\.palette) private var palette
    var height: CGFloat = 14
    /// Navy left bare at each end, so a card's rounded corners cut no diamond.
    var inset: CGFloat = 0

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.deepFill.color))
            let fit = WovenGeometry.fittedOdd(length: size.width - inset * 2, pitch: size.height)
            var outlines = Path(), paleEyes = Path(), goldEyes = Path()
            for index in 0..<fit.count {
                let centre = CGPoint(x: inset + (CGFloat(index) + 0.5) * fit.pitch, y: size.height / 2)
                outlines.addDiamond(centre: centre, radius: min(size.height, fit.pitch) / 2 - 1.5)
                if index.isMultiple(of: 2) {
                    paleEyes.addDiamond(centre: centre, radius: size.height / 5)
                } else {
                    goldEyes.addDiamond(centre: centre, radius: size.height / 5)
                }
            }
            context.stroke(outlines, with: .color(palette.hardware.color), lineWidth: 1.2)
            context.fill(paleEyes, with: .color(palette.deepInk.color))
            context.fill(goldEyes, with: .color(palette.hardware.color))
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The keffiyeh border as a divider: a row of slanted leaves between two rules, in one tone.
struct KeffiyehLeafBand: View {
    let tone: RGBA
    var height: CGFloat = 12

    var body: some View {
        Canvas { context, size in
            let fit = WovenGeometry.fitted(length: size.width, pitch: size.height * 0.67)
            var marks = Path()
            marks.addRect(CGRect(x: 0, y: 0, width: size.width, height: 1))
            marks.addRect(CGRect(x: 0, y: size.height - 1, width: size.width, height: 1))
            let leaf = Path(ellipseIn: CGRect(x: -fit.pitch * 0.46, y: -fit.pitch * 0.2, width: fit.pitch * 0.92,
                                              height: fit.pitch * 0.4))
            for index in 0..<fit.count {
                let rises = index.isMultiple(of: 2)
                let centre = CGPoint(x: (CGFloat(index) + 0.5) * fit.pitch,
                                     y: size.height / 2 + (rises ? -1 : 1) * fit.pitch * 0.2)
                marks.addPath(leaf, transform: CGAffineTransform(translationX: centre.x, y: centre.y)
                    .rotated(by: rises ? -0.5 : 0.5))
            }
            context.fill(marks, with: .color(tone.color))
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The keffiyeh net at full contrast: strands crossing on the diagonal with a knot at every crossing. An accent
/// hem for the foot of a card, on its own pale ground.
struct KeffiyehNet: View {
    let ink: RGBA
    let ground: RGBA
    /// Width of one mesh; adjusted so a whole number spans the band.
    var mesh: CGFloat = 11

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ground.color))
            let net = WovenGeometry.netKnots(in: size, mesh: mesh)
            var strands = Path(), knots = Path()
            for centre in net.knots {
                for side: CGFloat in [-1, 1] {
                    strands.move(to: centre)
                    strands.addLine(to: CGPoint(x: centre.x + side * net.across / 2, y: centre.y + net.down / 2))
                }
                knots.addDiamond(centre: centre, radius: net.across * 0.2)
            }
            context.stroke(strands, with: .color(ink.color), lineWidth: 1)
            context.fill(knots, with: .color(ink.color))
        }
        .accessibilityHidden(true)
    }
}

/// An embroidered ribbon: pale cross-stitched eight-point stars and small gold lozenges on maroon, between gold
/// rules, with a fringe along its lower edge. An accent: a hem, or laid diagonally across one corner of a card.
struct TatreezRibbon: View {
    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale
    /// Height of the band itself.
    var band: CGFloat = 20
    /// Length of the fringe below the band; 0 leaves it off.
    var fringe: CGFloat = 5
    /// How far a thread of the fringe drifts along the band for each point it drops. A ribbon laid at an angle
    /// passes the tangent of that angle (negative where the band rises to the trailing side), so its threads hang
    /// straight down the screen.
    var fringeLean: CGFloat = 0
    /// Maroon outside each gold rule; 0 puts the rules on the band's edges.
    var margin: CGFloat = 1.5
    /// Whether a gold rule closes the band's lower edge. A hem leaves it off: the tile's own rules close it.
    var lowerRule = true
    /// Plain maroon kept at each end, so no star is cut by a card's corner.
    var inset: CGFloat = 0

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: band)), with: .color(palette.ctaFill.color))
            let top = margin + 1, bottom = band - margin - (lowerRule ? 1 : 0)
            let reach = TatreezStar.ribbonRadius, side = CGFloat(TatreezStar.ribbonSide)
            let scale = displayScale
            let snapped: (CGFloat) -> CGFloat = { ($0 * scale).rounded() / scale }
            // One stitch is a whole number of pixels, so every stitch is crisp. Nine fill the band between its
            // rules, less half a point of maroon above and below.
            let fitting = min(1.7, (bottom - top - 1) / side)
            let stitch = max(1, (fitting * scale + 0.001).rounded(.down)) / scale
            let fit = WovenGeometry.fitted(length: max(0, size.width - inset * 2), pitch: stitch * side * 1.75)
            var stars = Path(), gold = Path(), threads = Path()
            gold.addRect(CGRect(x: 0, y: margin, width: size.width, height: 1))
            if lowerRule { gold.addRect(CGRect(x: 0, y: band - margin - 1, width: size.width, height: 1)) }
            let originY = snapped((top + bottom - side * stitch) / 2)
            for index in 0..<fit.count {
                let originX = snapped(inset + (CGFloat(index) + 0.5) * fit.pitch - side * stitch / 2)
                for dy in -reach...reach {
                    for dx in -reach...reach where TatreezStar.isRibbonStitch(dx: dx, dy: dy) {
                        stars.addRect(CGRect(x: originX + CGFloat(dx + reach) * stitch,
                                             y: originY + CGFloat(dy + reach) * stitch, width: stitch, height: stitch))
                    }
                }
                if index > 0 {
                    gold.addDiamond(centre: CGPoint(x: inset + CGFloat(index) * fit.pitch, y: (top + bottom) / 2),
                                    radius: stitch * 1.5)
                }
            }
            if fringe > 0 {
                var x: CGFloat = 1
                let drift = fringeLean * fringe
                while x < size.width {
                    threads.move(to: CGPoint(x: x, y: band))
                    threads.addLine(to: CGPoint(x: x + 1.2, y: band))
                    threads.addLine(to: CGPoint(x: x + 1.2 + drift, y: band + fringe))
                    threads.addLine(to: CGPoint(x: x + drift, y: band + fringe))
                    threads.closeSubpath()
                    x += 3.2
                }
            }
            context.fill(stars, with: .color(palette.ctaInk.color))
            context.fill(gold, with: .color(palette.hardware.color))
            // Maroon threads sink into charcoal, so the fringe turns pale there, a step behind the stars.
            context.fill(threads, with: .color((palette.logoNeedsEdge ? palette.ctaInk.alpha(0.55) : palette.ctaFill).color))
        }
        .frame(height: band + fringe)
        .accessibilityHidden(true)
    }
}

/// The divider between a screen's sections: the keffiyeh leaf band in gold, a step back from full strength.
struct ScriptDivider: View {
    @Environment(\.palette) private var palette

    var body: some View {
        KeffiyehLeafBand(tone: palette.hardware.alpha(0.7))
    }
}

/// Khoos: palm-frond plaiting on the diagonal, each cell's two strands crossing its neighbours'. A fill for
/// recessed surfaces.
struct KhoosPlait: View {
    let tone: RGBA
    var cell: CGFloat = 16

    var body: some View {
        Canvas { context, size in
            var layer = context
            layer.translateBy(x: size.width / 2, y: size.height / 2)
            layer.rotate(by: .degrees(45))
            let reach = Int(((size.width + size.height) / 2 / cell).rounded(.up)) + 1
            var strands = Path()
            for row in -reach..<reach {
                for column in -reach..<reach {
                    let x = CGFloat(column) * cell, y = CGFloat(row) * cell
                    for edge in [cell * 0.1, cell * 0.9] {
                        if WovenGeometry.plaitRunsAcross(column: column, row: row) {
                            strands.move(to: CGPoint(x: x, y: y + edge))
                            strands.addLine(to: CGPoint(x: x + cell, y: y + edge))
                        } else {
                            strands.move(to: CGPoint(x: x + edge, y: y))
                            strands.addLine(to: CGPoint(x: x + edge, y: y + cell))
                        }
                    }
                }
            }
            layer.stroke(strands, with: .color(tone.color), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

/// A sadu hem: a row of horse-teeth triangles standing on a tile's bottom edge, in one tone.
struct SaduHem: View {
    let tone: RGBA
    /// A second tone for teeth hanging down between the standing ones, so the two rows interlock.
    var down: RGBA? = nil
    var height: CGFloat = 8

    var body: some View {
        Canvas { context, size in
            let fit = WovenGeometry.fitted(length: size.width, pitch: size.height * 1.2)
            var teeth = Path()
            for index in 0..<fit.count {
                let left = CGFloat(index) * fit.pitch
                teeth.move(to: CGPoint(x: left, y: size.height))
                teeth.addLine(to: CGPoint(x: left + fit.pitch / 2, y: 1))
                teeth.addLine(to: CGPoint(x: left + fit.pitch, y: size.height))
                teeth.closeSubpath()
            }
            context.fill(teeth, with: .color(tone.color))
            guard let down, fit.count > 1 else { return }
            // Each hanging tooth spans the gap between two standing tips and points down to where they meet.
            var hanging = Path()
            for index in 0..<(fit.count - 1) {
                let tip = CGFloat(index) * fit.pitch + fit.pitch / 2
                hanging.move(to: CGPoint(x: tip, y: 1))
                hanging.addLine(to: CGPoint(x: tip + fit.pitch, y: 1))
                hanging.addLine(to: CGPoint(x: tip + fit.pitch / 2, y: size.height))
                hanging.closeSubpath()
            }
            context.fill(hanging, with: .color(down.color))
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The tatreez eight-point star as a marker: every stitch worked, or only its rim for a day still open, so the
/// state reads by shape as well as colour.
struct TatreezStarMark: View {
    @Environment(\.displayScale) private var displayScale
    let tone: RGBA
    var filled = true
    var size: CGFloat = 26
    /// False works the stitches edge to edge with no cloth showing between them: for a star so small that the
    /// gaps would be fractions of a pixel and blur it.
    var stitched = true
    /// A second colour for the heart (the centre stitch and the four around it) of a filled star.
    var heart: RGBA?
    /// While the star is being worked: how strongly each stitch shows, by its place in `TatreezStar.workOrder`.
    /// The rim shows throughout, as it did before the work began.
    var worked: ((Int) -> Double)?

    var body: some View {
        let scale = displayScale
        Canvas { context, canvas in
            let cell = canvas.width / CGFloat(TatreezStar.side)
            // Stitch edges snap to whole pixels (DESIGN_LANGUAGE.md, section 7); the cloth between them is at least
            // one pixel, or none.
            let snap = { (value: CGFloat) in (value * scale).rounded() / scale }
            let gap = stitched ? max(1, (cell * 0.12 * scale).rounded()) / scale : 0
            var stitches = Path(), hearts = Path()
            for dy in -TatreezStar.radius...TatreezStar.radius {
                for dx in -TatreezStar.radius...TatreezStar.radius {
                    guard filled ? TatreezStar.isStitched(dx: dx, dy: dy) : TatreezStar.isRim(dx: dx, dy: dy) else { continue }
                    let x = snap(CGFloat(dx + TatreezStar.radius) * cell), y = snap(CGFloat(dy + TatreezStar.radius) * cell)
                    let right = snap(CGFloat(dx + TatreezStar.radius + 1) * cell)
                    let bottom = snap(CGFloat(dy + TatreezStar.radius + 1) * cell)
                    let rect = CGRect(x: x, y: y, width: max(1 / scale, right - x - gap),
                                      height: max(1 / scale, bottom - y - gap))
                    let isHeart = heart != nil && TatreezStar.isHeart(dx: dx, dy: dy)
                    if let worked, !TatreezStar.isRim(dx: dx, dy: dy),
                       let rank = TatreezStar.workRank[TatreezStar.Stitch(dx: dx, dy: dy)] {
                        let shown = worked(rank)
                        if shown <= 0 { continue }
                        if shown < 1 {
                            let ink = isHeart ? heart ?? tone : tone
                            context.fill(Path(rect), with: .color(ink.alpha(ink.a * shown).color))
                            continue
                        }
                    }
                    if isHeart { hearts.addRect(rect) } else { stitches.addRect(rect) }
                }
            }
            context.fill(stitches, with: .color(tone.color))
            if let heart { context.fill(hearts, with: .color(heart.color)) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A pointed arch: upright sides that curve in to an apex, on a softly cornered base. The shape of the stat tiles.
struct PointedArch: InsettableShape {
    var corner: CGFloat = 10
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: inset, dy: inset)
        let shoulder = rect.minY + WovenGeometry.archRise(width: rect.width, height: rect.height)
        let pull = rect.minY + (shoulder - rect.minY) * 0.28
        // An inset arch turns a tighter corner, so a border stroked inside the shape ends on the shape's own edge.
        let corner = max(0, corner - inset)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: shoulder))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.minX, y: pull))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: shoulder), control: CGPoint(x: rect.maxX, y: pull))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY),
                    radius: corner)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: shoulder),
                    radius: corner)
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> PointedArch {
        var copy = self
        copy.inset += amount
        return copy
    }
}
