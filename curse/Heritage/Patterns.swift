import SwiftUI

// All cultural patterns are resolution-independent vector drawings. They are decorative and hidden from VoiceOver,
// and never sit behind numbers or text.

/// One Tatreez cross-stitch diamond on a 5×5 stitch grid.
/// Filled, it is a solid pigment diamond; empty, a faint stone outline only, so state reads by shape as well as colour.
struct TatreezStitch: View {
    @Environment(\.palette) private var palette
    /// nil = empty stitch.
    let tone: RGBA?
    var size: CGFloat = 16

    var body: some View {
        Canvas { context, canvas in
            let cell = canvas.width / 5
            let gap = max(0.4, cell * 0.14)
            for y in 0..<5 {
                for x in 0..<5 {
                    let d = abs(x - 2) + abs(y - 2)
                    guard d == 2 || (d < 2 && tone != nil) else { continue }
                    let rect = CGRect(x: CGFloat(x) * cell + gap / 2, y: CGFloat(y) * cell + gap / 2,
                                      width: cell - gap, height: cell - gap)
                    let color = tone ?? palette.inkMuted.alpha(0.38)
                    context.fill(Path(rect), with: .color(color.color))
                }
            }
        }
        .frame(width: size, height: size)
    }
}

/// Weekly cadence as a Tatreez field: rows are weeks (oldest on top), columns Monday → Sunday.
/// Each trained day is stitched in the pigment of its split; a text legend carries the meaning too.
struct TatreezMatrix: View {
    @Environment(\.palette) private var palette
    /// nil = rest day; otherwise an index into `palette.pigments`.
    let grid: [[Int?]]
    var stitch: CGFloat = 16
    var gap: CGFloat = 4

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            HStack(spacing: gap) {
                ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, d in
                    Text(d).font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkMuted.color)
                        .frame(width: stitch)
                }
            }
            ForEach(Array(grid.enumerated()), id: \.offset) { _, week in
                HStack(spacing: gap) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                        TatreezStitch(tone: day.map { palette.pigments[$0 % palette.pigments.count] }, size: stitch)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weekly cadence")
        .accessibilityValue(grid.map { "\($0.compactMap { $0 }.count) days" }.joined(separator: ", "))
    }
}

/// Eight-point star (khatam): two overlapping squares.
struct EightPointStar: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height) / 1.414
        let square = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
        var path = Path(square)
        path.addPath(Path(square), transform: CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .rotated(by: .pi / 4).translatedBy(x: -rect.midX, y: -rect.midY))
        return path
    }
}

/// Weekly session marker: a maroon star with a gold edge and eye when trained, a gold outline when still open.
/// The gold edge is what carries the star on the charcoal canvas, where maroon alone would sink.
struct StarMark: View {
    @Environment(\.palette) private var palette
    let filled: Bool
    var size: CGFloat = 26

    var body: some View {
        Group {
            if filled {
                EightPointStar().fill(palette.ctaFill.color)
                    .overlay { EightPointStar().stroke(palette.hardware.color, lineWidth: 1.2) }
                    .overlay { Rectangle().fill(palette.hardware.color).frame(width: size * 0.2, height: size * 0.2).rotationEffect(.degrees(45)) }
            } else {
                EightPointStar().stroke(palette.hardware.color, lineWidth: 1.4)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Ornamental bezel for the rest dial: brass rims around a ring of alternating crimson / indigo stars.
/// Sits outside the readout; nothing is drawn behind the numbers.
struct StarRing: View {
    @Environment(\.palette) private var palette
    var band: CGFloat = 26

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let rOuter = min(size.width, size.height) / 2 - 1.5
            let rInner = rOuter - band
            func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
            var ground = circle(rOuter)
            ground.addPath(circle(rInner))
            context.fill(ground, with: .color(palette.canvas.color), style: FillStyle(eoFill: true))
            let mid = (rOuter + rInner) / 2
            let starSize = band * 0.62
            let count = max(8, Int((2 * .pi * mid) / (starSize * 1.55)) / 2 * 2)
            for k in 0..<count {
                let a = Double(k) / Double(count) * 2 * .pi
                let p = CGPoint(x: c.x + mid * CGFloat(cos(a)), y: c.y + mid * CGFloat(sin(a)))
                var star = context
                star.translateBy(x: p.x, y: p.y)
                star.rotate(by: .radians(a))
                let rect = CGRect(x: -starSize / 2, y: -starSize / 2, width: starSize, height: starSize)
                star.fill(EightPointStar().path(in: rect), with: .color(palette.pigment(at: k.isMultiple(of: 2) ? 0 : 1).color))
                star.fill(Path(ellipseIn: rect.insetBy(dx: starSize * 0.38, dy: starSize * 0.38)), with: .color(palette.canvas.color))
                let between = a + .pi / Double(count)
                let q = CGPoint(x: c.x + mid * CGFloat(cos(between)), y: c.y + mid * CGFloat(sin(between)))
                let d = band * 0.1
                var diamond = Path()
                diamond.move(to: CGPoint(x: q.x, y: q.y - d)); diamond.addLine(to: CGPoint(x: q.x + d, y: q.y))
                diamond.addLine(to: CGPoint(x: q.x, y: q.y + d)); diamond.addLine(to: CGPoint(x: q.x - d, y: q.y))
                diamond.closeSubpath()
                context.fill(diamond, with: .color(palette.pigment(at: 2).color))
            }
            context.stroke(circle(rOuter), with: .color(palette.hardware.color), lineWidth: 3)
            context.stroke(circle(rOuter - 3), with: .color(palette.inkPrimary.alpha(0.6).color), lineWidth: 0.6)
            context.stroke(circle(rInner), with: .color(palette.hardware.color), lineWidth: 3)
            context.stroke(circle(rInner + 3), with: .color(palette.inkPrimary.alpha(0.6).color), lineWidth: 0.6)
        }
        .accessibilityHidden(true)
    }
}

/// Slanted set-progress bars: filled bars are done sets, the outlined bar is the next one.
struct SlantBars: View {
    @Environment(\.palette) private var palette
    let total: Int
    let done: Int
    var height: CGFloat = 22
    var barWidth: CGFloat = 46

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<max(total, 1), id: \.self) { i in
                let shape = Slant()
                Group {
                    if i < done {
                        shape.fill(palette.accent.color)
                    } else {
                        shape.fill(palette.recessed.color)
                            .overlay(shape.stroke((i == done ? palette.accent : palette.inkMuted.alpha(0.35)).color,
                                                  lineWidth: i == done ? 1.5 : 0.8))
                    }
                }
                .frame(width: barWidth, height: height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sets")
        .accessibilityValue("\(done) of \(total) done")
    }

    struct Slant: Shape {
        func path(in rect: CGRect) -> Path {
            let skew = rect.height * 0.55
            var p = Path()
            p.move(to: CGPoint(x: rect.minX + skew, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX - skew, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
            return p
        }
    }
}

/// Proportional pigment bar (session load by muscle). Empty segments are skipped.
struct SegmentBar: View {
    @Environment(\.palette) private var palette
    let values: [Double]
    var height: CGFloat = 14

    var body: some View {
        let total = values.reduce(0, +)
        GeometryReader { geo in
            HStack(spacing: 0) {
                if total <= 0 {
                    Rectangle().fill(palette.recessed.color)
                } else {
                    ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                        Rectangle().fill(palette.pigment(at: i).color)
                            .frame(width: geo.size.width * CGFloat(v / total))
                    }
                }
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(palette.inkMuted.alpha(0.25).color, lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}
