import SwiftUI

/// Flat stitched bead for slider thumbs and toggle knobs: maroon with a gold rim and a fine cream line inside it,
/// the same build as the hero card. The gold rim keeps it ≥3:1 against the dark track in dark mode.
struct HardwareKnob<S: InsettableShape>: View {
    @Environment(\.palette) private var palette
    let shape: S

    var body: some View {
        shape.fill(palette.ctaFill.color)
            .overlay { shape.strokeBorder(palette.hardware.color, lineWidth: 1.5) }
            .overlay { shape.inset(by: 3).strokeBorder(palette.ctaInk.alpha(0.55).color, lineWidth: 0.75) }
            .shadow(color: palette.shadow.color, radius: 2, x: 0, y: 1)
    }
}

extension View {
    /// A card: raised cream tile ruled like the logo's stripes, a gold edge with a fine navy line inside it.
    func framedTile(_ palette: Palette, padding: CGFloat = Metrics.tilePadding + 2) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        return self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .raised(shape, fill: palette.tile, palette: palette)
            .overlay { shape.strokeBorder(palette.hardware.color, lineWidth: 1.5) }
            .overlay { shape.inset(by: 3.5).strokeBorder(palette.pigment(at: 1).alpha(0.55).color, lineWidth: 0.75) }
    }

    /// The maroon hero card (Today's Workout): solid CTA fill with a gold inner rule and, optionally, the logo's
    /// branch in cream and gold at its top corner.
    func heroCard(_ palette: Palette, padding: CGFloat = Metrics.tilePadding + 4, emblem: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        return self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .raised(shape, fill: palette.ctaFill, palette: palette)
            .overlay { shape.inset(by: 4).strokeBorder(palette.hardware.color, lineWidth: 1) }
            .overlay(alignment: .topTrailing) {
                if emblem {
                    BranchEmblem(height: 38, tones: .init(primary: palette.ctaInk, second: palette.hardware, third: palette.hardware))
                        .padding(.top, 13)
                        .padding(.trailing, 18)
                }
            }
    }
}

/// Physical pill switch: carved track, dark rail when on, brass knob.
struct BrassToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { BrassToggleBody(configuration: configuration) }
}

private struct BrassToggleBody: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let configuration: ToggleStyleConfiguration

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78)) { configuration.isOn.toggle() }
            Haptics.thud()
        } label: {
            HStack(spacing: 10) {
                configuration.label
                Spacer(minLength: 4)
                track
            }
            .frame(minHeight: Metrics.minTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }

    private var track: some View {
        let on = configuration.isOn
        return ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(palette.recessed.alpha(0).color)
                .frame(width: 54, height: 28)
                .recessed(Capsule(), palette: palette, fill: on ? palette.frameSoft : palette.recessed)
            Group {
                if on {
                    HardwareKnob(shape: Circle())
                } else {
                    Circle().fill(palette.recessed.alpha(0).color).raised(Circle(), fill: palette.tile, palette: palette)
                        .overlay(Circle().strokeBorder(palette.inkMuted.alpha(0.6).color, lineWidth: 1))
                }
            }
            .frame(width: 22, height: 22)
            .padding(3)
        }
    }
}
