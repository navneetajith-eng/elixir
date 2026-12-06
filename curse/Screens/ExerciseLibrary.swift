import SwiftUI

/// The exercise list, grouped by primary muscle as on the Workout board, plus the custom exercise builder.
struct ExerciseLibrary: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var building = false

    /// Hems for the muscle cards in turn. Every third card is left plain so a long list stays calm.
    private static let accents: [HemAccent?] = [.fineNet, nil, .teeth]

    /// Muscles that have at least one exercise, in the model's order, each with its exercises in library order.
    private var groups: [(muscle: Muscle, exercises: [ExerciseDefinition])] {
        Muscle.allCases.compactMap { muscle in
            let own = store.data.exercises.filter { $0.primaryMuscle == muscle }
            return own.isEmpty ? nil : (muscle, own)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold))
                            .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.inkPrimary.color)
                    .accessibilityLabel("Back")
                    // The glyph, not its 44 pt target, lines up near the cards' leading edge.
                    .padding(.leading, -8)
                    BiLabel(.exerciseLibrary, style: .title, size: 18, lines: 2)
                    Spacer(minLength: 8)
                    Button("New exercise") { building = true }.buttonStyle(SoftPillStyle(compact: true))
                }
                ScriptDivider()
                summary
                ForEach(Array(groups.enumerated()), id: \.element.muscle) { index, group in
                    // The list never ends on a plain card.
                    let accent = Self.accents[index % Self.accents.count] ?? (index == groups.count - 1 ? .teeth : nil)
                    muscleCard(group.muscle, group.exercises, accent: accent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
        .mask { Rectangle().ignoresSafeArea(edges: .bottom) }
        .background(palette.canvas.color.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $building) { ExerciseBuilder() }
    }

    // MARK: Summary

    private var summary: some View {
        let total = store.data.exercises.count
        let muscles = groups.count
        return VStack(alignment: .leading, spacing: 8) {
            BiLabel(.exercises, showsArabic: false)
            HStack(alignment: .firstTextBaseline, spacing: 24) {
                stat("\(total)", "TOTAL")
                stat("\(muscles)", muscles == 1 ? "MUSCLE" : "MUSCLES")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lettered(Lexicon.exercises.headWord, palette: palette, size: 56, rise: 0.2)
        .hemmedTile(palette, accent: .ribbon, clearance: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Fmt.count(total, "exercise")) across \(Fmt.count(muscles, "muscle"))")
    }

    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.display(24, weight: .semibold).monospacedDigit()).foregroundStyle(palette.inkPrimary.color)
            MicroLabel(caption)
        }
    }

    // MARK: Muscle cards

    @ViewBuilder
    private func muscleCard(_ muscle: Muscle, _ exercises: [ExerciseDefinition], accent: HemAccent?) -> some View {
        let card = VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(muscle.rawValue.uppercased())
                    .font(.display(13, weight: .bold)).tracking(1.4)
                    .foregroundStyle(palette.inkPrimary.color)
                    .accessibilityLabel(muscle.rawValue)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(exercises.count)")
                    .font(.display(11, weight: .semibold).monospacedDigit()).tracking(1)
                    .foregroundStyle(palette.inkMuted.color)
                    .accessibilityLabel(Fmt.count(exercises.count, "exercise"))
            }
            .frame(minHeight: 28)
            .padding(.bottom, 8)
            ForEach(exercises) { exercise in
                Hairline()
                row(exercise)
            }
        }
        if let accent {
            card.hemmedTile(palette, padding: 14, accent: accent)
        } else {
            card.padding(.bottom, -4).framedTile(palette, padding: 14)
        }
    }

    /// The card names the primary muscle, so a row lists only the muscles that share the work.
    private func row(_ exercise: ExerciseDefinition) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text(exercise.name).font(.system(size: 16, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.8)
                if !exercise.secondaryMuscles.isEmpty {
                    Text("+ " + exercise.secondaryMuscles.map { "\($0.rawValue) ½" }.joined(separator: " · "))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.inkMuted.color)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                if exercise.isUnilateralDefault { MicroLabel("L / R") }
                if let ratio = exercise.pulleyRatio { MicroLabel("PULLEY \(ratio.rawValue)") }
            }
        }
        .foregroundStyle(palette.inkPrimary.color)
        .padding(.vertical, 8)
        .frame(minHeight: Metrics.minTarget)
        .accessibilityElement(children: .combine)
    }
}

struct ExerciseBuilder: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var primary: Muscle = .chest
    @State private var secondary: Set<Muscle> = []
    @State private var specs = ""
    @State private var unilateral = false
    @State private var pulley: PulleyRatio?
    @State private var error: String?
    private let onCreate: ((ExerciseDefinition) -> Void)?

    init(name: String = "", primary: Muscle = .chest, onCreate: ((ExerciseDefinition) -> Void)? = nil) {
        _name = State(initialValue: name)
        _primary = State(initialValue: primary)
        self.onCreate = onCreate
    }

    var body: some View {
        let unnamed = name.trimmingCharacters(in: .whitespaces).isEmpty
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("NEW EXERCISE")
                    .font(.display(22, weight: .heavy)).tracking(22 * 0.14)
                    .foregroundStyle(palette.title.color)
                    .accessibilityLabel("New exercise")
                    .accessibilityAddTraits(.isHeader)
                ScriptDivider()
                field("Name", text: $name, placeholder: "Pec Deck")
                    .framedTile(palette)
                VStack(alignment: .leading, spacing: 14) {
                    section("Primary mover", note: "1 SET") {
                        ForEach(Muscle.allCases) { m in
                            Button(m.rawValue) {
                                primary = m
                                secondary.remove(m)
                                Haptics.tick()
                            }
                            .buttonStyle(SoftPillStyle(selected: primary == m, compact: true))
                            .accessibilityAddTraits(primary == m ? .isSelected : [])
                        }
                    }
                    Hairline()
                    section("Secondary movers", note: "½ SET") {
                        ForEach(Muscle.allCases.filter { $0 != primary }) { m in
                            Button(m.rawValue) {
                                if secondary.contains(m) { secondary.remove(m) } else { secondary.insert(m) }
                                Haptics.tick()
                            }
                            .buttonStyle(SoftPillStyle(selected: secondary.contains(m), compact: true))
                            .accessibilityAddTraits(secondary.contains(m) ? .isSelected : [])
                        }
                    }
                }
                .hemmedTile(palette, accent: .fineNet, clearance: 8)
                VStack(alignment: .leading, spacing: 14) {
                    field("Setup", text: $specs, placeholder: "SEAT: 4 • GRIP: NEUTRAL")
                    // The toggle's 44 pt row would sit looser than the 14 pt rhythm of the card.
                    Toggle("Unilateral by default (L / R)", isOn: $unilateral).toggleStyle(PillToggleStyle())
                        .padding(.vertical, -7)
                    Hairline()
                    VStack(alignment: .leading, spacing: 8) {
                        BiLabel(.pulley)
                        FlowRow(spacing: 8) {
                            Button("none") { pulley = nil }.buttonStyle(SoftPillStyle(selected: pulley == nil, compact: true))
                                .accessibilityAddTraits(pulley == nil ? .isSelected : [])
                            ForEach(PulleyRatio.allCases, id: \.self) { r in
                                Button(r.rawValue) { pulley = r }.buttonStyle(SoftPillStyle(selected: pulley == r, compact: true))
                                    .accessibilityAddTraits(pulley == r ? .isSelected : [])
                            }
                        }
                    }
                }
                .hemmedTile(palette, accent: .teeth, clearance: 8)
                if let error {
                    Text(error).font(.footnote).foregroundStyle(palette.accent.color)
                }
                Button("Save exercise", action: save)
                    .buttonStyle(PrimaryPillStyle())
                    .frame(maxWidth: .infinity)
                    .disabled(unnamed)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        // Rows scroll away under this strip, not behind the grabber.
        .safeAreaInset(edge: .top, spacing: 0) { palette.canvas.color.frame(height: 24) }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(palette.canvas.color)
    }

    /// Caps label in the section type of `BiLabel`, for the form's terms that have no Arabic pairing.
    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.display(13, weight: .semibold)).tracking(13 * 0.08)
            .foregroundStyle(palette.inkPrimary.color)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            sectionLabel(label)
            TextField(label, text: text, prompt: Text(placeholder).foregroundStyle(palette.inkPrimary.alpha(0.66).color))
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(palette.inkPrimary.color)
                .padding(.horizontal, 12)
                .frame(minHeight: Metrics.minTarget)
                .background { KhoosPlait(tone: palette.inkMuted.alpha(0.06)).clipShape(shape) }
                .recessed(shape, palette: palette)
                .accessibilityLabel(label)
        }
    }

    /// A labelled row of pills; `note` is how much one set of the exercise counts towards those muscles.
    private func section<Content: View>(_ title: String, note: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                sectionLabel(title)
                Spacer(minLength: 8)
                MicroLabel(note)
            }
            FlowRow(spacing: 8) { content() }
        }
    }

    private func save() {
        let ordered = Muscle.allCases.filter { secondary.contains($0) }
        switch store.addExercise(name: name, primary: primary, secondary: ordered, setupSpecs: specs, unilateral: unilateral, pulley: pulley) {
        case .success(let def):
            Haptics.thud()
            dismiss()
            onCreate?(def)
        case .failure(let issue):
            error = issue.message.prefix(1).uppercased() + issue.message.dropFirst()
        }
    }
}
