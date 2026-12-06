import Foundation

/// The narrow sadu band that weaves itself along the Food screen as the day's eating adds up. It is set up like a
/// strap off a sadu loom: the warp runs the length of the band, so stripes run along it, a horse-teeth border sits
/// inside each selvedge, and a centre panel carries a chain of diamonds, each around a gold eye. Ends are warp
/// threads counted across the band from its top edge; picks are counted along it from the start. Pure geometry:
/// which yarn shows where.
enum SaduBand {
    private enum Lane: Sendable {
        case plain(SaduThread)
        /// A horse-teeth end, counted from the selvedge side.
        case teeth(Int)
        /// A centre-panel end, counted from the panel's top.
        case panel(Int)
    }

    /// Ends in the horse-teeth border; its teeth stand this many ends tall.
    static let teethEnds = 3
    /// Picks in one tooth.
    static let toothPicks = 6
    /// Ends in the centre panel.
    static let panelEnds = 6
    /// Picks in one diamond of the panel.
    static let diamondPicks = 12
    /// The pick a band starts on, so it opens on a whole tooth and a whole diamond rather than half of each.
    static let firstPick = 2

    /// The border from the top selvedge inward. The bottom border is the same, mirrored.
    private static let border: [Lane] = [.plain(.dark), .plain(.gold), .plain(.dark)]
        + (0..<teethEnds).map { Lane.teeth($0) } + [.plain(.red), .plain(.pale)]

    private static let lanes: [Lane] = border + (0..<panelEnds).map { Lane.panel($0) } + border.reversed()

    /// Warp ends across the band.
    static var ends: Int { lanes.count }

    /// The yarn on the face at `end` (0..<ends) and `pick` (0 or more).
    static func thread(end: Int, pick: Int) -> SaduThread {
        switch lanes[end] {
        case .plain(let thread):
            return thread
        case .teeth(let index):
            // Teeth stand on the selvedge side and point into the band: 1, 2, 3, 3, 2, 1 ends tall.
            let step = pick % toothPicks, reach = step < toothPicks / 2 ? step : toothPicks - 1 - step
            return index <= reach ? .dark : .pale
        case .panel(let index):
            return panel(index: index, pick: pick)
        }
    }

    /// The colour of the bare warp end at `end`, before the band is woven over it.
    static func warp(end: Int) -> SaduThread {
        switch lanes[end] {
        case .plain(let thread): thread
        case .teeth: .dark
        case .panel: .red
        }
    }

    /// The diamond chain: pale outlines on a red ground, each diamond around a two-by-two gold eye, the spaces
    /// between them dark. Drawn on the panel's top half and mirrored, so every diamond is the same from either edge
    /// and from either end.
    private static func panel(index: Int, pick: Int) -> SaduThread {
        let fromEdge = min(index, panelEnds - 1 - index)
        let down = Double(panelEnds / 2 - 1 - fromEdge)
        let along = abs(Double(pick % diamondPicks) - Double(diamondPicks - 1) / 2)
        let reach = along / 2 + down
        switch reach {
        case ..<0.5: return .gold
        case ..<2: return .red
        case ...2.75: return .pale
        default: return .dark
        }
    }
}
