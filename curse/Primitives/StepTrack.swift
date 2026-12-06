import SwiftUI

/// Horizontal carved track for stepped deltas (±2.5 kg, ±1 rep). Tap the right half for +1 step, the left half
/// for −1, or slide the stitched thumb: every 18pt of travel is one step and the thumb springs back to centre.
/// Horizontal on purpose: a vertical drag inside a scrolling deck would fight the scroll.
struct StepTrack: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let accessibilityName: String
    let accessibilityValueText: String
    let onStep: (Int) -> Void

    @State private var offset: CGFloat = 0
    @State private var applied = 0

    private let height: CGFloat = 34
    private let thumbWidth: CGFloat = 46
    private let stepDistance: CGFloat = 18

    var body: some View {
        GeometryReader { geo in
            let travel = max(0, (geo.size.width - thumbWidth) / 2 - 30)
            ZStack {
                Capsule().fill(palette.recessed.alpha(0).color)
                    .recessed(Capsule(), palette: palette)
                HStack {
                    Text("−").padding(.leading, 14)
                    Spacer()
                    Text("+").padding(.trailing, 14)
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(palette.inkPrimary.color)
                .accessibilityHidden(true)
                HardwareKnob(shape: Capsule())
                    .frame(width: thumbWidth, height: height - 8)
                    .overlay { CheckerDiamond(tone: palette.ctaInk, size: 11) }
                    .offset(x: offset)
            }
            .frame(height: height)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            // Exclusive: a slide that travels 8pt is a drag only; a tap counts only when the finger stays put.
            .gesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        offset = max(-travel, min(travel, value.translation.width))
                        let steps = Int((value.translation.width / stepDistance).rounded(.towardZero))
                        while applied != steps {
                            let dir = steps > applied ? 1 : -1
                            applied += dir
                            onStep(dir)
                            Haptics.tick()
                        }
                    }
                    .onEnded { _ in
                        applied = 0
                        withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6)) { offset = 0 }
                    }
                    .exclusively(before: SpatialTapGesture().onEnded { value in
                        onStep(value.location.x >= geo.size.width / 2 ? 1 : -1)
                        Haptics.tick()
                    })
            )
        }
        .frame(height: max(height, Metrics.minTarget))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityName)
        .accessibilityValue(accessibilityValueText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(1)
            case .decrement: onStep(-1)
            @unknown default: break
            }
        }
    }
}
