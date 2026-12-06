import SwiftUI

/// First launch: offers a plan before the tabs. Two explicit routes, ready-made presets or build your own, and
/// a way to skip. `onFinish` gets true when presets were saved.
struct PlanOnboarding: View {
    @Environment(\.palette) private var palette
    let onFinish: (Bool) -> Void

    @State private var survey: PresetSurvey.Mode?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    BiLabel(.yourPlan, style: .title, size: 26, alignment: .center)
                    Text("SET UP YOUR TRAINING DAYS")
                        .font(.display(11, weight: .semibold)).tracking(1.4)
                        .foregroundStyle(palette.inkMuted.color)
                }
                .frame(maxWidth: .infinity)
                LogoBorder()
                Text("A preset is one of your usual training days. Tap it when you get to the gym and the workout starts with your exercises, sets and reps lined up.")
                    .font(.system(size: 15)).foregroundStyle(palette.inkPrimary.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                route(number: "1", title: "Use ready-made presets",
                      detail: "Pick Push / Pull / Legs, Upper / Lower or Full Body. Three quick questions.",
                      symbol: "square.stack.3d.up", primary: true) { survey = .readyMade }
                route(number: "2", title: "Build my own",
                      detail: "Name the day, pick its muscle groups and exercises. Five quick questions.",
                      symbol: "hammer", primary: false) { survey = .custom(editing: nil) }
                StripeBand()
                Text("You can do both. More presets can be added any time from Clock In, and Quick Custom is always there for an odd day.")
                    .font(.system(size: 13)).foregroundStyle(palette.inkMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background(palette.canvas.color.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Skip for now") { Haptics.tick(); onFinish(false) }
                .buttonStyle(SoftPillStyle())
                .accessibilityHint("Opens the app without presets")
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
                .padding(.bottom, 10)
                .background(palette.canvas.color)
        }
        .sheet(item: $survey) { mode in
            PresetSurvey(mode: mode) { onFinish(true) }
        }
    }

    private func route(number: String, title: String, detail: String, symbol: String, primary: Bool,
                       action: @escaping () -> Void) -> some View {
        let ink = primary ? palette.ctaInk : palette.inkPrimary
        let content = HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("OPTION \(number)")
                    .font(.display(10, weight: .semibold)).tracking(1.6)
                    .foregroundStyle((primary ? palette.ctaInk.alpha(0.8) : palette.accent).color)
                Text(title.uppercased())
                    .font(.display(16, weight: .heavy)).tracking(1.2)
                    .foregroundStyle(ink.color)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail).font(.system(size: 14, weight: .medium))
                    .foregroundStyle((primary ? palette.ctaInk.alpha(0.85) : palette.inkMuted).color)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(ink.color)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 84)
        return Button {
            Haptics.tick()
            action()
        } label: {
            Group {
                if primary { content.heroCard(palette, padding: 16) } else { content.framedTile(palette, padding: 16) }
            }
            .contentShape(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
    }
}
