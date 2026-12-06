import SwiftUI

/// Builds presets one question per screen. Ready-made asks which programmes to add; build-your-own asks for a
/// name, muscles and exercises. Both end on the same two questions: the usual sets and reps, and the usual style.
struct PresetSurvey: View {
    enum Mode: Identifiable, Hashable {
        case readyMade
        case custom(editing: SplitTemplate?)

        var id: String {
            switch self {
            case .readyMade: "ready-made"
            case .custom(let editing): "custom-" + (editing?.name ?? "")
            }
        }
    }

    private enum Step { case programs, name, muscles, exercises, volume, style }

    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let mode: Mode
    private let onSaved: (() -> Void)?
    private let editing: SplitTemplate?

    @State private var stepIndex = 0
    @State private var programs: Set<String> = []
    @State private var name: String
    @State private var muscles: Set<Muscle>
    @State private var exerciseIds: Set<String>
    @State private var sets: Int
    @State private var reps: Int
    @State private var style: SetStyle
    @State private var error: String?
    @FocusState private var nameFocused: Bool

    init(mode: Mode, onSaved: (() -> Void)? = nil) {
        self.mode = mode
        self.onSaved = onSaved
        if case .custom(let preset) = mode { editing = preset } else { editing = nil }
        _name = State(initialValue: editing?.name ?? "")
        _muscles = State(initialValue: [])
        _exerciseIds = State(initialValue: Set(editing?.exerciseIds ?? []))
        _sets = State(initialValue: editing?.sets ?? 3)
        _reps = State(initialValue: editing?.reps ?? 10)
        _style = State(initialValue: editing?.style ?? .straight)
    }

    private var steps: [Step] {
        mode == .readyMade ? [.programs, .volume, .style] : [.name, .muscles, .exercises, .volume, .style]
    }

    private var step: Step { steps[min(stepIndex, steps.count - 1)] }
    private var isLast: Bool { stepIndex == steps.count - 1 }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Why the current answer can't be accepted yet; nil when it can.
    private var blocker: String? {
        switch step {
        case .programs:
            return programs.isEmpty ? "Pick at least one." : nil
        case .name:
            if trimmedName.isEmpty { return "Give it a name." }
            if trimmedName.count > SplitTemplate.maxNameLength { return "Keep it under \(SplitTemplate.maxNameLength) characters." }
            let taken = store.data.splits.contains {
                $0.name != editing?.name && $0.name.compare(trimmedName, options: .caseInsensitive) == .orderedSame
            }
            return taken ? "You already have a preset with that name." : nil
        case .muscles:
            return muscles.isEmpty ? "Pick at least one muscle group." : nil
        case .exercises:
            return exerciseIds.isEmpty ? "Pick at least one exercise." : nil
        case .volume, .style:
            return nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    question
                    answer
                    if let error {
                        Text(error).font(.footnote).foregroundStyle(palette.accent.color)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
        .background(palette.canvas.color.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        .presentationBackground(palette.canvas.color)
        .interactiveDismissDisabled(stepIndex > 0)
        .onAppear {
            if muscles.isEmpty {
                muscles = Set((editing?.exerciseIds ?? []).compactMap { store.exercise($0)?.primaryMuscle })
            }
        }
    }

    // MARK: Chrome

    private var header: some View {
        VStack(spacing: 10) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.inkPrimary.color)
                        .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close without saving")
                Spacer()
                MicroLabel("QUESTION \(stepIndex + 1) OF \(steps.count)")
                Spacer()
                Color.clear.frame(width: Metrics.minTarget, height: Metrics.minTarget).accessibilityHidden(true)
            }
            HStack(spacing: 4) {
                ForEach(steps.indices, id: \.self) { index in
                    Capsule().fill((index <= stepIndex ? palette.hardware : palette.inkMuted.alpha(0.25)).color)
                        .frame(height: 4)
                }
            }
            .padding(.horizontal, 18)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if stepIndex > 0 {
                Button("Back") { error = nil; stepIndex -= 1; Haptics.tick() }
                    .buttonStyle(SoftPillStyle())
            }
            Button {
                advance()
            } label: {
                Text(isLast ? (mode == .readyMade ? "ADD PRESETS" : "SAVE PRESET") : "NEXT")
                    .font(.display(13, weight: .bold)).tracking(1.2)
                    .foregroundStyle((blocker == nil ? palette.ctaInk : palette.inkMuted).color)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .raised(RoundedRectangle(cornerRadius: 16, style: .continuous),
                            fill: blocker == nil ? palette.ctaFill : palette.recessed, palette: palette, shadow: blocker == nil)
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(blocker != nil)
            .accessibilityHint(blocker ?? "")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(palette.canvas.color)
    }

    private var question: some View {
        let (title, detail): (String, String) = switch step {
        case .programs: ("Which programmes do you want?", "Each one adds its training days as presets. Pick as many as you like.")
        case .name: ("What do you call this day?", "For example Push, Arms or Upper A.")
        case .muscles: ("Which muscle groups?", "Everything you train on this day.")
        case .exercises: ("Which exercises?", "Your most used come first. You can still add others during a workout.")
        case .volume: ("How many sets and reps do you usually do?", "One answer for every exercise. You can change it later.")
        case .style: ("How do you usually run your sets?", "You can switch style for any exercise during a workout.")
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.display(20, weight: .heavy)).tracking(0.6)
                .foregroundStyle(palette.inkPrimary.color)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(detail).font(.system(size: 14)).foregroundStyle(palette.inkMuted.color)
                .fixedSize(horizontal: false, vertical: true)
            // An empty name needs no telling; a taken or overlong one does.
            if let blocker, !(step == .name && trimmedName.isEmpty) {
                Text(blocker).font(.system(size: 13, weight: .semibold))
                    .foregroundStyle((step == .name ? palette.accent : palette.inkMuted).color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Answers

    @ViewBuilder
    private var answer: some View {
        switch step {
        case .programs: programList
        case .name: nameField
        case .muscles: muscleGrid
        case .exercises: exerciseList
        case .volume: volumeSteppers
        case .style: styleList
        }
    }

    private func choiceCard(title: String, detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        let ink = selected ? palette.ctaInk : palette.inkPrimary
        let content = HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title.uppercased()).font(.display(13, weight: .bold)).tracking(1.2).foregroundStyle(ink.color)
                Text(detail).font(.system(size: 13, weight: .medium))
                    .foregroundStyle((selected ? palette.ctaInk.alpha(0.85) : palette.inkMuted).color)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if selected {
                Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(ink.color)
            }
        }
        .frame(minHeight: 48)
        return Button {
            action()
            Haptics.tick()
        } label: {
            Group {
                if selected { content.heroCard(palette, padding: 14) } else { content.framedTile(palette, padding: 14) }
            }
            .contentShape(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(detail)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var programList: some View {
        VStack(spacing: 10) {
            ForEach(Seed.programs) { program in
                choiceCard(title: program.title, detail: program.blurb, selected: programs.contains(program.id)) {
                    if programs.contains(program.id) { programs.remove(program.id) } else { programs.insert(program.id) }
                }
            }
        }
    }

    private var nameField: some View {
        TextField("Push", text: $name)
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(palette.inkPrimary.color)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.words)
            .submitLabel(.next)
            .focused($nameFocused)
            .onSubmit { advance() }
            // Focus is asked for by the field itself: asking from the sheet's root is too early to take.
            .onAppear { if editing == nil { nameFocused = true } }
            .padding(14)
            .recessed(RoundedRectangle(cornerRadius: 14, style: .continuous), palette: palette)
            .accessibilityLabel("Preset name")
    }

    private var muscleGrid: some View {
        FlowRow(spacing: 8) {
            ForEach(Muscle.allCases) { muscle in
                Button(muscle.rawValue.capitalized) {
                    if muscles.contains(muscle) { muscles.remove(muscle) } else { muscles.insert(muscle) }
                    Haptics.tick()
                }
                .buttonStyle(SoftPillStyle(selected: muscles.contains(muscle)))
                .accessibilityAddTraits(muscles.contains(muscle) ? .isSelected : [])
            }
        }
    }

    private func ranked(_ muscle: Muscle) -> [ExerciseDefinition] {
        Analytics.rank(store.data.exercises.filter { $0.primaryMuscle == muscle },
                       usage: Analytics.usageCounts(sessions: store.data.sessions))
    }

    private var exerciseList: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Muscle.allCases.filter(muscles.contains)) { muscle in
                let options = ranked(muscle)
                VStack(alignment: .leading, spacing: 0) {
                    MicroLabel(muscle.rawValue.uppercased()).padding(.bottom, 6)
                    if options.isEmpty {
                        Text("No exercises for this muscle yet. Add one during a workout.")
                            .font(.system(size: 13)).foregroundStyle(palette.inkMuted.color)
                    }
                    ForEach(Array(options.enumerated()), id: \.element.id) { index, exercise in
                        if index > 0 { Hairline() }
                        exerciseRow(exercise)
                    }
                }
                .framedTile(palette, padding: 14)
            }
        }
    }

    private func exerciseRow(_ exercise: ExerciseDefinition) -> some View {
        let picked = exerciseIds.contains(exercise.id)
        return Button {
            if picked { exerciseIds.remove(exercise.id) } else { exerciseIds.insert(exercise.id) }
            Haptics.tick()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle((picked ? palette.accent : palette.inkMuted.alpha(0.5)).color)
                Text(exercise.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(palette.inkPrimary.color)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(exercise.name)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    private var volumeSteppers: some View {
        VStack(spacing: 14) {
            stepper(.sets, value: sets, range: SplitTemplate.setsRange) { sets = $0 }
            Hairline()
            stepper(.reps, value: reps, range: SplitTemplate.repsRange) { reps = $0 }
        }
        .framedTile(palette, padding: 14)
    }

    private func stepper(_ term: Lexicon, value: Int, range: ClosedRange<Int>, set: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .center) {
                BiLabel(term, isHeader: false)
                Spacer()
                Text("\(value)")
                    .font(.display(42, weight: .bold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary.color)
                    .contentTransition(.numericText())
            }
            StepTrack(accessibilityName: term.english, accessibilityValueText: "\(value)") { direction in
                set(min(range.upperBound, max(range.lowerBound, value + direction)))
            }
        }
    }

    private var styleList: some View {
        VStack(spacing: 10) {
            ForEach(SetStyle.allCases) { option in
                choiceCard(title: option.title, detail: option.blurb, selected: style == option) { style = option }
            }
        }
    }

    // MARK: Flow

    private func advance() {
        guard blocker == nil else { return }
        error = nil
        if step == .muscles { alignExercises() }
        guard isLast else {
            nameFocused = false
            stepIndex += 1
            Haptics.tick()
            return
        }
        save()
    }

    /// Drops exercises of muscles that were unpicked, and starts each newly picked muscle with its two most used.
    private func alignExercises() {
        exerciseIds = exerciseIds.filter { id in store.exercise(id).map { muscles.contains($0.primaryMuscle) } ?? false }
        for muscle in muscles {
            let options = ranked(muscle)
            if !options.contains(where: { exerciseIds.contains($0.id) }) {
                exerciseIds.formUnion(options.prefix(2).map(\.id))
            }
        }
    }

    private func save() {
        var results: [Result<SplitTemplate, ValidationIssue>] = []
        switch mode {
        case .readyMade:
            for program in Seed.programs where programs.contains(program.id) {
                for var preset in program.presets {
                    preset.exerciseIds = preset.exerciseIds.filter { store.exercise($0) != nil }
                    preset.sets = sets
                    preset.reps = reps
                    preset.style = style
                    results.append(store.savePreset(preset))
                }
            }
        case .custom:
            // Muscle order, then most used first: the order the board shows them in.
            let ordered = Muscle.allCases.flatMap { ranked($0) }.map(\.id).filter(exerciseIds.contains)
            let preset = SplitTemplate(name: trimmedName, exerciseIds: ordered, sets: sets, reps: reps, style: style,
                                       exerciseStyles: editing?.exerciseStyles)
            results.append(store.savePreset(preset, replacing: editing?.name))
        }
        for case .failure(let issue) in results {
            error = "Couldn't save: \(issue.message)."
            return
        }
        Haptics.done()
        dismiss()
        onSaved?()
    }
}
