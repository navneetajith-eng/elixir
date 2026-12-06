import SwiftUI

// Cards of the Script design language: today's layout, with each box's own Arabic term set large behind its content
// and a woven detail attached to every card. Pattern tones are the palette's own colours at low strength, so they
// stay a step or two from the ground in both modes.

extension View {
    /// The primary card: maroon under a rug lattice, `word` set behind the content, a talli braid along the top
    /// edge and a sadu strip closing the bottom. A card with controls at its trailing side passes no word: the
    /// lettering would run through them.
    func scriptHeroCard(_ palette: Palette, word: String? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        let braid: CGFloat = 5, strip: CGFloat = 14
        let padding = Metrics.tilePadding + 4
        return self
            .padding(.horizontal, padding)
            .padding(.top, padding + braid)
            .padding(.bottom, padding + strip)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background {
                ZStack {
                    palette.ctaFill.color
                    RugLattice(tone: palette.deepFill.alpha(0.2))
                    // An overlay, so a word wider than the card runs off its edge without widening the ground.
                    if let word {
                        Color.clear.overlay(alignment: .topTrailing) {
                            ScriptLettering(text: word, size: 62, tone: palette.ctaInk.alpha(0.15))
                                .padding(.trailing, 18)
                                .padding(.top, 10)
                        }
                    }
                    VStack(spacing: 0) {
                        TalliBraid(height: braid)
                        Spacer(minLength: 0)
                        SaduDiamondBand(height: strip, inset: 12)
                    }
                }
                .clipShape(shape)
                .shadow(color: palette.shadow.color, radius: palette.shadowRadius, x: 2, y: 4)
            }
            .overlay {
                // On charcoal the navy strip sinks into the canvas, so the card takes a gold edge.
                if palette.logoNeedsEdge { shape.strokeBorder(palette.hardware.alpha(0.7).color, lineWidth: 1) }
            }
    }

    /// A framed tile closed by an accent hem inside its rules. The tile grows by the hem's height, so the hem never
    /// sits behind content; `clearance` adds room between the content and the hem, for a card whose last row could
    /// be read together with it.
    func hemmedTile(_ palette: Palette, padding: CGFloat = Metrics.tilePadding + 2, accent: HemAccent,
                    clearance: CGFloat = 2) -> some View {
        let height = accent.height
        let rules: CGFloat = 4.5
        return self.padding(.bottom, height - rules + clearance)
            .framedTile(palette, padding: padding)
            .overlay {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    switch accent {
                    case .net, .fineNet:
                        Rectangle().fill(palette.hardware.color).frame(height: 1)
                        KeffiyehNet(ink: palette.deepFill, ground: palette.weavePale, mesh: accent == .net ? 8 : 7)
                            .frame(height: height)
                    case .ribbon:
                        TatreezRibbon(band: height, fringe: 0, margin: 0, lowerRule: false, inset: 14)
                    case .teeth:
                        SaduHem(tone: palette.hardware, height: height).padding(.horizontal, 14)
                    case .interlock:
                        // Navy would sink into the charcoal tile, so the hanging teeth take the ink there.
                        SaduHem(tone: palette.hardware, down: palette.logoNeedsEdge ? palette.inkPrimary : palette.deepFill,
                                height: height)
                            .padding(.horizontal, 14)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Metrics.tileRadius - rules, style: .continuous))
                .padding(rules)
                .allowsHitTesting(false)
            }
    }

    /// A navy card closed by the keffiyeh net: for a card of figures that should stand apart from the pale tiles.
    /// Content on it takes `deepInk`, with labels in gold.
    func netHemmedDeepCard(_ palette: Palette, padding: CGFloat = Metrics.tilePadding) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        let hem: CGFloat = 16
        // On charcoal a full-strength pale hem outshines the figures above it.
        let ground = palette.deepInk.alpha(palette.logoNeedsEdge ? 0.82 : 1)
        return self.padding(padding)
            .padding(.bottom, hem)
            .frame(maxWidth: .infinity)
            .background {
                ZStack(alignment: .bottom) {
                    palette.deepFill.color
                    KeffiyehNet(ink: palette.deepFill, ground: ground, mesh: 8).frame(height: hem)
                }
                .clipShape(shape)
                .shadow(color: palette.shadow.color, radius: palette.shadowRadius, x: 2, y: 4)
            }
            // The inner half of a stroke on the shape itself: `strokeBorder` insets a continuous corner to a curve
            // that is not parallel to the edge, and the rim steps where the corner ends.
            .overlay { shape.stroke(palette.hardware.color, lineWidth: 3).clipShape(shape) }
    }

    /// A talli braid along the top edge of a primary button, cut to the button's `shape`.
    func talliTopped<S: Shape>(_ shape: S, active: Bool = true) -> some View {
        overlay {
            if active {
                VStack(spacing: 0) {
                    TalliBraid(height: 4)
                    Spacer(minLength: 0)
                }
                .clipShape(shape)
                .allowsHitTesting(false)
            }
        }
    }

    /// The card's own Arabic term set behind its content at the top trailing corner, for pale tiles. Applied to the
    /// content before the tile modifier, so it sits inside the tile's padding and never changes its size.
    /// `rise` is how far the word is lifted towards the tile's top rule, as a share of its size.
    func lettered(_ word: String, palette: Palette, size: CGFloat = 46, rise: CGFloat = 0.3) -> some View {
        background(alignment: .topTrailing) {
            ScriptLettering(text: word, size: size, tone: palette.hardware.alpha(0.2))
                .offset(y: -size * rise)
        }
    }

    /// A recessed card plaited like khoos, inside a gold hairline.
    func plaitedTile(_ palette: Palette, padding: CGFloat = Metrics.tilePadding) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        return self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background {
                ZStack {
                    palette.tile.color
                    KhoosPlait(tone: palette.inkMuted.alpha(0.1))
                }
                .clipShape(shape)
            }
            .overlay { shape.strokeBorder(palette.hardware.color, lineWidth: 1) }
    }
}

/// The accent that closes a framed tile (DESIGN_LANGUAGE.md, section 4a).
enum HemAccent {
    /// The keffiyeh net, dark on pale: two rows of mesh.
    case net
    /// The same net in a shorter band, for the cards of a working list.
    case fineNet
    /// The embroidered star ribbon.
    case ribbon
    /// Sadu horse-teeth in gold, standing on the tile's inner rule.
    case teeth
    /// Sadu teeth in two tones: gold standing up, the ink hanging down between them. For a tile beside one hemmed
    /// with `teeth`, so the two hems differ.
    case interlock

    var height: CGFloat {
        switch self {
        case .net: 16
        case .fineNet: 10
        case .ribbon: 14
        case .teeth: 10
        case .interlock: 8
        }
    }
}

/// Stat tile (Volume, Streak) as a pointed arch: the term's lettering fills the arch and the caps label and value
/// sit at its foot. The navy tile is closed by a keffiyeh net hem; the pale tile has an embroidered ribbon laid
/// across its trailing corner. Neighbouring tiles take different tones so their accents differ.
struct ArchStatTile: View {
    enum Tone { case navy, pale }

    @Environment(\.palette) private var palette
    let term: Lexicon
    let value: String
    let unit: String
    var tone: Tone = .navy
    /// The term's head word or its first letter, whichever suits the tile.
    let lettering: String
    var letteringSize: CGFloat = 48
    /// When the tile arrived: its hem is woven, the net laid thread by thread and knotted, the ribbon row by row.
    var weave: Date?

    var body: some View {
        let navy = tone == .navy
        let fill = navy ? palette.deepFill : palette.tile
        let ink = navy ? palette.deepInk : palette.inkPrimary
        let label = navy ? palette.hardware : palette.inkPrimary
        let ghost = navy ? palette.deepInk.alpha(0.12) : palette.hardware.alpha(0.28)
        let hem: CGFloat = navy ? 22 : 0
        // On charcoal a full-strength pale hem outshines the value above it.
        let hemGround = palette.deepInk.alpha(palette.logoNeedsEdge ? 0.82 : 1)
        let arch = PointedArch()
        return VStack(alignment: .leading, spacing: 2) {
            Text(term.english.uppercased()).font(.display(11, weight: .semibold)).tracking(0.9)
                .foregroundStyle(label.color)
            // The unit goes under the value when the two don't fit side by side.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value).font(.display(22, weight: .bold).monospacedDigit()).lineLimit(1)
                    Text(unit.uppercased()).font(.display(11, weight: .semibold)).tracking(0.9).lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(value).font(.display(22, weight: .bold).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(unit.uppercased()).font(.display(11, weight: .semibold)).tracking(0.9)
                }
            }
            .foregroundStyle(ink.color)
        }
        // The pale tile's block stays short of the ribbon and rides above it, its foot level with the navy tile's.
        .frame(maxWidth: navy ? .infinity : 100, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.bottom, hem + (navy ? 10 : 32))
        .frame(maxWidth: .infinity, minHeight: 152, alignment: .bottomLeading)
        .background {
            ZStack(alignment: .bottom) {
                // An overlay, so a word wider than the tile runs off its edge without widening the ground. The inset
                // keeps the start of the word inside the arch's shoulder.
                fill.color.overlay(alignment: .topTrailing) {
                    ScriptLettering(text: lettering, size: letteringSize, tone: ghost)
                        .padding(.trailing, 34)
                        .padding(.top, 18)
                }
                if navy {
                    WovenKeffiyehNet(ink: palette.deepFill, ground: hemGround, start: weave).frame(height: hem)
                } else {
                    // The ribbon's upper edge runs from 104 pt along the foot to 76 pt up the trailing side (half
                    // the tile's height). Its fringe hangs straight down and fills the corner below the band.
                    Color.clear.overlay(alignment: .bottomTrailing) {
                        let lay = Angle.degrees(36.2)
                        // Long enough to reach the tile's corner, 39.4 pt from the band's lower edge.
                        let fringe: CGFloat = 40
                        // A fringe longer than 5 pt makes the ribbon's frame taller; this much keeps the band
                        // where it lay.
                        let grow = fringe - 5
                        TatreezRibbon(band: 22, fringe: fringe, fringeLean: -tan(lay.radians))
                            .mask {
                                if let weave {
                                    ThreadClock(start: weave, duration: WeftMask.duration(band: 22, width: 190)) { t in
                                        WeftMask(band: 22, fringe: fringe, fringeLean: -tan(lay.radians), t: t)
                                    }
                                } else {
                                    Rectangle()
                                }
                            }
                            .frame(width: 190)
                            .rotationEffect(-lay)
                            .offset(x: 51 + grow * sin(lay.radians) / 2, y: -13.6 + grow * (1 + cos(lay.radians)) / 2)
                    }
                }
            }
            .clipShape(arch)
            .shadow(color: palette.shadow.color, radius: palette.shadowRadius, x: 2, y: 4)
        }
        .overlay { arch.strokeBorder(palette.hardware.color, lineWidth: 1.5) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(term.english): \(value) \(unit)")
    }
}
