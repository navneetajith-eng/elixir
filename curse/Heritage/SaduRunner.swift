import SwiftUI

/// Sizes of the sadu runner on screen. A thread is a whole number of pixels wide, so the weave stays crisp.
enum SaduMetrics {
    nonisolated static func thread(displayScale: CGFloat) -> CGFloat {
        (3 * displayScale).rounded() / displayScale
    }

    /// The runner's width across all its ends: the height of the band it lies along on screen.
    nonisolated static func band(displayScale: CGFloat) -> CGFloat {
        CGFloat(SaduWeave.columns) * thread(displayScale: displayScale)
    }

    /// Length of `picks` picks of cloth.
    nonisolated static func length(picks: Int, displayScale: CGFloat) -> CGFloat {
        CGFloat(picks) * thread(displayScale: displayScale)
    }
}

extension Palette {
    /// The colour a sadu yarn is dyed in this mode.
    func yarn(_ thread: SaduThread) -> RGBA {
        switch thread {
        case .dark: deepFill
        case .red: ctaFill
        case .pale: weavePale
        case .gold: hardware
        }
    }

    /// The tone a bare warp end of `thread` is drawn in: on the canvas, or `onDark`, on a navy ground. On a dark ground
    /// maroon all but vanishes, so there it is taken part of the way to the pale thread, keeping its hue.
    func warpTone(_ thread: SaduThread, onDark: Bool) -> RGBA {
        let darkGround = onDark || logoNeedsEdge
        return switch thread {
        case .pale: onDark ? weavePale.alpha(0.6) : inkMuted.alpha(0.75)
        case .dark where darkGround: (onDark ? weavePale : inkMuted).alpha(0.35)
        case .red where darkGround: yarn(.red).mixed(with: weavePale, 0.4).alpha(0.85)
        case .dark, .red, .gold: yarn(thread).alpha(0.85)
        }
    }
}

/// A piece of the sadu runner lying along the screen, drawn thread by thread: picks run from left to right and the
/// runner's ends from top to bottom. It is as tall as the runner is wide and fills the length it is given.
struct SaduCloth: View {
    enum Piece: Hashable, Sendable {
        /// A session's length of cloth: a gold bar, then its motif in the centre panel.
        case session(SaduMotif)
        /// A day with no session: the borders run on and the panel is left plain but for one bead.
        case rest
        /// Weeks with no session: bare warp left unwoven between the seams. It lies mid-cloth, so it has no beam.
        case gap
        /// The twill band that opens a week.
        case finish
        /// Bare warp ends: cloth that is not woven yet, up to the gold beam they are tied to.
        case warp
        /// Bare warp leading from its beam into the start of the cloth.
        case lead
    }

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale
    let piece: Piece

    var body: some View {
        let thread = SaduMetrics.thread(displayScale: displayScale)
        Canvas { context, size in
            let picks = Int((size.width / thread).rounded(.up))
            Self.draw(piece, picks: picks, at: .zero, thread: thread, in: &context, palette: palette)
        }
        .frame(height: SaduMetrics.band(displayScale: displayScale))
        .accessibilityHidden(true)
    }

    /// Draws the first `woven` of the `picks` picks of `piece` (all of them by default), its first pick's top left
    /// corner at `origin`. Bare warp is drawn the length of `picks`, with its beam at the far end, at the near end
    /// for the lead, and none for a gap. `onDark` lightens the warp
    /// for a navy ground; `antialiased` false keeps edges hard where `thread` is not a whole number of pixels, so
    /// neighbouring threads leave no seam between them.
    nonisolated static func draw(_ piece: Piece, picks: Int, woven: Int? = nil, at origin: CGPoint, thread: CGFloat,
                                 in context: inout GraphicsContext, palette: Palette, onDark: Bool = false,
                                 antialiased: Bool = true) {
        let columns = SaduWeave.columns
        let style = FillStyle(antialiased: antialiased)
        if piece == .warp || piece == .lead || piece == .gap {
            // Each end a single fine yarn with air either side, so the warp reads as unwoven.
            let length = CGFloat(picks) * thread
            var ends: [SaduThread: Path] = [:]
            for (yarn, centre) in SaduWeave.bareWarp {
                let y = origin.y + CGFloat(centre) * thread
                ends[yarn, default: Path()].addRect(CGRect(x: origin.x, y: y - 0.5, width: length, height: 1))
            }
            for (yarn, path) in ends {
                context.fill(path, with: .color(palette.warpTone(yarn, onDark: onDark).color))
            }
            guard piece != .gap else { return }
            let beam = CGRect(x: piece == .lead ? origin.x : origin.x + length - 3, y: origin.y, width: 3,
                              height: CGFloat(columns) * thread)
            context.fill(Path(beam), with: .color(palette.hardware.color))
            return
        }
        let woven = min(woven ?? picks, picks)
        guard woven > 0 else { return }
        // Picks are laid left to right; a session's closing bar, its last rows, comes first.
        func yarn(_ column: Int, _ pick: Int) -> SaduThread {
            let row = picks - 1 - pick
            return switch piece {
            case .session(let motif): SaduWeave.thread(column: column, row: row, of: picks, motif: motif)
            case .rest: SaduWeave.rest(column: column, row: row)
            case .finish, .warp, .lead, .gap: SaduWeave.finish(column: column, row: pick)
            }
        }
        // One path per yarn, with neighbouring ends of the same yarn in a pick merged into one run.
        var cloth: [SaduThread: Path] = [:]
        for pick in 0..<woven {
            let x = origin.x + CGFloat(pick) * thread
            var start = 0, current = yarn(0, pick)
            for column in 1...columns {
                let next = column < columns ? yarn(column, pick) : nil
                guard next != current else { continue }
                cloth[current, default: Path()].addRect(CGRect(x: x, y: origin.y + CGFloat(start) * thread,
                                                              width: thread, height: CGFloat(column - start) * thread))
                start = column
                if let next { current = next }
            }
        }
        for (yarn, path) in cloth {
            context.fill(path, with: .color(palette.yarn(yarn).color), style: style)
        }
        // The warp shows through as fine ribs running the length of the cloth.
        var ribs = Path()
        for column in 0...columns {
            ribs.addRect(CGRect(x: origin.x, y: origin.y + CGFloat(column) * thread,
                                width: CGFloat(woven) * thread, height: thread * 0.12))
        }
        context.fill(ribs, with: .color(palette.yarn(.dark).alpha(0.14).color))
    }
}
