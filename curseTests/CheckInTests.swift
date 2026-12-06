import Foundation
import Testing
@testable import curse

@Suite("Clock-in flow")
struct CheckInTests {
    @Test func sessionNameListsMusclesAndStaysShort() {
        #expect(WorkoutEngine.sessionName(muscles: []) == "open session")
        #expect(WorkoutEngine.sessionName(muscles: [.chest]) == "chest")
        #expect(WorkoutEngine.sessionName(muscles: [.chest, .shoulders, .triceps]) == "chest · shoulders · triceps")
        #expect(WorkoutEngine.sessionName(muscles: [.chest, .back, .shoulders, .biceps, .triceps]) == "chest · back +3")
        #expect(WorkoutEngine.sessionName(muscles: Muscle.allCases).count <= 40)
    }

    @MainActor @Test func clockInPickExercisesAndFinish() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AppStore(directory: dir, calendar: Fixtures.utc)
        let t0 = Fixtures.wednesday

        store.checkIn(muscles: [], unit: .kg, restTarget: 90, now: t0)
        #expect(store.active == nil)

        store.checkIn(muscles: [.triceps, .chest], unit: .kg, restTarget: 90, now: t0)
        #expect(store.active?.muscles == [.chest, .triceps])
        #expect(store.active?.splitName == "chest · triceps")
        #expect(store.active?.entries.isEmpty == true)

        // A second clock-in never replaces a running session.
        store.checkIn(muscles: [.quads], unit: .kg, restTarget: 90, now: t0)
        #expect(store.active?.muscles == [.chest, .triceps])

        store.openExercise("bench-press")
        store.openExercise("cable-lateral-raise")
        #expect(store.active?.entries.map(\.exerciseId) == ["bench-press", "cable-lateral-raise"])
        #expect(store.active?.currentIndex == 1)
        store.openExercise("bench-press")
        #expect(store.active?.entries.count == 2)
        #expect(store.active?.currentIndex == 0)
        store.openExercise("no-such-exercise")
        #expect(store.active?.entries.count == 2)

        // The muscle focus survives a relaunch mid-session.
        let relaunched = AppStore(directory: dir, calendar: Fixtures.utc)
        #expect(relaunched.active?.muscles == [.chest, .triceps])

        relaunched.updateInput { $0.weight = 80; $0.reps = 6 }
        relaunched.logSet(now: t0.addingTimeInterval(120))
        let session = try #require(relaunched.finishSession(now: t0.addingTimeInterval(1200)))
        #expect(session.muscles == [.chest, .triceps])
        #expect(session.splitName == "chest · triceps")
        #expect(session.exercises.map(\.exerciseId) == ["bench-press"])
        #expect(DataValidator.validate(relaunched.data).isEmpty)
    }

    @Test func sessionMusclesMustBeUnique() {
        var data = Fixtures.sampleData
        data.sessions[0].muscles = [.chest, .chest]
        #expect(DataValidator.validate(data).contains { $0.path.contains("muscles") })
        data.sessions[0].muscles = [.chest, .triceps]
        #expect(DataValidator.validate(data).isEmpty)
    }
}

@Suite("Body weight")
struct BodyWeightTests {
    @MainActor @Test func oneReadingPerDayRoundedToATenth() async {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AppStore(directory: dir, calendar: Fixtures.utc)
        let day = Fixtures.wednesday

        #expect(store.logBodyWeight(80.26, unit: .kg, on: day))
        #expect(store.data.bodyEntries.map(\.weight) == [80.3])
        #expect(store.logBodyWeight(81, unit: .kg, on: day.addingTimeInterval(3600)))
        #expect(store.data.bodyEntries.map(\.weight) == [81])
        #expect(store.logBodyWeight(79.5, unit: .kg, on: day.addingTimeInterval(-86_400)))
        #expect(store.data.bodyEntries.map(\.weight) == [79.5, 81])
        #expect(store.bodyEntriesNewestFirst.first?.weight == 81)

        await store.flush()
        let reopened = AppStore(directory: dir, calendar: Fixtures.utc)
        #expect(reopened.data.bodyEntries.count == 2)
        reopened.deleteBodyEntry(id: reopened.bodyEntriesNewestFirst[0].id)
        #expect(reopened.data.bodyEntries.map(\.weight) == [79.5])
    }

    @MainActor @Test func rejectsReadingsOutOfRange() {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AppStore(directory: dir, calendar: Fixtures.utc)
        for bad in [0, -5, 400.1, Double.nan, Double.infinity] {
            #expect(!store.logBodyWeight(bad, unit: .kg, on: Fixtures.wednesday), "\(bad) kg")
        }
        #expect(!store.logBodyWeight(900.5, unit: .lb, on: Fixtures.wednesday))
        #expect(store.data.bodyEntries.isEmpty)
        #expect(store.logBodyWeight(900, unit: .lb, on: Fixtures.wednesday))
    }

    @Test func validatorChecksEveryReading() {
        var data = Fixtures.sampleData
        data.bodyEntries = [
            BodyEntry(id: "w1", dateISO: "2026-12-01T07:00:00Z", weight: 80, unit: .kg),
            BodyEntry(id: "w1", dateISO: "not a date", weight: 0, unit: .kg),
            BodyEntry(id: "w3", dateISO: "2026-12-02T07:00:00Z", weight: 950, unit: .lb),
        ]
        let paths = DataValidator.validate(data).map(\.path)
        #expect(paths == ["bodyEntries[1].id", "bodyEntries[1].dateISO", "bodyEntries[1].weight", "bodyEntries[2].weight"])
    }

    @Test func version1FilesUpgradeWithoutBodyEntries() throws {
        let current = try Interchange.encodeJSON(Fixtures.sampleData)
        var object = try #require(try JSONSerialization.jsonObject(with: current) as? [String: Any])
        object["schemaVersion"] = 1
        object["bodyEntries"] = nil
        let legacy = try JSONSerialization.data(withJSONObject: object)

        let decoded = try Interchange.decodeJSON(legacy)
        #expect(decoded.schemaVersion == AppData.currentSchemaVersion)
        #expect(decoded.bodyEntries.isEmpty)
        #expect(decoded.sessions == Fixtures.sampleData.sessions)
        #expect(decoded.sessions.allSatisfy { $0.muscles == nil })
    }

    @Test func mergeAddsNewReadingsInDateOrder() {
        var base = Fixtures.sampleData
        base.bodyEntries = [BodyEntry(id: "w2", dateISO: "2026-12-02T07:00:00Z", weight: 80, unit: .kg)]
        var incoming = Fixtures.sampleData
        incoming.bodyEntries = [
            BodyEntry(id: "w2", dateISO: "2026-12-02T07:00:00Z", weight: 99, unit: .kg),
            BodyEntry(id: "w1", dateISO: "2026-12-01T07:00:00Z", weight: 79, unit: .kg),
        ]
        let (merged, _) = Interchange.merge(base, with: incoming)
        #expect(merged.bodyEntries.map(\.id) == ["w1", "w2"])
        #expect(merged.bodyEntries.map(\.weight) == [79, 80])
    }
}

@Suite("Weekly load")
struct WeeklyLoadTests {
    @Test func loadLevelThresholds() {
        #expect(LoadLevel(weeklySets: 0) == .untrained)
        #expect(LoadLevel(weeklySets: 0.2) == .untrained)
        #expect(LoadLevel(weeklySets: 0.5) == .low)
        #expect(LoadLevel(weeklySets: 4.5) == .low)
        #expect(LoadLevel(weeklySets: 5) == .moderate)
        #expect(LoadLevel(weeklySets: 9.5) == .moderate)
        #expect(LoadLevel(weeklySets: 10) == .high)
        #expect(LoadLevel.low < LoadLevel.high)
    }

    @Test func sessionsInAWeekOldestFirst() {
        let data = Fixtures.sampleData
        let thisWeek = Analytics.sessions(data.sessions.reversed(), inWeekContaining: Fixtures.wednesday, calendar: Fixtures.utc)
        #expect(thisWeek.map(\.id) == ["s1", "s2"])
        let lastWeek = Analytics.sessions(data.sessions, inWeekContaining: Fixtures.wednesday.addingTimeInterval(-7 * 86_400),
                                          calendar: Fixtures.utc)
        #expect(lastWeek.isEmpty)
    }

    @Test func daysSinceEachMuscleWasTrainedDirectly() {
        let data = Fixtures.sampleData
        let days = Analytics.daysSinceTrained(sessions: data.sessions, exercises: data.exercises,
                                              now: Fixtures.wednesday.addingTimeInterval(86_400), calendar: Fixtures.utc)
        #expect(days[.chest] == 3)
        #expect(days[.shoulders] == 3)
        #expect(days[.quads] == 1)
        // Secondary movers (glutes under the squat, triceps under the bench) do not count as trained directly.
        #expect(days[.glutes] == nil)
        #expect(days[.triceps] == nil)
    }

    @Test func stitchCountIsClampedToTheChartRows() {
        #expect(StitchColumns.stitches(for: 0, cellValue: 2, rows: 7) == 0)
        #expect(StitchColumns.stitches(for: 0.4, cellValue: 2, rows: 7) == 1)
        #expect(StitchColumns.stitches(for: 6, cellValue: 2, rows: 7) == 3)
        #expect(StitchColumns.stitches(for: 100, cellValue: 2, rows: 7) == 7)
        #expect(StitchColumns.stitches(for: 5, cellValue: 0, rows: 7) == 0)
    }
}
