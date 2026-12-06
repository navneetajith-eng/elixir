import SwiftUI

// Charts drawn as embroidery: counts are cross-stitches and diamonds on a grid, never smooth curves.
// Every chart is paired with text that carries the same numbers.

/// Daily load as a cross-stitch sampler: one column per day, one stitch per `cellValue` sets, with the 7-day
/// average as a row of brass diamonds on a thread.
struct StitchColumns: View {
    @Environment(\.palette) private var palette
    /// Oldest first, one value per day.
    let values: [Double]
    let average: [Double]
    /// One short label per column (weekday initials).
    let labels: [String]
    /// Sets represented by one stitch.
    let cellValue: Double
    var rows = 7
    var rowHeight: CGFloat = 17

    /// Stitches to draw for a day: any work shows at least one.
    nonisolated static func stitches(for value: Double, cellValue: Double, rows: Int) -> Int {
        guard value > 0, cellValue > 0 else { return 0 }
        return min(rows, max(1, Int((value / cellValue).rounded())))
    }

    var body: some View {
        VStack(spacing: 6) {
            Canvas { context, size in
                let columns = max(values.count, 1)
                let colW = size.width / CGFloat(columns)
                let cell = min(colW, size.height / CGFloat(rows))
                let arm = cell * 0.3
                var stitched = Path(), ground = Path()
                for (i, value) in values.enumerated() {
                    let cx = colW * (CGFloat(i) + 0.5)
                    let count = Self.stitches(for: value, cellValue: cellValue, rows: rows)
                    for r in 0..<rows {
                        let cy = size.height - cell * (CGFloat(r) + 0.5)
                        if r < count {
                            stitched.move(to: CGPoint(x: cx - arm, y: cy - arm)); stitched.addLine(to: CGPoint(x: cx + arm, y: cy + arm))
                            stitched.move(to: CGPoint(x: cx + arm, y: cy - arm)); stitched.addLine(to: CGPoint(x: cx - arm, y: cy + arm))
                        } else {
                            ground.addEllipse(in: CGRect(x: cx - 1, y: cy - 1, width: 2, height: 2))
                        }
                    }
                }
                context.fill(ground, with: .color(palette.inkMuted.alpha(0.35).color))
                context.stroke(stitched, with: .color(palette.pigment(at: 0).color),
                               style: StrokeStyle(lineWidth: max(2, cell * 0.2), lineCap: .round))

                var thread = Path(), knots = Path()
                for (i, avg) in average.enumerated() where i < columns {
                    let cx = colW * (CGFloat(i) + 0.5)
                    let cy = size.height - min(size.height - 3, max(3, cell * CGFloat(avg / max(cellValue, 0.001))))
                    if i == 0 { thread.move(to: CGPoint(x: cx, y: cy)) } else { thread.addLine(to: CGPoint(x: cx, y: cy)) }
                    let d: CGFloat = 3.2
                    knots.move(to: CGPoint(x: cx, y: cy - d)); knots.addLine(to: CGPoint(x: cx + d, y: cy))
                    knots.addLine(to: CGPoint(x: cx, y: cy + d)); knots.addLine(to: CGPoint(x: cx - d, y: cy))
                    knots.closeSubpath()
                }
                context.stroke(thread, with: .color(palette.hardware.color), lineWidth: 1)
                context.fill(knots, with: .color(palette.hardware.color))
                context.stroke(knots, with: .color(palette.frame.alpha(0.7).color), lineWidth: 0.6)
            }
            .frame(height: CGFloat(rows) * rowHeight)
            HStack(spacing: 0) {
                ForEach(Array(labels.enumerated()), id: \.offset) { i, label in
                    Text(label)
                        .font(.system(size: 11, weight: i == labels.count - 1 ? .heavy : .semibold))
                        .foregroundStyle((i == labels.count - 1 ? palette.inkPrimary : palette.inkMuted).color)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A row of stitched diamonds filled left to right. Used for per-muscle weekly load.
struct StitchBar: View {
    @Environment(\.palette) private var palette
    /// 0…1.
    let fraction: Double
    let tone: RGBA
    var height: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            let d = size.height
            let step = d + 2
            let count = max(1, Int((size.width + 2) / step))
            let clamped = min(1, max(0, fraction))
            let filled = clamped > 0 ? max(1, Int((clamped * Double(count)).rounded())) : 0
            var on = Path(), off = Path()
            for i in 0..<count {
                let cx = CGFloat(i) * step + d / 2, cy = d / 2, r = d / 2 - 0.5
                var diamond = Path()
                diamond.move(to: CGPoint(x: cx, y: cy - r)); diamond.addLine(to: CGPoint(x: cx + r, y: cy))
                diamond.addLine(to: CGPoint(x: cx, y: cy + r)); diamond.addLine(to: CGPoint(x: cx - r, y: cy))
                diamond.closeSubpath()
                if i < filled { on.addPath(diamond) } else { off.addPath(diamond) }
            }
            context.fill(off, with: .color(palette.recessed.color))
            context.stroke(off, with: .color(palette.inkMuted.alpha(0.3).color), lineWidth: 0.6)
            context.fill(on, with: .color(tone.color))
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Bodyweight trend: a brass thread through one stitched diamond per reading. The y-axis is padded around the
/// readings so small changes stay visible; the first and last values are printed beside the chart.
struct ThreadChart: View {
    @Environment(\.palette) private var palette
    /// Oldest first.
    let values: [Double]

    var body: some View {
        Canvas { context, size in
            guard let lo = values.min(), let hi = values.max() else { return }
            let span = max(hi - lo, 1)
            let inset: CGFloat = 8
            func point(_ i: Int) -> CGPoint {
                let x = values.count == 1 ? size.width / 2
                    : inset + (size.width - inset * 2) * CGFloat(i) / CGFloat(values.count - 1)
                // Readings that are all the same (a single one included) run through the middle, not along the foot.
                let y = hi > lo ? inset + (size.height - inset * 2) * CGFloat(1 - (values[i] - lo) / span) : size.height / 2
                return CGPoint(x: x, y: y)
            }
            // Flat readings sit on the middle rule, so there the chart is ruled in halves.
            let bands = hi > lo ? 3 : 2
            var rules = Path()
            for k in 0...bands {
                let y = inset + (size.height - inset * 2) * CGFloat(k) / CGFloat(bands)
                rules.move(to: CGPoint(x: 0, y: y)); rules.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(rules, with: .color(palette.inkMuted.alpha(0.25).color),
                           style: StrokeStyle(lineWidth: 0.6, dash: [2, 4]))
            var thread = Path(), knots = Path()
            for i in values.indices {
                let p = point(i)
                if i == 0 { thread.move(to: p) } else { thread.addLine(to: p) }
                let d: CGFloat = i == values.count - 1 ? 5.5 : 3.6
                knots.move(to: CGPoint(x: p.x, y: p.y - d)); knots.addLine(to: CGPoint(x: p.x + d, y: p.y))
                knots.addLine(to: CGPoint(x: p.x, y: p.y + d)); knots.addLine(to: CGPoint(x: p.x - d, y: p.y))
                knots.closeSubpath()
            }
            context.stroke(thread, with: .color(palette.hardware.color), lineWidth: 1.2)
            context.fill(knots, with: .color(palette.pigment(at: 0).color))
            context.stroke(knots, with: .color(palette.tile.color), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

extension Palette {
    /// Tone for a weekly load level: the scale's high end, gold when moderate, its low end, carved stone when
    /// untrained.
    func tone(for level: LoadLevel) -> RGBA {
        switch level {
        case .high: loadHigh
        case .moderate: pigment(at: 2)
        case .low: loadLow
        case .untrained: recessed
        }
    }
}
