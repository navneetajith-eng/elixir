import SwiftUI

// The opening splash, direction A ("Loom"): on a cold launch the logo is worked into a full-screen wallpaper (the
// border woven row by row down both sides, the branch stitched in, the wordmark rising out of a gold thread), it
// holds still, then the borders part and the branch and wordmark fly into the Home header. Timing and geometry live
// in `SplashGeometry.swift`; this file only draws them. Decorative: VoiceOver hears "Elixir" while it shows.

/// Where the Home header's branch and wordmark sit on screen, in global coordinates, so the splash can land on them.
/// Home writes the frames; nil while Home is not on screen, and then the splash fades instead.
@MainActor @Observable
final class SplashHandoff {
    var emblem: CGRect?
    var wordmark: CGRect?
}

extension EnvironmentValues {
    /// True while the splash covers the app: arrival animations wait until it has gone.
    @Entry var splashCovering = false
}

/// The colours the splash draws with, taken from the palette (DESIGN_LANGUAGE.md, section 2). On ivory the border is
/// maroon weft on pale cloth, as in the icon; on charcoal it is pale thread on a maroon cloth, so the brand colour
/// stays in the borders.
struct SplashTones: Equatable, Sendable {
    let ground: RGBA
    let weft: RGBA
    let warp: RGBA
    let rosette: RGBA
    let gold: RGBA
    let line: RGBA
    let hairline: RGBA
    let diamond: RGBA
    let cross: RGBA
    let title: RGBA
    let arabic: RGBA

    init(_ palette: Palette) {
        let dark = palette.logoNeedsEdge
        ground = palette.canvas
        weft = dark ? palette.ctaFill : palette.tile
        warp = dark ? palette.ctaFill.mixed(with: palette.pigment(at: 0), 0.08) : palette.recessed
        rosette = palette.pigment(at: 0)
        gold = palette.hardware
        line = palette.pigment(at: 1)
        hairline = palette.ctaFill
        diamond = palette.pigment(at: 0)
        cross = dark ? palette.hardware : palette.pigment(at: 1)
        title = palette.title
        arabic = palette.hardwareInk
    }
}

struct SplashScreen: View {
    let plan: SplashPlan
    let handoff: SplashHandoff
    let onFinish: () -> Void

    @Environment(\.palette) private var palette
    @State private var start = Date.now
    /// Seconds a tap has moved the clock on, to the start of the hand-off.
    @State private var skipped: Double = 0

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSince(start) + skipped
                SplashFrame(plan: plan, time: time, size: proxy.size, tones: SplashTones(palette),
                            emblemTones: BranchEmblem.standardTones(palette),
                            emblemTarget: handoff.emblem?.offsetBy(dx: -origin.x, dy: -origin.y),
                            wordmarkTarget: handoff.wordmark?.offsetBy(dx: -origin.x, dy: -origin.y))
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture {
            guard plan.skippable else { return }
            let time = Date.now.timeIntervalSince(start) + skipped
            if time < plan.settled { skipped += plan.settled - time }
        }
        .accessibilityElement()
        .accessibilityLabel(Lexicon.brand.english)
        .accessibilityAddTraits(.isHeader)
        .onAppear { UserDefaults.standard.set(true, forKey: SplashPlan.seenKey) }
        .task(id: skipped) {
            do {
                let now = Date.now.timeIntervalSince(start) + skipped
                if !plan.still && now < plan.build {
                    try await Task.sleep(for: .seconds(plan.build - now))
                    // The last letter has landed: the work is done.
                    Haptics.tick()
                }
                let later = Date.now.timeIntervalSince(start) + skipped
                if later < plan.total { try await Task.sleep(for: .seconds(plan.total - later)) }
                onFinish()
            } catch {
                // A skip restarted this wait with a new clock, or the splash went away: nothing left to do here.
                return
            }
        }
    }
}

/// One frame of the splash at `time` seconds.
private struct SplashFrame: View {
    let plan: SplashPlan
    let time: Double
    let size: CGSize
    let tones: SplashTones
    let emblemTones: BranchEmblem.Tones
    let emblemTarget: CGRect?
    let wordmarkTarget: CGRect?

    var body: some View {
        let build = plan.still ? 1 : SplashEase.share(time, 0, plan.build)
        let exit = SplashEase.share(time, plan.settled, plan.total)
        // The hand-off needs Home's header on screen; without it (or with Reduce Motion) the splash fades.
        let handsOff = !plan.still && emblemTarget != nil && wordmarkTarget != nil
        let motion = handsOff ? SplashHandoffMotion(at: exit) : SplashHandoffMotion(fadingAt: exit)
        let shift = SplashHandoffMotion.borderTravel * CGFloat(motion.borderShift)
        ZStack {
            tones.ground.color.opacity(motion.ground)
            ForEach([false, true], id: \.self) { right in
                LoomBorder(build: build, right: right, tones: tones)
                    .equatable()
                    .offset(x: right ? shift : -shift)
                    .opacity(motion.borderOpacity)
            }
            Canvas { context, canvas in
                SplashCentre.draw(in: &context, size: canvas, build: build, motion: motion, tones: tones,
                                  emblemTones: emblemTones, emblemTarget: handsOff ? emblemTarget : nil,
                                  wordmarkTarget: handsOff ? wordmarkTarget : nil)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

/// One woven border. Equatable on its build share, so once finished it is drawn once and only moved after that.
private struct LoomBorder: View, Equatable {
    let build: Double
    let right: Bool
    let tones: SplashTones

    var body: some View {
        Canvas { context, size in
            Self.draw(in: &context, size: size, build: build, right: right, tones: tones)
        }
    }

    static func draw(in context: inout GraphicsContext, size: CGSize, build f: Double, right: Bool, tones: SplashTones) {
        let loom = SplashLoom(height: size.height)
        let cell = SplashLoom.cell, inset = SplashLoom.inset, width = size.width, height = size.height
        func edge(_ x: CGFloat, _ span: CGFloat) -> CGFloat { right ? width - x - span : x }
        func cellX(_ across: Int) -> CGFloat { SplashLoom.cellX(across, right: right, screenWidth: width) }

        // Warp first, dropped from the top; then each row's weft passes under the pale warp and over it where the
        // pattern's coloured floats lie.
        var warpUnder = Path(), weft = Path(), warpOver = Path(), floats = Path()
        for across in 0..<SplashLoom.across {
            let drop = CGFloat(SplashLoom.warp(across, at: f)) * height
            if drop > 0 { warpUnder.addRect(CGRect(x: cellX(across) + 1.3, y: 0, width: cell - 2.6, height: drop)) }
        }
        for row in 0..<loom.rows {
            let woven = loom.weft(row: row, at: f), y = loom.rowY(row)
            guard woven > 0, y < height, y > -cell else { continue }
            let reach = CGFloat(woven) * CGFloat(SplashLoom.across)
            let span = min(reach, CGFloat(SplashLoom.across)) * cell
            weft.addRect(CGRect(x: edge(inset, span), y: y + 1, width: span, height: cell - 2))
            var across = 0
            while across < SplashLoom.across, CGFloat(across) + 0.5 <= reach {
                guard SplashLoom.isMark(across: across, row: row) else {
                    warpOver.addRect(CGRect(x: cellX(across) + 1.3, y: y, width: cell - 2.6, height: cell))
                    across += 1
                    continue
                }
                // A float runs over every coloured cell in a row, as weft does.
                var last = across
                while last + 1 < SplashLoom.across, CGFloat(last) + 1.5 <= reach,
                      SplashLoom.isMark(across: last + 1, row: row) { last += 1 }
                let runWidth = CGFloat(last - across + 1) * cell
                let runX = right ? width - inset - CGFloat(last + 1) * cell : inset + CGFloat(across) * cell
                floats.addRect(CGRect(x: runX + 0.2, y: y + 0.1, width: runWidth - 0.4, height: cell - 0.2))
                across = last + 1
            }
        }
        context.fill(warpUnder, with: .color(tones.warp.color))
        context.fill(weft, with: .color(tones.weft.color))
        context.fill(warpOver, with: .color(tones.warp.color))
        context.fill(floats, with: .color(tones.rosette.color))

        // The weft being carried across the leading row, from where it has reached to the inner edge.
        if let row = loom.leadingRow(at: f) {
            let reach = CGFloat(loom.weft(row: row, at: f)) * CGFloat(SplashLoom.across)
            let y = loom.rowY(row) + cell / 2
            let tip = right ? width - inset - reach * cell : inset + reach * cell
            let inner = right ? width - inset - CGFloat(SplashLoom.across) * cell - 3
                : inset + CGFloat(SplashLoom.across) * cell + 3
            var lead = Path()
            lead.move(to: CGPoint(x: tip, y: y))
            lead.addLine(to: CGPoint(x: inner, y: y))
            context.stroke(lead, with: .color(tones.rosette.color), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        }

        // The ruled stripes, each a thread run down from the top with its loose end showing until it reaches the foot.
        for (index, stripe) in SplashLoom.stripes.enumerated() {
            let run = CGFloat(SplashLoom.stripe(index, at: f)) * height
            guard run > 0 else { continue }
            let x = edge(stripe.x, stripe.width)
            let tone: RGBA
            var body = Path()
            switch stripe.kind {
            case .dots:
                tone = tones.gold
                for y in stride(from: CGFloat(1.5), to: run, by: cell) { body.addRect(CGRect(x: x, y: y, width: 3, height: 3)) }
            case .line:
                tone = tones.line
                body.addRect(CGRect(x: x, y: 0, width: stripe.width, height: run))
            case .hairline:
                tone = tones.hairline
                body.addRect(CGRect(x: x, y: 0, width: stripe.width, height: run))
            case .crenel:
                tone = tones.gold
                body.addRect(CGRect(x: x, y: 0, width: stripe.width, height: run))
                let teeth = edge(stripe.x + stripe.width, 2.5)
                for y in stride(from: CGFloat(1), to: run, by: 4) { body.addRect(CGRect(x: teeth, y: y, width: 2.5, height: 2)) }
            }
            context.fill(body, with: .color(tone.color))
            if stripe.kind == .line {
                // The twist of the navy cord.
                var twist = Path()
                for y in stride(from: CGFloat(2), to: run - 3, by: 4) {
                    twist.move(to: CGPoint(x: x + (right ? 4.4 : 0.6), y: y + 2.4))
                    twist.addLine(to: CGPoint(x: x + (right ? 0.6 : 4.4), y: y))
                }
                context.stroke(twist, with: .color(.white.opacity(0.13)), lineWidth: 0.6)
            }
            if run < height && stripe.kind != .dots {
                var tail = Path()
                let middle = x + stripe.width / 2
                tail.move(to: CGPoint(x: middle, y: run - 1))
                tail.addQuadCurve(to: CGPoint(x: middle + (right ? -3 : 3), y: run + 7), control: CGPoint(x: middle, y: run + 4))
                context.stroke(tail, with: .color(tone.color),
                               style: StrokeStyle(lineWidth: min(stripe.width, 1.6), lineCap: .round))
            }
        }
    }
}

/// The middle of the splash: the stitched marks, the branch, the wordmark and the Arabic.
@MainActor
private enum SplashCentre {
    static func draw(in context: inout GraphicsContext, size: CGSize, build f: Double, motion: SplashHandoffMotion,
                     tones: SplashTones, emblemTones: BranchEmblem.Tones, emblemTarget: CGRect?,
                     wordmarkTarget: CGRect?) {
        let layout = SplashLayout(size: size)
        let reveal = SplashReveal(at: f)

        var marks = context
        marks.opacity = motion.marks
        drawMarks(in: &marks, layout: layout, reveal: reveal, tones: tones)

        let flight = motion.flight
        let splashHeight = layout.emblemHeight
        let height = SplashEase.lerp(splashHeight, emblemTarget?.height ?? splashHeight, flight)
        let centreX = SplashEase.lerp(size.width / 2, emblemTarget?.midX ?? size.width / 2, flight)
        let top = SplashEase.lerp(layout.emblemTop, emblemTarget?.minY ?? layout.emblemTop, flight)
        var centre = context
        centre.opacity = motion.centre
        drawEmblem(in: centre, top: top, centreX: centreX, height: height,
                   stitching: f >= 1 ? .finished : EmblemStitching(at: f), tones: emblemTones,
                   texture: 1 - flight)

        drawWordmark(in: centre, layout: layout, reveal: reveal, motion: motion, tones: tones, target: wordmarkTarget)
        drawArabic(in: context, layout: layout, share: reveal.arabic, opacity: motion.marks, tones: tones)
    }

    private static func drawMarks(in context: inout GraphicsContext, layout: SplashLayout, reveal: SplashReveal,
                                  tones: SplashTones) {
        var diamonds = Path()
        for (index, mark) in layout.diamonds.enumerated() {
            let pattern = index < 2 ? SplashMarks.ring : SplashMarks.checker
            let span: CGFloat = index < 2 ? 7 : 5
            let cell = mark.side / span
            let shown = Int((reveal.diamonds * Double(pattern.count)).rounded(.up))
            for stitch in pattern.prefix(shown) {
                diamonds.addRect(CGRect(x: mark.centre.x - mark.side / 2 + CGFloat(stitch.x) * cell + 0.2,
                                        y: mark.centre.y - mark.side / 2 + CGFloat(stitch.y) * cell + 0.2,
                                        width: cell - 0.4, height: cell - 0.4))
            }
        }
        context.fill(diamonds, with: .color(tones.diamond.color))
        var crosses = Path()
        let cell = 4 * layout.scale
        let shown = Int((reveal.crosses * Double(SplashMarks.cross.count)).rounded(.up))
        for centre in layout.crosses {
            for stitch in SplashMarks.cross.prefix(shown) {
                crosses.addRect(CGRect(x: centre.x - cell * 1.5 + CGFloat(stitch.x) * cell + 0.2,
                                       y: centre.y - cell * 1.5 + CGFloat(stitch.y) * cell + 0.2,
                                       width: cell - 0.4, height: cell - 0.4))
            }
        }
        context.fill(crosses, with: .color(tones.cross.color))
    }

    /// The branch, drawn in `BranchEmblem`'s own design space. `texture` fades the satin's sheen as it lands, so the
    /// flat emblem in the header takes over without a jump.
    private static func drawEmblem(in context: GraphicsContext, top: CGFloat, centreX: CGFloat, height: CGFloat,
                                   stitching: EmblemStitching, tones: BranchEmblem.Tones, texture: Double) {
        let unit = height / BranchEmblem.space.height
        var space = context
        space.translateBy(x: centreX - BranchEmblem.space.width / 2 * unit, y: top)
        space.scaleBy(x: unit, y: unit)
        let stem = (tones.stem ?? tones.primary).color

        for (index, leaf) in BranchEmblem.leaves.enumerated() {
            let share = stitching.leaves[index]
            guard share > 0 else { continue }
            let tone: RGBA = switch leaf.slot {
            case .primary: tones.primary
            case .second: tones.second
            case .third: tones.third
            }
            for mirrored in [false, true] {
                var side = space
                if mirrored {
                    side.translateBy(x: BranchEmblem.space.width, y: 0)
                    side.scaleBy(x: -1, y: 1)
                }
                satin(in: side, base: leaf.base, tip: leaf.tip, width: leaf.width, share: share, tone: tone.color,
                      edge: tones.edge?.color, unit: unit, texture: texture)
            }
        }

        if stitching.stem > 0 {
            let reach = 148 - 141 * CGFloat(stitching.stem)
            var line = Path()
            line.move(to: CGPoint(x: 50, y: 148))
            line.addLine(to: CGPoint(x: 50, y: reach))
            space.stroke(line, with: .color(stem), style: StrokeStyle(lineWidth: 4.4, lineCap: .round))
            if texture > 0 {
                var twist = Path()
                for y in stride(from: CGFloat(146), to: reach + 2, by: -3.2) {
                    twist.move(to: CGPoint(x: 48.5, y: y))
                    twist.addLine(to: CGPoint(x: 51.5, y: y - 1.8))
                }
                space.stroke(twist, with: .color(.black.opacity(0.22 * texture)), lineWidth: 0.7)
            }
            if stitching.stem < 1 {
                // The thread's loose lead above the stitched stem.
                var lead = Path()
                lead.move(to: CGPoint(x: 50, y: reach))
                lead.addQuadCurve(to: CGPoint(x: 57, y: reach - 11), control: CGPoint(x: 54, y: reach - 3))
                space.stroke(lead, with: .color(stem), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            }
        }

        var crown = Path()
        for (index, chevron) in BranchEmblem.crown.enumerated() {
            let share = CGFloat(stitching.crown[index])
            guard share > 0 else { continue }
            for side: CGFloat in [-1, 1] {
                crown.move(to: CGPoint(x: 50, y: chevron.y))
                crown.addLine(to: CGPoint(x: 50 + side * chevron.reach * share, y: chevron.y - chevron.reach * share))
            }
        }
        space.stroke(crown, with: .color(stem), style: StrokeStyle(lineWidth: 4.4, lineCap: .round))

        // The foot, stitched from the bottom cell up.
        let footCells = SplashMarks.checker.sorted { $0.y > $1.y }
        var foot = Path()
        let cell: CGFloat = 2.6
        for stitch in footCells.prefix(Int((stitching.foot * Double(footCells.count)).rounded(.up))) {
            foot.addRect(CGRect(x: 50 - cell * 2.5 + CGFloat(stitch.x) * cell, y: 151 + CGFloat(stitch.y) * cell,
                                width: cell, height: cell))
        }
        space.fill(foot, with: .color(stem))
    }

    /// A leaf filled with slanted satin stitches laid from its base to its tip, the last one still being pulled across.
    private static func satin(in context: GraphicsContext, base: CGPoint, tip: CGPoint, width: CGFloat, share: Double,
                              tone: Color, edge: Color?, unit: CGFloat, texture: Double) {
        let blade = BranchEmblem.leaf(base: base, tip: tip, width: width)
        let dx = tip.x - base.x, dy = tip.y - base.y, span = max(0.001, hypot(dx, dy))
        let ux = dx / span, uy = dy / span, nx = -uy, ny = ux
        let slant: CGFloat = 0.5
        let sx = nx * cos(slant) + ux * sin(slant), sy = ny * cos(slant) + uy * sin(slant)
        let count = 15, step = (span + width * 1.4) / CGFloat(count), start = -width * 0.7, half = width * 2.6
        let laid = CGFloat(share) * CGFloat(count)

        func stitch(_ path: inout Path, _ index: Int, _ drawn: CGFloat, _ offset: CGFloat) {
            let along = start + (CGFloat(index) + 0.5) * step + offset
            let centre = CGPoint(x: base.x + ux * along, y: base.y + uy * along)
            let direction: CGFloat = index.isMultiple(of: 2) ? -1 : 1
            let from = CGPoint(x: centre.x - sx * half * direction, y: centre.y - sy * half * direction)
            path.move(to: from)
            path.addLine(to: CGPoint(x: from.x + sx * 2 * half * drawn * direction,
                                     y: from.y + sy * 2 * half * drawn * direction))
        }

        var inside = context
        inside.clip(to: blade)
        var thread = Path(), sheen = Path(), shade = Path()
        for index in 0..<Int(laid.rounded(.up)) {
            let drawn = min(1, laid - CGFloat(index))
            stitch(&thread, index, drawn, 0)
            if drawn >= 1 {
                stitch(&sheen, index, 1, step * 0.3)
                stitch(&shade, index, 1, -step * 0.45)
            }
        }
        inside.stroke(thread, with: .color(tone), style: StrokeStyle(lineWidth: step * 1.35, lineCap: .butt))
        if texture > 0 {
            inside.stroke(sheen, with: .color(.white.opacity(0.14 * texture)), lineWidth: 0.4)
            inside.stroke(shade, with: .color(.black.opacity(0.16 * texture)), lineWidth: 0.4)
        }
        if let edge {
            var rim = context
            rim.opacity = share
            rim.stroke(blade, with: .color(edge), style: StrokeStyle(lineWidth: 1 / unit, lineJoin: .round))
        }
    }

    /// ELIXIR rising letter by letter out of a gold thread; in the hand-off it shrinks onto the header's wordmark.
    private static func drawWordmark(in context: GraphicsContext, layout: SplashLayout, reveal: SplashReveal,
                                     motion: SplashHandoffMotion, tones: SplashTones, target: CGRect?) {
        let size = layout.wordmarkSize
        let tracking = size * 3 / 28
        let letters = Lexicon.brand.english.uppercased().map { String($0) }
        let resolved = letters.map { letter in
            context.resolve(Text(letter).font(.display(size, weight: .black)).foregroundStyle(tones.title.color))
        }
        let bounds = CGSize(width: 1000, height: 1000)
        let widths = resolved.map { $0.measure(in: bounds).width }
        let lineHeight = resolved.first?.measure(in: bounds).height ?? size * 1.2
        let natural = widths.reduce(0, +) + tracking * CGFloat(max(0, letters.count - 1))
        let fit = min(1, layout.wordmarkRoom / natural)

        let flight = motion.wordmarkFlight
        let scale = SplashEase.lerp(fit, target.map { $0.height / lineHeight } ?? fit, flight)
        let left = SplashEase.lerp(layout.wordmarkCentre.x - natural * fit / 2, target?.minX ?? 0, target == nil ? 0 : flight)
        let middle = SplashEase.lerp(layout.wordmarkCentre.y, target?.midY ?? layout.wordmarkCentre.y, flight)

        var word = context
        word.translateBy(x: left, y: middle)
        word.scaleBy(x: scale, y: scale)
        // The thread sits just under the baseline; the letters rise out of it.
        let threadY = lineHeight / 2 - size * 0.04

        if reveal.thread > 0 && motion.marks > 0 {
            let reach = natural / 2 * CGFloat(SplashEase.inOut(reveal.thread)) + 4
            var thread = Path()
            thread.move(to: CGPoint(x: natural / 2 - reach, y: threadY))
            thread.addLine(to: CGPoint(x: natural / 2 + reach, y: threadY))
            var rule = word
            rule.opacity = motion.marks
            rule.stroke(thread, with: .color(tones.gold.color), lineWidth: 1.2 / max(0.1, scale))
        }

        var x: CGFloat = 0
        for (index, letter) in resolved.enumerated() {
            let share = reveal.letters[index]
            if share > 0 {
                var glyph = word
                if share < 1 {
                    glyph.clip(to: Path(CGRect(x: x - 4, y: -size * 2, width: widths[index] + 8, height: size * 2 + threadY)))
                }
                let rise = (1 - CGFloat(SplashEase.out(share))) * size * 0.7
                glyph.draw(letter, at: CGPoint(x: x, y: rise), anchor: .leading)
            }
            x += widths[index] + tracking
        }
    }

    private static func drawArabic(in context: GraphicsContext, layout: SplashLayout, share: Double, opacity: Double,
                                   tones: SplashTones) {
        guard share > 0, opacity > 0 else { return }
        var text = context
        text.opacity = share * opacity
        let word = text.resolve(Text(Lexicon.brand.arabic).font(.system(size: layout.arabicSize, weight: .semibold))
            .foregroundStyle(tones.arabic.color))
        let rise = (1 - CGFloat(SplashEase.out(share))) * 6
        let centre = CGPoint(x: layout.arabicCentre.x, y: layout.arabicCentre.y + rise)
        text.draw(word, at: centre, anchor: .center)
        let half = word.measure(in: CGSize(width: 1000, height: 1000)).width / 2
        let dash = 18 * layout.scale * CGFloat(SplashEase.out(share)), gap = 10 * layout.scale
        var dashes = Path()
        dashes.move(to: CGPoint(x: centre.x - half - gap, y: centre.y + 1))
        dashes.addLine(to: CGPoint(x: centre.x - half - gap - dash, y: centre.y + 1))
        dashes.move(to: CGPoint(x: centre.x + half + gap, y: centre.y + 1))
        dashes.addLine(to: CGPoint(x: centre.x + half + gap + dash, y: centre.y + 1))
        text.stroke(dashes, with: .color(tones.gold.color), lineWidth: 1.2)
    }
}
