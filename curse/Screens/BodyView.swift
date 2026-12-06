import SwiftUI

/// Progress tab: the bodyweight log first, since it is used most often, then the muscle map for a week (front and
/// back), per-muscle load and its eight-week trend, and strength per exercise.
struct BodyView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @AppStorage("unit") private var unit: WeightUnit = .kg

    @State private var weekOffset = 0
    @State private var loggingWeight = false
    @State private var pendingDelete: BodyEntry?
    /// Exercise charted in the strength tile; nil follows the most-logged exercise.
    @State private var strengthExerciseId: String?
    /// Muscle charted in the volume trend; nil follows this week's most-trained muscle.
    @State private var trendMuscle: Muscle?

    private let calendar = Calendar.training

    var body: some View {
        let weekDate = WeekStepper.date(offset: weekOffset, calendar: calendar)
        let sets = Dictionary(uniqueKeysWithValues: Analytics.weeklyVolume(
            sessions: store.data.sessions, exercises: store.data.exercises, weekContaining: weekDate, calendar: calendar)
            .map { ($0.muscle, $0.sets) })
        ScrollView {
            VStack(spacing: 16) {
                BiLabel(.progress, style: .title, size: 26, alignment: .center).frame(maxWidth: .infinity)
                ScriptDivider()
                weightTile
                // Clear of the Body Weight card's hem, so the two bands do not read as one.
                ScriptDivider().padding(.top, 12)
                WeekStepper(offset: $weekOffset, calendar: calendar)
                figureTile(sets)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        BiLabel(.muscleLoad)
                        Spacer()
                        Text("\(Fmt.sets(sets.values.reduce(0, +))) SETS")
                            .font(.display(12, weight: .semibold).monospacedDigit()).tracking(1)
                            .foregroundStyle(palette.inkPrimary.color)
                    }
                    MuscleLoadList(sets: sets)
                }
                .hemmedTile(palette, accent: .teeth, clearance: 10)
                trendTile(defaultMuscle: sets.max { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }?.key ?? .chest)
                ScriptDivider()
                strengthTile
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .background(palette.canvas.color.ignoresSafeArea())
        .sheet(isPresented: $loggingWeight) {
            NumericKeypad(title: "Body weight", unitLabel: unit.rawValue,
                          initial: store.bodyEntriesNewestFirst.first.map { $0.weight(in: unit) } ?? (unit == .kg ? 75 : 165),
                          allowsDecimal: true, range: 20...(BodyEntry.maxWeight[unit] ?? 400)) { value in
                if store.logBodyWeight(value, unit: unit) { Haptics.done() }
            }
        }
        .confirmSheet("Delete this reading?", item: $pendingDelete, confirm: { _ in "Delete reading" }) { entry in
            store.deleteBodyEntry(id: entry.id)
        }
    }

    // MARK: Strength

    private var strengthTile: some View {
        let usage = Analytics.usageCounts(sessions: store.data.sessions)
        let tracked = Analytics.rank(store.data.exercises, usage: usage).filter { (usage[$0.id] ?? 0) > 0 }
        let current = tracked.first { $0.id == strengthExerciseId } ?? tracked.first
        let points = current.map { Analytics.strengthSeries(exerciseId: $0.id, sessions: store.data.sessions, unit: unit) } ?? []
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                BiLabel(.strength)
                Spacer(minLength: 8)
                if let current {
                    Menu {
                        ForEach(tracked) { ex in
                            Button(ex.name) { strengthExerciseId = ex.id }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(current.name).lineLimit(1)
                            Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary.color)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .raised(Capsule(), fill: palette.tile, palette: palette)
                        .contentShape(Capsule().inset(by: -4))
                    }
                    .accessibilityLabel("Exercise")
                    .accessibilityValue(current.name)
                }
            }
            if let latest = points.last {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Fmt.weight(latest.estimatedMax.rounded())).font(.display(40, weight: .bold).monospacedDigit())
                    Text(unit.rawValue).font(.display(16, weight: .semibold))
                    Spacer()
                    if let first = points.first, points.count > 1 {
                        let diff = (latest.estimatedMax - first.estimatedMax).rounded()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text((diff > 0 ? "+" : "") + Fmt.weight(diff) + " " + unit.rawValue)
                                .font(.display(15, weight: .semibold).monospacedDigit())
                            MicroLabel("OVER \(Fmt.count(points.count, "session").uppercased())")
                        }
                    }
                }
                .foregroundStyle(palette.inkPrimary.color)
                .accessibilityElement(children: .combine)
                MicroLabel("ESTIMATED 1-REP MAX · BEST SET \(Fmt.weight(latest.weight)) \(latest.unit.rawValue.uppercased()) × \(latest.reps)")
                if points.count > 1 {
                    ThreadChart(values: points.suffix(30).map(\.estimatedMax)).frame(height: 96)
                } else {
                    Text("Log this exercise again to start the trend line.")
                        .font(.system(size: 13)).foregroundStyle(palette.inkMuted.color)
                }
            } else {
                Text("No sessions yet. Log a workout to see your strength trend.")
                    .font(.system(size: 14)).foregroundStyle(palette.inkMuted.color)
            }
        }
        .hemmedTile(palette, accent: .net)
    }

    // MARK: Volume trend

    private func trendTile(defaultMuscle: Muscle) -> some View {
        let weeks = 8, rows = 6
        let muscle = trendMuscle ?? defaultMuscle
        let now = Date()
        let values = Analytics.weeklySets(for: muscle, sessions: store.data.sessions, exercises: store.data.exercises,
                                          weeks: weeks, endingOn: now, calendar: calendar)
        let labels = (0..<weeks).map { i -> String in
            let day = calendar.date(byAdding: .weekOfYear, value: i - (weeks - 1), to: now) ?? now
            let start = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
            return start.formatted(.dateTime.day())
        }
        let cellValue = max(1, ((values.max() ?? 0) / Double(rows)).rounded(.up))
        let average = values.reduce(0, +) / Double(weeks)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                BiLabel(.muscleVolume)
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Fmt.sets(average)).font(.display(24, weight: .semibold).monospacedDigit())
                    MicroLabel("SETS / WEEK")
                }
                .foregroundStyle(palette.inkPrimary.color)
                .accessibilityElement(children: .combine)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Muscle.allCases) { m in
                        Button(m.rawValue.capitalized) { trendMuscle = m; Haptics.tick() }
                            .buttonStyle(SoftPillStyle(selected: m == muscle, compact: true))
                            .accessibilityAddTraits(m == muscle ? .isSelected : [])
                    }
                }
                // Room for the pills' shadows, which the scroll view would otherwise cut into a hard-edged band.
                .padding(.vertical, 14)
            }
            .contentMargins(.horizontal, 10, for: .scrollContent)
            .scrollIndicators(.hidden)
            .padding(.horizontal, -10)
            .padding(.vertical, -8)
            StitchColumns(values: values, average: [], labels: labels, cellValue: cellValue, rows: rows)
            Hairline()
            HStack(spacing: 5) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(palette.pigment(at: 0).color)
                Text("1 stitch = \(Fmt.count(Int(cellValue), "set"))")
                Spacer(minLength: 0)
                Text("\(weeks) weeks · week starting")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(palette.inkMuted.color)
        }
        .framedTile(palette)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(muscle.rawValue) volume, \(weeks) weeks")
        .accessibilityValue("Average \(Fmt.sets(average)) sets a week, \(Fmt.sets(values.last ?? 0)) this week")
    }

    // MARK: Muscle map

    private func figureTile(_ sets: [Muscle: Double]) -> some View {
        let levels = sets.mapValues { LoadLevel(weeklySets: $0) }
        let trained = Muscle.allCases.filter { (levels[$0] ?? .untrained) != .untrained }
        return VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 6) {
                    BodyFigure(side: .front, levels: levels)
                    BiLabel(.front, size: 11, alignment: .center, isHeader: false)
                }
                VStack(spacing: 6) {
                    BodyFigure(side: .back, levels: levels)
                    BiLabel(.back, size: 11, alignment: .center, isHeader: false)
                }
            }
            .frame(maxWidth: .infinity)
            // The card's own term, in the gap between the two heads.
            .background(alignment: .top) {
                ScriptLettering(text: Lexicon.body.headWord, size: 40, tone: palette.hardware.alpha(0.2))
                    .offset(y: -12)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Muscle map")
            .accessibilityValue(trained.isEmpty ? "Nothing trained this week"
                                : trained.map { "\($0.rawValue) \((levels[$0] ?? .untrained).title.lowercased())" }.joined(separator: ", "))
            Hairline()
            VStack(alignment: .leading, spacing: 10) {
                BiLabel(.weeklyVolume)
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                          alignment: .leading, spacing: 10) {
                    legend(.high, "\(Fmt.sets(LoadLevel.highFrom))+ sets")
                    legend(.moderate, "\(Fmt.sets(LoadLevel.moderateFrom))–\(Fmt.sets(LoadLevel.highFrom)) sets")
                    legend(.low, "under \(Fmt.sets(LoadLevel.moderateFrom)) sets")
                    legend(.untrained, "no sets")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .framedTile(palette)
    }

    private func legend(_ level: LoadLevel, _ range: String) -> some View {
        HStack(spacing: 8) {
            Circle().fill(palette.tone(for: level).color).frame(width: 18, height: 18)
                .overlay(Circle().strokeBorder(palette.inkMuted.alpha(0.5).color, lineWidth: 0.75))
            VStack(alignment: .leading, spacing: 0) {
                Text(level.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.inkPrimary.color)
                Text("\(level.term.arabic) · \(range)").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkMuted.color)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(level.title): \(range)")
    }

    // MARK: Bodyweight

    private var weightTile: some View {
        let newest = store.bodyEntriesNewestFirst
        let recent = Array(newest.prefix(30).reversed())
        let values = recent.map { $0.weight(in: unit) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                BiLabel(.bodyWeight)
                Spacer()
                Button { loggingWeight = true } label: { Label("Log", systemImage: "plus") }
                    .buttonStyle(SoftPillStyle(selected: true, compact: true))
                    .accessibilityLabel("Log body weight")
            }
            if let latest = values.last, let latestEntry = recent.last {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Fmt.weight(latest)).font(.display(40, weight: .bold).monospacedDigit())
                    Text(unit.rawValue).font(.display(16, weight: .semibold))
                    Spacer()
                    if let first = values.first, values.count > 1 {
                        let diff = ((latest - first) * 10).rounded() / 10
                        VStack(alignment: .trailing, spacing: 0) {
                            Text((diff > 0 ? "+" : "") + Fmt.weight(diff) + " " + unit.rawValue)
                                .font(.display(15, weight: .semibold).monospacedDigit())
                            MicroLabel("OVER \(Fmt.count(values.count, "reading").uppercased())")
                        }
                    }
                }
                .foregroundStyle(palette.inkPrimary.color)
                .accessibilityElement(children: .combine)
                MicroLabel("LAST LOGGED " + (latestEntry.date?.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)).uppercased() ?? "—"))
                // The first reading already draws: one knot on the rules, waiting for its thread.
                ThreadChart(values: values).frame(height: 96)
                if values.count == 1 {
                    Text("Log again to start the trend line.")
                        .font(.system(size: 13)).foregroundStyle(palette.inkMuted.color)
                }
                VStack(spacing: 0) {
                    ForEach(newest.prefix(3)) { entry in
                        Hairline()
                        HStack {
                            Text(entry.date?.formatted(.dateTime.weekday(.abbreviated).day(.twoDigits).month(.abbreviated)) ?? "—")
                                .font(.system(size: 14, weight: .medium).monospacedDigit())
                                .foregroundStyle(palette.inkMuted.color)
                            Spacer()
                            Text("\(Fmt.weight(entry.weight(in: unit))) \(unit.rawValue)")
                                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                                .foregroundStyle(palette.inkPrimary.color)
                        }
                        .frame(minHeight: Metrics.minTarget)
                        .contentShape(Rectangle())
                        .contextMenu {
                            Button("Delete reading", systemImage: "trash", role: .destructive) { pendingDelete = entry }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAction(named: "Delete") { pendingDelete = entry }
                    }
                }
            } else {
                Text("No readings yet. Log your weight to start the thread.")
                    .font(.system(size: 14)).foregroundStyle(palette.inkMuted.color)
            }
        }
        .hemmedTile(palette, accent: .ribbon, clearance: 10)
    }
}

extension BodyEntry {
    /// The reading in `target` units, to one decimal place.
    func weight(in target: WeightUnit) -> Double {
        guard unit != target else { return weight }
        let raw = unit == .kg ? weight * 2.20462 : weight / 2.20462
        return (raw * 10).rounded() / 10
    }
}
