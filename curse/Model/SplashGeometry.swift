import CoreGraphics
import Foundation

// Pure timing and geometry for the opening splash (direction A, "Loom"): the logo's border woven row by row down both
// sides, the branch stitched in the middle, the wordmark rising out of a gold thread, then a hand-off into Home.
// Build shares (`f`) run 0...1 over the plan's build time; exit shares run 0...1 over its exit time. The view in
// `SplashScreen.swift` only draws what these return.

/// How long the splash runs on this launch.
struct SplashPlan: Equatable, Sendable {
    /// Seconds the threads take to finish the wallpaper.
    let build: Double
    /// Seconds the finished wallpaper holds still before the hand-off.
    let hold: Double
    /// Seconds of the hand-off into the app.
    let exit: Double
    /// A tap moves straight on to the hand-off.
    let skippable: Bool
    /// Drawn finished from the first frame, then faded (Reduce Motion).
    let still: Bool

    /// When the hand-off starts.
    var settled: Double { build + hold }
    /// When the splash is gone.
    var total: Double { settled + exit }

    /// The first open ever: played in full, no skipping.
    static let firstOpen = SplashPlan(build: 4.0, hold: 0.5, exit: 0.9, skippable: false, still: false)
    /// Every later cold launch: the same weave, quicker, and a tap skips it.
    static let coldLaunch = SplashPlan(build: 2.4, hold: 0.5, exit: 0.8, skippable: true, still: false)
    /// Reduce Motion: the finished wallpaper, still, then a fade.
    static let restful = SplashPlan(build: 0, hold: 1.2, exit: 0.4, skippable: true, still: true)

    /// Set once the splash has been shown, so later launches get the quicker plan.
    static let seenKey = "splashSeen"
    /// Leaves the splash out (UI tests, screenshots).
    static let skipArgument = "-noSplash"

    /// The plan for this launch. Only cold launches call this: coming back from the background keeps the app's
    /// state, so no splash plays.
    static func forLaunch(seen: Bool, reduceMotion: Bool, arguments: [String]) -> SplashPlan? {
        if arguments.contains(skipArgument) { return nil }
        if reduceMotion { return .restful }
        return seen ? .coldLaunch : .firstOpen
    }
}

/// Shares and easing.
enum SplashEase {
    /// How far `t` is from `start` to `end`, clamped to 0...1.
    static func share(_ t: Double, _ start: Double, _ end: Double) -> Double {
        guard end > start else { return t >= end ? 1 : 0 }
        return min(1, max(0, (t - start) / (end - start)))
    }

    static func inOut(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }

    static func out(_ x: Double) -> Double { 1 - pow(1 - x, 3) }

    static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * CGFloat(t) }
}

/// The logo border woven down each side: a column of rosettes on a 6 pt grid, then ruled stripes.
struct SplashLoom: Equatable, Sendable {
    static let cell: CGFloat = 6
    /// Gap between the screen edge and the woven column.
    static let inset: CGFloat = 8
    static let across = 9
    static let repeatLength = 16
    /// Where the border ends, measured in from the screen edge.
    static let width: CGFloat = 96

    /// One repeat as the icon draws it, read down the column (rows across, characters along): a rosette whose four
    /// petals sit on the axes, split by pale diagonals with an open centre, then a small solid diamond between
    /// stepped triangles at the edges.
    static let motif: [[Bool]] = [
        "....#.....###...",
        "...###.....#....",
        "...###..........",
        ".##.#.##....#...",
        "####.####..###..",
        ".##.#.##....#...",
        "...###..........",
        "...###.....#....",
        "....#.....###...",
    ].map { line in line.map { $0 == "#" } }

    enum StripeKind: Sendable { case dots, line, hairline, crenel }

    /// The stripes inside the column, from the outside in: x measured from the screen edge.
    static let stripes: [(x: CGFloat, width: CGFloat, kind: StripeKind)] = [
        (67, 3, .dots), (75, 5, .line), (84, 2, .hairline), (90, 3, .crenel),
    ]

    let height: CGFloat
    /// The top of row 0, above the screen so the rosettes sit centred on the screen's middle.
    let firstRowY: CGFloat
    let rows: Int

    init(height: CGFloat) {
        self.height = height
        let cell = Self.cell, span = cell * CGFloat(Self.repeatLength)
        let offset = (height / 2 - 4.5 * cell).truncatingRemainder(dividingBy: span)
        firstRowY = (offset + span).truncatingRemainder(dividingBy: span) - span
        rows = Int(((height - firstRowY) / cell).rounded(.up)) + 1
    }

    func rowY(_ row: Int) -> CGFloat { firstRowY + CGFloat(row) * Self.cell }

    /// Whether the coloured weft floats over cell `across` of `row`.
    static func isMark(across: Int, row: Int) -> Bool {
        motif[across][((row % repeatLength) + repeatLength) % repeatLength]
    }

    /// The x of cell `across` (0 at the screen edge), for the left column or the mirrored right one.
    static func cellX(_ across: Int, right: Bool, screenWidth: CGFloat) -> CGFloat {
        right ? screenWidth - inset - CGFloat(across + 1) * cell : inset + CGFloat(across) * cell
    }

    /// How far the warp thread `across` has dropped, as a share of the screen height.
    static func warp(_ across: Int, at f: Double) -> Double {
        let start = Double(across) * 0.012
        return SplashEase.out(SplashEase.share(f, start, start + 0.2))
    }

    /// How far the weft has crossed `row`: 0 untouched, 1 woven. Rows are woven top to bottom, a few in flight.
    func weft(row: Int, at f: Double) -> Double {
        let start = 0.06 + 0.52 * Double(row) / Double(max(1, rows))
        return SplashEase.share(f, start, start + 0.025)
    }

    /// The lowest row still being woven, the one whose weft is drawn across: nil when none is under way.
    func leadingRow(at f: Double) -> Int? {
        (0..<rows).last { row in
            let woven = weft(row: row, at: f)
            return woven > 0 && woven < 1
        }
    }

    /// How far stripe `index` has run down, as a share of the screen height.
    static func stripe(_ index: Int, at f: Double) -> Double {
        let start = 0.03 + 0.04 * Double(index)
        return SplashEase.inOut(SplashEase.share(f, start, start + 0.45))
    }
}

/// How far each part of the branch emblem is stitched at build share `f`: the foot, the stem up from it, the crown's
/// chevrons from the lowest up, then the leaves in satin stitch from the bottom pair up.
struct EmblemStitching: Equatable, Sendable {
    let foot: Double
    let stem: Double
    /// Index 0 is the top chevron, as `BranchEmblem.crown` lists them.
    let crown: [Double]
    /// Index 0 is the top leaf, as `BranchEmblem.leaves` lists them.
    let leaves: [Double]

    static let finished = EmblemStitching(foot: 1, stem: 1, crown: [1, 1, 1, 1], leaves: Array(repeating: 1, count: 7))

    init(foot: Double, stem: Double, crown: [Double], leaves: [Double]) {
        self.foot = foot
        self.stem = stem
        self.crown = crown
        self.leaves = leaves
    }

    init(at f: Double) {
        foot = SplashEase.share(f, 0.30, 0.36)
        stem = SplashEase.inOut(SplashEase.share(f, 0.33, 0.50))
        crown = (0..<4).map { index in
            let start = 0.47 + Double(3 - index) * 0.025
            return SplashEase.out(SplashEase.share(f, start, start + 0.07))
        }
        leaves = (0..<7).map { index in
            let start = 0.40 + Double(6 - index) * 0.045
            return SplashEase.inOut(SplashEase.share(f, start, start + 0.13))
        }
    }
}

/// The small marks, the wordmark and the Arabic at build share `f`.
struct SplashReveal: Equatable, Sendable {
    /// Checker diamonds, stitched cell by cell.
    let diamonds: Double
    /// Small crosses.
    let crosses: Double
    /// The gold thread the wordmark rises from, run out from the middle.
    let thread: Double
    /// Each letter of ELIXIR rising, left to right.
    let letters: [Double]
    let arabic: Double

    init(at f: Double) {
        diamonds = SplashEase.share(f, 0.58, 0.72)
        crosses = SplashEase.share(f, 0.62, 0.74)
        thread = SplashEase.share(f, 0.68, 0.80)
        letters = (0..<6).map { index in
            let start = 0.70 + Double(index) * 0.025
            return SplashEase.share(f, start, start + 0.12)
        }
        arabic = SplashEase.share(f, 0.84, 0.98)
    }
}

/// The exit at share `x`. In the hand-off the small marks go first, the borders part off screen like curtains, the
/// branch and wordmark fly into the Home header, and only once they have landed does the splash's ground clear to show
/// Home. With nowhere to land (the first-open plan screen, Reduce Motion) everything fades to the plain ground first,
/// and only then does the ground clear, so the splash and the screen beneath never show through each other.
struct SplashHandoffMotion: Equatable, Sendable {
    /// Opacity of the small marks, the gold thread and the Arabic.
    let marks: Double
    /// Opacity of the branch and the wordmark.
    let centre: Double
    /// How far each border has moved out, as a share of `borderTravel`.
    let borderShift: Double
    let borderOpacity: Double
    /// The branch: 0 at the splash's place, 1 in the header.
    let flight: Double
    /// The wordmark, trailing the branch a little so it never passes over it on the way up.
    let wordmarkFlight: Double
    /// Opacity of the splash's ground over the app.
    let ground: Double

    static let borderTravel: CGFloat = 215

    init(at x: Double) {
        marks = 1 - SplashEase.share(x, 0, 0.2)
        centre = 1
        borderShift = SplashEase.inOut(SplashEase.share(x, 0, 0.6))
        borderOpacity = 1 - SplashEase.share(x, 0.25, 0.6)
        flight = SplashEase.inOut(SplashEase.share(x, 0.1, 0.62))
        wordmarkFlight = SplashEase.inOut(SplashEase.share(x, 0.18, 0.7))
        // Starts only after the flight has ended, so Home's header never shows beside a wordmark still moving.
        ground = 1 - SplashEase.share(x, 0.74, 1)
    }

    init(fadingAt x: Double) {
        let artwork = 1 - SplashEase.inOut(SplashEase.share(x, 0, 0.5))
        marks = artwork
        centre = artwork
        borderShift = 0
        borderOpacity = artwork
        flight = 0
        wordmarkFlight = 0
        ground = 1 - SplashEase.inOut(SplashEase.share(x, 0.55, 1))
    }
}

/// Where the centre pieces sit on a screen of `size`. Positions are drawn for a 390 × 844 pt screen and scaled about
/// its middle; the woven borders keep their size and simply run the full height.
struct SplashLayout: Equatable, Sendable {
    static let design = CGSize(width: 390, height: 844)

    let size: CGSize
    let scale: CGFloat

    init(size: CGSize) {
        self.size = size
        let field = size.width - 2 * (SplashLoom.width + 1.5)
        let designField = Self.design.width - 2 * (SplashLoom.width + 1.5)
        scale = min(1.15, max(0.75, min(size.height / Self.design.height, field / designField)))
    }

    /// A point given in design coordinates, moved about the screen's middle.
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: size.width / 2 + (x - Self.design.width / 2) * scale,
                y: size.height / 2 + (y - Self.design.height / 2) * scale)
    }

    var emblemTop: CGFloat { point(195, 215).y }
    var emblemHeight: CGFloat { 270 * scale }
    var wordmarkCentre: CGPoint { point(195, 563) }
    var wordmarkSize: CGFloat { 34 * scale }
    var arabicCentre: CGPoint { point(195, 617) }
    var arabicSize: CGFloat { 23 * scale }
    /// Widest the wordmark may run, inside the borders.
    var wordmarkRoom: CGFloat { size.width - 2 * (SplashLoom.width + 12) }

    /// Checker diamonds beside the branch (design 21 pt across) and on the centre axis (24 pt).
    var diamonds: [(centre: CGPoint, side: CGFloat)] {
        [(point(115, 336), 21 * scale), (point(275, 336), 21 * scale),
         (point(195, 110), 24 * scale), (point(195, 734), 24 * scale)]
    }

    /// Small crosses beside the branch and on the centre axis (12 pt).
    var crosses: [CGPoint] {
        [point(117, 404), point(273, 404), point(195, 152), point(195, 692)]
    }
}

/// The small stitched marks, as cells on their own grid, centre first so they are stitched outward.
enum SplashMarks {
    /// The ring diamond beside the branch: 7 × 7, every other cell of the outline and the inner ring.
    static let ring: [(x: Int, y: Int)] = cells(span: 7) { x, y in
        abs(x - 3) + abs(y - 3) <= 3 && (x + y) % 2 == 1
    }
    /// The icon's checker diamond: 5 × 5, the same as the branch's foot.
    static let checker: [(x: Int, y: Int)] = cells(span: 5) { x, y in
        abs(x - 2) + abs(y - 2) <= 2 && (x + y) % 2 == 0
    }
    /// A small cross of four cells round an open middle, on a 3 × 3 grid.
    static let cross: [(x: Int, y: Int)] = [(1, 0), (0, 1), (2, 1), (1, 2)]

    private static func cells(span: Int, _ keep: (Int, Int) -> Bool) -> [(x: Int, y: Int)] {
        let middle = (span - 1) / 2
        var found: [(x: Int, y: Int)] = []
        for y in 0..<span { for x in 0..<span where keep(x, y) { found.append((x, y)) } }
        return found.sorted { abs($0.x - middle) + abs($0.y - middle) < abs($1.x - middle) + abs($1.y - middle) }
    }
}
