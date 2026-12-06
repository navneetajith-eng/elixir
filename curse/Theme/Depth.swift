import SwiftUI

enum Metrics {
    static let tileRadius: CGFloat = 18
    static let gutter: CGFloat = 10
    static let tilePadding: CGFloat = 14
    static let minTarget: CGFloat = 44
}

extension View {
    /// Raised: 2–4% top lift, crisp 1px top-left bevel, tight bottom-right drop shadow.
    func raised<S: InsettableShape>(_ shape: S, fill: RGBA, palette: Palette, shadow: Bool = true) -> some View {
        background {
            shape.fill(fill.color)
                .overlay {
                    shape.fill(LinearGradient(colors: [palette.bevel.alpha(palette.liftAlpha).color, palette.bevel.alpha(0).color],
                                              startPoint: .top, endPoint: .bottom))
                }
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(colors: [palette.bevel.color, palette.bevel.alpha(0).color],
                                       startPoint: .topLeading, endPoint: UnitPoint(x: 0.55, y: 0.55)),
                        lineWidth: 1)
                }
                .shadow(color: shadow ? palette.shadow.color : palette.shadow.alpha(0).color, radius: palette.shadowRadius, x: 2, y: 4)
        }
    }

    /// Recessed well: `--surface-recessed` with a crisp top-left inner shadow and a faint bottom-right catch light.
    func recessed<S: InsettableShape>(_ shape: S, palette: Palette, fill: RGBA? = nil) -> some View {
        background {
            shape.fill(
                (fill ?? palette.recessed).color
                    .shadow(.inner(color: palette.shadow.color, radius: 1.5, x: 1.5, y: 1.5))
                    .shadow(.inner(color: palette.bevel.color, radius: 0.5, x: -1, y: -1))
            )
        }
    }

    /// A bento tile.
    func tile(_ palette: Palette, padding: CGFloat = Metrics.tilePadding) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .raised(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous), fill: palette.tile, palette: palette)
    }
}

/// Flat 1px hairline for dense lists.
struct Hairline: View {
    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale

    var body: some View {
        Rectangle().fill(palette.inkMuted.alpha(0.35).color).frame(height: 1 / scale)
    }
}

/// Lowercase tile caption, as in the reference.
struct TileTitle: View {
    @Environment(\.palette) private var palette
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(palette.inkPrimary.color)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Small uppercase label used under readouts.
struct MicroLabel: View {
    @Environment(\.palette) private var palette
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(palette.inkMuted.color)
    }
}
