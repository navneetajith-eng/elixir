import Foundation
@testable import curse

enum Fixtures {
    static var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    /// Wednesday 2026-12-02 12:00 UTC.
    static let wednesday = ISODate.parse("2026-12-02T12:00:00Z")!

    static func set(_ weight: Double, _ reps: Int, rir: RIR = .one, side: Side? = .both, id: String = UUID().uuidString,
                    at iso: String = "2026-12-02T12:00:00Z") -> LoggedSet {
        LoggedSet(id: id, weight: weight, unit: .kg, reps: reps, rir: rir, side: side, restSec: 90, completedAtISO: iso)
    }

    static func session(_ id: String, _ iso: String, _ exercises: [LoggedExercise], tag: ContextTag = .normal,
                        split: String = "push") -> WorkoutSession {
        WorkoutSession(id: id, dateISO: iso, splitName: split, durationSec: 3600, contextTag: tag, exercises: exercises)
    }

    static var sampleData: AppData {
        var data = Seed.initialData
        data.sessions = [
            session("s1", "2026-11-30T18:00:00Z", [
                LoggedExercise(exerciseId: "bench-press", sets: [set(90, 8, id: "a1"), set(90, 7, rir: .zero, id: "a2")]),
                LoggedExercise(exerciseId: "cable-lateral-raise",
                               sets: [set(10, 12, side: .left, id: "a3"), set(10, 11, side: .right, id: "a4")]),
            ], tag: .sharp),
            session("s2", "2026-12-02T18:00:00Z", [
                LoggedExercise(exerciseId: "back-squat", sets: [set(120, 5, rir: .two, id: "b1")]),
            ], tag: .underSlept, split: "legs, heavy \"top\" day"),
        ]
        data.checklists = [DailyChecklist(dayKey: "2026-12-02", done: ["Creatine", "Mobility"])]
        return data
    }
}
