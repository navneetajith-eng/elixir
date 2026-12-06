import SwiftUI

/// Home in the Script style: the logo's branch beside a heavy wordmark, the maroon clock-in card, greeting, this
/// week's sessions, volume / streak stats and training load. The daily checks sit beside the greeting. The screen
/// ground stays plain; every pattern is attached to a card or a divider (DESIGN_LANGUAGE.md).
struct HomeDeck: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(SplashHandoff.self) private var handoff: SplashHandoff?
    @Environment(\.splashCovering) private var splashCovering
    @AppStorage("unit") private var unit: WeightUnit = .kg
    let onOpenWorkout: () -> Void

    private let calendar = Calendar.training
    private let weeklyTarget = 3
    /// The whole checklist, opened from the greeting when it holds more items than fit beside it.
    @State private var showingChecklist = false
    /// When the stat tiles first came into view: they slide in and their hems are woven. Nil until then, and
    /// left nil with Reduce Motion, so the tiles rest as they are.
    @State private var tilesArrived: Date?
    @State private var tilesShown = false
    /// The stat tiles are on screen; they wait for the opening splash to go before arriving.
    @State private var tilesInView = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                todayCard
                greeting
                ScriptDivider()
                weekRow
                HStack(spacing: 12) {
                    volumeCard.arriving(tilesShown, order: 0)
                    streakCard.arriving(tilesShown, order: 1)
                }
                .fixedSize(horizontal: false, vertical: true)
                .onScrollVisibilityChange(threshold: 0.6) { visible in
                    tilesInView = visible
                    showTilesIfReady()
                }
                .onChange(of: splashCovering) { showTilesIfReady() }
                waveTile
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .background(palette.canvas.color.ignoresSafeArea())
        .sheet(isPresented: $showingChecklist) { checklistSheet }
    }

    private func showTilesIfReady() {
        guard tilesInView, !tilesShown, !splashCovering else { return }
        if reduceMotion {
            tilesShown = true
        } else {
            tilesArrived = .now
            tilesShown = true
        }
    }

    // MARK: Header + greeting

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            BranchEmblem(height: 46)
                // The opening splash lands its branch and wordmark here.
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { handoff?.emblem = $0 }
            Text(Lexicon.brand.english.uppercased())
                .font(.display(28, weight: .black)).tracking(3)
                .foregroundStyle(palette.title.color)
                .lineLimit(1).minimumScaleFactor(0.7)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { handoff?.wordmark = $0 }
                .accessibilityLabel(Lexicon.brand.english)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Text(Lexicon.brand.arabic)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(palette.inkPrimary.alpha(0.65).color)
                .lineLimit(1)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    private var greeting: some View {
        let hour = calendar.component(.hour, from: Date())
        let term: Lexicon = hour < 12 ? .goodMorning : .goodEvening
        let items = store.data.checklistItems
        return HStack(alignment: .center, spacing: 12) {
            // Always two lines, at its own width: what is left of the row belongs to the checks.
            BiLabel(term, style: .title, size: 22, english: term.english.replacingOccurrences(of: " ", with: "\n"), lines: 2)
                .fixedSize()
                .layoutPriority(1)
            Spacer(minLength: 0)
            if !items.isEmpty { dailyChecks(items) }
        }
    }

    // MARK: Daily checks

    /// Today's checklist beside the greeting. Past `ChecklistRules.inlineRows` the last row opens the whole list.
    private func dailyChecks(_ items: [String]) -> some View {
        let done = store.checklist(for: Date()).done
        let inline = ChecklistRules.inline(items)
        let doneCount = items.filter(done.contains).count
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(inline, id: \.self) { item in
                let isOn = done.contains(item)
                Button { store.toggle(item, on: Date()); Haptics.tick() } label: {
                    HStack(spacing: 8) {
                        checkMark(isOn)
                        // A long name wraps to a second line before it shrinks or truncates.
                        Text(item).font(.system(size: 14, weight: .semibold))
                            .foregroundStyle((isOn ? palette.inkMuted : palette.inkPrimary).color)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(minHeight: Metrics.minTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item)
                .accessibilityValue(isOn ? "done" : "not done")
                .accessibilityHint("Daily check")
            }
            if inline.count < items.count {
                Button { showingChecklist = true; Haptics.tick() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "list.bullet").font(.system(size: 12, weight: .bold))
                            .foregroundStyle(palette.inkMuted.color)
                            .frame(width: 24, height: 24)
                        Text("\(doneCount) of \(items.count) done").font(.system(size: 14, weight: .semibold).monospacedDigit())
                            .foregroundStyle(palette.inkPrimary.color)
                            .lineLimit(1)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.inkMuted.color)
                    }
                    .frame(minHeight: Metrics.minTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Daily checklist, \(doneCount) of \(items.count) done")
                .accessibilityHint("Shows every item")
            }
        }
    }

    private func checkMark(_ isOn: Bool) -> some View {
        ZStack {
            Circle().strokeBorder((isOn ? palette.accent : palette.inkMuted).color, lineWidth: 2)
            if isOn {
                Circle().fill(palette.accent.color).padding(4)
                Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(palette.ctaInk.color)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }

    private var checklistSheet: some View {
        let done = store.checklist(for: Date()).done
        let rows = store.data.checklistItems.enumerated().map { i, item in
            ChecklistRow(id: item, label: item, tone: palette.pigment(at: i), isOn: done.contains(item))
        }
        return ScrollView {
            ChecklistModule(rows: rows, onToggle: { store.toggle($0, on: Date()); Haptics.tick() })
                .padding(.horizontal, 16)
                .padding(.top, 24)
                .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
        .presentationBackground(palette.canvas.color)
    }

    // MARK: This week

    private var weekRow: some View {
        let now = Date()
        let done = Analytics.sessionsInWeek(sessions: store.data.sessions, containing: now, calendar: calendar)
        let days = Analytics.weekDays(sessions: store.data.sessions, containing: now, calendar: calendar)
        let todayKey = DayKey.string(now, calendar: calendar)
        let trainedNames = days.filter(\.trained).map { $0.date.formatted(.dateTime.weekday(.wide)) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                BiLabel(.thisWeek)
                Spacer()
                Text(Fmt.sessions(done).uppercased())
                    .font(.display(12, weight: .semibold).monospacedDigit())
                    .tracking(1)
                    .foregroundStyle(palette.inkPrimary.color)
            }
            // One stitched star per day, first weekday first: every stitch worked once a session is saved on it,
            // the rim alone while it is open, in gold for today.
            HStack(spacing: 0) {
                ForEach(days, id: \.date) { day in
                    let isToday = DayKey.string(day.date, calendar: calendar) == todayKey
                    VStack(spacing: 6) {
                        TatreezStarMark(tone: day.trained ? palette.pigment(at: 0)
                                            : isToday ? palette.hardware : palette.inkMuted.alpha(0.55),
                                        filled: day.trained, size: 24)
                        Text(day.date.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 11, weight: isToday ? .heavy : .semibold))
                            .foregroundStyle((isToday ? palette.inkPrimary : palette.inkMuted).color)
                    }
                    .frame(maxWidth: .infinity)
                    .opacity(day.date > now ? 0.5 : 1)
                }
            }
        }
        .plaitedTile(palette)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week: \(Fmt.sessions(done))")
        .accessibilityValue(trainedNames.isEmpty ? "" : "Trained \(trainedNames.formatted(.list(type: .and)))")
    }

    // MARK: Today's workout

    private var todayCard: some View {
        let ink = palette.ctaInk
        let active = store.active
        let now = Date()
        let todayKey = DayKey.string(now, calendar: calendar)
        let trainedToday = store.sessionsNewestFirst.first { session in
            session.date.map { DayKey.string($0, calendar: calendar) == todayKey } ?? false
        }
        let term: Lexicon = active == nil ? .todaysWorkout : .sessionInProgress
        let headline = active?.splitName ?? trainedToday?.splitName ?? now.formatted(.dateTime.weekday(.wide))
        let detail: String = {
            if active != nil { return "TAP RESUME TO KEEP LOGGING" }
            let date = now.formatted(.dateTime.day().month(.wide)).uppercased()
            return trainedToday == nil ? "\(date) • NOT CLOCKED IN" : "\(date) • TRAINED TODAY"
        }()
        return VStack(alignment: .leading, spacing: 8) {
            // The Arabic is the card's lettering, set large behind the content.
            Text(term.english.uppercased())
                .font(.display(11, weight: .semibold)).tracking(1.6)
                .foregroundStyle(ink.alpha(0.85).color)
            Text(headline.uppercased())
                .font(.display(28, weight: .heavy)).tracking(2)
                .lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(ink.color)
            Text(detail)
                .font(.display(11, weight: .semibold)).tracking(1.4)
                .foregroundStyle(ink.alpha(0.85).color)
            Button {
                Haptics.tick()
                onOpenWorkout()
            } label: {
                HStack(spacing: 8) {
                    Text(active == nil ? "CLOCK IN" : "RESUME")
                        .font(.display(14, weight: .bold)).tracking(1.4)
                    if active == nil {
                        Text(Lexicon.clockIn.arabic).font(.system(size: 13)).opacity(0.8).accessibilityHidden(true)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 15, weight: .bold))
                }
                .foregroundStyle(palette.ctaFill.color)
                .padding(.horizontal, 18)
                .frame(minHeight: 50)
                .background(Capsule().fill(ink.color))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(active == nil ? "Clock in and pick today's muscles" : "Resume session")
            .padding(.top, 6)
        }
        .scriptHeroCard(palette, word: term.headWord)
    }

    // MARK: Stats

    private var volumeCard: some View {
        let tonnage = Analytics.weeklyTonnage(sessions: store.data.sessions, weekContaining: Date(), unit: unit,
                                              calendar: calendar)
        return ArchStatTile(term: .volume, value: Int(tonnage.rounded()).formatted(), unit: unit.rawValue,
                            tone: .navy, lettering: Lexicon.volume.headWord, weave: tilesArrived)
    }

    private var streakCard: some View {
        let streak = Analytics.dayStreak(sessions: store.data.sessions, target: weeklyTarget, now: Date(), calendar: calendar)
        return ArchStatTile(term: .streak, value: "\(streak)", unit: streak == 1 ? "Day" : "Days", tone: .pale,
                            lettering: Lexicon.streak.headWord, weave: tilesArrived)
    }

    private var waveTile: some View {
        let days = 14
        let wave = Analytics.wave(sessions: store.data.sessions, days: days, endingOn: Date(), calendar: calendar)
        let today = calendar.startOfDay(for: Date())
        let labels = (0..<days).map { i -> String in
            let day = calendar.date(byAdding: .day, value: i - (days - 1), to: today) ?? today
            return day.formatted(.dateTime.weekday(.narrow))
        }
        return TrainingLoadModule(load: wave.load, average: wave.average, labels: labels,
                                  readinessNow: Int((wave.readiness.last ?? 100).rounded()))
    }

}

private extension View {
    /// A stat tile coming in from the trailing side, one after another, as Home first shows it.
    func arriving(_ shown: Bool, order: Int) -> some View {
        modifier(Arrival(shown: shown, order: order))
    }
}

private struct Arrival: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let shown: Bool
    let order: Int

    func body(content: Content) -> some View {
        let resting = shown || reduceMotion
        content
            .opacity(resting ? 1 : 0)
            .offset(x: resting ? 0 : 28)
            .animation(reduceMotion ? nil : .timingCurve(0.45, 0, 0.2, 1, duration: 0.52).delay(Double(order) * 0.09),
                       value: shown)
    }
}
