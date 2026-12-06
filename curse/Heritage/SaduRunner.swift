import SwiftUI

/// Sizes of the sadu runner on screen. A thread is a whole number of pixels wide, so the weave stays crisp.
enum SaduMetrics {
    nonisolated static func thread(displayScale: CGFloat) -> CGFloat {
        (2.6 * displayScale).rounded() / displayScale
    }

    nonisolated static func width(displayScale: CGFloat) -> CGFloat {
        CGFloat(SaduWeave.columns) * thread(displayScale: displayScale)
    }

    /// Height of `rows` picks of cloth.
    nonisolated static func height(rows: Int, displayScale: CGFloat) -> CGFloat {
        CGFloat(rows) * thread(displayScale: displayScale)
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
}

/// A piece of the sadu runner, drawn thread by thread. It is as wide as the runner and fills the height it is given;
/// cloth is woven up from the bottom edge, so a session's closing bar always sits on it.
struct SaduCloth: View {
    enum Piece: Equatable {
        /// A session's length of cloth: its motif in the centre panel and a gold bar closing it.
        case session(SaduMotif)
        /// Bare warp ends: cloth that is not woven yet.
        case warp
        /// The twill band that finishes a week.
        case finish
    }

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale
    let piece: Piece

    var body: some View {
        let thread = SaduMetrics.thread(displayScale: displayScale)
        Canvas { context, size in
            Self.draw(piece, in: &context, size: size, thread: thread, palette: palette)
        }
        .frame(width: SaduMetrics.width(displayScale: displayScale))
        .accessibilityHidden(true)
    }

    private nonisolated static func draw(_ piece: Piece, in context: inout GraphicsContext, size: CGSize,
                                         thread: CGFloat, palette: Palette) {
        let columns = SaduWeave.columns
        if piece == .warp {
            // Each end is a single yarn with air either side. Pale ends take the muted ink so they show on the ground;
            // navy ends would sink into charcoal, so there they are the same ink at half strength.
            var ends: [SaduThread: Path] = [:]
            for column in 0..<columns {
                let end = CGRect(x: (CGFloat(column) + 0.33) * thread, y: 0, width: thread * 0.34, height: size.height)
                ends[SaduWeave.warp(column: column), default: Path()].addRect(end)
            }
            for (yarn, path) in ends {
                let tone: RGBA = switch yarn {
                case .pale: palette.inkMuted.alpha(0.8)
                case .dark where palette.logoNeedsEdge: palette.inkMuted.alpha(0.4)
                case .dark, .red, .gold: palette.yarn(yarn).alpha(0.8)
                }
                context.fill(path, with: .color(tone.color))
            }
            return
        }
        let rows = Int((size.height / thread).rounded(.up))
        let top = size.height - CGFloat(rows) * thread
        func yarn(_ column: Int, _ row: Int) -> SaduThread {
            switch piece {
            case .session(let motif): SaduWeave.thread(column: column, row: row, of: rows, motif: motif)
            case .warp, .finish: SaduWeave.finish(column: column, row: row)
            }
        }
        // One path per yarn, with neighbouring ends of the same yarn merged into a single run.
        var cloth: [SaduThread: Path] = [:]
        for row in 0..<rows {
            var start = 0, current = yarn(0, row)
            for column in 1...columns {
                let next = column < columns ? yarn(column, row) : nil
                guard next != current else { continue }
                cloth[current, default: Path()].addRect(CGRect(x: CGFloat(start) * thread, y: top + CGFloat(row) * thread,
                                                              width: CGFloat(column - start) * thread, height: thread))
                start = column
                if let next { current = next }
            }
        }
        for (yarn, path) in cloth {
            context.fill(path, with: .color(palette.yarn(yarn).color))
        }
        // The warp shows as fine ribs running the length of the cloth.
        var ribs = Path()
        for column in 0...columns {
            ribs.addRect(CGRect(x: CGFloat(column) * thread, y: 0, width: thread * 0.12, height: size.height))
        }
        context.fill(ribs, with: .color(palette.yarn(.dark).alpha(0.14).color))
    }
}
