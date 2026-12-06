import Foundation
import Testing
@testable import curse

@Suite("History cloth layout")
struct ClothLayoutTests {
    private let cal = Fixtures.utc
    /// Wednesday 2 December 2026, midday.
    private let now = Fixtures.wednesday

    private func day(_ iso: String) -> Date { cal.startOfDay(for: ISODate.parse(iso + "T12:00:00Z")!) }

    private func layout(_ sessions: [WorkoutSession], atLeast: Int = 0) -> ClothLayout {
        ClothLayout(sessions: sessions, now: now, calendar: cal, weeksAtLeast: atLeast)
    }

    private var sessionPicks: Int { SaduWeave.rows(forSets: 0) }

    @Test func noSessionsIsBareWarpForThisWeek() {
        let cloth = layout([])
        #expect(cloth.pieces.map(\.kind) == [.warp(trainedToday: false)])
        #expect(cloth.length == ClothLayout.openWarpPicks)
        #expect(cloth.weeks.map(\.start) == [day("2026-11-30")])
    }

    @Test func daysRunInOrderWithRestBandsAndASeamBetweenWeeks() {
        let cloth = layout([
            Fixtures.session("c", "2026-12-02T08:00:00Z", []),
            Fixtures.session("a", "2026-11-25T18:00:00Z", []),
            Fixtures.session("undated", "soon", []),
            Fixtures.session("b", "2026-11-27T09:00:00Z", []),
        ])
        #expect(cloth.pieces.map(\.kind) == [
            .session(id: "a", sets: 0), .rest, .session(id: "b", sets: 0), .rest, .rest,
            .seam, .rest, .rest, .session(id: "c", sets: 0), .warp(trainedToday: true),
        ])
        #expect(cloth.pieces.map(\.day) == [
            day("2026-11-25"), day("2026-11-26"), day("2026-11-27"), day("2026-11-28"), day("2026-11-29"),
            day("2026-11-30"), day("2026-11-30"), day("2026-12-01"), day("2026-12-02"), day("2026-12-02"),
        ])
        // Each piece starts where the one before it ends.
        #expect(zip(cloth.pieces, cloth.pieces.dropFirst()).allSatisfy { $0.end == $1.start })
        let firstWeek = 2 * sessionPicks + 3 * SaduWeave.restRows
        #expect(cloth.weeks.map(\.start) == [day("2026-11-23"), day("2026-11-30")])
        #expect(cloth.weeks.map(\.span) == [0..<firstWeek, firstWeek..<cloth.length])
        #expect(cloth.length == firstWeek + SaduWeave.finishRows + 2 * SaduWeave.restRows + sessionPicks
            + ClothLayout.closedWarpPicks)
        #expect(cloth.piece(on: ISODate.parse("2026-11-26T22:00:00Z")!, calendar: cal)?.kind == .rest)
        #expect(cloth.piece(on: now, calendar: cal)?.kind == .session(id: "c", sets: 0))
        #expect(cloth.piece(on: day("2026-11-20"), calendar: cal) == nil)
    }

    @Test func sessionsAreAsLongAsTheirSets() {
        let sets = (0..<18).map { _ in Fixtures.set(100, 8) }
        let cloth = layout([Fixtures.session("legs", "2026-12-01T08:00:00Z", [LoggedExercise(exerciseId: "squat", sets: sets)])])
        #expect(cloth.pieces.first?.kind == .session(id: "legs", sets: 18))
        #expect(cloth.pieces.first?.length == SaduWeave.rows(forSets: 18))
    }

    @Test func emptyWeeksAreWovenAsOneGap() {
        let cloth = layout([
            Fixtures.session("old", "2026-11-04T08:00:00Z", []),
            Fixtures.session("now", "2026-12-02T08:00:00Z", []),
        ])
        #expect(cloth.pieces.map(\.kind) == [
            .session(id: "old", sets: 0), .rest, .rest, .rest, .rest,
            .seam, .gap(weeks: 3),
            .seam, .rest, .rest, .session(id: "now", sets: 0), .warp(trainedToday: true),
        ])
        #expect(cloth.weeks.map(\.start) == [day("2026-11-02"), day("2026-11-09"), day("2026-11-30")])
        #expect(cloth.weeks.map(\.count) == [1, 3, 1])
        let gap = cloth.weeks[1].span
        #expect(gap.count == SaduWeave.finishRows + ClothLayout.gapPicks)
        // Every day of every week in the gap finds the gap.
        for date in ["2026-11-09", "2026-11-18", "2026-11-29"] {
            #expect(cloth.week(containing: day(date), calendar: cal) == 1, "\(date)")
        }
        #expect(cloth.week(containing: day("2026-11-08"), calendar: cal) == 0)
        #expect(cloth.week(containing: day("2026-11-30"), calendar: cal) == 2)
    }

    @Test func datesOffEitherEndFindTheEndWeeks() {
        let cloth = layout([
            Fixtures.session("old", "2026-11-18T08:00:00Z", []),
            Fixtures.session("now", "2026-12-01T08:00:00Z", []),
        ])
        #expect(cloth.week(containing: day("2026-10-01"), calendar: cal) == 0)
        #expect(cloth.week(containing: day("2027-01-20"), calendar: cal) == cloth.weeks.count - 1)
        #expect(layout([]).week(containing: day("2026-10-01"), calendar: cal) == 0)
    }

    @Test func twoSessionsOnADayAreBothWovenInTimeOrder() {
        let cloth = layout([
            Fixtures.session("evening", "2026-12-01T19:00:00Z", []),
            Fixtures.session("morning", "2026-12-01T07:00:00Z", []),
        ])
        #expect(cloth.pieces.map(\.kind) == [
            .session(id: "morning", sets: 0), .session(id: "evening", sets: 0), .warp(trainedToday: false),
        ])
    }

    @Test func theWarpGrowsUntilTheCurrentWeekIsLongEnough() {
        #expect(layout([], atLeast: 60).length == 60)
        let trained = layout([Fixtures.session("now", "2026-12-02T08:00:00Z", [])], atLeast: 60)
        #expect(trained.pieces.last?.length == 60 - sessionPicks)
        #expect(trained.length == 60)
        let long = layout([Fixtures.session("now", "2026-12-02T08:00:00Z", [])], atLeast: 10)
        #expect(long.pieces.last?.length == ClothLayout.closedWarpPicks)
    }

    @Test func bareWarpLeadsIntoAShortFirstWeek() {
        let sessions = [
            Fixtures.session("first", "2026-11-28T08:00:00Z", []),
            Fixtures.session("now", "2026-12-02T08:00:00Z", []),
        ]
        let cloth = layout(sessions, atLeast: 60)
        let firstWeek = sessionPicks + SaduWeave.restRows
        #expect(cloth.pieces.map(\.kind) == [
            .lead, .session(id: "first", sets: 0), .rest,
            .seam, .rest, .rest, .session(id: "now", sets: 0), .warp(trainedToday: true),
        ])
        #expect(cloth.pieces.first?.length == 60 - firstWeek)
        #expect(cloth.weeks.map(\.span.count) == [60, 60])
        #expect(zip(cloth.pieces, cloth.pieces.dropFirst()).allSatisfy { $0.end == $1.start })
        #expect(layout(sessions, atLeast: firstWeek).pieces.first?.kind == .session(id: "first", sets: 0))
    }

    @Test func sessionsDatedAfterTodayAreWovenWithToday() {
        let cloth = layout([Fixtures.session("ahead", "2026-12-05T08:00:00Z", [])])
        #expect(cloth.pieces.map(\.kind) == [.session(id: "ahead", sets: 0), .warp(trainedToday: true)])
        #expect(cloth.pieces.first?.day == day("2026-12-02"))
    }
}

@Suite("Day streak")
struct DayStreakTests {
    private let cal = Fixtures.utc

    private func day(_ offset: Int) -> String {
        ISODate.string(cal.date(byAdding: .day, value: offset, to: Fixtures.wednesday)!)
    }

    private func streak(_ sessions: [WorkoutSession]) -> Int {
        Analytics.dayStreak(sessions: sessions, target: 3, now: Fixtures.wednesday, calendar: cal)
    }

    /// Three sessions a week (Monday, Wednesday, Friday) for `weeks` weeks before this one.
    private func pastWeeks(_ weeks: ClosedRange<Int>, days: [Int] = [-2, 0, 2]) -> [WorkoutSession] {
        weeks.flatMap { week in days.map { Fixtures.session("w\(week)d\($0)", day(-7 * week + $0), []) } }
    }

    @Test func countsEveryTrainingDayBackToAShortWeek() {
        #expect(streak([]) == 0)
        var sessions = pastWeeks(1...3)
        #expect(streak(sessions) == 9, "an empty current week does not break the run")
        sessions.append(Fixtures.session("now", day(0), []))
        #expect(streak(sessions) == 10)
        sessions.append(Fixtures.session("again", day(0), []))
        #expect(streak(sessions) == 10, "a second session on the same day is the same day")
        sessions += pastWeeks(5...6)
        #expect(streak(sessions) == 10, "an empty fourth week ends the run")
        sessions += pastWeeks(4...4, days: [-1, 1])
        #expect(streak(sessions) == 10, "two days in the fourth week still fall short")
        sessions.append(Fixtures.session("w4d3", day(-7 * 4 + 3), []))
        #expect(streak(sessions) == 10 + 3 + 6, "with three days it carries the run back to week six")
    }

    @Test func aShortWeekLastWeekLeavesOnlyThisWeek() {
        let sessions = pastWeeks(2...3) + pastWeeks(1...1, days: [-2, 0]) + [Fixtures.session("now", day(-1), [])]
        #expect(streak(sessions) == 1)
    }
}

@Suite("Loom choreography")
struct LoomChoreographyTests {
    @Test func ticksFallInsideTheWeaveInOrderAndApart() {
        for rows in [SaduWeave.rows(forSets: 0), SaduWeave.rows(forSets: 14), SaduWeave.rows(forSets: 40)] {
            for every in [4, 10, 16] {
                let ticks = LoomChoreography.ticks(rows: rows, every: every)
                #expect(!ticks.isEmpty)
                #expect(ticks.allSatisfy { $0 > LoomChoreography.weaveStart && $0 < LoomChoreography.weaveEnd })
                #expect(zip(ticks, ticks.dropFirst()).allSatisfy { $1 - $0 >= 70 }, "rows \(rows) every \(every)")
                // Each tick lands where that many picks have just been woven.
                #expect(LoomChoreography.woven(at: ticks[0], rows: rows) >= Double(every) - 0.01)
                #expect(LoomChoreography.woven(at: ticks[0] - 1, rows: rows) < Double(every))
            }
        }
        #expect(LoomChoreography.ticks(rows: 26, every: 0).isEmpty)
    }

    @Test func longSessionsTakeAFinerThreadToFitTheStage() {
        let short = LoomChoreography.threads(rows: SaduWeave.rows(forSets: 14))
        #expect(short.weaving == LoomChoreography.weavingThread)
        #expect(short.resting == LoomChoreography.restingThread)
        let rows = SaduWeave.rows(forSets: 40)
        let long = LoomChoreography.threads(rows: rows)
        #expect(Double(rows) * long.weaving <= LoomChoreography.longest + 0.001)
        #expect(long.resting <= long.weaving)
    }

    @Test func theWeekLineSaysWhenTheStreakIsSafe() {
        #expect(LoomChoreography.weekLine(days: 1, target: 3) == "1 OF 3 DAYS THIS WEEK")
        #expect(LoomChoreography.weekLine(days: 3, target: 3) == "3 DAYS THIS WEEK · STREAK SAFE")
        #expect(LoomChoreography.weekLine(days: 5, target: 3) == "5 DAYS THIS WEEK · STREAK SAFE")
    }
}
