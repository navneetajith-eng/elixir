import SwiftUI

/// Active session. Three faces:
/// - the exercise board: pick what you are hitting right now, see what is done, end the session;
/// - the set tracker for one exercise: the planned sets to tick off, or the full logger (weight, pulley, reps,
///   RIR) for a set that needs changing, plus set bars and the log button;
/// - the Rest screen, shown after each logged set until it is skipped or hidden.
struct WorkoutDeck: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("restTarget") private var savedRestTarget = 120
    /// Tracker mode: false ticks planned sets off a list, true shows the full logger for every set.
    @AppStorage("fullLog") private var fullLog = false
    let onLeave: () -> Void

    @State private var keypad: KeypadTarget?
    @State private var editingSetup = false
    @State private var drawerOpen = false
    @State private var building = false
    @State private var confirmEnd = false
    /// True while one exercise is open in the set tracker; false shows the exercise board.
    @State private var tracking = false
    /// Board filter: false shows only the muscles picked at check-in (plus anything already logged).
    @State private var showAll = false
    /// True when the lifter left the Rest screen to adjust the next set while the timer keeps running.
    @State private var restHidden = false
    /// Board search text; non-empty swaps the muscle groups for matching exercises from the whole library.
    @State private var query = ""
    @FocusState private var searching: Bool
    /// Board groups the lifter opened or closed by hand (true = collapsed). Others collapse once work moves on.
    @State private var groupCollapsed: [Muscle: Bool] = [:]
    /// The full logger opened for the next set only, from the check-off list. Closes when that set is logged.
    @State private var editingNext = false
    /// The set whose mark is being stitched after a log from the check-off list. Rest waits until it is done.
    @State private var stitch: SetStitch?

    struct SetStitch: Equatable {
        let set: Int
        let start: Date
    }

    enum KeypadTarget: String, Identifiable {
        /// `repsDone` asks for the reps of a failure set and logs it.
        case weight, reps, repsRight, repsDone
        var id: String { rawValue }
    }

    var body: some View {
        Group {
            if let workout = store.active {
                VStack(spacing: 0) {
                    if tracking, let entry = workout.current, let def = store.exercise(entry.exerciseId) {
                        topBar(workout, backLabel: "Exercises") { tracking = false }
                        if workout.restStartedAtISO != nil && !restHidden && stitch == nil {
                            restScreen(workout: workout, entry: entry).transition(.opacity)
                        } else {
                            trackerScreen(workout: workout, entry: entry, def: def).transition(.opacity)
                        }
                    } else {
                        topBar(workout, backLabel: "Home", action: onLeave)
                        boardScreen(workout).transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: tracking)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22),
                           value: workout.restStartedAtISO != nil && !restHidden && stitch == nil)
            }
        }
        .background(palette.canvas.color.ignoresSafeArea())
        .onChange(of: store.active?.restStartedAtISO) { _, _ in restHidden = false }
        .task(id: stitch) {
            guard stitch != nil else { return }
            do {
                try await Task.sleep(for: .milliseconds(MarkThreads.duration))
            } catch {
                // A newer stitch, or leaving the tracker, took this one's place.
                return
            }
            stitch = nil
        }
        .sheet(item: $keypad) { target in keypadSheet(target) }
        .sheet(isPresented: $editingSetup) { setupEditor }
        .sheet(isPresented: $drawerOpen) { UtilityDrawer(showPlates: tracking) }
        .sheet(isPresented: $building) {
            ExerciseBuilder(name: trimmedQuery, primary: store.active?.muscles?.first ?? .chest) { open($0.id) }
        }
        .confirmSheet("End this session?", message: "The session is saved to History. You can clock in again later today.",
                      confirm: "End and save", isPresented: $confirmEnd) {
            Haptics.done()
            store.finishSession()
        }
    }

    // MARK: Top bar

    private func topBar(_ workout: ActiveWorkout, backLabel: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 2) {
            iconButton("chevron.left", label: backLabel, action: action)
            Spacer()
            sessionClock(workout)
            Spacer()
            iconButton("ellipsis", label: "Session menu", hint: "Plates, how it felt, end or discard") { drawerOpen = true }
        }
        .padding(.horizontal, 8)
        .padding(.top, 2)
    }

    private func iconButton(_ symbol: String, label: String, hint: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(palette.inkPrimary.color)
                .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
    }

    private func sessionClock(_ workout: ActiveWorkout) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let start = ISODate.parse(workout.startedAtISO) ?? ctx.date
            let elapsed = Int(ctx.date.timeIntervalSince(start))
            HStack(spacing: 6) {
                Image(systemName: "timer").font(.system(size: 12, weight: .semibold))
                Text(Fmt.clock(elapsed)).font(.display(13, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(palette.inkMuted.color)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Session time \(Fmt.clock(elapsed))")
        }
    }

    // MARK: Exercise board

    private func boardMuscles(_ workout: ActiveWorkout) -> [Muscle] {
        guard !showAll, let focus = workout.muscles else { return Muscle.allCases }
        let logged = Set(workout.entries.compactMap { store.exercise($0.exerciseId)?.primaryMuscle })
        return Muscle.allCases.filter { focus.contains($0) || logged.contains($0) }
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Opens the set tracker for an exercise, adding it to the session if it isn't there yet.
    private func open(_ exerciseId: String) {
        store.openExercise(exerciseId)
        query = ""
        searching = false
        restHidden = true
        editingNext = false
        tracking = true
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.inkMuted.color)
            TextField("Search or type an exercise", text: $query,
                      prompt: Text("Search or type an exercise").foregroundStyle(palette.inkPrimary.alpha(0.55).color))
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.inkPrimary.color)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($searching)
                .accessibilityLabel("Search exercises")
            if !query.isEmpty {
                Button { query = ""; Haptics.tick() } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 16))
                        .foregroundStyle(palette.inkMuted.color)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .background {
            KhoosPlait(tone: palette.inkMuted.alpha(0.1)).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .recessed(RoundedRectangle(cornerRadius: 14, style: .continuous), palette: palette)
    }

    private func searchResults(_ matches: [ExerciseDefinition], workout: ActiveWorkout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if matches.isEmpty {
                Text("No exercise matches. Create it below.")
                    .font(.system(size: 13)).foregroundStyle(palette.inkMuted.color)
            }
            ForEach(Array(matches.enumerated()), id: \.element.id) { index, ex in
                if index > 0 { Hairline() }
                exerciseRow(ex, workout: workout, showMuscle: true)
            }
        }
        .framedTile(palette, padding: 14)
    }

    private func boardScreen(_ workout: ActiveWorkout) -> some View {
        let totalSets = workout.entries.reduce(0) { $0 + WorkoutEngine.slots($1.logged).count }
        let usage = Analytics.usageCounts(sessions: store.data.sessions)
        let lastMuscle = WorkoutEngine.lastLoggedMuscle(entries: workout.entries, exercises: store.data.exercises)
        return ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    BiLabel(.session, style: .title, size: 24, alignment: .center)
                    Text((workout.splitName + (workout.mode.map { $0 == .normal ? "" : " · \($0.title)" } ?? "")).uppercased())
                        .font(.display(11, weight: .semibold)).tracking(1.4)
                        .foregroundStyle(palette.inkMuted.color)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                ScriptDivider()
                if workout.restStartedAtISO != nil, workout.current != nil {
                    restStrip(workout) { tracking = true; restHidden = false }
                }
                HStack(alignment: .top) {
                    BiLabel(.exercises)
                    Spacer()
                    if workout.muscles != nil {
                        Button(showAll ? "Focus only" : "All muscles") { showAll.toggle(); Haptics.tick() }
                            .buttonStyle(SoftPillStyle(selected: showAll, compact: true))
                            .accessibilityHint("Shows exercises for every muscle group")
                    }
                }
                searchField
                if trimmedQuery.isEmpty {
                    ForEach(Array(boardMuscles(workout).enumerated()), id: \.element.id) { index, muscle in
                        muscleGroup(muscle, workout: workout, usage: usage, lastMuscle: lastMuscle,
                                    accent: index.isMultiple(of: 2) ? .fineNet : .teeth)
                    }
                } else {
                    searchResults(Analytics.rank(store.data.exercises, usage: usage, query: trimmedQuery), workout: workout)
                }
                Button { building = true } label: {
                    Label(trimmedQuery.isEmpty ? "New exercise" : "Create \u{201C}\(trimmedQuery.prefix(24))\u{201D}",
                          systemImage: "plus")
                }
                .buttonStyle(SoftPillStyle())
                ScriptDivider().padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Hidden while typing so the keyboard doesn't push it over the results.
            if !searching {
                Button { confirmEnd = true } label: {
                    HStack(spacing: 8) {
                        Text(totalSets == 0 ? "END SESSION" : "END SESSION · \(Fmt.count(totalSets, "set").uppercased())")
                            .font(.display(13, weight: .bold)).tracking(1.2)
                        Text(Lexicon.endSession.arabic).font(.system(size: 13)).opacity(0.85).accessibilityHidden(true)
                    }
                    .foregroundStyle(palette.ctaInk.color)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .raised(RoundedRectangle(cornerRadius: 16, style: .continuous), fill: palette.ctaFill, palette: palette)
                    .talliTopped(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(totalSets == 0 ? "End session" : "End session, \(Fmt.count(totalSets, "set"))")
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 10)
                .background(palette.canvas.color)
            }
        }
    }

    private func muscleGroup(_ muscle: Muscle, workout: ActiveWorkout, usage: [String: Int], lastMuscle: Muscle?,
                             accent: HemAccent) -> some View {
        let ranked = Analytics.rank(store.data.exercises.filter { $0.primaryMuscle == muscle }, usage: usage)
        // In a preset session the preset's exercises lead each group.
        let lined = Set(workout.presetName == nil ? [] : workout.entries.map(\.exerciseId))
        let exercises = ranked.filter { lined.contains($0.id) } + ranked.filter { !lined.contains($0.id) }
        let done = workout.entries.filter { store.exercise($0.exerciseId)?.primaryMuscle == muscle }
            .reduce(0) { $0 + WorkoutEngine.slots($1.logged).count }
        // A group with sets folds away once the latest set belongs to another muscle; a tap on the header overrides.
        let collapsed = groupCollapsed[muscle] ?? (done > 0 && lastMuscle != nil && lastMuscle != muscle)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { groupCollapsed[muscle] = !collapsed }
                Haptics.tick()
            } label: {
                HStack(alignment: .firstTextBaseline) {
                    // Every stitch worked once the group has a set today; the rim alone until then.
                    TatreezStarMark(tone: done > 0 ? palette.pigment(at: 0) : palette.hardware,
                                    filled: done > 0, size: 20)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                    Text(muscle.rawValue.uppercased())
                        .font(.display(13, weight: .bold)).tracking(1.4)
                        .foregroundStyle(palette.inkPrimary.color)
                    Spacer()
                    if done > 0 {
                        Text(Fmt.count(done, "set").uppercased())
                            .font(.display(11, weight: .semibold).monospacedDigit()).tracking(1)
                            .foregroundStyle(palette.accent.color)
                    }
                    Image(systemName: collapsed ? "chevron.down" : "chevron.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.inkMuted.color)
                        .padding(.leading, 4)
                }
                .frame(minHeight: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(muscle.rawValue)
            .accessibilityValue((done > 0 ? Fmt.count(done, "set") + ", " : "") + (collapsed ? "collapsed" : "expanded"))
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, collapsed ? 0 : 8)
            if !collapsed {
                if exercises.isEmpty {
                    Hairline()
                    Text("No exercises for this muscle yet. Add one below.")
                        .font(.system(size: 13)).foregroundStyle(palette.inkMuted.color)
                        .padding(.top, 10)
                }
                ForEach(exercises) { ex in
                    Hairline()
                    exerciseRow(ex, workout: workout)
                }
            }
        }
        .hemmedTile(palette, padding: 14, accent: accent)
    }

    private func exerciseRow(_ ex: ExerciseDefinition, workout: ActiveWorkout, showMuscle: Bool = false) -> some View {
        let entry = workout.entries.first { $0.exerciseId == ex.id }
        let done = entry.map { WorkoutEngine.slots($0.logged).count } ?? 0
        let last = store.lastSlots(for: ex.id)
        let detail: String = {
            guard let top = last.first else { return "No history yet" }
            let reps = top.repsRight.map { "\(top.reps) | \($0)" } ?? "\(top.reps)"
            return "Last \(Fmt.weight(top.weight)) \(top.unit.rawValue) × \(reps) · \(Fmt.count(last.count, "set"))"
        }()
        return Button {
            open(ex.id)
            Haptics.tick()
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(ex.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(palette.inkPrimary.color)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Text(showMuscle ? "\(ex.primaryMuscle.rawValue.capitalized) · \(detail)" : detail)
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(palette.inkMuted.color).lineLimit(1)
                }
                Spacer(minLength: 6)
                if let entry, done > 0 || workout.presetName != nil {
                    SlantBars(total: max(entry.plannedSets, done), done: done, height: 10, barWidth: 14)
                }
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.inkMuted.color)
            }
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ex.name)
        .accessibilityValue(done > 0 ? "\(Fmt.count(done, "set")) done today. \(detail)" : detail)
        .accessibilityHint("Opens the set tracker")
    }

    // MARK: Set tracker

    private func trackerScreen(workout: ActiveWorkout, entry: DraftEntry, def: ExerciseDefinition) -> some View {
        let lastSlots = store.lastSlots(for: def.id)
        let todaySlots = WorkoutEngine.slots(entry.logged)
        let ghost = WorkoutEngine.ghost(slotIndex: todaySlots.count, lastSlots: lastSlots)
        let delta = WorkoutEngine.delta(input: entry.input, unilateral: entry.unilateral, unit: workout.unit, ghost: ghost)
        let done = todaySlots.count
        let complete = entry.isComplete
        // Once the plan is done there is no "next" bar or row: an extra set is something the lifter asks for.
        let total = complete ? done : max(entry.plannedSets, done + 1)
        let style = entry.style ?? .straight
        let detailed = fullLog || editingNext
        return ScrollView {
            VStack(spacing: 16) {
                exerciseHeader(def: def, ghost: ghost, delta: delta)
                ScriptDivider()
                if workout.restStartedAtISO != nil { restStrip(workout) { restHidden = false } }
                stylePicker(style)
                HStack(spacing: 6) {
                    Text(complete ? "\(Fmt.count(done, "set")) done".uppercased() : "SET \(min(done + 1, total)) OF \(total)")
                        .font(.display(13, weight: .semibold).monospacedDigit()).tracking(2)
                        .foregroundStyle(palette.inkPrimary.color)
                    Spacer(minLength: 4)
                    modeButton("Check off", full: false)
                    modeButton("Full log", full: true)
                }
                if detailed {
                    weightBlock(entry: entry, unit: workout.unit)
                    pulleyRow(def: def, weight: entry.input.weight, unit: workout.unit)
                    Hairline()
                    repsBlock(entry: entry)
                    Hairline()
                    rirBlock(entry: entry)
                    if !todaySlots.isEmpty {
                        Hairline()
                        setLog(todaySlots)
                    }
                } else {
                    let upcoming = WorkoutEngine.preview(
                        next: entry.input, startIndex: done, count: total, style: style, targetReps: entry.targetReps,
                        unilateral: entry.unilateral, lastSlots: store.planSlots(for: def.id), loggedToday: todaySlots,
                        unit: workout.unit)
                    setChecklist(entry: entry, done: todaySlots, upcoming: upcoming, style: style, unit: workout.unit)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Pinned within thumb reach: set bars and the log button never scroll away.
            VStack(spacing: 8) {
                setBars(entry: entry, done: done, total: total, canPlanMore: !complete)
                if complete {
                    completeButton(done: done)
                    addSetButton(setNumber: done + 1, entry: entry)
                } else {
                    logButton(setNumber: done + 1, entry: entry)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 10)
            .background(palette.canvas.color)
        }
        .overlayPreferenceValue(StitchAnchors.self) { anchors in
            GeometryReader { proxy in
                if let stitch, let button = anchors.button, let mark = anchors.marks[stitch.set] {
                    let from = proxy[button], to = proxy[mark]
                    // From the tip of the check's long stroke, so the cords never cut across the check itself.
                    ThreadToMark(from: CGPoint(x: from.maxX - 2, y: from.minY + 3), to: CGPoint(x: to.midX, y: to.midY),
                                 start: stitch.start)
                }
            }
        }
    }

    /// Logs the next set as it stands. A failure set ticked off the list asks for its reps first.
    private func logNext(_ entry: DraftEntry) {
        // A second tap while the last set's mark is still being stitched finishes it; it never logs another set.
        if stitch != nil {
            stitch = nil
            return
        }
        let checkingOff = !(fullLog || editingNext)
        if entry.style == .failure && checkingOff {
            if entry.unilateral { editingNext = true } else { keypad = .repsDone }
            Haptics.tick()
            return
        }
        Haptics.thud()
        let number = WorkoutEngine.slots(entry.logged).count + 1
        store.logSet()
        editingNext = false
        // Thread to the mark: from the button, a needle stitches the logged set's star in the list.
        if checkingOff && !reduceMotion { stitch = SetStitch(set: number, start: .now) }
    }

    private func stylePicker(_ style: SetStyle) -> some View {
        HStack(spacing: 6) {
            ForEach(SetStyle.allCases) { option in
                Button(option.title) { store.setStyle(option); Haptics.tick() }
                    .buttonStyle(SoftPillStyle(selected: option == style, compact: true))
                    .accessibilityLabel("Set style \(option.title)")
                    .accessibilityHint(option.blurb)
                    .accessibilityAddTraits(option == style ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func modeButton(_ title: String, full: Bool) -> some View {
        Button(title) { fullLog = full; editingNext = false; Haptics.tick() }
            .buttonStyle(SoftPillStyle(selected: fullLog == full, compact: true))
            .accessibilityHint(full ? "Set weight, pulley, reps and RIR for every set" : "Tick planned sets off a list")
            .accessibilityAddTraits(fullLog == full ? .isSelected : [])
    }

    private func setText(weight: Double, unit: WeightUnit, reps: Int, repsRight: Int?, toFailure: Bool) -> String {
        let count = toFailure ? "max" : repsRight.map { "\(reps) | \($0)" } ?? "\(reps)"
        return "\(Fmt.weight(weight)) \(unit.rawValue) × \(count)"
    }

    /// The exercise as a list of sets: done ones ticked, the next one ready to tick, the rest as planned.
    private func setChecklist(entry: DraftEntry, done: [SetSlot], upcoming: [SetInput], style: SetStyle,
                              unit: WeightUnit) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(done.enumerated()), id: \.offset) { index, slot in
                if index > 0 { Hairline() }
                let isLast = index == done.count - 1
                checklistRow(number: index + 1, done: true, isNext: false,
                             text: setText(weight: slot.weight, unit: slot.unit, reps: slot.reps, repsRight: slot.repsRight,
                                           toFailure: false),
                             tickLabel: isLast ? "Undo set \(index + 1)" : nil,
                             onTick: isLast ? { stitch = nil; store.undoLastSet(); Haptics.tick() } : nil, onEdit: nil)
            }
            ForEach(Array(upcoming.enumerated()), id: \.offset) { offset, input in
                let index = done.count + offset
                if index > 0 { Hairline() }
                checklistRow(number: index + 1, done: false, isNext: offset == 0,
                             text: setText(weight: input.weight, unit: unit, reps: input.reps,
                                           repsRight: entry.unilateral ? input.repsRight : nil,
                                           toFailure: style == .failure),
                             tickLabel: offset == 0 ? "Log set \(index + 1)" : nil,
                             onTick: offset == 0 ? { logNext(entry) } : nil,
                             onEdit: offset == 0 ? { editingNext = true; Haptics.tick() } : nil)
            }
        }
        .hemmedTile(palette, padding: 14, accent: .net)
    }

    private func checklistRow(number: Int, done: Bool, isNext: Bool, text: String, tickLabel: String?,
                              onTick: (() -> Void)?, onEdit: (() -> Void)?) -> some View {
        let ink = done || isNext ? palette.inkPrimary : palette.inkMuted
        // Each set's mark is the tatreez star: its rim while the set is to come, every stitch worked once it is done.
        let tick = StitchedSetMark(done: done, isNext: isNext, stitching: stitch?.set == number ? stitch?.start : nil)
            // Only a done set is ever stitched, and only a done row says where its mark is: the row that held the
            // next set can still answer for its old number for a frame after the log.
            .anchorPreference(key: StitchAnchors.self, value: .bounds) {
                StitchAnchors.Value(marks: done ? [number: $0] : [:])
            }
            .frame(width: 28, height: 28)
        .frame(width: Metrics.minTarget, height: Metrics.minTarget)
        .contentShape(Rectangle())
        return HStack(spacing: 6) {
            if let onTick, let tickLabel {
                Button(action: onTick) { tick }.buttonStyle(.plain).accessibilityLabel(tickLabel)
            } else {
                tick.accessibilityHidden(true)
            }
            MicroLabel("SET \(number)")
            Spacer(minLength: 6)
            Text(text)
                .font(.display(isNext ? 17 : 14, weight: isNext ? .bold : .semibold).monospacedDigit())
                .foregroundStyle(ink.color)
                .lineLimit(1).minimumScaleFactor(0.7)
            if let onEdit {
                Button(action: onEdit) {
                    Image(systemName: "pencil").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(palette.inkMuted.color)
                        .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Change set \(number)")
                .accessibilityHint("Opens weight, pulley, reps and RIR for this set")
            } else {
                Color.clear.frame(width: Metrics.minTarget, height: 1).accessibilityHidden(true)
            }
        }
        .frame(minHeight: 50)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Set \(number), \(text)\(done ? ", done" : "")")
    }

    private func exerciseHeader(def: ExerciseDefinition, ghost: SetSlot?, delta: DeltaBadge?) -> some View {
        VStack(spacing: 6) {
            Text(def.name.uppercased())
                .font(.display(21, weight: .heavy)).tracking(2)
                .foregroundStyle(palette.inkPrimary.color)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(def.name)
            Text(([def.primaryMuscle.rawValue] + def.secondaryMuscles.map(\.rawValue)).joined(separator: " · ").uppercased())
                .font(.display(11, weight: .semibold)).tracking(1.2)
                .foregroundStyle(palette.accent.color)
            Button { editingSetup = true } label: { SetupStrip(text: def.setupSpecs) }
                .buttonStyle(.plain)
                .frame(minHeight: Metrics.minTarget)
                .accessibilityLabel("Setup: \(def.setupSpecs.isEmpty ? "none" : def.setupSpecs)")
                .accessibilityHint("Edit setup")
            HStack(spacing: 8) {
                Text(ghost?.ghostText ?? "LAST: —")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .tracking(0.4)
                    .foregroundStyle(palette.inkMuted.color)
                if let delta {
                    DeltaPill(text: delta.text)
                        .transition(.scale.combined(with: .opacity))
                        .accessibilityLabel("Beats last time by \(delta.text)")
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.75), value: delta)
        }
    }

    /// Compact countdown shown while rest runs in the background; tap to open the Rest screen.
    private func restStrip(_ workout: ActiveWorkout, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let start = workout.restStartedAtISO.flatMap(ISODate.parse) ?? ctx.date
                let remaining = workout.restTargetSec - Int(ctx.date.timeIntervalSince(start))
                HStack(spacing: 8) {
                    BiLabel(.rest, isHeader: false)
                    Spacer()
                    Text(remaining >= 0 ? Fmt.clock(remaining) : "+" + Fmt.clock(-remaining))
                        .font(.display(17, weight: .bold).monospacedDigit())
                        .foregroundStyle((remaining < 0 ? palette.accent : palette.inkPrimary).color)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.inkMuted.color)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .framedTile(palette, padding: 0)
        .accessibilityLabel("Rest running. Open rest timer")
    }

    private func weightBlock(entry: DraftEntry, unit: WeightUnit) -> some View {
        let weight = Fmt.weight(entry.input.weight)
        return VStack(spacing: 10) {
            Button { keypad = .weight } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(weight)
                        .font(.display(58, weight: .bold).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text(unit.rawValue).font(.display(22, weight: .semibold))
                }
                .foregroundStyle(palette.inkPrimary.color)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Weight \(weight) \(unit.rawValue)")
            .accessibilityHint("Opens the keypad")
            StepTrack(accessibilityName: "Weight", accessibilityValueText: "\(weight) \(unit.rawValue)") { dir in
                store.updateInput { $0.weight += Double(dir) * unit.loadStep }
            }
        }
    }

    /// Pulley ratio for cable work. Tap the selected ratio again to mark the exercise as not a cable.
    private func pulleyRow(def: ExerciseDefinition, weight: Double, unit: WeightUnit) -> some View {
        let ratio = def.pulleyRatio
        return HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                BiLabel(.pulley, isHeader: false)
                Text(ratio.map { "\(Fmt.weight(weight / $0.divisor)) \(unit.rawValue) at the handle" } ?? "Not a cable")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(palette.inkMuted.color)
            }
            Spacer(minLength: 4)
            ForEach(PulleyRatio.allCases, id: \.self) { r in
                Button(r.rawValue) {
                    store.setPulley(exerciseId: def.id, ratio: ratio == r ? nil : r)
                    Haptics.tick()
                }
                .buttonStyle(SoftPillStyle(selected: ratio == r, compact: true))
                .accessibilityLabel("Pulley \(r.rawValue)")
                .accessibilityAddTraits(ratio == r ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private func repsBlock(entry: DraftEntry) -> some View {
        if entry.unilateral {
            repsRow(side: "L", value: entry.input.reps, target: .reps) { dir in store.updateInput { $0.reps += dir } }
            repsRow(side: "R", value: entry.input.repsRight, target: .repsRight) { dir in store.updateInput { $0.repsRight += dir } }
        } else {
            repsRow(side: nil, value: entry.input.reps, target: .reps) { dir in store.updateInput { $0.reps += dir } }
        }
    }

    private func repsRow(side: String?, value: Int, target: KeypadTarget, onStep: @escaping (Int) -> Void) -> some View {
        let spoken = side.map { $0 == "L" ? "Left reps" : "Right reps" } ?? "Reps"
        return VStack(spacing: 8) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    BiLabel(.reps, isHeader: false)
                    if let side { MicroLabel(side) }
                }
                Spacer()
                Button { keypad = target } label: {
                    Text("\(value)")
                        .font(.display(42, weight: .bold).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary.color)
                        .contentTransition(.numericText())
                        .frame(minWidth: Metrics.minTarget, minHeight: Metrics.minTarget, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(spoken) \(value)")
                .accessibilityHint("Opens the keypad")
            }
            StepTrack(accessibilityName: spoken, accessibilityValueText: "\(value)", onStep: onStep)
        }
    }

    private func rirBlock(entry: DraftEntry) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .center) {
                BiLabel(.rir, isHeader: false)
                Spacer()
                Toggle(isOn: Binding(get: { entry.unilateral }, set: { store.setUnilateral($0) })) {
                    Text("L / R").font(.display(13, weight: .semibold)).foregroundStyle(palette.inkPrimary.color)
                }
                .toggleStyle(BrassToggleStyle())
                .fixedSize()
                .accessibilityLabel("Unilateral, split left and right")
            }
            StopSlider(title: "Reps in reserve", stops: RIR.allCases, label: \.label,
                       selection: Binding(get: { entry.input.rir }, set: { v in store.updateInput { $0.rir = v } }))
        }
    }

    private func setBars(entry: DraftEntry, done: Int, total: Int, canPlanMore: Bool) -> some View {
        HStack(spacing: 10) {
            SlantBars(total: total, done: done, height: 24, barWidth: total > 5 ? 30 : 46)
                .contextMenu {
                    if done > 0 {
                        Button("Undo set \(done)", systemImage: "arrow.uturn.backward") { store.undoLastSet() }
                    }
                }
                .accessibilityAction(named: "Undo last set") { if done > 0 { store.undoLastSet() } }
            if canPlanMore {
                Button { store.addPlannedSet(); Haptics.tick() } label: {
                    Image(systemName: "plus").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(palette.inkMuted.color)
                        .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add a planned set")
            }
        }
        .frame(maxWidth: .infinity, minHeight: Metrics.minTarget)
    }

    /// Shown in place of the log button once every planned set is in. The sets are already saved; this closes
    /// the exercise so nobody has to reach for the back arrow.
    private func completeButton(done: Int) -> some View {
        Button {
            Haptics.done()
            editingNext = false
            tracking = false
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 22, weight: .bold))
                    .anchorPreference(key: StitchAnchors.self, value: .bounds) { StitchAnchors.Value(button: $0) }
                Text(Lexicon.complete.english.uppercased()).font(.display(14, weight: .bold)).tracking(1.4)
                Text(Lexicon.complete.arabic).font(.system(size: 13)).opacity(0.85).accessibilityHidden(true)
            }
            .foregroundStyle(palette.ctaInk.color)
            .frame(maxWidth: .infinity, minHeight: 58)
            .raised(RoundedRectangle(cornerRadius: 16, style: .continuous), fill: palette.ctaFill, palette: palette)
            .talliTopped(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Complete exercise")
        .accessibilityHint("\(Fmt.count(done, "set")) saved. Returns to the exercise list.")
    }

    /// The quiet way to go past the plan: logs one more set exactly as the log button would.
    private func addSetButton(setNumber: Int, entry: DraftEntry) -> some View {
        Button { logNext(entry) } label: {
            Label("Add set \(setNumber)", systemImage: "plus")
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(palette.inkMuted.color)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Logs one more set and starts rest")
    }

    private func logButton(setNumber: Int, entry: DraftEntry) -> some View {
        Button {
            logNext(entry)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "checkmark").font(.system(size: 22, weight: .bold))
                    .anchorPreference(key: StitchAnchors.self, value: .bounds) { StitchAnchors.Value(button: $0) }
                Text("LOG SET \(setNumber)").font(.display(14, weight: .bold).monospacedDigit()).tracking(1.4)
                Text(Lexicon.logSet.arabic).font(.system(size: 13)).opacity(0.85).accessibilityHidden(true)
            }
            .foregroundStyle(palette.ctaInk.color)
            .frame(maxWidth: .infinity, minHeight: 58)
            .raised(RoundedRectangle(cornerRadius: 16, style: .continuous), fill: palette.ctaFill, palette: palette)
            .talliTopped(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log set \(setNumber)")
        .accessibilityHint("Saves this set and starts rest")
    }

    private func setLog(_ slots: [SetSlot]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(slots.enumerated()), id: \.offset) { i, slot in
                HStack {
                    Text("\(i + 1)").frame(width: 24, alignment: .leading).foregroundStyle(palette.inkMuted.color)
                    Text("\(Fmt.weight(slot.weight)) \(slot.unit.rawValue)")
                    Spacer()
                    Text(slot.repsRight.map { "\(slot.reps) | \($0)" } ?? "\(slot.reps)")
                    Text("@ \(slot.rir.label)").frame(width: 44, alignment: .trailing).foregroundStyle(palette.inkMuted.color)
                }
                .font(.system(size: 14, weight: .medium).monospacedDigit())
                .foregroundStyle(palette.inkPrimary.color)
                .padding(.vertical, 9)
                .accessibilityElement(children: .combine)
                if i < slots.count - 1 { Hairline() }
            }
        }
        .padding(.horizontal, 4)
    }

    // MARK: Rest screen

    private func restScreen(workout: ActiveWorkout, entry: DraftEntry) -> some View {
        let done = WorkoutEngine.slots(entry.logged).count
        let complete = entry.isComplete
        let total = complete ? done : max(entry.plannedSets, done + 1)
        let load = sessionLoad(workout)
        return ScrollView {
            VStack(spacing: 18) {
                BiLabel(.rest, style: .title, size: 28, alignment: .center)
                    .frame(maxWidth: .infinity)
                ZStack {
                    StarRing(band: 30)
                    RotaryDial(targetSec: workout.restTargetSec, startedAt: workout.restStartedAtISO.flatMap(ISODate.parse),
                               onTarget: { store.setRestTarget($0); savedRestTarget = $0 },
                               onToggle: { store.toggleRest(); Haptics.thud() }, prominent: true)
                        .padding(36)
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 300)
                HStack(spacing: 8) {
                    ForEach([60, 90, 120], id: \.self) { sec in
                        Button("\(sec)s") { store.setRestTarget(sec); savedRestTarget = sec; Haptics.tick() }
                            .buttonStyle(SoftPillStyle(selected: workout.restTargetSec == sec, compact: true))
                            .accessibilityLabel("\(sec) seconds")
                            .accessibilityAddTraits(workout.restTargetSec == sec ? .isSelected : [])
                    }
                }
                Hairline()
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        BiLabel(.nextSet)
                        Text(complete ? "\(Fmt.count(done, "set")) done".uppercased() : nextSetText(entry: entry, unit: workout.unit))
                            .font(.display(14, weight: .semibold).monospacedDigit())
                            .foregroundStyle(palette.inkPrimary.color)
                    }
                    Spacer(minLength: 8)
                    SlantBars(total: total, done: done, height: 14, barWidth: 24)
                }
                Hairline()
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        BiLabel(.sessionLoad)
                        Spacer()
                        Text(Fmt.count(Int(load.reduce(0) { $0 + $1.sets }), "set"))
                            .font(.display(12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(palette.inkPrimary.color)
                    }
                    SegmentBar(values: load.map(\.sets))
                    if !load.isEmpty {
                        FlowRow(spacing: 10) {
                            ForEach(Array(load.enumerated()), id: \.offset) { i, part in
                                HStack(spacing: 4) {
                                    Circle().fill(palette.pigment(at: i).color).frame(width: 8, height: 8)
                                    Text("\(part.label) \(Fmt.sets(part.sets))")
                                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                                        .foregroundStyle(palette.inkMuted.color)
                                }
                            }
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 10) {
                if complete {
                    // The timer carries on in the strip above the exercise list.
                    Button(Lexicon.complete.english) { Haptics.done(); editingNext = false; tracking = false }
                        .buttonStyle(SoftPillStyle(selected: true))
                        .accessibilityLabel("Complete exercise")
                        .accessibilityHint("\(Fmt.count(done, "set")) saved. Returns to the exercise list; the timer keeps running")
                }
                Button("Back to set") { restHidden = true }
                    .buttonStyle(SoftPillStyle())
                    .accessibilityHint(complete ? "Add another set; the timer keeps running"
                                                : "Adjust the next set; the timer keeps running")
                Button("Skip rest") { store.toggleRest(); Haptics.tick() }
                    .buttonStyle(SoftPillStyle())
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
            .padding(.bottom, 10)
            .background(palette.canvas.color)
        }
    }

    private func nextSetText(entry: DraftEntry, unit: WeightUnit) -> String {
        setText(weight: entry.input.weight, unit: unit, reps: entry.input.reps,
                repsRight: entry.unilateral ? entry.input.repsRight : nil, toFailure: entry.style == .failure)
    }

    /// Sets logged this session per primary muscle, biggest first; anything past the third pigment folds into "other".
    private func sessionLoad(_ workout: ActiveWorkout) -> [(label: String, sets: Double)] {
        var totals: [Muscle: Double] = [:]
        for entry in workout.entries {
            guard let muscle = store.exercise(entry.exerciseId)?.primaryMuscle else { continue }
            totals[muscle, default: 0] += Double(entry.logged.filter { $0.side != .right }.count)
        }
        let sorted = totals.filter { $0.value > 0 }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.rawValue < $1.key.rawValue }
        var parts = sorted.prefix(2).map { (label: $0.key.rawValue, sets: $0.value) }
        let rest = sorted.dropFirst(2)
        if rest.count == 1, let only = rest.first {
            parts.append((label: only.key.rawValue, sets: only.value))
        } else if !rest.isEmpty {
            parts.append((label: "other", sets: rest.reduce(0) { $0 + $1.value }))
        }
        return parts
    }

    // MARK: Sheets

    @ViewBuilder
    private func keypadSheet(_ target: KeypadTarget) -> some View {
        if let workout = store.active, let entry = workout.current {
            switch target {
            case .weight:
                NumericKeypad(title: "Load", unitLabel: workout.unit.rawValue, initial: entry.input.weight, allowsDecimal: true,
                              range: 0...workout.unit.maxLoad) { v in store.updateInput { $0.weight = v } }
            case .reps:
                NumericKeypad(title: entry.unilateral ? "Left reps" : "Reps", unitLabel: "reps", initial: Double(entry.input.reps),
                              allowsDecimal: false, range: 0...Double(DataValidator.maxReps)) { v in store.updateInput { $0.reps = Int(v) } }
            case .repsRight:
                NumericKeypad(title: "Right reps", unitLabel: "reps", initial: Double(entry.input.repsRight), allowsDecimal: false,
                              range: 0...Double(DataValidator.maxReps)) { v in store.updateInput { $0.repsRight = Int(v) } }
            case .repsDone:
                NumericKeypad(title: "Reps done", unitLabel: "reps", initial: Double(entry.input.reps), allowsDecimal: false,
                              range: 0...Double(DataValidator.maxReps)) { v in
                    store.updateInput { $0.reps = Int(v) }
                    store.logSet()
                    Haptics.thud()
                }
            }
        }
    }

    @ViewBuilder
    private var setupEditor: some View {
        if let entry = store.active?.current, let def = store.exercise(entry.exerciseId) {
            SetupEditor(exerciseName: def.name, initial: def.setupSpecs) { store.updateSetup(exerciseId: def.id, specs: $0) }
        }
    }
}

/// One-field editor for the garment-tag setup strip.
struct SetupEditor: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let exerciseName: String
    let onSave: (String) -> Void
    @State private var text: String
    @FocusState private var focused: Bool

    init(exerciseName: String, initial: String, onSave: @escaping (String) -> Void) {
        self.exerciseName = exerciseName
        self.onSave = onSave
        _text = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MicroLabel("SETUP · \(exerciseName.uppercased())")
            TextField("SEAT: 4 • BENCH: 30° • GRIP: RING", text: $text)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
                .foregroundStyle(palette.inkPrimary.color)
                .padding(14)
                .recessed(RoundedRectangle(cornerRadius: 14, style: .continuous), palette: palette)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(save)
            Text("Separate settings with •").font(.footnote).foregroundStyle(palette.inkMuted.color)
            Button("Save setup", action: save).buttonStyle(PrimaryPillStyle()).frame(maxWidth: .infinity)
        }
        .padding(18)
        .presentationDetents([.height(260)])
        .presentationBackground(palette.canvas.color)
        .onAppear { focused = true }
    }

    private func save() {
        onSave(String(text.prefix(DataValidator.maxSpecsLength)))
        dismiss()
    }
}
