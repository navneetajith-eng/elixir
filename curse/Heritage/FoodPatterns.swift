import SwiftUI

// Patterns of the Food screen (DESIGN_LANGUAGE.md, sections 3 and 4a). Decorative and hidden from VoiceOver: the
// card each one sits in carries the numbers it shows.

/// The day's eating as a sadu band (`SaduBand`), woven thread by thread from the start as calories add up. Past
/// the woven length the warp lies bare, a pale weft thread marks the fell where weaving stopped, and every woven end
/// shows its floats, so the band reads as cloth up close.
struct WovenProgressBand: View, Animatable {
    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale
    /// Share of the band's length that is woven, 0...1.
    var woven: Double
    /// True when the band lies on the screen's own ground rather than the navy card: the bare warp and the fell
    /// then take the screen's ink, faint.
    var onCanvas = false

    nonisolated var animatableData: Double {
        get { woven }
        set { woven = newValue }
    }

    /// One warp end: a whole number of pixels, about a point, so each diamond and tooth reads at arm's length.
    nonisolated static func thread(displayScale: CGFloat) -> CGFloat {
        max(1, (1.0 * displayScale).rounded()) / displayScale
    }

    nonisolated static func height(displayScale: CGFloat) -> CGFloat {
        CGFloat(SaduBand.ends) * thread(displayScale: displayScale)
    }

    var body: some View {
        let thread = Self.thread(displayScale: displayScale), pixel = 1 / displayScale
        let woven = min(max(woven, 0), 1)
        Canvas { context, size in
            Self.draw(in: &context, size: size, thread: thread, pixel: pixel, woven: woven, onCanvas: onCanvas,
                      palette: palette)
        }
        .frame(height: Self.height(displayScale: displayScale))
        .accessibilityHidden(true)
    }

    private nonisolated static func draw(in context: inout GraphicsContext, size: CGSize, thread: CGFloat,
                                         pixel: CGFloat, woven: Double, onCanvas: Bool, palette: Palette) {
        let picks = Int(size.width / thread)
        let wovenPicks = Int((woven * Double(picks)).rounded(.down))
        let fell = CGFloat(wovenPicks) * thread
        // One path per yarn, with neighbouring picks of the same yarn merged into a single float.
        var cloth: [SaduThread: Path] = [:]
        var floats = Path(), ribs = Path()
        // A one-pixel rib along the foot of every end: the warp yarns lying side by side.
        let rib = pixel
        for end in 0..<SaduBand.ends {
            let y = CGFloat(end) * thread
            if wovenPicks > 0 {
                var start = 0, current = SaduBand.thread(end: end, pick: SaduBand.firstPick)
                for pick in 1...wovenPicks {
                    let next = pick < wovenPicks ? SaduBand.thread(end: end, pick: SaduBand.firstPick + pick) : nil
                    guard next != current else { continue }
                    cloth[current, default: Path()].addRect(CGRect(x: CGFloat(start) * thread, y: y,
                                                                  width: CGFloat(pick - start) * thread, height: thread))
                    start = pick
                    if let next { current = next }
                }
                // Each end passes over and under alternate picks: the under picks sit a shade deeper.
                for pick in stride(from: end % 2, to: wovenPicks, by: 2) {
                    floats.addRect(CGRect(x: CGFloat(pick) * thread, y: y, width: thread, height: thread))
                }
                ribs.addRect(CGRect(x: 0, y: y + thread - rib, width: fell, height: rib))
            }
        }
        for (yarn, path) in cloth {
            context.fill(path, with: .color(palette.yarn(yarn).color))
        }
        context.fill(floats, with: .color(palette.deepFill.alpha(0.14).color))
        context.fill(ribs, with: .color(palette.deepFill.alpha(0.2).color))

        // The bare warp: each end a single yarn with air either side. Navy ends would vanish into the card, so they
        // take the card's own ink, faint.
        guard fell < size.width else { return }
        // On the screen's own ground every bare end is the screen's ink, faint: coloured ends there read as a
        // pink stripe on ivory and a second fill on charcoal.
        let ink = onCanvas ? palette.inkPrimary : palette.deepInk
        var ends: [SaduThread: Path] = [:]
        for end in 0..<SaduBand.ends {
            ends[SaduBand.warp(end: end), default: Path()].addRect(
                CGRect(x: fell, y: (CGFloat(end) + 0.3) * thread, width: size.width - fell, height: thread * 0.4))
        }
        for (yarn, path) in ends {
            let tone = yarn == .dark || onCanvas ? ink.alpha(0.18) : palette.yarn(yarn).alpha(0.55)
            context.fill(path, with: .color(tone.color))
        }
        // The last pick beaten in: a pale weft thread across the whole band at the fell.
        if wovenPicks > 0 {
            context.fill(Path(CGRect(x: fell, y: 0, width: thread, height: size.height)),
                         with: .color(ink.alpha(onCanvas ? 0.35 : 0.85).color))
        }
    }
}

/// A macronutrient's share of its goal as a tiny woven tape under the calorie band: five ends of a twill in two
/// shades of one colour, each yarn floating over three picks, woven up to the share, then the bare warp running on.
/// A hairline of the ground between ends keeps each one reading as its own yarn.
struct MacroThread: View {
    @Environment(\.displayScale) private var displayScale
    /// Share of the goal reached; anything past 1 weaves the whole tape.
    let fraction: Double
    let tone: RGBA
    /// The second shade of the twill.
    let shade: RGBA
    /// The bare warp's yarn, drawn faint.
    let bare: RGBA
    /// The ground behind the tape.
    let ground: RGBA

    nonisolated static let ends = 5
    /// Picks each float passes over.
    nonisolated static let float = 3

    /// One end: a whole number of pixels, about a point and a half.
    nonisolated static func thread(displayScale: CGFloat) -> CGFloat {
        max(1, (1.5 * displayScale).rounded()) / displayScale
    }

    /// Whether `end` shows the main tone at `pick`; otherwise the shade. Floats step one pick per end, so the
    /// twill runs on the diagonal.
    nonisolated static func showsTone(end: Int, pick: Int) -> Bool {
        ((pick + end) / float).isMultiple(of: 2)
    }

    var body: some View {
        let thread = Self.thread(displayScale: displayScale), pixel = 1 / displayScale
        let fraction = min(max(fraction.isFinite ? fraction : 0, 0), 1)
        Canvas { context, size in
            let picks = Int(size.width / thread)
            let woven = Int((fraction * Double(picks)).rounded())
            let fell = CGFloat(woven) * thread
            var main = Path(), second = Path(), gaps = Path(), warp = Path()
            for end in 0..<Self.ends {
                let y = CGFloat(end) * thread
                var start = 0
                for pick in 0..<woven where pick == woven - 1
                    || Self.showsTone(end: end, pick: pick + 1) != Self.showsTone(end: end, pick: pick) {
                    let run = CGRect(x: CGFloat(start) * thread, y: y, width: CGFloat(pick + 1 - start) * thread,
                                     height: thread)
                    if Self.showsTone(end: end, pick: pick) { main.addRect(run) } else { second.addRect(run) }
                    start = pick + 1
                }
                if end > 0 { gaps.addRect(CGRect(x: 0, y: y, width: fell, height: pixel)) }
                warp.addRect(CGRect(x: fell, y: y + thread * 0.35, width: size.width - fell,
                                    height: max(pixel, thread * 0.3)))
            }
            context.fill(main, with: .color(tone.color))
            context.fill(second, with: .color(shade.color))
            context.fill(gaps, with: .color(ground.alpha(0.35).color))
            context.fill(warp, with: .color(bare.alpha(0.32).color))
        }
        .frame(height: CGFloat(Self.ends) * thread)
        .accessibilityHidden(true)
    }
}

/// A macronutrient's share of its goal as a row of cross stitches on aida cloth: worked stitches up to the share,
/// the cloth's bare holes after it. Every stitch's upper arm crosses the same way, as an embroiderer works them, and
/// each stitch fills its square, so neighbours meet corner to corner in one worked chain.
struct CrossStitchBar: View {
    /// Share of the goal reached; anything past 1 fills the row.
    let fraction: Double
    let tone: RGBA
    /// The thread of the under arms, for a two-tone stitch; by default the tone a step back.
    var under: RGBA? = nil
    /// The tone of the bare cloth's holes.
    let blank: RGBA
    var height: CGFloat = 7

    var body: some View {
        let lineWidth: CGFloat = 1.6
        Canvas { context, size in
            let fit = WovenGeometry.fitted(length: size.width, pitch: size.height)
            guard fit.count > 0 else { return }
            let worked = min(fit.count, max(0, Int((fraction * Double(fit.count)).rounded())))
            var under = Path(), over = Path(), holes = Path()
            for index in 0..<fit.count {
                // Inset only from the row's edges, so the round caps stay whole.
                let cell = CGRect(x: CGFloat(index) * fit.pitch, y: 0, width: fit.pitch, height: size.height)
                    .insetBy(dx: 0, dy: lineWidth / 2)
                if index < worked {
                    under.move(to: CGPoint(x: cell.minX, y: cell.maxY))
                    under.addLine(to: CGPoint(x: cell.maxX, y: cell.minY))
                    over.move(to: CGPoint(x: cell.minX, y: cell.minY))
                    over.addLine(to: CGPoint(x: cell.maxX, y: cell.maxY))
                } else {
                    for corner in [CGPoint(x: cell.minX, y: cell.minY), CGPoint(x: cell.maxX, y: cell.maxY)] {
                        holes.addEllipse(in: CGRect(x: corner.x - 0.7, y: corner.y - 0.7, width: 1.4, height: 1.4))
                    }
                }
            }
            let stroke = StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            // The under arm a step back, so the over arm reads as lying on top of it.
            context.stroke(under, with: .color((self.under ?? tone.alpha(0.78)).color), style: stroke)
            context.stroke(over, with: .color(tone.color), style: stroke)
            context.fill(holes, with: .color(blank.color))
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

extension View {
    /// An embroidered ribbon laid across the bottom trailing corner of a framed tile, inside its rules. Its upper
    /// edge runs from 42% along the foot to half-way up the trailing side, and its fringe hangs straight down the
    /// screen to fill the corner below it (DESIGN_LANGUAGE.md, section 4a.6). Keep the tile's content to its top
    /// and leading side.
    func cornerRibbon(band: CGFloat = 20) -> some View {
        let rules: CGFloat = 4.5
        return overlay {
            GeometryReader { geo in
                let width = geo.size.width, height = geo.size.height
                let start = CGPoint(x: width * 0.42, y: height), end = CGPoint(x: width, y: height * 0.5)
                let angle = atan2(start.y - end.y, end.x - start.x)
                // The ribbon runs on past both edges, so neither cut end shows.
                let overshoot = band * 2
                let length = hypot(end.x - start.x, end.y - start.y) + overshoot * 2
                TatreezRibbon(band: band, fringe: height, fringeLean: -tan(angle))
                    .frame(width: length, alignment: .topLeading)
                    .rotationEffect(.radians(-angle), anchor: .topLeading)
                    .offset(x: start.x - overshoot * cos(angle), y: start.y + overshoot * sin(angle))
            }
            .clipShape(RoundedRectangle(cornerRadius: Metrics.tileRadius - rules, style: .continuous))
            .padding(rules)
            .allowsHitTesting(false)
        }
    }
}

/// A small sadu band closing the head of the scan screen's tray: a gold rule, a row of horse teeth hanging from it,
/// and a fainter gold hairline under their points, so the teeth sit between two rules as in a woven band. The teeth
/// are centred, so the row ends the same way at both edges.
struct SaduTeethRule: View {
    @Environment(\.displayScale) private var displayScale
    let tone: RGBA

    /// Width of one tooth and its gap.
    nonisolated static let pitch: CGFloat = 8
    /// Down to the teeth's points; the lower hairline sits a point below them.
    nonisolated static let teethDepth: CGFloat = 5

    /// The teeth across `width`, each as the span of its top edge; each one's point hangs below the middle.
    nonisolated static func teeth(width: CGFloat) -> [ClosedRange<CGFloat>] {
        let count = Int(width / pitch)
        let start = (width - CGFloat(count) * pitch) / 2
        return (0..<count).map { index in
            let x = start + CGFloat(index) * pitch
            return (x + 1.5)...(x + pitch - 1.5)
        }
    }

    var body: some View {
        let rule = max(1, displayScale.rounded()) / displayScale
        Canvas { context, size in
            var path = Path(CGRect(x: 0, y: 0, width: size.width, height: rule))
            for tooth in Self.teeth(width: size.width) {
                path.move(to: CGPoint(x: tooth.lowerBound, y: rule))
                path.addLine(to: CGPoint(x: (tooth.lowerBound + tooth.upperBound) / 2, y: Self.teethDepth))
                path.addLine(to: CGPoint(x: tooth.upperBound, y: rule))
                path.closeSubpath()
            }
            context.fill(path, with: .color(tone.color))
            context.fill(Path(CGRect(x: 0, y: Self.teethDepth + 1, width: size.width, height: rule)),
                         with: .color(tone.alpha(0.4).color))
        }
        .frame(height: Self.teethDepth + 1 + rule)
        .accessibilityHidden(true)
    }
}
