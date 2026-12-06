import SwiftUI

/// An sRGB color token. The only place in the app where literal color values exist is `ThemeMode.palette`.
struct RGBA: Sendable, Equatable {
    let r: Double, g: Double, b: Double, a: Double

    init(hex: UInt32, alpha: Double = 1) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
        a = alpha
    }

    init(r255: Double, g255: Double, b255: Double, alpha: Double) {
        r = r255 / 255; g = g255 / 255; b = b255 / 255; a = alpha
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }

    func alpha(_ value: Double) -> RGBA { RGBA(r255: r * 255, g255: g * 255, b255: b * 255, alpha: value) }

    /// WCAG 2.x relative luminance (opaque colors only).
    var luminance: Double {
        func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// This colour moved `amount` (0...1) of the way to `other`: a lighter or deeper shade of the same hue.
    func mixed(with other: RGBA, _ amount: Double) -> RGBA {
        let t = min(max(amount, 0), 1)
        return RGBA(r255: (r + (other.r - r) * t) * 255, g255: (g + (other.g - g) * t) * 255,
                    b255: (b + (other.b - b) * t) * 255, alpha: a + (other.a - a) * t)
    }

    static func contrast(_ x: RGBA, _ y: RGBA) -> Double {
        let (hi, lo) = x.luminance > y.luminance ? (x.luminance, y.luminance) : (y.luminance, x.luminance)
        return (hi + 0.05) / (lo + 0.05)
    }
}

/// Raw tokens plus the semantic roles each mode assigns to them.
struct Palette: Sendable, Equatable {
    // Raw tokens (spec names)
    let canvas: RGBA
    let tile: RGBA
    let recessed: RGBA
    let secondary: RGBA
    let inkPrimary: RGBA
    let inkMuted: RGBA
    let accent: RGBA
    let bevel: RGBA
    let shadow: RGBA

    // Semantic roles
    let activeThumb: RGBA
    let dotFilled: RGBA
    let ctaFill: RGBA
    let ctaInk: RGBA
    let dialWellActive: RGBA
    let donutTones: [RGBA]
    let waveBack: RGBA
    let waveMid: RGBA
    let waveDeep: RGBA
    /// Fill used for an "on" pill-toggle track or selected chip.
    let selectedFill: RGBA
    let selectedInk: RGBA
    /// Lightening at the top of raised surfaces (2–4%).
    let liftAlpha: Double

    // Structural hardware
    /// Card frames and active ink rails.
    let frame: RGBA
    /// Secondary rails and dark hardware fills (e.g. an "on" toggle track).
    let frameSoft: RGBA
    /// Physical knobs, slider thumbs, ornament rims and fine inset rules (aged brass).
    let hardware: RGBA
    /// Gold for small text on the canvas. On ivory the trim gold is too pale to read, so it deepens a step.
    let hardwareInk: RGBA
    /// Data pigments, in segment order: primary, baseline, secondary telemetry.
    let pigments: [RGBA]
    /// The two ends of the weekly load scale; its middle is the third pigment. Light mode tells them apart by hue
    /// (maroon over navy). Those two sink into charcoal, so dark mode tells them apart by brightness instead.
    let loadHigh: RGBA
    let loadLow: RGBA
    /// Blur radius of the raised drop shadow, in points.
    let shadowRadius: CGFloat

    // Tab bar: a floating navy capsule holding the icons. `barFill` also grounds the navy stat card.
    let barFill: RGBA
    let barInk: RGBA
    let barSelectedFill: RGBA
    let barSelectedInk: RGBA
    /// The thread of the stitch pattern worked across the tab capsule. Kept faint: at full strength the stitches
    /// run through the icons' own lozenges and rosettes and blur their edges.
    let barStitch: RGBA
    /// The rule around the tab capsule: the edge that separates it from the canvas.
    let barRim: RGBA

    /// The logo's navy as a solid ground for stat cards, and the cream that reads on it. Both are the same in
    /// light and dark; they are separate from the tab capsule, which changes ground between modes.
    let deepFill: RGBA
    let deepInk: RGBA
    /// The pale yarn of woven cloth: the ground itself in light mode, the stitch thread in dark. Dark yarn and the
    /// maroon both read against it.
    let weavePale: RGBA

    /// Screen titles and the wordmark.
    let title: RGBA
    /// True when the canvas is too dark to carry the logo's maroon and navy bare: the emblem's leaves then keep
    /// their colours behind a fine gold edge, and its stem is stitched in the ink colour.
    let logoNeedsEdge: Bool
}

/// The two palettes, both built from the Elixir logo's four colours: on ivory (light) and on charcoal (dark).
enum ThemeMode: String, CaseIterable, Sendable {
    case light, dark

    var colorScheme: ColorScheme { self == .dark ? .dark : .light }

    var palette: Palette {
        switch self {
        case .light: Self.sand
        case .dark: Self.nightSand
        }
    }

    /// Light mode on ivory. The logo's maroon and navy are used exactly as drawn: maroon thread, navy ink. Its
    /// cream is taken a step away from pink, and its saffron gold becomes the same antique gold as dark mode, so
    /// the two modes share one gold.
    static let sand: Palette = {
        let canvas = RGBA(hex: 0xF4EDE2), tile = RGBA(hex: 0xECE3D5), recessed = RGBA(hex: 0xE0D5C4)
        let navy = RGBA(hex: 0x091721), navySoft = RGBA(hex: 0x1B2B38), muted = RGBA(hex: 0x6B5F55)
        let maroon = RGBA(hex: 0x690404), gold = RGBA(hex: 0xB98B45)
        return Palette(
            canvas: canvas, tile: tile, recessed: recessed, secondary: muted, inkPrimary: navy, inkMuted: muted,
            accent: maroon, bevel: RGBA(r255: 255, g255: 255, b255: 255, alpha: 0.55),
            shadow: RGBA(r255: 70, g255: 30, b255: 15, alpha: 0.14),
            activeThumb: navy, dotFilled: maroon, ctaFill: maroon, ctaInk: canvas, dialWellActive: recessed,
            donutTones: [maroon, navy, gold, recessed],
            waveBack: maroon, waveMid: navy, waveDeep: gold,
            selectedFill: maroon, selectedInk: canvas, liftAlpha: 0.02,
            frame: navy, frameSoft: navySoft, hardware: gold, hardwareInk: RGBA(hex: 0x86601F),
            pigments: [maroon, navy, gold],
            loadHigh: maroon, loadLow: navy, shadowRadius: 6,
            barFill: tile, barInk: navy, barSelectedFill: maroon, barSelectedInk: canvas,
            barStitch: maroon.alpha(0.14), barRim: maroon, deepFill: navy, deepInk: canvas, weavePale: canvas,
            title: maroon, logoNeedsEdge: false)
    }()

    /// Dark mode on warm charcoal. The logo's maroon and navy are used exactly as they are in light mode, as fills
    /// (cards, buttons, the tab capsule) edged in gold. Its cream and gold are each taken down a step, never
    /// brightened: at full strength on charcoal they glare. Cream becomes parchment for text and a greyer thread for
    /// the stitched patterns; gold becomes antique gold for accents, rules and rims.
    static let nightSand: Palette = {
        let canvas = RGBA(hex: 0x1C1B1A), tile = RGBA(hex: 0x272524), recessed = RGBA(hex: 0x121110)
        let soft = RGBA(hex: 0x3B3836), muted = RGBA(hex: 0xA69E97), greige = RGBA(hex: 0x8E8680)
        let parchment = RGBA(hex: 0xE4D8CC), thread = RGBA(hex: 0xBDB1A6), onMaroon = RGBA(hex: 0xEFE3D8)
        let maroon = RGBA(hex: 0x690404), navy = RGBA(hex: 0x091721), gold = RGBA(hex: 0xB98B45)
        // The low end of the load scale: the dimmest grey that still holds 3:1 on the tile and under parchment.
        let dim = RGBA(hex: 0x7A746E)
        return Palette(
            canvas: canvas, tile: tile, recessed: recessed, secondary: muted, inkPrimary: parchment, inkMuted: muted,
            accent: gold, bevel: RGBA(r255: 250, g255: 236, b255: 226, alpha: 0.06),
            shadow: RGBA(r255: 0, g255: 0, b255: 0, alpha: 0.5),
            activeThumb: parchment, dotFilled: gold, ctaFill: maroon, ctaInk: onMaroon, dialWellActive: recessed,
            donutTones: [thread, greige, gold, soft],
            waveBack: thread, waveMid: greige, waveDeep: gold,
            selectedFill: maroon, selectedInk: onMaroon, liftAlpha: 0.03,
            frame: parchment, frameSoft: soft, hardware: gold, hardwareInk: gold, pigments: [thread, greige, gold],
            loadHigh: parchment, loadLow: dim, shadowRadius: 6,
            barFill: navy, barInk: parchment, barSelectedFill: gold, barSelectedInk: navy,
            barStitch: gold.alpha(0.1), barRim: gold, deepFill: navy, deepInk: parchment, weavePale: thread,
            title: parchment, logoNeedsEdge: true)
    }()
}

/// The user's appearance choice. `system` follows the device's light / dark setting.
enum Appearance: String, CaseIterable, Sendable {
    case system, light, dark

    /// Light until the user picks otherwise in Settings.
    static let standard: Appearance = .light

    var displayName: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    func resolve(system: ColorScheme) -> ThemeMode {
        switch self {
        case .system: system == .dark ? .dark : .light
        case .light: .light
        case .dark: .dark
        }
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue: Palette = ThemeMode.sand
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}
