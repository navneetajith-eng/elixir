import SwiftUI

/// Horizontal recessed groove with a raised pill thumb that snaps to discrete stops (RIR 0 / 1 / 2 / 3+).
struct StopSlider<Value: Hashable>: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let stops: [Value]
    let label: (Value) -> String
    @Binding var selection: Value

    private let height: CGFloat = 34
    private let thumbWidth: CGFloat = 50

    var body: some View {
        GeometryReader { geo in
            let usable = geo.size.width - thumbWidth - 6
            let index = stops.firstIndex(of: selection) ?? 0
            let xFor = { (i: Int) -> CGFloat in 3 + usable * CGFloat(i) / CGFloat(max(1, stops.count - 1)) }
            ZStack(alignment: .topLeading) {
                Capsule().fill(palette.recessed.alpha(0).color)
                    .frame(height: height)
                    .recessed(Capsule(), palette: palette)
                Capsule()
                    .fill(palette.recessed.alpha(0).color)
                    .frame(width: thumbWidth, height: height - 8)
                    .raised(Capsule(), fill: palette.activeThumb, palette: palette)
                    .offset(x: xFor(index), y: 4)
                ForEach(Array(stops.enumerated()), id: \.offset) { i, stop in
                    Text(label(stop))
                        .font(.system(size: 13, weight: stop == selection ? .bold : .medium).monospacedDigit())
                        .foregroundStyle((stop == selection ? palette.inkPrimary : palette.inkMuted).color)
                        .frame(width: thumbWidth)
                        .offset(x: xFor(i), y: height + 6)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                let fraction = (value.location.x - thumbWidth / 2) / max(1, usable)
                let i = min(stops.count - 1, max(0, Int((fraction * CGFloat(stops.count - 1)).rounded())))
                select(stops[i])
            })
        }
        .frame(height: height + 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(label(selection))
        .accessibilityAdjustableAction { direction in
            guard let i = stops.firstIndex(of: selection) else { return }
            switch direction {
            case .increment: if i + 1 < stops.count { select(stops[i + 1]) }
            case .decrement: if i > 0 { select(stops[i - 1]) }
            @unknown default: break
            }
        }
    }

    private func select(_ value: Value) {
        guard value != selection else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.8)) { selection = value }
        Haptics.tick()
    }
}

/// Vertical recessed groove for stepped deltas. Tap the top half for +1 step, bottom half for −1,
/// or drag the raised thumb: every 18pt of travel is one step. The thumb springs back to centre.
struct DeltaGroove: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let accessibilityName: String
    let accessibilityValueText: String
    let onStep: (Int) -> Void

    @State private var offset: CGFloat = 0
    @State private var applied = 0

    private let grooveWidth: CGFloat = 30
    private let travel: CGFloat = 40
    private let stepDistance: CGFloat = 18

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Capsule().fill(palette.recessed.alpha(0).color)
                    .frame(width: grooveWidth)
                    .recessed(Capsule(), palette: palette)
                VStack {
                    Text("+").padding(.top, 6)
                    Spacer()
                    Text("−").padding(.bottom, 6)
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.inkMuted.color)
                .accessibilityHidden(true)
                Capsule().fill(palette.recessed.alpha(0).color)
                    .frame(width: grooveWidth - 8, height: 40)
                    .raised(Capsule(), fill: palette.activeThumb, palette: palette)
                    .offset(y: offset)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        offset = max(-travel, min(travel, value.translation.height))
                        let steps = Int((-value.translation.height / stepDistance).rounded(.towardZero))
                        while applied != steps {
                            let dir = steps > applied ? 1 : -1
                            applied += dir
                            onStep(dir)
                            Haptics.tick()
                        }
                    }
                    .onEnded { value in
                        if abs(value.translation.height) < 4 && applied == 0 {
                            onStep(value.location.y < geo.size.height / 2 ? 1 : -1)
                            Haptics.tick()
                        }
                        applied = 0
                        withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6)) { offset = 0 }
                    }
            )
        }
        .frame(width: Metrics.minTarget)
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
