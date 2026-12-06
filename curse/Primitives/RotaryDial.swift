import SwiftUI

/// Recessed rotary rest timer. Drag around the dial to set the target (snaps to 5 s), tap the knob to start
/// or stop. Tick marks fill as rest elapses; past the target the dial shifts to the accent and, unless
/// Reduce Motion is on, breathes.
struct RotaryDial: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let targetSec: Int
    let startedAt: Date?
    let onTarget: (Int) -> Void
    let onToggle: () -> Void
    /// Rest-screen style: large mm:ss readout and a pigment play / pause button under it.
    var prominent = false

    static let maxSec = 300
    /// How often a stopped dial's timeline fires: in effect never, since nothing on it changes with time.
    private static let idleRefresh: TimeInterval = 3600
    private let tickCount = 60

    @State private var pulse = false

    var body: some View {
        // Once a second while resting; stopped, there's nothing to count, so the dial isn't redrawn.
        TimelineView(.periodic(from: .now, by: startedAt == nil ? Self.idleRefresh : 1)) { context in
            let elapsed = startedAt.map { max(0, Int(context.date.timeIntervalSince($0))) }
            dial(elapsed: elapsed)
        }
        .aspectRatio(1, contentMode: .fit)
        .task(id: TaskKey(startedAt: startedAt, target: targetSec)) {
            guard let startedAt else { return }
            let remaining = Double(targetSec) - Date().timeIntervalSince(startedAt)
            guard remaining > 0 else { return }
            try? await Task.sleep(for: .seconds(remaining))
            if !Task.isCancelled { Haptics.done() }
        }
    }

    private struct TaskKey: Hashable { let startedAt: Date?; let target: Int }

    @ViewBuilder
    private func dial(elapsed: Int?) -> some View {
        let running = elapsed != nil
        let over = (elapsed ?? 0) > targetSec
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let progress = running ? min(1, Double(elapsed ?? 0) / Double(max(1, targetSec))) : 0
            ZStack {
                Circle().fill(palette.recessed.alpha(0).color)
                    .recessed(Circle(), palette: palette, fill: running ? palette.dialWellActive : palette.recessed)
                if over {
                    Circle()
                        .strokeBorder(palette.activeThumb.color, lineWidth: 3)
                        .opacity(reduceMotion ? 0.9 : (pulse ? 0.95 : 0.25))
                        .padding(2)
                        .onAppear {
                            guard !reduceMotion else { return }
                            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true }
                        }
                        .onDisappear { pulse = false }
                }
                ticks(size: size, progress: progress, over: over, running: running)
                knob(size: size, elapsed: elapsed, over: over)
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 6).onChanged { value in
                    let dx = value.location.x - center.x
                    let dy = value.location.y - center.y
                    var angle = atan2(dx, -dy) * 180 / .pi
                    if angle < 0 { angle += 360 }
                    let raw = Int((angle / 360 * Double(Self.maxSec) / 5).rounded()) * 5
                    let snapped = min(Self.maxSec, max(15, raw))
                    guard abs(snapped - targetSec) < Self.maxSec / 2, snapped != targetSec else { return }
                    if snapped / 15 != targetSec / 15 { Haptics.tick() }
                    onTarget(snapped)
                }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rest timer")
        .accessibilityValue(accessibilityText(elapsed: elapsed))
        .accessibilityHint("Double-tap to \(running ? "stop" : "start"). Swipe up or down to change the target.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onToggle() }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onTarget(min(Self.maxSec, targetSec + 15))
            case .decrement: onTarget(max(15, targetSec - 15))
            @unknown default: break
            }
        }
    }

    private func ticks(size: CGFloat, progress: Double, over: Bool, running: Bool) -> some View {
        let lit = Int((progress * Double(tickCount)).rounded(.down))
        let targetTick = Int(Double(targetSec) / Double(Self.maxSec) * Double(tickCount))
        let count = tickCount
        let palette = palette
        // One drawing for all 60 ticks rather than 60 views, since the dial redraws every second while resting.
        return Canvas { context, canvasSize in
            context.translateBy(x: canvasSize.width / 2, y: canvasSize.height / 2)
            for i in 0..<count {
                let major = i % 5 == 0
                let isLit = running && (over || i < lit)
                let width: CGFloat = major || i == targetTick ? 2 : 1.2
                let height = i == targetTick ? size * 0.07 : (major ? size * 0.05 : size * 0.03)
                // Centred on a point 0.06 of the dial in from its rim, then turned into place about the centre.
                let tick = CGRect(x: -width / 2, y: -size / 2 + size * 0.06 - height / 2, width: width, height: height)
                var turned = context
                turned.rotate(by: .degrees(Double(i) / Double(count) * 360))
                turned.fill(Capsule().path(in: tick),
                            with: .color((isLit ? palette.activeThumb : palette.inkMuted.alpha(i == targetTick ? 1 : 0.55)).color))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func knob(size: CGFloat, elapsed: Int?, over: Bool) -> some View {
        let knobSize = size * (prominent ? 0.72 : 0.6)
        let angle = Double(targetSec) / Double(Self.maxSec) * 360
        let clock: (Int) -> String = { prominent ? String(format: "%02d:%02d", $0 / 60, $0 % 60) : Fmt.clock($0) }
        let readout: String = {
            guard let elapsed else { return clock(targetSec) }
            let remaining = targetSec - elapsed
            return remaining >= 0 ? clock(remaining) : "+" + clock(-remaining)
        }()
        return Button(action: onToggle) {
            ZStack {
                Circle().fill(palette.recessed.alpha(0).color)
                    .raised(Circle(), fill: palette.tile, palette: palette)
                Capsule()
                    .fill(palette.inkPrimary.color)
                    .frame(width: 2.5, height: knobSize * 0.12)
                    .offset(y: -knobSize / 2 + knobSize * 0.1)
                    .rotationEffect(.degrees(angle))
                if prominent {
                    VStack(spacing: knobSize * 0.06) {
                        Text(readout)
                            .font(.display(knobSize * 0.22, weight: .bold).monospacedDigit())
                            .foregroundStyle((over ? palette.accent : palette.inkPrimary).color)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                            .contentTransition(.numericText())
                        Image(systemName: elapsed == nil ? "play.fill" : "pause.fill")
                            .font(.system(size: knobSize * 0.09, weight: .bold))
                            .foregroundStyle(palette.ctaInk.color)
                            .frame(width: knobSize * 0.24, height: knobSize * 0.24)
                            .raised(Circle(), fill: palette.ctaFill, palette: palette)
                            .overlay(Circle().strokeBorder(palette.hardware.color, lineWidth: 1.5))
                    }
                    .padding(.top, knobSize * 0.1)
                } else {
                    VStack(spacing: 1) {
                        Text(readout)
                            .font(.system(size: knobSize * 0.24, weight: .semibold).monospacedDigit())
                            .foregroundStyle((over ? palette.accent : palette.inkPrimary).color)
                            .contentTransition(.numericText())
                        Text(elapsed == nil ? "TAP · REST" : (over ? "OVER" : "REST"))
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(palette.inkMuted.color)
                    }
                }
            }
            .frame(width: knobSize, height: knobSize)
        }
        .buttonStyle(.plain)
    }

    private func accessibilityText(elapsed: Int?) -> String {
        let target = "target \(Fmt.clock(targetSec))"
        guard let elapsed else { return target + ", stopped" }
        let remaining = targetSec - elapsed
        return remaining >= 0 ? "\(target), \(Fmt.clock(remaining)) left" : "\(target), \(Fmt.clock(-remaining)) over"
    }
}
