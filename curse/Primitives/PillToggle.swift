import SwiftUI

/// Physical pill switch: a recessed track with a raised round thumb.
struct PillToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        PillToggleBody(configuration: configuration)
    }
}

private struct PillToggleBody: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let configuration: ToggleStyleConfiguration

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78)) {
                configuration.isOn.toggle()
            }
            Haptics.thud()
        } label: {
            HStack(spacing: 10) {
                configuration.label
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(palette.inkPrimary.color)
                Spacer(minLength: 4)
                track
            }
            .frame(minHeight: Metrics.minTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }

    private var track: some View {
        let on = configuration.isOn
        return ZStack(alignment: on ? .trailing : .leading) {
            Capsule()
                .fill(palette.recessed.alpha(0).color)
                .frame(width: 58, height: 30)
                .recessed(Capsule(), palette: palette)
            Circle()
                .fill(palette.recessed.alpha(0).color)
                .frame(width: 24, height: 24)
                .raised(Circle(), fill: on ? palette.activeThumb : palette.tile, palette: palette)
                // The off thumb is the tile's own colour, so a rim keeps it apart from the track.
                .overlay { if !on { Circle().strokeBorder(palette.inkMuted.color, lineWidth: 1) } }
                .padding(3)
        }
    }
}
