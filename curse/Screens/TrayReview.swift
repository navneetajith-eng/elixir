import SwiftUI

/// The tray before it is logged (scan flow, the "Quiet" take): what the day comes to after it, as the woven band
/// with the tray's share bracketed in gold; protein, carbs and fat as tiny threads; each food with a stepper; and the
/// meal and the Log button pinned at the foot. The ground stays plain and maroon is kept for the Log button, so the
/// band is the one rich thing on screen.
struct TrayReview: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("calorieGoal") private var goalKcal = NutritionGoal.defaultKcal
    @Binding var tray: FoodTray
    @Binding var meal: Meal
    let day: Date
    /// Called once the whole tray is logged.
    let onLogged: () -> Void
    /// False lays the screen out at its full height, for previews and snapshots.
    var scrolls = true
    /// Where the back button returns to, as VoiceOver says it: "Back to scanning".
    var backTo = "scanning"
    @State private var problem: String?
    /// The food being renamed, and the name typed so far.
    @State private var renaming: UUID?
    @State private var newName = ""

    /// The ink of a well: two steps lighter than the ground in dark mode, two darker in light (DESIGN_LANGUAGE.md 2).
    private var well: RGBA { palette.logoNeedsEdge ? palette.tile : palette.recessed }

    var body: some View {
        let today = FoodDay(entries: store.foodEntries(on: day))
        let goal = NutritionGoal(kcal: goalKcal)
        let budget = goal.kcal + store.workoutBurn(on: day)
        let content = VStack(alignment: .leading, spacing: 0) {
            summary(before: today.kcal, budget: budget)
                .padding(.top, 10)
            macros(today: today, goal: goal)
                .padding(.top, 22)
            Hairline().padding(.top, 18).padding(.bottom, 4)
            items
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 12)

        VStack(spacing: 0) {
            header
            if scrolls {
                ScrollView { content }
                    .scrollIndicators(.hidden)
            } else {
                content
                Spacer(minLength: 0)
            }
            footer
        }
        .background(palette.canvas.color.ignoresSafeArea())
        .onChange(of: tray) { _, _ in problem = nil }
        .alert("Name this food", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
                .textInputAutocapitalization(.sentences)
            Button("Save") {
                if let renaming {
                    let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    tray.rename(id: renaming, to: String(name.prefix(FoodEntry.maxNameLength)))
                }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary.color)
                    .frame(width: Metrics.minTarget, height: Metrics.minTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to \(backTo)")
            Spacer(minLength: 8)
            VStack(spacing: 3) {
                Text(Lexicon.yourTray.english.uppercased())
                    .font(.display(12, weight: .semibold)).tracking(1.9)
                    .foregroundStyle(palette.inkPrimary.color)
                    .accessibilityAddTraits(.isHeader)
                Text(Lexicon.yourTray.arabic)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.hardwareInk.color)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 8)
            Color.clear.frame(width: Metrics.minTarget, height: Metrics.minTarget)
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
    }

    // MARK: Summary

    /// The day after this tray: the total, what's left, and the band with the tray's share marked.
    private func summary(before: Int, budget: Int) -> some View {
        let after = before + tray.kcal
        let left = budget - after
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .total) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("AFTER THIS TRAY")
                        .font(.display(11, weight: .semibold)).tracking(1.6)
                        .foregroundStyle(palette.inkMuted.color)
                    Text(after.formatted())
                        .font(.display(46, weight: .bold).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary.color)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .alignmentGuide(.total) { $0[.lastTextBaseline] }
                    Text("of \(budget.formatted()) kcal")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.inkMuted.color)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(abs(left).formatted())
                        .font(.display(28, weight: .bold).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary.color)
                        .alignmentGuide(.total) { $0[.lastTextBaseline] }
                    Text(left >= 0 ? "LEFT" : "OVER")
                        .font(.display(11, weight: .semibold)).tracking(1.6)
                        .foregroundStyle(palette.inkMuted.color)
                }
            }
            // The calories term, whole, set large behind the numbers and running off the leading edge.
            .background(alignment: .topTrailing) {
                ScriptLettering(text: Lexicon.calories.arabic, size: 92, tone: palette.tile)
                    .offset(x: 6, y: -10)
            }
            bandBlock(before: before, after: after, budget: budget)
                .padding(.top, 16)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("After this tray: \(after) of \(budget) kilocalories")
        .accessibilityValue("\(left >= 0 ? "\(left) left" : "\(-left) over"). The tray adds \(tray.kcal).")
    }

    /// The woven band to the day's total after the tray, with the tray's own stretch bracketed above it and the
    /// goal marked as on the Food screen: a star over the band and a gold tick across it.
    private func bandBlock(before: Int, after: Int, budget: Int) -> some View {
        let end = FoodMath.band(eaten: after, budget: budget)
        let start = after > 0 ? end.eaten * Double(before) / Double(after) : 0
        let star: CGFloat = 13
        return VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geo in
                let width = geo.size.width
                let x0 = (width * start).rounded(), x1 = (width * end.eaten).rounded()
                let labelWidth: CGFloat = 56
                let centre = min(max((x0 + x1) / 2, labelWidth / 2), width - labelWidth / 2)
                ZStack(alignment: .topLeading) {
                    if tray.kcal > 0 {
                        Text("+\(tray.kcal.formatted())")
                            .font(.display(11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(palette.hardwareInk.color)
                            .frame(width: labelWidth)
                            .offset(x: centre - labelWidth / 2)
                        Path { path in
                            path.move(to: CGPoint(x: x0 + 0.5, y: 28))
                            path.addLine(to: CGPoint(x: x0 + 0.5, y: 21.5))
                            path.addLine(to: CGPoint(x: max(x0, x1 - 0.5), y: 21.5))
                            path.addLine(to: CGPoint(x: max(x0, x1 - 0.5), y: 28))
                        }
                        .stroke(palette.hardware.color, lineWidth: 1)
                    }
                    TatreezStarMark(tone: palette.hardware, size: star, stitched: false)
                        .frame(width: star, height: star)
                        .offset(x: width * end.goal - star / 2, y: 28 - star)
                }
            }
            .frame(height: 28)
            WovenProgressBand(woven: end.eaten, onCanvas: true)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.4), value: end.eaten)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Rectangle().fill(palette.hardware.color)
                            .frame(width: 1)
                            .offset(x: geo.size.width * end.goal - 0.5)
                    }
                }
        }
        .accessibilityHidden(true)
    }

    // MARK: Macros

    private func macros(today: FoodDay, goal: NutritionGoal) -> some View {
        // Each thread is one of the logo's hues in two shades: the hue, and the hue moved towards the mode's light
        // end. Dark navy, mid maroon and light gold stay apart in greyscale too.
        let light = palette.logoNeedsEdge ? palette.inkPrimary : palette.canvas
        let ink = palette.inkPrimary
        return VStack(spacing: 10) {
            threadRow(.protein, grams: today.protein + tray.protein, goal: goal.protein, tone: ink,
                      shade: ink.mixed(with: palette.canvas, palette.logoNeedsEdge ? 0.15 : 0.25))
            threadRow(.carbs, grams: today.carbs + tray.carbs, goal: goal.carbs, tone: palette.ctaFill,
                      shade: palette.ctaFill.mixed(with: light, 0.45))
            threadRow(.fat, grams: today.fat + tray.fat, goal: goal.fat, tone: palette.hardware,
                      shade: palette.hardware.mixed(with: light, 0.3))
        }
    }

    private func threadRow(_ term: Lexicon, grams: Double, goal: Int, tone: RGBA, shade: RGBA) -> some View {
        let eaten = Int(grams.rounded())
        let share = grams / Double(max(goal, 1))
        return HStack(spacing: 12) {
            Text(term.english)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.inkPrimary.color)
                .frame(width: 58, alignment: .leading)
            MacroThread(fraction: share, tone: tone, shade: shade, bare: palette.inkPrimary, ground: palette.canvas)
                .frame(maxWidth: .infinity)
                // Over the goal the whole thread is what was eaten, and a gold tick marks where the goal fell.
                .overlay(alignment: .leading) {
                    if share > 1 {
                        GeometryReader { geo in
                            Rectangle().fill(palette.hardware.color)
                                .frame(width: 1, height: geo.size.height + 4)
                                .offset(x: (geo.size.width / share).rounded() - 0.5, y: -2)
                        }
                    }
                }
            (Text("\(eaten)").font(.system(size: 13, weight: .bold).monospacedDigit())
                .foregroundStyle(palette.inkPrimary.color)
             + Text(" / \(goal) g").font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(palette.inkMuted.color))
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 84, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(term.english) after this tray: \(eaten) of \(goal) grams")
    }

    // MARK: Items

    @ViewBuilder
    private var items: some View {
        if tray.isEmpty {
            Text("Nothing on the tray. Go back and add a food.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.inkMuted.color)
                .padding(.vertical, 18)
        } else {
            VStack(spacing: 0) {
                ForEach(tray.items) { item in
                    if item.id != tray.items.first?.id { Hairline() }
                    row(item)
                }
            }
        }
    }

    private func row(_ item: TrayItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                // A label read without a product name arrives unnamed; tapping the name renames any food.
                Button {
                    newName = item.name
                    renaming = item.id
                } label: {
                    Text(item.name.isEmpty ? "Name this food" : item.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle((item.name.isEmpty ? palette.accent : palette.inkPrimary).color)
                        .lineLimit(1)
                        .frame(minHeight: 22, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.name.isEmpty ? "Unnamed food" : item.name)
                .accessibilityHint("Renames this food")
                Text(Self.detail(item))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(palette.inkMuted.color)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            stepper(item)
        }
        .frame(minHeight: 62)
    }

    /// "1 pot · 170 g · 160 kcal", or "100 g · 94 kcal" for food weighed loose.
    static func detail(_ item: TrayItem) -> String {
        let kcal = "\(item.draft.kcal) kcal"
        guard let serving = item.serving else { return "\(Fmt.weight(item.grams)) g · \(kcal)" }
        let unit = item.count == 1 ? serving.name : serving.name + "s"
        return "\(Fmt.weight(item.count)) \(unit) · \(Fmt.weight(item.grams.rounded())) g · \(kcal)"
    }

    private static func amount(_ item: TrayItem) -> String {
        item.serving == nil ? "\(Fmt.weight(item.count)) g" : Fmt.weight(item.count)
    }

    /// Less, the amount, more. At the least amount, "less" takes the food off the tray instead.
    private func stepper(_ item: TrayItem) -> some View {
        let removes = !item.canStepDown
        return HStack(spacing: 0) {
            stepButton(removes ? "trash" : "minus") { step(item, up: false) }
            Text(Self.amount(item))
                .font(.system(size: 15, weight: .bold).monospacedDigit())
                .foregroundStyle(palette.inkPrimary.color)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 36)
            stepButton("plus") { step(item, up: true) }
        }
        .background(Capsule().fill(well.color))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Amount of \(item.name)")
        .accessibilityValue(Self.amount(item))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(item, up: true)
            case .decrement: if item.canStepDown { step(item, up: false) }
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Remove from tray") {
            tray.remove(id: item.id)
        }
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.tick()
        } label: {
            Image(systemName: symbol).font(.system(size: 14, weight: .bold))
                .foregroundStyle(palette.inkPrimary.color)
                .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func step(_ item: TrayItem, up: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            if !up && !item.canStepDown {
                tray.remove(id: item.id)
            } else {
                tray.step(id: item.id, up: up)
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        let count = tray.items.count
        let title = "Log \(count) \(count == 1 ? "item" : "items") · \(tray.kcal.formatted()) kcal"
        return VStack(spacing: 12) {
            if let problem {
                Text(problem)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accent.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            MealSegments(selection: $meal)
            Button(action: log) {
                Text(title).frame(maxWidth: .infinity)
            }
            .buttonStyle(FlatPillStyle())
            .disabled(tray.isEmpty)
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(palette.canvas.color)
    }

    private func log() {
        if store.logTray(tray, meal: meal, on: day) {
            Haptics.done()
            onLogged()
        } else {
            problem = tray.drafts.compactMap(\.problem).first ?? "This tray can't be logged."
            Haptics.tick()
        }
    }
}

/// The four meals as one segmented well, the chosen one raised.
struct MealSegments: View {
    @Environment(\.palette) private var palette
    @Binding var selection: Meal

    var body: some View {
        // The tile, not the recessed well, so the muted names keep 4.5:1 in light mode too.
        let well = palette.tile
        let raised = palette.logoNeedsEdge ? palette.frameSoft : palette.canvas
        HStack(spacing: 2) {
            ForEach(Meal.allCases) { meal in
                let selected = meal == selection
                Button {
                    selection = meal
                    Haptics.tick()
                } label: {
                    Text(meal.term.english)
                        .font(.system(size: 13, weight: selected ? .bold : .semibold))
                        .foregroundStyle((selected ? palette.inkPrimary : palette.inkMuted).color)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTarget)
                        .background {
                            if selected {
                                Capsule().fill(raised.color)
                                    .shadow(color: palette.shadow.color, radius: 2, x: 0, y: 1)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(well.color))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Meal")
    }
}

/// The scan flow's main button: a flat maroon pill with no bevel, edged in gold where maroon alone sinks into the
/// ground (charcoal).
struct FlatPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FlatPillBody(configuration: configuration)
    }
}

private struct FlatPillBody: View {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration

    var body: some View {
        let rimmed = isEnabled && RGBA.contrast(palette.ctaFill, palette.canvas) < 3
        configuration.label
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle((isEnabled ? palette.ctaInk : palette.inkMuted).color)
            .padding(.horizontal, 18)
            .frame(minHeight: 52)
            .background(Capsule().fill((isEnabled ? palette.ctaFill : palette.tile).color))
            .overlay {
                if rimmed { Capsule().strokeBorder(palette.hardware.color, lineWidth: 1) }
            }
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private extension VerticalAlignment {
    /// The baseline of the two big numbers, so the total and what's left sit on one line.
    enum Total: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.lastTextBaseline] }
    }

    static let total = VerticalAlignment(Total.self)
}
