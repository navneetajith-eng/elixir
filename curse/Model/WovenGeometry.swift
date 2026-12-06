import Foundation

/// Pure geometry for the woven and stitched patterns of the Script design language: where repeats fall and which
/// stitches are worked. The views in `WovenPatterns.swift` only turn these into paths.
enum WovenGeometry {
    /// A whole number of repeats that exactly fills `length`, each as close to `pitch` as that allows, so a band
    /// never ends on a cut motif.
    static func fitted(length: CGFloat, pitch: CGFloat) -> (count: Int, pitch: CGFloat) {
        guard length > 0, pitch > 0 else { return (0, 0) }
        let count = max(1, Int((length / pitch).rounded()))
        return (count, length / CGFloat(count))
    }

    /// As `fitted`, with an odd number of repeats, so a band whose repeats alternate starts and ends on the same one.
    static func fittedOdd(length: CGFloat, pitch: CGFloat) -> (count: Int, pitch: CGFloat) {
        let fit = fitted(length: length, pitch: pitch)
        guard fit.count > 0, fit.count.isMultiple(of: 2) else { return fit }
        return (fit.count + 1, length / CGFloat(fit.count + 1))
    }

    /// Centres of the rug lattice's diamonds across `size`: rows half a pitch apart, alternate rows shifted half a
    /// pitch, so diamonds one pitch wide and tall interlock. Each row is the same from either edge when `pitch`
    /// divides the width, as `fitted` makes it.
    static func latticeCentres(in size: CGSize, pitch: CGFloat) -> [CGPoint] {
        guard size.width > 0, size.height > 0, pitch > 0 else { return [] }
        let columns = Int((size.width / pitch).rounded(.up))
        let rows = Int((size.height / (pitch / 2)).rounded(.up))
        var centres: [CGPoint] = []
        for row in 0...rows {
            let y = CGFloat(row) * pitch / 2
            if row.isMultiple(of: 2) {
                for column in 0...columns { centres.append(CGPoint(x: CGFloat(column) * pitch, y: y)) }
            } else {
                for column in 0..<columns { centres.append(CGPoint(x: (CGFloat(column) + 0.5) * pitch, y: y)) }
            }
        }
        return centres
    }

    /// Knots of a keffiyeh net filling a band of `size`: the lattice with its rows respaced so the band's top and
    /// bottom edges both fall on a row of knots and no mesh is cut along its length. `across` is the width of one
    /// mesh, `down` its height.
    static func netKnots(in size: CGSize, mesh: CGFloat) -> (knots: [CGPoint], across: CGFloat, down: CGFloat) {
        let across = fitted(length: size.width, pitch: mesh).pitch
        let down = fitted(length: size.height, pitch: mesh / 2).pitch * 2
        guard across > 0, down > 0 else { return ([], 0, 0) }
        let rows = fitted(length: size.height, pitch: mesh / 2).count
        let square = CGSize(width: size.width, height: CGFloat(rows) * across / 2)
        let knots = latticeCentres(in: square, pitch: across).map { CGPoint(x: $0.x, y: $0.y * down / across) }
        return (knots, across, down)
    }

    /// Whether the strands of a plaited cell run across (true) or down (false). Neighbouring cells always differ:
    /// that is the over-under of palm-frond plaiting.
    static func plaitRunsAcross(column: Int, row: Int) -> Bool {
        !(column + row).isMultiple(of: 2)
    }

    /// How far below its apex a pointed arch's sides become upright.
    static func archRise(width: CGFloat, height: CGFloat) -> CGFloat {
        max(0, min(height * 0.42, width * 0.9))
    }
}

/// The tatreez eight-point star on a 13 × 13 stitch grid: a square and a diamond worked over each other, with the
/// stitch where their edges cross left out, so each of the eight points stands clear of its neighbours at marker
/// size. Offsets are counted in stitches from the centre stitch.
enum TatreezStar {
    /// Stitches from the centre to a point.
    static let radius = 6
    /// Stitches across the whole star.
    static let side = radius * 2 + 1
    /// Half the side of the square, in stitches from the centre.
    private static let square = 4

    static func isStitched(dx: Int, dy: Int) -> Bool {
        isWorked(dx: dx, dy: dy, radius: radius, square: square)
    }

    /// Stitches from the centre to a point of the ribbon star: the same star on a 9 × 9 grid, for bands too
    /// short for the marker.
    static let ribbonRadius = 4
    /// Stitches across the ribbon star.
    static let ribbonSide = ribbonRadius * 2 + 1

    static func isRibbonStitch(dx: Int, dy: Int) -> Bool {
        isWorked(dx: dx, dy: dy, radius: ribbonRadius, square: 3)
    }

    private static func isWorked(dx: Int, dy: Int, radius: Int, square: Int) -> Bool {
        let across = abs(dx), down = abs(dy)
        let isNotch = max(across, down) == square && across + down == radius
        return max(across, down) <= radius && (across + down <= radius || max(across, down) <= square) && !isNotch
    }

    /// A stitch on the star's rim: worked, with an unworked stitch beside it. The rim alone draws an open star.
    static func isRim(dx: Int, dy: Int) -> Bool {
        isStitched(dx: dx, dy: dy)
            && !(isStitched(dx: dx + 1, dy: dy) && isStitched(dx: dx - 1, dy: dy)
                && isStitched(dx: dx, dy: dy + 1) && isStitched(dx: dx, dy: dy - 1))
    }
}
