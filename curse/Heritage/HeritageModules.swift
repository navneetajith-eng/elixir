import SwiftUI

// Dashboard modules. Each reuses a palette-driven primitive (donut, wave, Tatreez field) so the screens stay thin.

/// Training Load: a cross-stitch sampler of the last 14 days, with the 7-day average on a brass thread.
struct TrainingLoadModule: View {
    @Environment(\.palette) private var palette
    /// Effort-weighted sets per day, oldest first.
    let load: [Double]
    /// Trailing 7-day mean of `load`.
    let average: [Double]
    /// Weekday initial per day.
    let labels: [String]
    let readinessNow: Int

    var body: some View {
        let rows = 7
        let cellValue = max(1, ((load.max() ?? 0) / Double(rows)).rounded(.up))
        let today = load.last ?? 0
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                BiLabel(.trainingLoad)
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(readinessNow)").font(.display(24, weight: .semibold).monospacedDigit())
                    MicroLabel("READINESS")
                }
                .foregroundStyle(palette.inkPrimary.color)
                .accessibilityElement(children: .combine)
            }
            StitchColumns(values: load, average: average, labels: labels, cellValue: cellValue, rows: rows)
            Hairline()
            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(palette.pigment(at: 0).color)
                    Text("1 stitch = \(Fmt.count(Int(cellValue), "set"))")
                }
                HStack(spacing: 5) {
                    Rectangle().fill(palette.hardware.color).frame(width: 7, height: 7).rotationEffect(.degrees(45))
                    Text("7-day average")
                }
                Spacer(minLength: 0)
                Text("14 days")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(palette.inkMuted.color)
            .accessibilityHidden(true)
        }
        .hemmedTile(palette, accent: .teeth)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Training load, last 14 days")
        .accessibilityValue("Readiness \(readinessNow). Today \(Fmt.sets(today)) sets, 7-day average \(Fmt.sets(average.last ?? 0)).")
    }
}

/// Cadence: the Tatreez field (one stitch per training day, last six weeks) beside the week streak.
struct CadenceModule: View {
    @Environment(\.palette) private var palette
    let grid: [[Bool]]
    let streakWeeks: Int
    let trainedDays: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BiLabel(.cadence, showsArabic: false)
            HStack(alignment: .bottom, spacing: 16) {
                TatreezMatrix(grid: grid.map { week in week.map { $0 ? 0 : nil } }, stitch: 16, gap: 4)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 10) {
                    stat("\(streakWeeks)", streakWeeks == 1 ? "WEEK STREAK" : "WEEKS STREAK")
                    stat("\(trainedDays)", "DAYS · 6 WK")
                }
            }
        }
        .lettered(Lexicon.cadence.headWord, palette: palette)
        .hemmedTile(palette, accent: .ribbon)
    }

    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(value).font(.display(24, weight: .semibold).monospacedDigit()).foregroundStyle(palette.inkPrimary.color)
            MicroLabel(caption)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Per-muscle weekly load: name, set count and a row of stitched diamonds tinted by load level.
struct MuscleLoadList: View {
    @Environment(\.palette) private var palette
    /// Weekly fractional sets per muscle. Muscles missing from the map count as zero.
    let sets: [Muscle: Double]

    var body: some View {
        let scale = max(LoadLevel.highFrom * 1.5, sets.values.max() ?? 0)
        VStack(spacing: 12) {
            ForEach(Muscle.allCases) { muscle in
                let value = sets[muscle] ?? 0
                let level = LoadLevel(weeklySets: value)
                VStack(spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(muscle.rawValue.capitalized).font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text(value > 0 ? Fmt.sets(value) + (value == 1 ? " set" : " sets") : "—")
                            .font(.system(size: 14, weight: .semibold).monospacedDigit())
                    }
                    .foregroundStyle(palette.inkPrimary.color)
                    StitchBar(fraction: value / scale, tone: palette.tone(for: level))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(muscle.rawValue)
                .accessibilityValue(value > 0 ? "\(Fmt.sets(value)) sets, \(level.title.lowercased())" : "not trained")
            }
        }
    }
}

extension LoadLevel {
    var title: String { term.english }

    var term: Lexicon {
        switch self {
        case .high: .high
        case .moderate: .moderate
        case .low: .low
        case .untrained: .notTrained
        }
    }
}

extension Palette {
    /// Pigment for a split or series index, cycling through maroon, navy, gold.
    func pigment(at index: Int) -> RGBA { pigments[((index % pigments.count) + pigments.count) % pigments.count] }
}

/// Small stat card (Volume, Streak): bilingual caps label, a motif, and a large value, on a solid navy or gold
/// ground taken from the logo. The grounds are the same in light and dark.
struct StatCard: View {
    enum Tone { case navy, gold }

    @Environment(\.palette) private var palette
    let term: Lexicon
    let value: String
    let unit: String
    let motif: Motif
    var tone: Tone = .navy

    var body: some View {
        let fill = tone == .navy ? palette.deepFill : palette.hardware
        let ink = tone == .navy ? palette.deepInk : palette.deepFill
        let trim = tone == .navy ? palette.hardware : palette.deepFill
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(term.english.uppercased()).font(.display(11, weight: .semibold)).tracking(0.9)
                    Text(term.arabic).font(.system(size: 10)).opacity(0.85)
                }
                Spacer(minLength: 4)
                MotifIcon(motif: motif, size: 22)
                    .foregroundStyle(trim.color)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.display(22, weight: .bold).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(unit).font(.system(size: 14, weight: .semibold))
            }
        }
        .foregroundStyle(ink.color)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .raised(shape, fill: fill, palette: palette)
        .overlay { shape.inset(by: 3.5).strokeBorder(trim.alpha(0.7).color, lineWidth: 0.75) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(term.english): \(value) \(unit)")
    }
}

struct ChecklistRow: Identifiable {
    let id: String
    let label: String
    let tone: RGBA
    var isOn: Bool
}

/// Daily Checklist: flat hairline rows with a pigment marker and a brass-knob pill toggle.
struct ChecklistModule: View {
    @Environment(\.palette) private var palette
    let rows: [ChecklistRow]
    let onToggle: (ChecklistRow.ID) -> Void
    var padding: CGFloat = Metrics.tilePadding + 2

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BiLabel(.dailyChecklist).padding(.bottom, 6)
            ForEach(rows) { row in
                Hairline()
                Toggle(isOn: Binding(get: { row.isOn }, set: { _ in onToggle(row.id) })) {
                    HStack(spacing: 8) {
                        Circle().fill(row.tone.color).frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(row.label).font(.system(size: 15, weight: .medium)).foregroundStyle(palette.inkPrimary.color)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .toggleStyle(BrassToggleStyle())
            }
        }
        .framedTile(palette, padding: padding)
    }
}
