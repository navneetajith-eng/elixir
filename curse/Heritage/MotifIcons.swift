import SwiftUI

/// The app's own pictograms, drawn in the same vocabulary as its borders: pointed arches, lozenges and the
/// eight-point star. Each is named for what it shows, not where it is used.
enum Motif: CaseIterable {
    /// A flat-roofed house under a pointed dome with a finial, and an arched doorway.
    case domedHouse
    /// A kettlebell stamped with the eight-point star.
    case kettlebell
    /// A stem with a bud and three pairs of leaves, after the logo's branch.
    case branch
    /// Three ledger lines, each led by a lozenge.
    case ledger
    /// The border's four-petal rosette around a small eye.
    case rosette
    /// Three weights stacked, widest at the bottom.
    case weightStack
    /// A crescent moon.
    case crescent
    /// A dallah, the Arab coffee pot: a stepped finial on a domed lid, a waisted body on a flared foot, a beak
    /// spout rising to the lid and a looped handle.
    case dallah
}

/// A motif as a solid glyph. It takes the foreground style, like an SF Symbol, and is hidden from VoiceOver:
/// the control it sits in carries the label.
struct MotifIcon: View {
    let motif: Motif
    var size: CGFloat = 24

    var body: some View {
        MotifShape(motif: motif)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The outline of a motif, designed on a 24-point grid and scaled to fit the rect.
struct MotifShape: Shape {
    let motif: Motif

    /// Side of the design grid, in design points.
    nonisolated static let grid: CGFloat = 24

    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / Self.grid
        let fit = CGAffineTransform(translationX: rect.midX - Self.grid / 2 * unit, y: rect.midY - Self.grid / 2 * unit)
            .scaledBy(x: unit, y: unit)
        return Self.design(motif).applying(fit)
    }

    /// The motif on the design grid.
    nonisolated static func design(_ motif: Motif) -> Path {
        switch motif {
        case .domedHouse:
            var dome = Path()
            dome.move(to: CGPoint(x: 5.5, y: 12.6))
            dome.addQuadCurve(to: CGPoint(x: 12, y: 3.6), control: CGPoint(x: 5.5, y: 5.5))
            dome.addQuadCurve(to: CGPoint(x: 18.5, y: 12.6), control: CGPoint(x: 18.5, y: 5.5))
            dome.closeSubpath()
            return Path(CGRect(x: 4, y: 12.5, width: 16, height: 9))
                .union(dome)
                .union(Path(roundedRect: CGRect(x: 11.5, y: 1.2, width: 1, height: 3), cornerRadius: 0.5))
                .subtracting(arch(left: 9.8, right: 14.2, base: 21.5, apex: 14.4, rise: 3))
        case .kettlebell:
            var handle = Path()
            handle.move(to: CGPoint(x: 7.2, y: 10.5))
            handle.addLine(to: CGPoint(x: 7.2, y: 7.4))
            handle.addQuadCurve(to: CGPoint(x: 12, y: 2.9), control: CGPoint(x: 7.2, y: 2.9))
            handle.addQuadCurve(to: CGPoint(x: 16.8, y: 7.4), control: CGPoint(x: 16.8, y: 2.9))
            handle.addLine(to: CGPoint(x: 16.8, y: 10.5))
            let bell = CGPoint(x: 12, y: 14.2), radius: CGFloat = 7.8
            return handle.strokedPath(StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .union(Path(ellipseIn: CGRect(x: bell.x - radius, y: bell.y - radius, width: radius * 2,
                                              height: radius * 2)))
                .subtracting(star(centre: bell, size: 8.4))
        case .branch:
            var branch = Path(roundedRect: CGRect(x: 11.3, y: 6, width: 1.4, height: 15.5), cornerRadius: 0.7)
                .union(lozenge(centre: CGPoint(x: 12, y: 4.4), halfWidth: 1.9, halfHeight: 2.8))
            for base: CGFloat in [19, 14.2, 9.4] {
                for side: CGFloat in [-1, 1] {
                    var leaf = Path()
                    leaf.move(to: CGPoint(x: 12 + side * 0.4, y: base))
                    leaf.addQuadCurve(to: CGPoint(x: 12 + side * 8, y: base - 6),
                                      control: CGPoint(x: 12 + side * 5.5, y: base - 0.5))
                    leaf.addQuadCurve(to: CGPoint(x: 12 + side * 0.4, y: base),
                                      control: CGPoint(x: 12 + side * 1.8, y: base - 5))
                    leaf.closeSubpath()
                    branch = branch.union(leaf)
                }
            }
            return branch
        case .ledger:
            var rows = Path()
            for line: CGFloat in [6, 12, 18] {
                rows.addPath(lozenge(centre: CGPoint(x: 4.6, y: line), halfWidth: 2.4, halfHeight: 2.4))
                rows.addRoundedRect(in: CGRect(x: 9, y: line - 1.1, width: 12.5, height: 2.2),
                                    cornerSize: CGSize(width: 1.1, height: 1.1))
            }
            return rows
        case .rosette:
            var petals = lozenge(centre: CGPoint(x: 12, y: 12), halfWidth: 2, halfHeight: 2)
            petals.addPath(lozenge(centre: CGPoint(x: 12, y: 5.6), halfWidth: 3.7, halfHeight: 4.6))
            petals.addPath(lozenge(centre: CGPoint(x: 12, y: 18.4), halfWidth: 3.7, halfHeight: 4.6))
            petals.addPath(lozenge(centre: CGPoint(x: 5.6, y: 12), halfWidth: 4.6, halfHeight: 3.7))
            petals.addPath(lozenge(centre: CGPoint(x: 18.4, y: 12), halfWidth: 4.6, halfHeight: 3.7))
            return petals
        case .weightStack:
            var stack = Path()
            let corner = CGSize(width: 1.2, height: 1.2)
            stack.addRoundedRect(in: CGRect(x: 3.5, y: 16.6, width: 17, height: 4.6), cornerSize: corner)
            stack.addRoundedRect(in: CGRect(x: 6, y: 10.7, width: 12, height: 4.6), cornerSize: corner)
            stack.addRoundedRect(in: CGRect(x: 8.5, y: 4.8, width: 7, height: 4.6), cornerSize: corner)
            return stack
        case .crescent:
            return Path(ellipseIn: CGRect(x: 1.9, y: 2.4, width: 19.2, height: 19.2))
                .subtracting(Path(ellipseIn: CGRect(x: 7.4, y: 1.8, width: 16, height: 16)))
        case .dallah:
            var lid = Path()
            lid.move(to: CGPoint(x: 9, y: 6.4))
            lid.addQuadCurve(to: CGPoint(x: 12, y: 3.5), control: CGPoint(x: 9, y: 3.5))
            lid.addQuadCurve(to: CGPoint(x: 15, y: 6.4), control: CGPoint(x: 15, y: 3.5))
            lid.closeSubpath()
            var body = Path()
            body.move(to: CGPoint(x: 9, y: 6.4))
            body.addLine(to: CGPoint(x: 15, y: 6.4))
            body.addLine(to: CGPoint(x: 14, y: 9.6))
            body.addQuadCurve(to: CGPoint(x: 17.6, y: 20), control: CGPoint(x: 18, y: 12.6))
            body.addLine(to: CGPoint(x: 18.2, y: 21.4))
            body.addLine(to: CGPoint(x: 5.8, y: 21.4))
            body.addLine(to: CGPoint(x: 6.4, y: 20))
            body.addQuadCurve(to: CGPoint(x: 10, y: 9.6), control: CGPoint(x: 6, y: 12.6))
            body.closeSubpath()
            var spout = Path()
            spout.move(to: CGPoint(x: 7, y: 13.6))
            spout.addQuadCurve(to: CGPoint(x: 2.2, y: 3.8), control: CGPoint(x: 4.4, y: 11))
            spout.addLine(to: CGPoint(x: 3.6, y: 3.6))
            spout.addQuadCurve(to: CGPoint(x: 8.4, y: 11.4), control: CGPoint(x: 5.8, y: 9.2))
            spout.closeSubpath()
            var handle = Path()
            handle.move(to: CGPoint(x: 15.6, y: 8.4))
            handle.addQuadCurve(to: CGPoint(x: 20.4, y: 13), control: CGPoint(x: 20.6, y: 8.4))
            handle.addQuadCurve(to: CGPoint(x: 17.8, y: 17.2), control: CGPoint(x: 20.2, y: 16))
            return body.union(lid).union(spout)
                .union(handle.strokedPath(StrokeStyle(lineWidth: 1.6, lineCap: .round)))
                .union(Path(CGRect(x: 11.3, y: 1, width: 1.4, height: 1.3)))
                .union(Path(CGRect(x: 10.5, y: 2.2, width: 3, height: 1.3)))
        }
    }

    /// A doorway with a pointed head: straight sides from `base`, curving in over `rise` to meet at `apex`.
    private nonisolated static func arch(left: CGFloat, right: CGFloat, base: CGFloat, apex: CGFloat,
                                         rise: CGFloat) -> Path {
        let mid = (left + right) / 2, shoulder = apex + rise, pull = apex + rise * 0.3
        var path = Path()
        path.move(to: CGPoint(x: left, y: base))
        path.addLine(to: CGPoint(x: left, y: shoulder))
        path.addQuadCurve(to: CGPoint(x: mid, y: apex), control: CGPoint(x: left, y: pull))
        path.addQuadCurve(to: CGPoint(x: right, y: shoulder), control: CGPoint(x: right, y: pull))
        path.addLine(to: CGPoint(x: right, y: base))
        path.closeSubpath()
        return path
    }

    private nonisolated static func lozenge(centre: CGPoint, halfWidth: CGFloat, halfHeight: CGFloat) -> Path {
        var path = Path()
        path.addLines([CGPoint(x: centre.x, y: centre.y - halfHeight), CGPoint(x: centre.x + halfWidth, y: centre.y),
                       CGPoint(x: centre.x, y: centre.y + halfHeight), CGPoint(x: centre.x - halfWidth, y: centre.y)])
        path.closeSubpath()
        return path
    }

    /// The khatam: a square and the same square turned an eighth of a turn, `size` across its points.
    private nonisolated static func star(centre: CGPoint, size: CGFloat) -> Path {
        let side = size / 2.0.squareRoot()
        let square = Path(CGRect(x: centre.x - side / 2, y: centre.y - side / 2, width: side, height: side))
        let turn = CGAffineTransform(translationX: centre.x, y: centre.y).rotated(by: .pi / 4)
            .translatedBy(x: -centre.x, y: -centre.y)
        return square.union(square.applying(turn))
    }
}
