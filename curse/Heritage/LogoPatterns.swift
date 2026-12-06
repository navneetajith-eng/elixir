import SwiftUI

// Patterns taken from the Elixir logo. All are vector drawings, decorative and hidden from VoiceOver,
// and never sit behind numbers or text.

/// The logo's side border: stitched four-petal rosettes alternating with facing stepped triangles, between maroon rules.
struct LogoBorder: View {
    @Environment(\.palette) private var palette
    var axis: Axis = .horizontal
    /// Size across the band.
    var thickness: CGFloat = 18
    /// Replaces the palette's threads on coloured cards.
    var tones: Tones?

    struct Tones {
        let thread: RGBA
        let eye: RGBA
        let dot: RGBA
        let rule: RGBA
    }

    /// One repeat, read along the band: a 9×9 rosette with a gold eye, then two triangles facing a navy stitch.
    fileprivate static let motif = [
        "..##.##...#####.",
        ".###.###...###..",
        "####.####...#...",
        "###...###.......",
        "....o.......n...",
        "###...###.......",
        "####.####...#...",
        ".###.###...###..",
        "..##.##...#####.",
    ]

    var body: some View {
        let tones = tones ?? Tones(thread: palette.pigment(at: 0), eye: palette.hardware, dot: palette.pigment(at: 1),
                                   rule: palette.accent)
        Canvas { context, size in
            let horizontal = axis == .horizontal
            let length = horizontal ? size.width : size.height
            let across = horizontal ? size.height : size.width
            let rule: CGFloat = 1
            let inset = rule + 1.5
            let cell = (across - inset * 2) / 9
            let unit = cell * 16
            let count = max(1, Int((length + cell) / unit))
            let start = (length - (CGFloat(count) * unit - cell)) / 2
            func rect(along: CGFloat, cross: CGFloat, length: CGFloat, breadth: CGFloat) -> CGRect {
                horizontal ? CGRect(x: along, y: cross, width: length, height: breadth)
                    : CGRect(x: cross, y: along, width: breadth, height: length)
            }
            var thread = Path(), eyes = Path(), dots = Path(), rules = Path()
            rules.addRect(rect(along: 0, cross: 0, length: length, breadth: rule))
            rules.addRect(rect(along: 0, cross: across - rule, length: length, breadth: rule))
            for repeatIndex in 0..<count {
                let origin = start + CGFloat(repeatIndex) * unit
                for (row, line) in Self.motif.enumerated() {
                    for (column, mark) in line.enumerated() where mark != "." {
                        let stitch = rect(along: origin + CGFloat(column) * cell, cross: inset + CGFloat(row) * cell,
                                          length: cell * 0.94, breadth: cell * 0.94)
                        switch mark {
                        case "o": eyes.addRect(stitch)
                        case "n": dots.addRect(stitch)
                        default: thread.addRect(stitch)
                        }
                    }
                }
            }
            context.fill(rules, with: .color(tones.rule.color))
            context.fill(thread, with: .color(tones.thread.color))
            context.fill(eyes, with: .color(tones.eye.color))
            context.fill(dots, with: .color(tones.dot.color))
        }
        .frame(width: axis == .vertical ? thickness : nil, height: axis == .horizontal ? thickness : nil)
        .accessibilityHidden(true)
    }
}

/// The logo border's rosettes and triangles as an all-over field of stitches in one quiet tone, for coloured grounds
/// such as the tab capsule. Rows are sized to fill the height exactly, and alternate rows shift half a repeat.
struct StitchField: View {
    let tone: RGBA
    var rows = 3
    /// Clear space above the first row and below the last.
    var margin: CGFloat = 5

    var body: some View {
        Canvas { context, size in
            let motif = LogoBorder.motif
            let rowCells = CGFloat(motif.count), gapCells: CGFloat = 2
            let cell = (size.height - margin * 2) / (CGFloat(rows) * rowCells + CGFloat(rows - 1) * gapCells)
            let unit = CGFloat(motif[0].count) * cell
            let repeats = Int(size.width / unit) + 2
            var stitches = Path()
            for row in 0..<rows {
                let top = margin + CGFloat(row) * (rowCells + gapCells) * cell
                // A rosette sits on the centre line of even rows; odd rows shift half a repeat.
                let centred = size.width / 2 - 4.5 * cell - (row.isMultiple(of: 2) ? 0 : unit / 2)
                for step in -repeats...repeats {
                    let left = centred + CGFloat(step) * unit
                    guard left < size.width, left + unit > 0 else { continue }
                    for (line, marks) in motif.enumerated() {
                        for (column, mark) in marks.enumerated() where mark != "." {
                            stitches.addRect(CGRect(x: left + CGFloat(column) * cell, y: top + CGFloat(line) * cell,
                                                    width: cell * 0.94, height: cell * 0.94))
                        }
                    }
                }
            }
            context.fill(stitches, with: .color(tone.color))
        }
        .accessibilityHidden(true)
    }
}

/// The logo's ruled stripes: a maroon hairline, a navy line and a crenellated gold band.
/// `mirrored` flips the order across the band, so the gold teeth can face either way.
struct StripeBand: View {
    @Environment(\.palette) private var palette
    var axis: Axis = .horizontal
    var mirrored = false
    /// 1 draws the band 10 points thick.
    var scale: CGFloat = 1

    var body: some View {
        let thickness = 10 * scale
        Canvas { context, size in
            let horizontal = axis == .horizontal
            let length = horizontal ? size.width : size.height
            func rect(along: CGFloat, length: CGFloat, from: CGFloat, to: CGFloat) -> CGRect {
                let lo = (mirrored ? 10 - to : from) * scale, breadth = (to - from) * scale
                return horizontal ? CGRect(x: along, y: lo, width: length, height: breadth)
                    : CGRect(x: lo, y: along, width: breadth, height: length)
            }
            context.fill(Path(rect(along: 0, length: length, from: 0, to: 1)), with: .color(palette.accent.color))
            context.fill(Path(rect(along: 0, length: length, from: 2.5, to: 4.5)), with: .color(palette.pigment(at: 1).color))
            var gold = Path(rect(along: 0, length: length, from: 6, to: 8))
            let period = 4 * scale, tooth = 2 * scale
            var along = (length.truncatingRemainder(dividingBy: period) + period - tooth) / 2 - period
            while along < length {
                gold.addRect(rect(along: along, length: tooth, from: 8, to: 10))
                along += period
            }
            context.fill(gold, with: .color(palette.hardware.color))
        }
        .frame(width: axis == .vertical ? thickness : nil, height: axis == .horizontal ? thickness : nil)
        .accessibilityHidden(true)
    }
}

/// The logo's small checkered cross-stitch diamond.
struct CheckerDiamond: View {
    let tone: RGBA
    var size: CGFloat = 12

    var body: some View {
        Canvas { context, canvas in
            let cell = canvas.width / 5
            var path = Path()
            for y in 0..<5 {
                for x in 0..<5 where abs(x - 2) + abs(y - 2) <= 2 && (x + y).isMultiple(of: 2) {
                    path.addRect(CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell))
                }
            }
            context.fill(path, with: .color(tone.color))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The logo's emblem: a branch with a chevron crown and paired leaves in maroon, navy and gold, on a stitched foot.
/// On a dark canvas the leaves keep those colours behind a fine gold edge, and the stem, crown and foot are stitched
/// in the thread colour, as the borders are.
struct BranchEmblem: View {
    @Environment(\.palette) private var palette
    var height: CGFloat = 72
    /// Replaces the palette's maroon / navy / gold on coloured cards.
    var tones: Tones?

    struct Tones {
        let primary: RGBA
        let second: RGBA
        let third: RGBA
        /// Stem, crown and foot; nil draws them in `primary`.
        var stem: RGBA?
        /// A hairline around every leaf, for grounds the leaf colours sink into.
        var edge: RGBA?
    }

    enum Slot: Sendable { case primary, second, third }

    /// Design space, in points: x 0–100, y 0–164, stem on x = 50.
    static let space = CGSize(width: 100, height: 164)

    /// Right-hand leaves as (base, tip, half-width, colour); the left side mirrors them.
    static let leaves: [(base: CGPoint, tip: CGPoint, width: CGFloat, slot: Slot)] = [
        (CGPoint(x: 73, y: 65), CGPoint(x: 88, y: 42), 9.5, .second),
        (CGPoint(x: 56, y: 79), CGPoint(x: 71, y: 53), 9.5, .third),
        (CGPoint(x: 54, y: 97), CGPoint(x: 90, y: 62), 11, .primary),
        (CGPoint(x: 73, y: 105), CGPoint(x: 88, y: 82), 9.5, .second),
        (CGPoint(x: 56, y: 119), CGPoint(x: 71, y: 93), 9.5, .second),
        (CGPoint(x: 54, y: 136), CGPoint(x: 90, y: 101), 11, .third),
        (CGPoint(x: 54, y: 148), CGPoint(x: 82, y: 125), 11, .primary),
    ]

    /// Chevron strokes of the crown: where each leaves the stem, and how far it reaches up and out.
    static let crown: [(y: CGFloat, reach: CGFloat)] = [(20, 8), (29, 11), (38, 14), (48, 15)]

    /// A pointed leaf blade from `base` to `tip`, fuller on its upper side.
    nonisolated static func leaf(base: CGPoint, tip: CGPoint, width: CGFloat) -> Path {
        let dx = tip.x - base.x, dy = tip.y - base.y
        let span = max(0.001, (dx * dx + dy * dy).squareRoot())
        let nx = -dy / span, ny = dx / span
        let mid = CGPoint(x: (base.x + tip.x) / 2, y: (base.y + tip.y) / 2)
        var path = Path()
        path.move(to: base)
        path.addQuadCurve(to: tip, control: CGPoint(x: mid.x - nx * width * 1.5, y: mid.y - ny * width * 1.5))
        path.addQuadCurve(to: base, control: CGPoint(x: mid.x + nx * width * 0.5, y: mid.y + ny * width * 0.5))
        path.closeSubpath()
        return path
    }

    /// The emblem's own colours on the canvas of `palette`.
    static func standardTones(_ palette: Palette) -> Tones {
        palette.logoNeedsEdge
            ? Tones(primary: palette.ctaFill, second: palette.barFill, third: palette.hardware,
                    stem: palette.pigment(at: 0), edge: palette.hardware)
            : Tones(primary: palette.pigment(at: 0), second: palette.pigment(at: 1), third: palette.hardware)
    }

    var body: some View {
        let tones = tones ?? Self.standardTones(palette)
        let stem = tones.stem ?? tones.primary
        Canvas { context, size in
            let unit = size.height / Self.space.height
            let fit = CGAffineTransform(scaleX: unit, y: unit)
            let mirror = CGAffineTransform(translationX: Self.space.width, y: 0).scaledBy(x: -1, y: 1)
            func colour(_ slot: Slot) -> Color {
                switch slot {
                case .primary: tones.primary.color
                case .second: tones.second.color
                case .third: tones.third.color
                }
            }
            for item in Self.leaves {
                let blade = Self.leaf(base: item.base, tip: item.tip, width: item.width)
                for side in [blade.applying(fit), blade.applying(mirror).applying(fit)] {
                    context.fill(side, with: .color(colour(item.slot)))
                    if let edge = tones.edge {
                        context.stroke(side, with: .color(edge.color), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
                    }
                }
            }
            var strokes = Path()
            strokes.move(to: CGPoint(x: 50, y: 7))
            strokes.addLine(to: CGPoint(x: 50, y: 148))
            for chevron in Self.crown {
                for side: CGFloat in [-1, 1] {
                    strokes.move(to: CGPoint(x: 50, y: chevron.y))
                    strokes.addLine(to: CGPoint(x: 50 + side * chevron.reach, y: chevron.y - chevron.reach))
                }
            }
            context.stroke(strokes.applying(fit), with: .color(stem.color),
                           style: StrokeStyle(lineWidth: 4.4 * unit, lineCap: .round))
            var foot = Path()
            let cell: CGFloat = 2.6
            for y in 0..<5 {
                for x in 0..<5 where abs(x - 2) + abs(y - 2) <= 2 && (x + y).isMultiple(of: 2) {
                    foot.addRect(CGRect(x: 50 - cell * 2.5 + CGFloat(x) * cell, y: 151 + CGFloat(y) * cell, width: cell, height: cell))
                }
            }
            context.fill(foot.applying(fit), with: .color(stem.color))
        }
        .frame(width: height * Self.space.width / Self.space.height, height: height)
        .accessibilityHidden(true)
    }
}
