import SwiftUI

/// Clock in for today, opened from the card on Home while no session is running. Tap a saved preset to start it,
/// build a new one, or open Quick Custom to pick muscle groups for a one-off session.
struct CheckInView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @AppStorage("unit") private var unit: WeightUnit = .kg
    @AppStorage("restTarget") private var restTarget = 120
    @State private var picked: Set<Muscle> = []
    /// Quick Custom's muscle picker is folded away until asked for.
    @State private var quickOpen = false
    @State private var survey: PresetSurvey.Mode?
    @State private var deleting: SplitTemplate?
    /// How hard today is meant to be. Always starts on normal; a deload is suggested, never chosen for the lifter.
    @State private var mode: TrainingMode = .normal

    /// Back to Home without clocking in.
    var onLeave: () -> Void = {}

    private let calendar = Calendar.training
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        let now = Date()
        let since = Analytics.daysSinceTrained(sessions: store.data.sessions, exercises: store.data.exercises, now: now,
                                               calendar: calendar)
        let weekly = Dictionary(uniqueKeysWithValues: Analytics.weeklyVolume(
            sessions: store.data.sessions, exercises: store.data.exercises, weekContaining: now, calendar: calendar)
            .map { ($0.muscle, $0.sets) })
        ScrollView {
            VStack(spacing: 16) {
                Button(action: onLeave) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary.color)
                        .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Home")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, -8)
                .padding(.bottom, -14)
                VStack(spacing: 6) {
                    BiLabel(.clockIn, style: .title, size: 26, alignment: .center)
                    Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                        .font(.display(11, weight: .semibold)).tracking(1.4)
                        .foregroundStyle(palette.inkMuted.color)
                }
                .frame(maxWidth: .infinity)
                ScriptDivider()
                modeTile(suggestion: Analytics.suggestedMode(sessions: store.data.sessions, now: now, calendar: calendar))
                HStack(alignment: .top) {
                    BiLabel(.presets)
                    Spacer()
                }
                if store.data.splits.isEmpty {
                    Text("No presets yet. A preset is one of your usual training days: tap it and the workout starts.")
                        .font(.system(size: 14)).foregroundStyle(palette.inkMuted.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .framedTile(palette, padding: 14)
                }
                let usual = Analytics.suggestedPreset(presets: store.data.splits, sessions: store.data.sessions, now: now,
                                                      calendar: calendar)
                // The preset the lifter usually does today leads the list.
                let ordered = store.data.splits.filter { $0.name == usual?.name } + store.data.splits.filter { $0.name != usual?.name }
                // Neighbouring presets close with different accents.
                ForEach(Array(ordered.enumerated()), id: \.element.id) { index, preset in
                    presetCard(preset, tag: preset.name == usual?.name ? usual?.reason : nil,
                               accent: index.isMultiple(of: 2) ? .teeth : .net)
                }
                HStack(spacing: 8) {
                    Button { survey = .custom(editing: nil) } label: { Label("Build a preset", systemImage: "plus") }
                        .buttonStyle(SoftPillStyle())
                        .accessibilityHint("Five quick questions")
                    Button("Ready-made") { survey = .readyMade }
                        .buttonStyle(SoftPillStyle())
                        .accessibilityHint("Add Push Pull Legs, Upper Lower or Full Body")
                    Spacer(minLength: 0)
                }
                ScriptDivider()
                quickCustom(since: since, weekly: weekly)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .background(palette.canvas.color.ignoresSafeArea())
        .sheet(item: $survey) { PresetSurvey(mode: $0) }
        .confirmSheet("Delete this preset?", message: "Sessions you already logged with it stay in History.",
                      item: $deleting, confirm: { "Delete \($0.name)" }) { preset in
            store.deletePreset(name: preset.name)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The start button belongs to Quick Custom; a preset starts from its own card.
            if quickOpen { startButton }
        }
    }

    private var startButton: some View {
        Button {
            Haptics.thud()
            store.checkIn(muscles: Array(picked), unit: unit, restTarget: restTarget, mode: mode)
        } label: {
            HStack(spacing: 8) {
                Text(picked.isEmpty ? "PICK A MUSCLE GROUP" : "START SESSION · \(picked.count)")
                    .font(.display(13, weight: .bold).monospacedDigit()).tracking(1.2)
                if !picked.isEmpty {
                    Text(Lexicon.startSession.arabic).font(.system(size: 13)).opacity(0.85).accessibilityHidden(true)
                }
            }
            .foregroundStyle((picked.isEmpty ? palette.inkMuted : palette.ctaInk).color)
            .frame(maxWidth: .infinity, minHeight: 54)
            .raised(RoundedRectangle(cornerRadius: 16, style: .continuous),
                    fill: picked.isEmpty ? palette.recessed : palette.ctaFill, palette: palette, shadow: !picked.isEmpty)
            .talliTopped(RoundedRectangle(cornerRadius: 16, style: .continuous), active: !picked.isEmpty)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(picked.isEmpty)
        .accessibilityLabel(picked.isEmpty ? "Pick a muscle group to start" : "Start session, \(Fmt.count(picked.count, "muscle group"))")
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(palette.canvas.color)
    }

    // MARK: Presets

    private func muscles(of split: SplitTemplate) -> [Muscle] {
        let primaries = Set(split.exerciseIds.compactMap { store.exercise($0)?.primaryMuscle })
        return Muscle.allCases.filter(primaries.contains)
    }

    /// "5 exercises · 3 × 10 · Straight"; the plan part is left out for presets saved before plans existed.
    private func summary(of preset: SplitTemplate) -> String {
        var parts = [Fmt.count(preset.exerciseIds.count, "exercise")]
        if let sets = preset.sets, let reps = preset.reps { parts.append("\(sets) × \(reps)") }
        if let style = preset.style { parts.append(style.title) }
        return parts.joined(separator: " · ")
    }

    // MARK: Mode

    private func modeTile(suggestion: ModeSuggestion?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            BiLabel(.mode, showsArabic: false)
            HStack(spacing: 8) {
                ForEach(TrainingMode.allCases) { option in
                    Button(option.title) { mode = option; Haptics.tick() }
                        .buttonStyle(SoftPillStyle(selected: mode == option))
                        .accessibilityHint(option.blurb)
                        .accessibilityAddTraits(mode == option ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            Text(mode.blurb).font(.system(size: 13, weight: .medium)).foregroundStyle(palette.inkMuted.color)
                .fixedSize(horizontal: false, vertical: true)
            if let suggestion, suggestion.mode != mode {
                Hairline()
                HStack(alignment: .center, spacing: 8) {
                    Text("Suggested: \(suggestion.mode.title). \(suggestion.reason)")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accent.color)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Use") { mode = suggestion.mode; Haptics.tick() }
                        .buttonStyle(SoftPillStyle(compact: true))
                        .accessibilityLabel("Use \(suggestion.mode.title) mode")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lettered(Lexicon.mode.headWord, palette: palette, size: 40)
        .framedTile(palette, padding: 13)
    }

    /// A tagged preset is the one the lifter usually does today: it is the screen's primary card, in maroon under
    /// the rug lattice. The rest are pale tiles, each closed by `accent`.
    private func presetCard(_ preset: SplitTemplate, tag: String?, accent: HemAccent) -> some View {
        let muscles = self.muscles(of: preset).map(\.rawValue.capitalized).joined(separator: " · ")
        let primary = tag != nil
        let nameInk = primary ? palette.ctaInk : palette.inkPrimary
        let musclesInk = primary ? palette.ctaInk.alpha(0.85) : palette.accent
        let quietInk = primary ? palette.ctaInk.alpha(0.85) : palette.inkMuted
        let content = HStack(spacing: 4) {
            Button {
                Haptics.thud()
                store.startSession(split: preset, unit: unit, restTarget: restTarget, mode: mode)
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let tag {
                            Text(tag.uppercased()).font(.display(11, weight: .semibold)).tracking(1.4)
                                .foregroundStyle((primary ? palette.ctaInk.alpha(0.85) : palette.hardware).color)
                        }
                        Text(preset.name.uppercased())
                            .font(.display(15, weight: .bold)).tracking(1.2)
                            .foregroundStyle(nameInk.color)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        if !muscles.isEmpty {
                            Text(muscles).font(.system(size: 13, weight: .medium))
                                .foregroundStyle(musclesInk.color).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        Text(summary(of: preset)).font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(quietInk.color).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if primary {
                        // The screen's primary action: a full-size disc, so it outweighs the mode pills.
                        Image(systemName: "play.fill").font(.system(size: 15, weight: .bold))
                            .foregroundStyle(palette.ctaFill.color)
                            .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                            .background(Circle().fill(palette.ctaInk.color))
                    } else {
                        Image(systemName: "play.fill").font(.system(size: 14, weight: .bold))
                            .foregroundStyle(palette.accent.color)
                    }
                }
                .frame(minHeight: 58)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(preset.exerciseIds.isEmpty)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Start \(preset.name)")
            .accessibilityValue("\(tag.map { $0 + ". " } ?? "")\(muscles). \(summary(of: preset))")
            Menu {
                Button("Edit", systemImage: "pencil") { survey = .custom(editing: preset) }
                Button("Delete", systemImage: "trash", role: .destructive) { deleting = preset }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold))
                    .foregroundStyle(quietInk.color)
                    .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("\(preset.name) options")
        }
        return Group {
            if primary {
                content.scriptHeroCard(palette)
            } else {
                content.hemmedTile(palette, padding: 13, accent: accent)
            }
        }
    }

    // MARK: Quick custom

    /// One-off session for an odd day: opens to the muscle picker; nothing is saved as a preset.
    @ViewBuilder
    private func quickCustom(since: [Muscle: Int], weekly: [Muscle: Double]) -> some View {
        Button {
            quickOpen.toggle()
            Haptics.tick()
        } label: {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    BiLabel(.quickCustom, isHeader: false)
                    Text("One-off workout. Pick muscle groups and go.")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(palette.inkMuted.color)
                }
                Spacer(minLength: 0)
                Image(systemName: quickOpen ? "chevron.up" : "chevron.down")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(palette.inkMuted.color)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .framedTile(palette, padding: 13)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Quick custom")
        .accessibilityValue(quickOpen ? "expanded" : "collapsed")
        .accessibilityHint("One-off workout. Pick muscle groups and go.")
        if quickOpen {
            HStack(alignment: .top) {
                BiLabel(.todaysMuscles)
                Spacer()
                if !picked.isEmpty {
                    Button("Clear") { picked.removeAll(); Haptics.tick() }
                        .buttonStyle(SoftPillStyle(compact: true))
                }
            }
            .frame(minHeight: 44, alignment: .top)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(Muscle.allCases) { muscle in
                    muscleTile(muscle, daysSince: since[muscle], weeklySets: weekly[muscle] ?? 0)
                }
            }
        }
    }

    /// A muscle with no session as a primary mover can still have picked up secondary sets this week.
    private func recency(_ days: Int?, weeklySets: Double) -> String {
        switch days {
        case nil: weeklySets > 0 ? "Indirect work only" : "Never trained"
        case 0: "Trained today"
        case 1: "Yesterday"
        case let d?: "\(d) days ago"
        }
    }

    private func muscleTile(_ muscle: Muscle, daysSince: Int?, weeklySets: Double) -> some View {
        let selected = picked.contains(muscle)
        let ink = selected ? palette.ctaInk : palette.inkPrimary
        let content = HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(muscle.rawValue.uppercased())
                    .font(.display(13, weight: .bold)).tracking(1.2)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(ink.color)
                Text(recency(daysSince, weeklySets: weeklySets))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle((selected ? palette.ctaInk.alpha(0.85) : palette.inkMuted).color)
                Text(weeklySets > 0 ? "\(Fmt.sets(weeklySets)) sets this week" : "0 sets this week")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle((selected ? palette.ctaInk.alpha(0.85) : palette.inkMuted).color)
            }
            Spacer(minLength: 0)
            if selected {
                Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(ink.color)
            } else {
                StarMark(filled: false, size: 18)
            }
        }
        .frame(minHeight: 58)
        return Button {
            if selected { picked.remove(muscle) } else { picked.insert(muscle) }
            Haptics.tick()
        } label: {
            Group {
                if selected { content.heroCard(palette, padding: 13) } else { content.framedTile(palette, padding: 13) }
            }
            .contentShape(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(muscle.rawValue)
        .accessibilityValue("\(recency(daysSince, weeklySets: weeklySets)), \(Fmt.sets(weeklySets)) sets this week")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
