import SwiftUI

/// Food in the Script style (option B, "Woven bar"): a navy card whose sadu band weaves itself as the day's
/// calories add up, the ways to log a food, the macros as cross stitches on a plaited tile, and the four meals as
/// tiles. The screen ground stays plain; every pattern is attached to a card (DESIGN_LANGUAGE.md).
struct FoodView: View {
    private enum Sheet: Identifiable {
        case add(Meal, FoodSource)
        case meal(Meal)
        case search
        case recent
        case goal

        var id: String {
            switch self {
            case .add(let meal, let source): "add-\(meal.rawValue)-\(source.rawValue)"
            case .meal(let meal): "meal-\(meal.rawValue)"
            case .search: "search"
            case .recent: "recent"
            case .goal: "goal"
            }
        }
    }

    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("calorieGoal") private var goalKcal = NutritionGoal.defaultKcal
    @State private var day = Date()
    @State private var sheet: Sheet?
    @State private var scanning = false
    /// False lays the whole screen out at its full height, for previews and snapshots.
    var scrolls = true

    private let calendar = Calendar.training

    private var isToday: Bool { calendar.isDateInToday(day) }
    /// The meal a food logged right now most likely belongs to; on a past day, the one still empty, else snacks.
    private var likelyMeal: Meal {
        if isToday { return Meal.suggested(forHour: calendar.component(.hour, from: Date())) }
        let totals = FoodDay(entries: store.foodEntries(on: day)).byMeal
        return Meal.allCases.first { totals[$0] == nil } ?? .snacks
    }

    var body: some View {
        let entries = store.foodEntries(on: day)
        let totals = FoodDay(entries: entries)
        let goal = NutritionGoal(kcal: goalKcal)
        let content = VStack(spacing: 14) {
            header
            heroCard(totals: totals, goal: goal)
            actionRow
            macrosCard(totals: totals, goal: goal)
            mealGrid(entries: entries, totals: totals)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 20)
        Group {
            if scrolls {
                ScrollView { content }.scrollIndicators(.hidden)
            } else {
                content
            }
        }
        .background(palette.canvas.color.ignoresSafeArea())
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .add(let meal, let source):
                AddFoodSheet(meal: meal, day: day, source: source)
            case .meal(let meal):
                MealSheet(meal: meal, day: day)
            case .search:
                FoodSearchFlow(day: day, meal: likelyMeal)
            case .recent:
                RecentFoodsSheet(day: day, meal: likelyMeal)
            case .goal:
                NumericKeypad(title: "Daily calories", unitLabel: "kcal", initial: Double(goal.kcal), allowsDecimal: false,
                              range: Double(NutritionGoal.kcalRange.lowerBound)...Double(NutritionGoal.kcalRange.upperBound)) {
                    goalKcal = NutritionGoal(kcal: Int($0)).kcal
                    Haptics.done()
                }
            }
        }
        .fullScreenCover(isPresented: $scanning) {
            ScanFlow(day: day, meal: likelyMeal)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            BiLabel(.food, style: .title, size: 28)
            Spacer(minLength: 8)
            dayStepper
        }
    }

    private var dayStepper: some View {
        let label: String = {
            if isToday { return "Today" }
            if calendar.isDateInYesterday(day) { return "Yesterday" }
            return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }()
        return HStack(spacing: 0) {
            stepButton("chevron.left", label: "Previous day") { shiftDay(-1) }
            Text(label.uppercased())
                .font(.display(11, weight: .semibold)).tracking(1)
                .foregroundStyle(palette.inkPrimary.color)
                .lineLimit(1)
                .accessibilityHidden(true)
            stepButton("chevron.right", label: "Next day") { shiftDay(1) }
                .opacity(isToday ? 0 : 1)
                .allowsHitTesting(!isToday)
                .accessibilityHidden(isToday)
        }
        .padding(.horizontal, 2)
        // A well is two steps lighter than the ground in dark mode (DESIGN_LANGUAGE.md, section 2), like the tiles.
        .background(Capsule().fill((palette.logoNeedsEdge ? palette.tile : palette.recessed).color))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Showing \(label)")
    }

    private func stepButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.tick()
        } label: {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold))
                .foregroundStyle(palette.inkPrimary.color)
                .frame(width: 36, height: Metrics.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func shiftDay(_ days: Int) {
        guard let next = calendar.date(byAdding: .day, value: days, to: day) else { return }
        day = min(next, Date())
    }

    // MARK: Hero

    private func heroCard(totals: FoodDay, goal: NutritionGoal) -> some View {
        let burn = store.workoutBurn(on: day)
        let budget = goal.kcal + burn
        let left = budget - totals.kcal
        let band = FoodMath.band(eaten: totals.kcal, budget: budget)
        let ink = palette.deepInk
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        return Button { sheet = .goal } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isToday ? "EATEN TODAY" : "EATEN")
                            .font(.display(11, weight: .semibold)).tracking(1.4)
                            .foregroundStyle(palette.hardware.color)
                        Text(totals.kcal.formatted())
                            .font(.display(40, weight: .bold).monospacedDigit())
                            .foregroundStyle(ink.color)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text("OF \(budget.formatted()) KCAL")
                            .font(.display(11, weight: .semibold)).tracking(1)
                            .foregroundStyle(ink.alpha(0.75).color)
                        if burn > 0 {
                            Text("\(goal.kcal.formatted()) GOAL + \(burn.formatted()) WORKOUT")
                                .font(.display(11, weight: .semibold)).tracking(1)
                                .foregroundStyle(ink.alpha(0.75).color)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(abs(left).formatted())
                            .font(.display(26, weight: .bold).monospacedDigit())
                            .foregroundStyle(palette.hardware.color)
                        Text(left >= 0 ? "LEFT" : "OVER")
                            .font(.display(11, weight: .semibold)).tracking(1.4)
                            .foregroundStyle(palette.hardware.color)
                    }
                }
                bandBlock(eaten: band.eaten, goal: band.goal, budget: budget)
            }
            .padding(.horizontal, Metrics.tilePadding + 4)
            .padding(.top, Metrics.tilePadding + 9)
            .padding(.bottom, Metrics.tilePadding + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    palette.deepFill.color
                    KeffiyehNet(ink: ink.alpha(0.05), ground: palette.deepFill, mesh: 14)
                    Color.clear.overlay(alignment: .topTrailing) {
                        ScriptLettering(text: Lexicon.calories.headWord, size: 84, tone: ink.alpha(0.06))
                            .padding(.trailing, 16)
                            .offset(y: -8)
                    }
                    VStack(spacing: 0) {
                        TalliBraid(height: 5)
                        Spacer(minLength: 0)
                    }
                }
                .clipShape(shape)
                .shadow(color: palette.shadow.color, radius: palette.shadowRadius, x: 2, y: 4)
            }
            .overlay { shape.stroke(palette.hardware.color, lineWidth: 3).clipShape(shape) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calories: \(totals.kcal) eaten of \(budget)")
        .accessibilityValue(left >= 0 ? "\(left) left" : "\(-left) over")
        .accessibilityHint("Sets your daily calorie goal")
    }

    /// The woven band, with the day's budget marked in one gold column: a star over the band, a tick across it and
    /// the number under it.
    private func bandBlock(eaten: Double, goal: Double, budget: Int) -> some View {
        let star: CGFloat = 13
        return VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                TatreezStarMark(tone: palette.hardware, size: star, stitched: false)
                    .offset(x: geo.size.width * goal - star / 2)
            }
            .frame(height: star)
            WovenProgressBand(woven: eaten)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: eaten)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Rectangle().fill(palette.hardware.color)
                            .frame(width: 1)
                            .offset(x: geo.size.width * goal - 0.5)
                    }
                }
            GeometryReader { geo in
                Text(budget.formatted())
                    .font(.display(11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.hardware.color)
                    .fixedSize()
                    .frame(width: 60)
                    .offset(x: geo.size.width * goal - 30)
            }
            .frame(height: 14)
        }
    }

    // MARK: Actions

    private var actionRow: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return HStack(spacing: 10) {
            Button {
                scanning = true
                Haptics.tick()
            } label: {
                Label("Scan", systemImage: "barcode.viewfinder")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.ctaInk.color)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(shape.fill(palette.ctaFill.color))
                    .talliTopped(shape)
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Adds a food to \(likelyMeal.term.english)")
            secondaryAction("Search", symbol: "magnifyingglass", hint: "Finds a food by name") {
                sheet = .search
            }
            secondaryAction("Recent", symbol: "clock.arrow.circlepath", hint: "Log a food you had before") {
                sheet = .recent
            }
        }
    }

    private func secondaryAction(_ title: String, symbol: String, hint: String,
                                 action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            action()
            Haptics.tick()
        } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 14, weight: .semibold))
                .labelStyle(.titleAndIcon)
                .foregroundStyle(palette.inkPrimary.color)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 100, height: 56)
                .raised(shape, fill: palette.tile, palette: palette)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityHint(hint)
    }

    // MARK: Macros

    private func macrosCard(totals: FoodDay, goal: NutritionGoal) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            BiLabel(.macros)
            // Protein in ink, carbs in maroon (in dark mode a maroon under arm beneath an ink one, as maroon alone
            // sinks into the charcoal tile), fat in gold.
            macroRow(.protein, grams: totals.protein, goal: goal.protein, tone: palette.inkPrimary)
            macroRow(.carbs, grams: totals.carbs, goal: goal.carbs,
                     tone: palette.logoNeedsEdge ? palette.inkPrimary : palette.ctaFill, under: palette.ctaFill)
            macroRow(.fat, grams: totals.fat, goal: goal.fat, tone: palette.pigment(at: 2))
        }
        .plaitedTile(palette, padding: Metrics.tilePadding + 2)
    }

    private func macroRow(_ term: Lexicon, grams: Double, goal: Int, tone: RGBA, under: RGBA? = nil) -> some View {
        let eaten = Int(grams.rounded())
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(term.english).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary.color)
                Spacer()
                Text("\(eaten)").font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary.color)
                    + Text(" / \(goal) g").font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.inkMuted.color)
            }
            CrossStitchBar(fraction: grams / Double(max(goal, 1)), tone: tone, under: under,
                           blank: palette.inkMuted.alpha(0.45))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(term.english): \(eaten) of \(goal) grams")
    }

    // MARK: Meals

    /// Each pale meal tile's hem, so no two neighbours share one. Dinner is framed and takes the corner ribbon.
    private static func hem(for meal: Meal) -> HemAccent {
        switch meal {
        case .breakfast: .net
        case .lunch: .teeth
        case .snacks, .dinner: .interlock
        }
    }

    private func mealGrid(entries: [FoodEntry], totals: FoodDay) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                mealTile(.breakfast, entries: entries, totals: totals)
                mealTile(.lunch, entries: entries, totals: totals)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                mealTile(.snacks, entries: entries, totals: totals)
                mealTile(.dinner, entries: entries, totals: totals)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func mealTile(_ meal: Meal, entries: [FoodEntry], totals: FoodDay) -> some View {
        let kcal = totals.byMeal[meal]
        let foods = entries.filter { $0.meal == meal }
        let content = VStack(alignment: .leading, spacing: 3) {
            Text(meal.term.english.uppercased())
                .font(.display(11, weight: .semibold)).tracking(1.2)
                .foregroundStyle(palette.inkPrimary.color)
            if let kcal {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(kcal.formatted()).font(.display(22, weight: .bold).monospacedDigit())
                    Text("KCAL").font(.display(10, weight: .semibold)).tracking(0.8)
                }
                .foregroundStyle(palette.inkPrimary.color)
                Text(foods.map(\.name).joined(separator: ", "))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkMuted.color)
                    .lineLimit(1)
            } else {
                Label("Add", systemImage: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(palette.accent.color)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

        Button {
            sheet = kcal == nil ? .add(meal, .manual) : .meal(meal)
            Haptics.tick()
        } label: {
            switch meal {
            case .dinner:
                // The corner ribbon takes the tile's trailing foot, so the letter sits on the leading side, on the
                // label's margin and clear of the inner frame.
                content
                    .frame(minHeight: 78, alignment: .topLeading)
                    .background(alignment: .bottomLeading) {
                        ScriptLettering(text: meal.term.initial, size: 60, tone: palette.hardware.alpha(0.2))
                            .offset(y: 4)
                    }
                    .framedTile(palette)
                    .cornerRibbon()
            default:
                content
                    .frame(minHeight: 60, alignment: .topLeading)
                    .lettered(meal.term.initial, palette: palette, size: 56, rise: 0.12)
                    .hemmedTile(palette, accent: Self.hem(for: meal), clearance: 6)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(meal.term.english)
        .accessibilityValue(kcal.map { "\($0) kilocalories: \(foods.map(\.name).formatted(.list(type: .and)))" } ?? "Nothing logged")
        .accessibilityHint(kcal == nil ? "Adds a food" : "Shows what you logged")
    }
}

// MARK: - Add food

/// Logs a food by hand: its name, calories and macros, and the meal it belongs to.
struct AddFoodSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var meal: Meal
    let day: Date
    let source: FoodSource
    /// Called once the food is logged, in place of closing this sheet; for a flow that closes as a whole.
    private let onLogged: (() -> Void)?

    @State private var name: String
    @State private var kcal: String
    @State private var protein: String
    @State private var carbs: String
    @State private var fat: String
    @State private var problem: String?
    @FocusState private var focused: Field?

    private enum Field { case name, kcal, protein, carbs, fat }

    init(meal: Meal, day: Date, source: FoodSource, prefill: FoodEntry? = nil, name: String = "",
         onLogged: (() -> Void)? = nil) {
        _meal = State(initialValue: meal)
        self.day = day
        self.source = source
        self.onLogged = onLogged
        _name = State(initialValue: prefill?.name ?? name)
        _kcal = State(initialValue: prefill.map { String($0.kcal) } ?? "")
        _protein = State(initialValue: prefill.map { Fmt.weight($0.protein) } ?? "")
        _carbs = State(initialValue: prefill.map { Fmt.weight($0.carbs) } ?? "")
        _fat = State(initialValue: prefill.map { Fmt.weight($0.fat) } ?? "")
    }

    private var draft: FoodDraft {
        let grams = { (text: String) in Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        return FoodDraft(name: name, kcal: Int(kcal) ?? -1, protein: grams(protein), carbs: grams(carbs),
                         fat: grams(fat), source: .manual)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BiLabel(.food, style: .title, size: 22, english: "Add food")
                field("Name", text: $name, placeholder: "Greek yogurt", field: .name, keyboard: .default)
                field("Calories", text: $kcal, placeholder: "160", unit: "kcal", field: .kcal, keyboard: .numberPad)
                HStack(spacing: 10) {
                    field("Protein", text: $protein, placeholder: "0", unit: "g", field: .protein, keyboard: .decimalPad)
                    field("Carbs", text: $carbs, placeholder: "0", unit: "g", field: .carbs, keyboard: .decimalPad)
                    field("Fat", text: $fat, placeholder: "0", unit: "g", field: .fat, keyboard: .decimalPad)
                }
                VStack(alignment: .leading, spacing: 6) {
                    MicroLabel("MEAL")
                    MealPicker(selection: $meal)
                }
                if let problem {
                    Text(problem).font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accent.color)
                }
                Button {
                    if let issue = draft.problem {
                        problem = issue
                        Haptics.tick()
                    } else if store.logFood(draft, meal: meal, on: day) {
                        Haptics.done()
                        if let onLogged { onLogged() } else { dismiss() }
                    }
                } label: {
                    Text(draft.kcal >= 0 ? "Log to \(meal.term.english) · \(draft.kcal) kcal" : "Log to \(meal.term.english)")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryPillStyle())
                .talliTopped(Capsule())
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.large])
        .presentationBackground(palette.canvas.color)
        .onChange(of: draft) { _, _ in problem = nil }
        .onAppear { focused = name.isEmpty ? .name : kcal.isEmpty ? .kcal : nil }
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String, unit: String? = nil, field: Field,
                       keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            MicroLabel(title.uppercased())
            HStack(spacing: 6) {
                TextField(title, text: text, prompt: Text(placeholder).foregroundStyle(palette.inkMuted.color))
                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary.color)
                    .keyboardType(keyboard)
                    .textInputAutocapitalization(field == .name ? .sentences : .never)
                    .focused($focused, equals: field)
                    .accessibilityLabel(title)
                if let unit {
                    Text(unit).font(.system(size: 13, weight: .medium)).foregroundStyle(palette.inkMuted.color)
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .recessed(RoundedRectangle(cornerRadius: 12, style: .continuous), palette: palette)
        }
    }
}

/// The four meals as chips, the chosen one filled.
struct MealPicker: View {
    @Binding var selection: Meal

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Meal.allCases) { meal in
                Button(meal.term.english) {
                    selection = meal
                    Haptics.tick()
                }
                .buttonStyle(SoftPillStyle(selected: selection == meal, compact: true, tight: true))
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(selection == meal ? .isSelected : [])
            }
        }
    }
}

// MARK: - One meal

/// What was logged for one meal on one day, with a way to remove an entry or add another.
struct MealSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    let meal: Meal
    let day: Date
    @State private var adding = false
    @State private var deleting: FoodEntry?

    var body: some View {
        let foods = store.foodEntries(on: day).filter { $0.meal == meal }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    BiLabel(meal.term, style: .title, size: 22)
                    Spacer()
                    Text("\(foods.reduce(0) { $0 + $1.kcal }.formatted()) KCAL")
                        .font(.display(13, weight: .bold).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary.color)
                }
                VStack(spacing: 0) {
                    ForEach(foods) { food in
                        if food.id != foods.first?.id { Hairline() }
                        foodRow(food)
                    }
                }
                .framedTile(palette, padding: 12)
                Button { adding = true } label: {
                    Label("Add to \(meal.term.english)", systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryPillStyle())
                .talliTopped(Capsule())
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
        .presentationBackground(palette.canvas.color)
        .sheet(isPresented: $adding) { AddFoodSheet(meal: meal, day: day, source: .manual) }
        .confirmSheet("Remove this food?", item: $deleting, confirm: { "Remove \($0.name)" }) { food in
            store.deleteFood(id: food.id)
        }
    }

    private func foodRow(_ food: FoodEntry) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name).font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary.color)
                Text("P \(Fmt.weight(food.protein)) · C \(Fmt.weight(food.carbs)) · F \(Fmt.weight(food.fat)) g")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(palette.inkMuted.color)
            }
            Spacer(minLength: 8)
            Text(food.kcal.formatted()).font(.system(size: 15, weight: .bold).monospacedDigit())
                .foregroundStyle(palette.inkPrimary.color)
            Button { deleting = food } label: {
                Image(systemName: "trash").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.inkMuted.color)
                    .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(food.name)")
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Recent

/// Foods logged before, newest first: one tap logs one again.
struct RecentFoodsSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let day: Date
    @State var meal: Meal

    var body: some View {
        let recent = store.recentFoods()
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BiLabel(.food, style: .title, size: 22, english: "Recent")
                VStack(alignment: .leading, spacing: 6) {
                    MicroLabel("LOG TO")
                    MealPicker(selection: $meal)
                }
                if recent.isEmpty {
                    Text("Foods you log show up here, so the ones you eat often take one tap.")
                        .font(.system(size: 14)).foregroundStyle(palette.inkMuted.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .framedTile(palette, padding: 14)
                } else {
                    VStack(spacing: 0) {
                        ForEach(recent) { food in
                            if food.id != recent.first?.id { Hairline() }
                            Button {
                                let draft = FoodDraft(name: food.name, kcal: food.kcal, protein: food.protein,
                                                      carbs: food.carbs, fat: food.fat, source: food.source)
                                if store.logFood(draft, meal: meal, on: day) {
                                    Haptics.done()
                                    dismiss()
                                }
                            } label: {
                                HStack {
                                    Text(food.name).font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(palette.inkPrimary.color)
                                    Spacer()
                                    Text("\(food.kcal) kcal").font(.system(size: 14, weight: .bold).monospacedDigit())
                                        .foregroundStyle(palette.inkPrimary.color)
                                    Image(systemName: "plus.circle.fill").font(.system(size: 18))
                                        .foregroundStyle(palette.accent.color)
                                }
                                .frame(minHeight: Metrics.minTarget)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Log \(food.name), \(food.kcal) kilocalories, to \(meal.term.english)")
                        }
                    }
                    .framedTile(palette, padding: 12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
        .presentationBackground(palette.canvas.color)
    }
}
