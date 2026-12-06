import SwiftUI

/// Front and back muscle map. Each muscle group is a vector region tinted by its weekly load level.
/// Drawn in a 200 × 440 design space, right half only; the left half is mirrored.
struct BodyFigure: View {
    enum Side: Sendable { case front, back }

    @Environment(\.palette) private var palette
    let side: Side
    let levels: [Muscle: LoadLevel]

    private typealias Pt = (CGFloat, CGFloat)

    // Silhouette pieces (right half).
    private static let torso: [Pt] = [(109, 58), (130, 64), (146, 72), (148, 90), (136, 105), (131, 135), (126, 168),
                                      (134, 202), (137, 228), (118, 238), (100, 240)]
    private static let arm: [Pt] = [(140, 72), (153, 78), (157, 110), (161, 148), (169, 182), (172, 212), (175, 230),
                                    (168, 243), (160, 232), (159, 212), (152, 180), (145, 152), (139, 118), (136, 96)]
    private static let leg: [Pt] = [(101, 222), (137, 214), (138, 250), (134, 285), (129, 306), (133, 340), (127, 385),
                                    (121, 410), (129, 428), (108, 435), (107, 412), (108, 350), (106, 305), (102, 262)]
    private static let neck: [Pt] = [(100, 46), (109, 48), (111, 68), (100, 70)]

    // Muscle regions (right half).
    private static let delt: [Pt] = [(131, 66), (146, 71), (154, 84), (153, 102), (144, 109), (138, 92), (133, 78)]
    private static let upperArm: [Pt] = [(142, 108), (152, 104), (157, 126), (158, 146), (150, 152), (143, 134)]
    private static let pec: [Pt] = [(101, 76), (128, 74), (137, 88), (135, 106), (122, 118), (104, 116), (101, 98)]
    private static let abs: [Pt] = [(101, 120), (117, 122), (119, 152), (116, 190), (101, 208)]
    private static let oblique: [Pt] = [(122, 122), (132, 110), (131, 140), (127, 170), (131, 199), (121, 193), (123, 152)]
    private static let quad: [Pt] = [(105, 238), (134, 217), (138, 250), (134, 286), (123, 303), (109, 299), (103, 266)]
    private static let shin: [Pt] = [(110, 318), (128, 315), (131, 344), (125, 384), (114, 386), (109, 350)]
    private static let trap: [Pt] = [(101, 56), (111, 62), (131, 68), (119, 84), (104, 101), (101, 101)]
    private static let lat: [Pt] = [(104, 104), (121, 87), (136, 103), (133, 136), (123, 169), (104, 182)]
    private static let glute: [Pt] = [(101, 199), (121, 194), (136, 209), (135, 231), (117, 241), (101, 235)]
    private static let hamstring: [Pt] = [(105, 247), (120, 247), (135, 239), (137, 263), (133, 291), (122, 304),
                                          (109, 300), (103, 271)]
    private static let calf: [Pt] = [(109, 312), (128, 309), (133, 338), (127, 374), (114, 378), (108, 345)]

    private var regions: [(Muscle, [Pt])] {
        switch side {
        case .front:
            [(.shoulders, Self.delt), (.biceps, Self.upperArm), (.chest, Self.pec), (.core, Self.abs),
             (.core, Self.oblique), (.quads, Self.quad), (.calves, Self.shin)]
        case .back:
            [(.shoulders, Self.delt), (.triceps, Self.upperArm), (.back, Self.trap), (.back, Self.lat),
             (.glutes, Self.glute), (.hamstrings, Self.hamstring), (.calves, Self.calf)]
        }
    }

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 200, size.height / 440)
            let ox = (size.width - 200 * scale) / 2, oy = (size.height - 440 * scale) / 2
            func place(_ pts: [Pt], mirrored: Bool) -> [CGPoint] {
                pts.map { CGPoint(x: ox + (mirrored ? 200 - $0.0 : $0.0) * scale, y: oy + $0.1 * scale) }
            }
            func both(_ pts: [Pt]) -> [Path] { [Self.smooth(place(pts, mirrored: false)), Self.smooth(place(pts, mirrored: true))] }
            /// A piece that crosses the centre line: right half, then the mirrored half walked back up.
            func whole(_ pts: [Pt]) -> Path {
                Self.smooth(place(pts, mirrored: false) + place(pts.reversed().filter { $0.0 != 100 }, mirrored: true))
            }

            let head = Path(ellipseIn: CGRect(x: ox + 83 * scale, y: oy + 8 * scale, width: 34 * scale, height: 44 * scale))
            let silhouette: [Path] = [head, whole(Self.neck), whole(Self.torso)] + both(Self.arm) + both(Self.leg)
            // Outline first, then fills, so only the outer edge of the joined pieces is stroked.
            for piece in silhouette {
                context.stroke(piece, with: .color(palette.inkMuted.color), lineWidth: 2.2)
            }
            for piece in silhouette {
                context.fill(piece, with: .color(palette.canvas.color))
            }
            for (muscle, pts) in regions {
                let tone = palette.tone(for: levels[muscle] ?? .untrained)
                for path in both(pts) {
                    context.fill(path, with: .color(tone.color))
                    context.stroke(path, with: .color(palette.canvas.color), lineWidth: 1)
                }
            }
            if side == .front {
                // Tendinous lines across the abdominals.
                var lines = Path()
                for y in [142.0, 162.0, 182.0] {
                    lines.move(to: CGPoint(x: ox + 85 * scale, y: oy + y * scale))
                    lines.addLine(to: CGPoint(x: ox + 115 * scale, y: oy + y * scale))
                }
                context.stroke(lines, with: .color(palette.canvas.color), lineWidth: 1)
            }
        }
        .aspectRatio(200 / 440, contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// Closed curve through the midpoints of a control polygon, giving soft organic corners.
    private nonisolated static func smooth(_ pts: [CGPoint]) -> Path {
        var path = Path()
        guard pts.count > 2 else { return path }
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        path.move(to: mid(pts[pts.count - 1], pts[0]))
        for i in pts.indices {
            path.addQuadCurve(to: mid(pts[i], pts[(i + 1) % pts.count]), control: pts[i])
        }
        path.closeSubpath()
        return path
    }
}
