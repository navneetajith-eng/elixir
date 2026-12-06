import Foundation
import Testing
@testable import curse

@Suite("Analytics")
struct AnalyticsTests {
    let cal = Fixtures.utc

    @Test func fractionalWeeklyVolume() {
        let data = Fixtures.sampleData
        let volume = Analytics.weeklyVolume(sessions: data.sessions, exercises: data.exercises,
                                            weekContaining: Fixtures.wednesday, calendar: cal)
        let byMuscle = Dictionary(uniqueKeysWithValues: volume.map { ($0.muscle, $0.sets) })
        // Bench: 2 sets → chest 2, triceps 1, shoulders 1. Lateral raise L+R pair → shoulders +1. Squat → quads 1, glutes 0.5.
        #expect(byMuscle[.chest] == 2)
        #expect(byMuscle[.triceps] == 1)
        #expect(byMuscle[.shoulders] == 2)
        #expect(byMuscle[.quads] == 1)
        #expect(byMuscle[.glutes] == 0.5)
        #expect(volume.first?.muscle == .chest || volume.first?.muscle == .shoulders)
    }

    @Test func volumeIgnoresOtherWeeks() {
        let data = Fixtures.sampleData
        let nextWeek = cal.date(byAdding: .day, value: 7, to: Fixtures.wednesday)!
        #expect(Analytics.weeklyVolume(sessions: data.sessions, exercises: data.exercises,
                                       weekContaining: nextWeek, calendar: cal).isEmpty)
    }

    @Test func dailyLoadIsEffortWeighted() {
        let load = Analytics.dailyLoad(sessions: Fixtures.sampleData.sessions, days: 3, endingOn: Fixtures.wednesday, calendar: cal)
        // Mon: 3 sets at RIR ≤1 → 3.0. Tue: none. Wed: 1 set at RIR 2 → 0.85.
        #expect(load == [3.0, 0, 0.85])
    }

    @Test func readinessDropsAfterLoadAndRespondsToTags() {
        let r = Analytics.readiness(load: [0, 20, 0, 0], tags: [nil, nil, nil, .underSlept])
        #expect(r[0] == 100)
        #expect(r[1] == 100)
        #expect(r[2] < 100)
        #expect(r[3] < r[2])
        #expect(r.allSatisfy { (0...100).contains($0) })
    }

    @Test func cadenceGridMarksTrainingDays() {
        let grid = Analytics.cadence(sessions: Fixtures.sampleData.sessions, weeks: 2, endingOn: Fixtures.wednesday, calendar: cal)
        #expect(grid.count == 2)
        #expect(grid[1] == [true, false, true, false, false, false, false])
        #expect(grid[0].allSatisfy { !$0 })
    }

    @Test func weeklyTonnageSumsEverySideAndConvertsUnits() {
        let iso = ISODate.string(Fixtures.wednesday)
        let lastWeek = ISODate.string(cal.date(byAdding: .day, value: -7, to: Fixtures.wednesday)!)
        let sessions = [
            Fixtures.session("a", iso, [LoggedExercise(exerciseId: "bench-press", sets: [
                Fixtures.set(100, 5, id: "a1"),
                Fixtures.set(20, 10, side: .left, id: "a2"), Fixtures.set(20, 8, side: .right, id: "a3"),
            ])]),
            Fixtures.session("b", lastWeek, [LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(500, 5, id: "b1")])]),
        ]
        let kg = Analytics.weeklyTonnage(sessions: sessions, weekContaining: Fixtures.wednesday, unit: .kg, calendar: cal)
        #expect(kg == 500 + 200 + 160)
        let lb = Analytics.weeklyTonnage(sessions: sessions, weekContaining: Fixtures.wednesday, unit: .lb, calendar: cal)
        #expect(abs(lb - 860 * 2.20462) < 0.001)
        #expect(Analytics.sessionsInWeek(sessions: sessions, containing: Fixtures.wednesday, calendar: cal) == 1)
    }

    @Test func cadenceSplitsIndexEachDayBySplitWithLatestWinning() {
        func day(_ offset: Int, hour: Int = 9) -> String {
            let d = cal.date(byAdding: .day, value: offset, to: Fixtures.wednesday)!
            return ISODate.string(cal.date(bySettingHour: hour, minute: 0, second: 0, of: d)!)
        }
        let sessions = [
            Fixtures.session("a", day(-2), [], split: "pull"),             // Monday
            Fixtures.session("b", day(0, hour: 8), [], split: "push"),     // Wednesday, early
            Fixtures.session("c", day(0, hour: 18), [], split: "legs"),    // Wednesday, later: wins
            Fixtures.session("d", day(-7), [], split: "arms"),             // last Wednesday, unknown split
        ]
        let grid = Analytics.cadenceSplits(sessions: sessions, weeks: 2, endingOn: Fixtures.wednesday, calendar: cal,
                                           splitOrder: ["push", "pull", "legs"])
        #expect(grid.count == 2)
        #expect(grid[1] == [1, nil, 2, nil, nil, nil, nil])
        #expect(grid[0] == [nil, nil, 3, nil, nil, nil, nil])
        #expect(Analytics.cadence(sessions: sessions, weeks: 2, endingOn: Fixtures.wednesday, calendar: cal)
            == grid.map { $0.map { $0 != nil } })
        #expect(Analytics.cadenceSplits(sessions: sessions, weeks: 0, endingOn: Fixtures.wednesday, calendar: cal,
                                        splitOrder: []).isEmpty)
    }

    @Test func streakCountsCompletedWeeksAndToleratesUnfinishedCurrentWeek() {
        func day(_ offset: Int) -> String {
            ISODate.string(cal.date(byAdding: .day, value: offset, to: Fixtures.wednesday)!)
        }
        // Three prior weeks with 3 sessions each (Mon, Wed, Fri relative to this Wednesday), current week 1 session.
        var sessions: [WorkoutSession] = []
        for week in 1...3 {
            for d in [-2, 0, 2] {
                sessions.append(Fixtures.session("w\(week)d\(d)", day(-7 * week + d), []))
            }
        }
        sessions.append(Fixtures.session("now", day(0), []))
        #expect(Analytics.streak(sessions: sessions, target: 3, now: Fixtures.wednesday, calendar: cal) == 3)
        sessions.append(Fixtures.session("now2", day(-1), []))
        sessions.append(Fixtures.session("now3", day(-2), []))
        #expect(Analytics.streak(sessions: sessions, target: 3, now: Fixtures.wednesday, calendar: cal) == 4)
    }

    @Test func rankPutsMostUsedFirstAndFiltersByEveryWord() {
        let data = Fixtures.sampleData
        let usage = Analytics.usageCounts(sessions: data.sessions + [
            Fixtures.session("s3", "2026-12-01T18:00:00Z", [LoggedExercise(exerciseId: "incline-db-press", sets: [Fixtures.set(30, 10)])]),
            Fixtures.session("s4", "2026-12-01T19:00:00Z", [
                LoggedExercise(exerciseId: "incline-db-press", sets: [Fixtures.set(30, 10), Fixtures.set(30, 9)]),
                LoggedExercise(exerciseId: "overhead-press", sets: []),
            ]),
        ])
        // Counted per session, not per set; an exercise with no sets isn't counted.
        #expect(usage["incline-db-press"] == 2)
        #expect(usage["bench-press"] == 1)
        #expect(usage["overhead-press"] == nil)

        let chest = data.exercises.filter { $0.primaryMuscle == .chest }
        #expect(Analytics.rank(chest, usage: usage).prefix(2).map(\.id) == ["incline-db-press", "bench-press"])
        // No usage: library order is kept.
        #expect(Analytics.rank(chest, usage: [:]).map(\.id) == chest.map(\.id))

        #expect(Analytics.rank(data.exercises, usage: usage, query: "press").first?.id == "incline-db-press")
        #expect(Analytics.rank(data.exercises, usage: usage, query: "PRESS db").map(\.id) == ["incline-db-press"])
        #expect(Analytics.rank(data.exercises, usage: usage, query: "zzz").isEmpty)
    }

    @Test func recordsNeedEarlierHistoryAndABetterEstimatedMax() {
        let earlier = Fixtures.session("old", "2026-11-25T18:00:00Z", [
            LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(90, 8)]),
            LoggedExercise(exerciseId: "back-squat", sets: [Fixtures.set(120, 5)]),
        ])
        let today = Fixtures.session("new", "2026-12-02T18:00:00Z", [
            // Same weight, one more rep: a record.
            LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(90, 9), Fixtures.set(90, 7)]),
            // Lighter for the same reps: not a record.
            LoggedExercise(exerciseId: "back-squat", sets: [Fixtures.set(110, 5)]),
            // First time: not a record.
            LoggedExercise(exerciseId: "overhead-press", sets: [Fixtures.set(50, 8)]),
        ])
        let later = Fixtures.session("later", "2026-12-04T18:00:00Z", [
            LoggedExercise(exerciseId: "back-squat", sets: [Fixtures.set(60, 5)]),
        ])
        let records = Analytics.records(in: today, among: [later, today, earlier])
        #expect(records == [SessionRecord(exerciseId: "bench-press", weight: 90, unit: .kg, reps: 9)])
        // Sessions after this one never count as history.
        #expect(Analytics.records(in: earlier, among: [later, today, earlier]).isEmpty)
    }

    @Test func strengthSeriesTakesEachSessionsBestSetOldestFirst() {
        let sessions = [
            Fixtures.session("b", "2026-12-02T18:00:00Z", [
                LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(90, 9), Fixtures.set(95, 3)]),
            ]),
            Fixtures.session("a", "2026-11-25T18:00:00Z", [
                LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(90, 8)]),
                LoggedExercise(exerciseId: "back-squat", sets: [Fixtures.set(120, 5)]),
            ]),
            // No load: skipped.
            Fixtures.session("c", "2026-12-03T18:00:00Z", [LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(0, 10)])]),
        ]
        let series = Analytics.strengthSeries(exerciseId: "bench-press", sessions: sessions, unit: .kg)
        #expect(series.map(\.reps) == [8, 9])
        #expect(series.map(\.weight) == [90, 90])
        #expect(abs(series[0].estimatedMax - 114) < 0.001)
        #expect(abs(series[1].estimatedMax - 117) < 0.001)
        let lb = Analytics.strengthSeries(exerciseId: "bench-press", sessions: sessions, unit: .lb)
        #expect(abs(lb[1].estimatedMax - 117 * 2.20462) < 0.001)
        #expect(Analytics.strengthSeries(exerciseId: "overhead-press", sessions: sessions, unit: .kg).isEmpty)
    }

    @Test func weeklySetsPerMuscleOldestFirst() {
        let data = Fixtures.sampleData
        // Both sample sessions fall in the week of the fixture Wednesday: chest 2 sets, shoulders 1 + 1.
        #expect(Analytics.weeklySets(for: .chest, sessions: data.sessions, exercises: data.exercises, weeks: 3,
                                     endingOn: Fixtures.wednesday, calendar: cal) == [0, 0, 2])
        let nextWeek = cal.date(byAdding: .day, value: 7, to: Fixtures.wednesday)!
        #expect(Analytics.weeklySets(for: .shoulders, sessions: data.sessions, exercises: data.exercises, weeks: 3,
                                     endingOn: nextWeek, calendar: cal) == [0, 2, 0])
        #expect(Analytics.weeklySets(for: .calves, sessions: data.sessions, exercises: data.exercises, weeks: 0,
                                     endingOn: Fixtures.wednesday, calendar: cal).isEmpty)
    }

    @Test func monthGridPadsToMondayFirstWeeks() {
        // December 2026 starts on a Tuesday and has 31 days.
        let grid = Analytics.monthGrid(containing: Fixtures.wednesday, calendar: cal)
        #expect(grid.count == 5)
        #expect(grid.allSatisfy { $0.count == 7 })
        #expect(grid[0][0] == nil)
        #expect(grid[0][1].map { cal.component(.day, from: $0) } == 1)
        #expect(grid[0][2] == cal.startOfDay(for: Fixtures.wednesday))
        #expect(grid.joined().compactMap { $0 }.count == 31)
        #expect(grid[4][3].map { cal.component(.day, from: $0) } == 31)
        #expect(grid[4][4] == nil)
        // February 2027 starts on a Monday and fills exactly four weeks.
        let feb = Analytics.monthGrid(containing: ISODate.parse("2027-02-10T12:00:00Z")!, calendar: cal)
        #expect(feb.count == 4)
        #expect(!feb.joined().contains(nil))
    }

    @Test func weekOffsetOfADate() {
        func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: Fixtures.wednesday)! }
        // The fixture Wednesday's week runs Mon 30 Nov – Sun 6 Dec.
        #expect(WeekStepper.offset(of: day(0), calendar: cal, now: Fixtures.wednesday) == 0)
        #expect(WeekStepper.offset(of: day(-2), calendar: cal, now: Fixtures.wednesday) == 0)
        #expect(WeekStepper.offset(of: day(-3), calendar: cal, now: Fixtures.wednesday) == -1)
        #expect(WeekStepper.offset(of: day(-30), calendar: cal, now: Fixtures.wednesday) == -4)
        #expect(WeekStepper.offset(of: day(5), calendar: cal, now: Fixtures.wednesday) == 1)
    }

    @Test func lastLoggedMuscleFollowsTheNewestSet() {
        let data = Fixtures.sampleData
        func entry(_ id: String, _ sets: [LoggedSet]) -> DraftEntry {
            DraftEntry(exerciseId: id, plannedSets: 3, unilateral: false, logged: sets,
                       input: SetInput(weight: 20, reps: 8, repsRight: 8, rir: .two))
        }
        #expect(WorkoutEngine.lastLoggedMuscle(entries: [entry("bench-press", [])], exercises: data.exercises) == nil)
        let entries = [
            entry("bench-press", [Fixtures.set(90, 8, at: "2026-12-02T12:00:00Z"), Fixtures.set(90, 8, at: "2026-12-02T12:10:00Z")]),
            entry("back-squat", [Fixtures.set(120, 5, at: "2026-12-02T12:05:00Z")]),
        ]
        #expect(WorkoutEngine.lastLoggedMuscle(entries: entries, exercises: data.exercises) == .chest)
        let moved = entries + [entry("overhead-press", [Fixtures.set(50, 8, at: "2026-12-02T12:20:00Z")])]
        #expect(WorkoutEngine.lastLoggedMuscle(entries: moved, exercises: data.exercises) == .shoulders)
    }

    @Test func sessionTonnageConvertsUnits() {
        let session = Fixtures.session("t", "2026-12-02T18:00:00Z", [
            LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(100, 5), Fixtures.set(50, 10, side: .left), Fixtures.set(50, 10, side: .right)]),
        ])
        #expect(Analytics.tonnage(of: session, unit: .kg) == 1500)
        #expect(abs(Analytics.tonnage(of: session, unit: .lb) - 1500 * 2.20462) < 0.001)
    }

    // MARK: Routine

    /// One session per week going back from the week of `Fixtures.wednesday`; `skip` leaves weeks empty.
    private func weekly(_ weeks: Int, skip: Set<Int> = [], deloadAt: Int? = nil, split: String = "push") -> [WorkoutSession] {
        (0..<weeks).filter { !skip.contains($0) }.map { back in
            let date = Fixtures.wednesday.addingTimeInterval(Double(-back) * 7 * 86_400 - 86_400)
            var session = Fixtures.session("w\(back)", ISODate.string(date), [
                LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(90, 8)]),
            ], split: split)
            if back == deloadAt { session.mode = .deload }
            return session
        }
    }

    @Test func deloadIsSuggestedAfterSixStraightWeeks() {
        let cal = Fixtures.utc, now = Fixtures.wednesday
        #expect(Analytics.weeksWithoutBreak(sessions: [], now: now, calendar: cal) == 0)
        #expect(Analytics.weeksWithoutBreak(sessions: weekly(5), now: now, calendar: cal) == 5)
        #expect(Analytics.suggestedMode(sessions: weekly(5), now: now, calendar: cal) == nil)

        let six = Analytics.suggestedMode(sessions: weekly(6), now: now, calendar: cal)
        #expect(six?.mode == .deload)
        #expect(six?.reason == "6 weeks of training without a lighter week.")

        // A week off or a deload resets the count; nothing logged yet this week doesn't.
        #expect(Analytics.weeksWithoutBreak(sessions: weekly(8, skip: [3]), now: now, calendar: cal) == 3)
        #expect(Analytics.weeksWithoutBreak(sessions: weekly(8, deloadAt: 2), now: now, calendar: cal) == 2)
        #expect(Analytics.suggestedMode(sessions: weekly(8, deloadAt: 2), now: now, calendar: cal) == nil)
        #expect(Analytics.weeksWithoutBreak(sessions: weekly(8, skip: [0]), now: now, calendar: cal) == 7)
    }

    @Test func usualPresetComesFromTheWeekdayThenTheRotation() {
        let cal = Fixtures.utc, now = Fixtures.wednesday
        let presets = ["Arms", "Legs", "Back"].map { SplitTemplate(name: $0, exerciseIds: ["bench-press"]) }
        func done(_ split: String, daysAgo: Int) -> WorkoutSession {
            Fixtures.session("\(split)-\(daysAgo)", ISODate.string(now.addingTimeInterval(Double(-daysAgo) * 86_400 - 3600)),
                             [LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(90, 8)])], split: split)
        }
        #expect(Analytics.suggestedPreset(presets: presets, sessions: [], now: now, calendar: cal) == nil)
        // One preset in use is not a rotation yet.
        #expect(Analytics.suggestedPreset(presets: presets, sessions: [done("Arms", daysAgo: 2)], now: now, calendar: cal) == nil)

        // Twice on this weekday beats the rotation.
        let wednesdays = [done("Legs", daysAgo: 7), done("Legs", daysAgo: 14), done("Arms", daysAgo: 5), done("Back", daysAgo: 1)]
        let usual = Analytics.suggestedPreset(presets: presets, sessions: wednesdays, now: now, calendar: cal)
        #expect(usual?.name == "Legs")
        #expect(usual?.reason == "Usual Wednesday")

        // Two sessions on one day are one day, not a habit.
        let sameDay = [done("Legs", daysAgo: 7), done("Legs", daysAgo: 7), done("Arms", daysAgo: 5), done("Back", daysAgo: 1)]
        #expect(Analytics.suggestedPreset(presets: presets, sessions: sameDay, now: now, calendar: cal)?.reason == "Next in your rotation")

        // Otherwise the preset that has waited longest.
        let rotation = [done("Arms", daysAgo: 3), done("Legs", daysAgo: 2), done("Back", daysAgo: 1), done("Legs", daysAgo: 7)]
        let next = Analytics.suggestedPreset(presets: presets, sessions: rotation, now: now, calendar: cal)
        #expect(next?.name == "Arms")
        #expect(next?.reason == "Next in your rotation")

        // Deleted presets, quick custom days and anything older than six weeks don't count.
        let stale = [done("Chest · Back", daysAgo: 7), done("Chest · Back", daysAgo: 14), done("Arms", daysAgo: 50), done("Legs", daysAgo: 2)]
        #expect(Analytics.suggestedPreset(presets: presets, sessions: stale, now: now, calendar: cal) == nil)
    }

    @Test func weekRowHasSevenDaysAndFillsTheTrainedOnes() {
        let cal = Fixtures.utc
        func on(_ id: String, _ iso: String) -> WorkoutSession {
            Fixtures.session(id, iso, [LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(90, 8)])])
        }
        // Monday twice, Wednesday once, and one the Sunday before (previous week).
        let sessions = [on("a", "2026-11-30T07:00:00Z"), on("b", "2026-11-30T18:00:00Z"), on("c", "2026-12-02T18:00:00Z"),
                        on("d", "2026-11-29T18:00:00Z")]
        let days = Analytics.weekDays(sessions: sessions, containing: Fixtures.wednesday, calendar: cal)
        #expect(days.count == 7)
        #expect(days.first.map { DayKey.string($0.date, calendar: cal) } == "2026-11-30")
        #expect(days.last.map { DayKey.string($0.date, calendar: cal) } == "2026-12-06")
        #expect(days.map(\.trained) == [true, false, true, false, false, false, false])
        #expect(Analytics.weekDays(sessions: [], containing: Fixtures.wednesday, calendar: cal).allSatisfy { !$0.trained })
    }

    @Test func sessionCountReadsAsWords() {
        #expect(Fmt.sessions(0) == "No sessions")
        #expect(Fmt.sessions(1) == "1 session")
        #expect(Fmt.sessions(3) == "3 sessions")
    }
}
