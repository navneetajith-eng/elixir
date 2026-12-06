import Foundation

struct StarterProgram: Identifiable, Sendable {
    let id: String
    let title: String
    let blurb: String
    let presets: [SplitTemplate]
}

enum Seed {
    static let exercises: [ExerciseDefinition] = [
        ex("bench-press", "Bench Press", .chest, [.triceps, .shoulders], "BENCH: FLAT • GRIP: RING"),
        ex("incline-db-press", "Incline DB Press", .chest, [.shoulders, .triceps], "BENCH: 30°"),
        ex("overhead-press", "Overhead Press", .shoulders, [.triceps], "GRIP: SHOULDER WIDTH"),
        ex("cable-lateral-raise", "Cable Lateral Raise", .shoulders, [], "PULLEY: HIP", unilateral: true, pulley: .twoToOne),
        ex("triceps-pushdown", "Triceps Pushdown", .triceps, [], "PULLEY: TOP • ROPE", pulley: .oneToOne),
        ex("pull-up", "Pull-Up", .back, [.biceps], "GRIP: PRONATED"),
        ex("barbell-row", "Barbell Row", .back, [.biceps], "GRIP: 1 THUMB OUT"),
        ex("lat-pulldown", "Lat Pulldown", .back, [.biceps], "SEAT: 4 • PAD: 3", pulley: .oneToOne),
        ex("db-curl", "DB Curl", .biceps, [], "BENCH: 60°"),
        ex("back-squat", "Back Squat", .quads, [.glutes], "RACK: 11 • SAFETY: 5"),
        ex("romanian-deadlift", "Romanian Deadlift", .hamstrings, [.glutes, .back], "GRIP: DOUBLE OVERHAND"),
        ex("leg-press", "Leg Press", .quads, [.glutes], "SEAT: 5 • FEET: MID"),
        ex("bulgarian-split-squat", "Bulgarian Split Squat", .quads, [.glutes], "BENCH: 3 PADS", unilateral: true),
        ex("lying-leg-curl", "Lying Leg Curl", .hamstrings, [], "PAD: 2 • ROM: 4"),
        ex("standing-calf-raise", "Standing Calf Raise", .calves, [], "SHOULDER PAD: 6"),
    ]

    static let splits: [SplitTemplate] = [
        SplitTemplate(name: "push", exerciseIds: ["bench-press", "incline-db-press", "overhead-press", "cable-lateral-raise", "triceps-pushdown"]),
        SplitTemplate(name: "pull", exerciseIds: ["pull-up", "barbell-row", "lat-pulldown", "db-curl"]),
        SplitTemplate(name: "legs", exerciseIds: ["back-squat", "romanian-deadlift", "leg-press", "bulgarian-split-squat", "lying-leg-curl", "standing-calf-raise"]),
    ]

    /// Ready-made programmes offered when building a plan. Each one adds its presets.
    static let programs: [StarterProgram] = [
        StarterProgram(id: "ppl", title: "Push / Pull / Legs", blurb: "3 presets · 3 to 6 days a week", presets: splits),
        StarterProgram(id: "upper-lower", title: "Upper / Lower", blurb: "2 presets · 4 days a week", presets: [
            SplitTemplate(name: "upper", exerciseIds: ["bench-press", "barbell-row", "overhead-press", "lat-pulldown", "db-curl", "triceps-pushdown"]),
            SplitTemplate(name: "lower", exerciseIds: ["back-squat", "romanian-deadlift", "leg-press", "lying-leg-curl", "standing-calf-raise"]),
        ]),
        StarterProgram(id: "full-body", title: "Full Body", blurb: "1 preset · 2 to 3 days a week", presets: [
            SplitTemplate(name: "full body", exerciseIds: ["back-squat", "bench-press", "barbell-row", "overhead-press", "romanian-deadlift"]),
        ]),
    ]

    /// A new install starts with the exercise library and no presets: the lifter picks or builds them.
    static var initialData: AppData {
        AppData(schemaVersion: AppData.currentSchemaVersion, exercises: exercises, sessions: [], splits: [], checklists: [])
    }

    private static func ex(
        _ id: String, _ name: String, _ primary: Muscle, _ secondary: [Muscle], _ specs: String,
        unilateral: Bool = false, pulley: PulleyRatio? = nil
    ) -> ExerciseDefinition {
        ExerciseDefinition(id: id, name: name, primaryMuscle: primary, secondaryMuscles: secondary, setupSpecs: specs,
                           isUnilateralDefault: unilateral, pulleyRatio: pulley)
    }

    #if DEBUG
    /// Five weeks of push/pull/legs for screenshots and manual checks. Debug builds only (`-demo` launch argument).
    static func demoSessions(endingOn now: Date, calendar: Calendar) -> [WorkoutSession] {
        let start = calendar.startOfDay(for: now)
        let pattern = [0, 2, 3, 5]  // days ago within each week block
        let tags: [ContextTag] = [.normal, .sharp, .normal, .underSlept, .normal, .flat, .normal, .jointTight]
        var sessions: [WorkoutSession] = []
        var n = 0
        for week in 0..<5 {
            for offset in pattern {
                let daysAgo = week * 7 + offset + 1
                guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: start),
                      let date = calendar.date(byAdding: .hour, value: 18, to: day) else { continue }
                let split = splits[n % splits.count]
                let progression = Double(week) * 2.5
                let logged = split.exerciseIds.map { id -> LoggedExercise in
                    let def = exercises.first { $0.id == id }
                    let base = baseLoad(id) - progression
                    let unilateral = def?.isUnilateralDefault ?? false
                    var sets: [LoggedSet] = []
                    for i in 0..<3 {
                        let input = SetInput(weight: max(0, base), reps: 8 - i, repsRight: 8 - i - (i == 2 ? 1 : 0),
                                             rir: RIR(rawValue: max(0, 2 - i)) ?? .one)
                        let at = date.addingTimeInterval(Double(sets.count) * 150)
                        sets += WorkoutEngine.makeSets(input: input, unilateral: unilateral, unit: .kg,
                                                       restSec: i == 0 ? 0 : 120, at: at)
                    }
                    return LoggedExercise(exerciseId: id, sets: sets)
                }
                sessions.append(WorkoutSession(id: "demo-\(n)", dateISO: ISODate.string(date), splitName: split.name,
                                               durationSec: 3600 + n * 60, contextTag: tags[n % tags.count], exercises: logged))
                n += 1
            }
        }
        return sessions.sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
    }

    private static func baseLoad(_ id: String) -> Double {
        switch id {
        case "bench-press": 90
        case "back-squat": 120
        case "romanian-deadlift": 110
        case "leg-press": 200
        case "barbell-row", "overhead-press": 60
        case "lat-pulldown": 65
        case "pull-up": 0
        case "incline-db-press": 32.5
        case "standing-calf-raise": 80
        default: 20
        }
    }
    #endif
}
