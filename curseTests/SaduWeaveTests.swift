import Testing
@testable import curse

@Suite("Sadu weave")
struct SaduWeaveTests {
    private let rows = SaduWeave.rows(forSets: 12)
    private var panel: Range<Int> {
        let start = (SaduWeave.columns - SaduWeave.panelWidth) / 2
        return start..<start + SaduWeave.panelWidth
    }

    @Test(arguments: SaduMotif.allCases)
    func clothIsTheSameFromEitherEdge(_ motif: SaduMotif) {
        for row in 0..<rows {
            for column in 0..<SaduWeave.columns {
                let mirrored = SaduWeave.columns - 1 - column
                #expect(SaduWeave.thread(column: column, row: row, of: rows, motif: motif)
                    == SaduWeave.thread(column: mirrored, row: row, of: rows, motif: motif), "row \(row) column \(column)")
            }
        }
    }

    @Test(arguments: SaduMotif.allCases)
    func selvedgesAreDarkAndThePanelIsEdgedInDark(_ motif: SaduMotif) {
        for row in 0..<rows - SaduWeave.closingRows {
            #expect(SaduWeave.thread(column: 0, row: row, of: rows, motif: motif) == .dark)
            #expect(SaduWeave.thread(column: panel.lowerBound, row: row, of: rows, motif: motif) == .dark)
            #expect(SaduWeave.thread(column: panel.upperBound - 1, row: row, of: rows, motif: motif) == .dark)
        }
    }

    @Test(arguments: SaduMotif.allCases)
    func aSessionClosesWithAGoldBarAcrossThePanelOnly(_ motif: SaduMotif) {
        for row in rows - SaduWeave.closingRows..<rows {
            for column in panel {
                #expect(SaduWeave.thread(column: column, row: row, of: rows, motif: motif) == .gold)
            }
            #expect(SaduWeave.thread(column: 0, row: row, of: rows, motif: motif) == .dark)
        }
    }

    /// The face of the panel for one motif, as a string of yarns, so motifs can be compared.
    private func face(_ motif: SaduMotif) -> [SaduThread] {
        (0..<rows - SaduWeave.closingRows).flatMap { row in
            panel.map { SaduWeave.thread(column: $0, row: row, of: rows, motif: motif) }
        }
    }

    @Test func everyMotifIsItsOwnPatternInDarkOnPale() {
        let faces = SaduMotif.allCases.map(face)
        #expect(Set(faces).count == SaduMotif.allCases.count)
        for face in faces {
            #expect(Set(face) == [.dark, .pale])
        }
    }

    /// 25 picks of panel hold two whole hourglasses; the spare picks are left pale, shared between the two ends.
    @Test func motifsAreWovenWholeBetweenPaleMargins() {
        let rows = 25 + SaduWeave.closingRows
        let inside = panel.dropFirst().dropLast()
        func picks(_ row: Int) -> Set<SaduThread> {
            Set(inside.map { SaduWeave.thread(column: $0, row: row, of: rows, motif: .hourglass) })
        }
        #expect(picks(0) == [.pale])
        #expect(picks(1) == [.pale])
        #expect(picks(2).contains(.dark))
        #expect(picks(21).contains(.dark))
        #expect(picks(22) == [.pale])
        #expect(picks(24) == [.pale])
    }

    @Test func onlyThePanelChangesWithTheMotif() {
        for row in 0..<rows {
            for column in 0..<SaduWeave.columns where !panel.contains(column) {
                let threads = Set(SaduMotif.allCases.map { SaduWeave.thread(column: column, row: row, of: rows, motif: $0) })
                #expect(threads.count == 1, "row \(row) column \(column)")
            }
        }
    }

    @Test func longerSessionsWeaveLongerCloth() {
        #expect(SaduWeave.rows(forSets: 18) > SaduWeave.rows(forSets: 9))
        #expect(SaduWeave.rows(forSets: 9) == 9 * SaduWeave.rowsPerSet + SaduWeave.closingRows)
        #expect(SaduWeave.rows(forSets: 0) == SaduWeave.rows(forSets: SaduWeave.drawnSets.lowerBound))
        #expect(SaduWeave.rows(forSets: 500) == SaduWeave.rows(forSets: SaduWeave.drawnSets.upperBound))
    }

    @Test func warpAndFinishUseEveryColumn() {
        #expect(SaduWeave.columns == 58)
        for column in 0..<SaduWeave.columns {
            #expect(SaduWeave.warp(column: column) == SaduWeave.warp(column: SaduWeave.columns - 1 - column))
        }
        let band = (0..<SaduWeave.finishRows).flatMap { row in
            (0..<SaduWeave.columns).map { SaduWeave.finish(column: $0, row: row) }
        }
        #expect(Set(band) == [.gold, .red])
    }

    @Test func everyMuscleHasAMotif() {
        #expect(SaduMotif(.chest) == .eye)
        #expect(SaduMotif(.triceps) == .eye)
        #expect(SaduMotif(.back) == .hourglass)
        #expect(SaduMotif(.biceps) == .hourglass)
        #expect(SaduMotif(.quads) == .chevron)
        #expect(SaduMotif(.calves) == .chevron)
        #expect(SaduMotif(.core) == .grain)
    }

    @Test func motifFollowsTheMusclesPickedAtCheckIn() {
        var session = Fixtures.session("s", "2026-12-02T12:00:00Z", [])
        session.muscles = [.chest, .shoulders, .biceps]
        #expect(SaduWeave.motif(for: session, exercises: []) == .eye)
        session.muscles = [.back, .biceps, .core]
        #expect(SaduWeave.motif(for: session, exercises: []) == .hourglass)
        session.muscles = [.biceps, .quads]
        #expect(SaduWeave.motif(for: session, exercises: []) == .hourglass, "a tie goes to the first picked")
    }

    @Test func motifFallsBackToLoggedExercisesWeightedBySets() {
        let library = Fixtures.sampleData.exercises
        let bench = LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(90, 8)])
        let legWork = library.first { SaduMotif($0.primaryMuscle) == .chevron }
        let legs = LoggedExercise(exerciseId: legWork?.id ?? "", sets: [Fixtures.set(100, 8), Fixtures.set(100, 8)])
        #expect(legWork != nil)
        #expect(SaduWeave.motif(for: Fixtures.session("s", "2026-12-02T12:00:00Z", [bench]), exercises: library) == .eye)
        #expect(SaduWeave.motif(for: Fixtures.session("s", "2026-12-02T12:00:00Z", [bench, legs]), exercises: library) == .chevron)
        #expect(SaduWeave.motif(for: Fixtures.session("s", "2026-12-02T12:00:00Z", []), exercises: library) == .grain)
    }
}
