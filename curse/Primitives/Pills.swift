import SwiftUI

/// High-contrast primary pill (Start Session, End Session). Disabled, it is a dimmed tile-coloured pill.
struct PrimaryPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrimaryPillBody(configuration: configuration)
    }
}

private struct PrimaryPillBody: View {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration

    var body: some View {
        let label = configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle((isEnabled ? palette.ctaInk : palette.inkPrimary).color)
            .padding(.horizontal, 18)
            .frame(minHeight: Metrics.minTarget)
        return label
            .raised(Capsule(), fill: isEnabled ? palette.ctaFill : palette.tile, palette: palette)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private extension Palette {
    /// A gold edge for the selected fill where it does not stand off a tile by itself (maroon on charcoal).
    var selectedRim: RGBA? { RGBA.contrast(selectedFill, tile) < 3 ? hardware : nil }
}

/// Quiet tile-coloured pill. `selected` flips it to the selected fill.
struct SoftPillStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    var selected = false
    var compact = false
    var tight = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 13 : 15, weight: .semibold).monospacedDigit())
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle((selected ? palette.selectedInk : palette.inkPrimary).color)
            .padding(.horizontal, tight ? 8 : (compact ? 12 : 16))
            .frame(minHeight: compact ? 36 : Metrics.minTarget)
            .raised(Capsule(), fill: selected ? palette.selectedFill : palette.tile, palette: palette)
            .overlay {
                if selected, let rim = palette.selectedRim { Capsule().strokeBorder(rim.color, lineWidth: 1) }
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(Capsule().inset(by: compact ? -4 : 0))
    }
}

/// Flat text button for dense areas.
struct FlatButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(palette.inkPrimary.color)
            .frame(minHeight: Metrics.minTarget)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Garment-tag style setup strip: tight caps, hairline border, flat.
struct SetupStrip: View {
    @Environment(\.palette) private var palette
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Text(text.isEmpty ? "ADD SETUP" : text.uppercased())
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .tracking(1)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Image(systemName: "pencil")
                .font(.system(size: 10, weight: .semibold))
                .accessibilityHidden(true)
        }
        .foregroundStyle(palette.inkMuted.color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(palette.inkMuted.alpha(0.5).color, lineWidth: 1))
    }
}

/// Small accent badge, e.g. "+2.5 kg".
struct DeltaPill: View {
    @Environment(\.palette) private var palette
    let text: String

    var body: some View {
        // Prefer the accent (limestone: madder crimson) when it holds AA text contrast; otherwise the selected fill.
        let accentReads = RGBA.contrast(palette.ctaInk, palette.accent) >= 4.5
        Text(text)
            .font(.system(size: 12, weight: .bold).monospacedDigit())
            .foregroundStyle((accentReads ? palette.ctaInk : palette.selectedInk).color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill((accentReads ? palette.accent : palette.selectedFill).color))
            .overlay {
                if !accentReads, let rim = palette.selectedRim { Capsule().strokeBorder(rim.color, lineWidth: 1) }
            }
    }
}
