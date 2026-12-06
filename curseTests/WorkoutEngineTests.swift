import Foundation
import Testing
@testable import curse

@Suite("Workout engine")
struct WorkoutEngineTests {
    @Test func pairsLeftAndRightIntoOneSlot() {
        let slots = WorkoutEngine.slots([
            Fixtures.set(10, 12, rir: .one, side: .left), Fixtures.set(10, 11, rir: .two, side: .right), Fixtures.set(12, 8),
        ])
        #expect(slots.count == 2)
        #expect(slots[0].repsRight == 11)
        #expect(slots[0].rir == .one)
        #expect(slots[1].repsRight == nil)
    }

    @Test func ghostText() {
        let slot = SetSlot(weight: 90, unit: .kg, reps: 8, repsRight: nil, rir: .one)
        #expect(slot.ghostText == "LAST: 90 kg × 8 @ 1 RIR")
        let uni = SetSlot(weight: 22.5, unit: .kg, reps: 10, repsRight: 9, rir: .threePlus)
        #expect(uni.ghostText == "LAST: 22.5 kg × 10 | 9 @ 3+ RIR")
    }

    @Test func deltaOnlyWhenBeatingGhost() {
        let ghost = SetSlot(weight: 90, unit: .kg, reps: 8, repsRight: nil, rir: .one)
        func input(_ w: Double, _ r: Int) -> SetInput { SetInput(weight: w, reps: r, repsRight: r, rir: .one) }
        #expect(WorkoutEngine.delta(input: input(92.5, 6), unilateral: false, unit: .kg, ghost: ghost)?.text == "+2.5 kg")
        #expect(WorkoutEngine.delta(input: input(90, 9), unilateral: false, unit: .kg, ghost: ghost)?.text == "+1 REP")
        #expect(WorkoutEngine.delta(input: input(90, 10), unilateral: false, unit: .kg, ghost: ghost)?.text == "+2 REPS")
        #expect(WorkoutEngine.delta(input: input(90, 8), unilateral: false, unit: .kg, ghost: ghost) == nil)
        #expect(WorkoutEngine.delta(input: input(87.5, 12), unilateral: false, unit: .kg, ghost: ghost) == nil)
        #expect(WorkoutEngine.delta(input: input(90, 9), unilateral: false, unit: .kg, ghost: nil) == nil)
    }

    @Test func prefillUsesMatchingSlotThenLastLogged() {
        let last = [SetSlot(weight: 90, unit: .kg, reps: 8, repsRight: nil, rir: .one),
                    SetSlot(weight: 90, unit: .kg, reps: 7, repsRight: nil, rir: .zero)]
        #expect(WorkoutEngine.prefill(slotIndex: 1, lastSlots: last, loggedToday: [], unit: .kg).reps == 7)
        let today = [SetSlot(weight: 95, unit: .kg, reps: 6, repsRight: nil, rir: .zero)]
        #expect(WorkoutEngine.prefill(slotIndex: 2, lastSlots: last, loggedToday: today, unit: .kg).weight == 95)
        let fresh = WorkoutEngine.prefill(slotIndex: 0, lastSlots: [], loggedToday: [], unit: .lb)
        #expect(fresh.weight == 45 && fresh.reps == 8)
    }

    @Test func unilateralLogsTwoSides() {
        let sets = WorkoutEngine.makeSets(input: SetInput(weight: 20, reps: 10, repsRight: 9, rir: .one), unilateral: true,
                                          unit: .kg, restSec: 60, at: Fixtures.wednesday)
        #expect(sets.map(\.side) == [.left, .right])
        #expect(sets.map(\.reps) == [10, 9])
    }

    @Test func platesPerSide() {
        #expect(WorkoutEngine.plates(total: 82.5, unit: .kg).perSide == [25, 5, 1.25])
        #expect(WorkoutEngine.plates(total: 20, unit: .kg).perSide.isEmpty)
        #expect(WorkoutEngine.plates(total: 15, unit: .kg).belowBar)
        #expect(WorkoutEngine.plates(total: 225, unit: .lb).perSide == [45, 45])
        let odd = WorkoutEngine.plates(total: 21, unit: .kg)
        #expect(odd.perSide.isEmpty && abs(odd.remainder - 1) < 0.001)
    }

    @Test func weightFormatting() {
        #expect(Fmt.weight(90) == "90")
        #expect(Fmt.weight(92.5) == "92.5")
        #expect(Fmt.weight(1.25) == "1.25")
        #expect(Fmt.clock(125) == "2:05")
    }

    @MainActor @Test func sessionLifecycle() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AppStore(directory: dir, calendar: Fixtures.utc)
        let push = try #require(Seed.splits.first { $0.name == "push" })
        let t0 = Fixtures.wednesday
        store.startSession(split: push, unit: .kg, restTarget: 90, now: t0)
        store.updateInput { $0.weight = 100; $0.reps = 5 }
        store.logSet(now: t0.addingTimeInterval(60))
        store.logSet(now: t0.addingTimeInterval(240))
        #expect(store.active?.current?.logged.count == 2)
        #expect(store.active?.current?.logged.last?.restSec == 180)
        #expect(store.active?.restStartedAtISO != nil)
        store.undoLastSet()
        #expect(store.active?.current?.logged.count == 1)

        // Relaunch mid-session: the draft survives.
        let relaunched = AppStore(directory: dir, calendar: Fixtures.utc)
        #expect(relaunched.active?.current?.logged.count == 1)

        let session = try #require(relaunched.finishSession(now: t0.addingTimeInterval(1800)))
        #expect(session.durationSec == 1800)
        #expect(session.exercises.count == 1)
        #expect(relaunched.active == nil)
        #expect(relaunched.justFinished == session)
        await relaunched.flush()
        #expect(AppStore(directory: dir, calendar: Fixtures.utc).data.sessions.count == 1)
    }

    /// Regression: the draft file lives under "Application Support"; a percent-encoded path check never deleted it.
    @MainActor @Test func finishedDraftIsRemovedFromDiskInDirectoryWithSpaces() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse test \(UUID().uuidString)/Application Support")
        defer { try? FileManager.default.removeItem(at: dir.deletingLastPathComponent()) }
        let store = AppStore(directory: dir, calendar: Fixtures.utc)
        store.startSession(split: try #require(Seed.splits.first), unit: .kg, restTarget: 90)
        store.logSet()
        #expect(store.finishSession() != nil)
        #expect(!FileManager.default.fileExists(atPath: dir.appending(path: "active.json").path(percentEncoded: false)))
        await store.flush()
        let relaunched = AppStore(directory: dir, calendar: Fixtures.utc)
        #expect(relaunched.active == nil)
        #expect(relaunched.data.sessions.count == 1)
    }

    @MainActor @Test func emptySessionIsNotSaved() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AppStore(directory: dir, calendar: Fixtures.utc)
        store.startSession(split: try #require(Seed.splits.first), unit: .kg, restTarget: 90)
        #expect(store.finishSession() == nil)
        #expect(store.justFinished == nil)
        #expect(store.data.sessions.isEmpty)
    }

    @MainActor @Test func builderRejectsBlankName() {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AppStore(directory: dir, calendar: Fixtures.utc)
        let before = store.data.exercises.count
        if case .success = store.addExercise(name: "   ", primary: .chest, secondary: [], setupSpecs: "", unilateral: false, pulley: nil) {
            Issue.record("blank name accepted")
        }
        let ok = store.addExercise(name: "Pec Deck", primary: .chest, secondary: [.chest, .shoulders], setupSpecs: "SEAT: 3",
                                   unilateral: false, pulley: nil)
        #expect((try? ok.get())?.secondaryMuscles == [.shoulders])
        #expect(store.data.exercises.count == before + 1)
    }

    // MARK: Set styles

    @Test func plannedSetFollowsTheStyle() {
        let first = SetSlot(weight: 40, unit: .kg, reps: 10, repsRight: nil, rir: .two)
        func next(_ style: SetStyle, lock: Int? = nil) -> SetInput {
            WorkoutEngine.planned(slotIndex: 1, style: style, targetReps: lock, lastSlots: [], loggedToday: [first], unit: .kg)
        }
        #expect(next(.straight).weight == 40)
        #expect(next(.straight).reps == 10)
        #expect(next(.straight, lock: 12).reps == 12)
        // 20% lighter, on the plate grid.
        #expect(next(.drop).weight == 32.5)
        #expect(next(.drop).reps == 10)
        // 5% heavier but never less than one plate step, two reps fewer.
        #expect(next(.ramp).weight == 42.5)
        #expect(next(.ramp).reps == 8)
        #expect(next(.failure).weight == 40)
        #expect(next(.failure).rir == .zero)
    }

    @Test func plannedFirstSetUsesLastTimeAndThePresetReps() {
        let last = [SetSlot(weight: 60, unit: .kg, reps: 8, repsRight: nil, rir: .one)]
        let open = WorkoutEngine.planned(slotIndex: 0, style: .straight, targetReps: 10, lastSlots: last, loggedToday: [], unit: .kg)
        #expect(open.weight == 60)
        #expect(open.reps == 10)
        let fresh = WorkoutEngine.planned(slotIndex: 0, style: .straight, targetReps: nil, lastSlots: [], loggedToday: [], unit: .kg)
        #expect(fresh.weight == 20)
        #expect(fresh.reps == 8)
    }

    @Test func dropNeverGoesBelowZeroAndRampStopsAtThreeReps() {
        let light = SetSlot(weight: 2.5, unit: .kg, reps: 4, repsRight: nil, rir: .one)
        let drop = WorkoutEngine.planned(slotIndex: 1, style: .drop, targetReps: nil, lastSlots: [], loggedToday: [light], unit: .kg)
        #expect(drop.weight == 0)
        let ramp = WorkoutEngine.planned(slotIndex: 1, style: .ramp, targetReps: nil, lastSlots: [], loggedToday: [light], unit: .kg)
        #expect(ramp.reps == 3)
    }

    @Test func previewWalksThePlanFromTheNextSet() {
        let next = SetInput(weight: 100, reps: 10, repsRight: 10, rir: .two)
        let drops = WorkoutEngine.preview(next: next, startIndex: 0, count: 3, style: .drop, targetReps: 10, unilateral: false,
                                          lastSlots: [], loggedToday: [], unit: .kg)
        #expect(drops.map(\.weight) == [100, 80, 65])
        #expect(drops.map(\.reps) == [10, 10, 10])
        let ramp = WorkoutEngine.preview(next: next, startIndex: 1, count: 3, style: .ramp, targetReps: nil, unilateral: false,
                                         lastSlots: [], loggedToday: [], unit: .kg)
        #expect(ramp.map(\.weight) == [100, 105])
        #expect(ramp.map(\.reps) == [10, 8])
        #expect(WorkoutEngine.preview(next: next, startIndex: 3, count: 3, style: .straight, targetReps: nil, unilateral: false,
                                      lastSlots: [], loggedToday: [], unit: .kg).isEmpty)
    }

    @Test func lastStyleReadsTheNewestSessionWithTheExercise() {
        var dropSet = Fixtures.set(60, 10)
        dropSet.style = .drop
        let sessions = [
            Fixtures.session("old", "2026-11-20T18:00:00Z", [LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(60, 10)])]),
            Fixtures.session("new", "2026-11-27T18:00:00Z", [LoggedExercise(exerciseId: "bench-press", sets: [dropSet])]),
        ]
        #expect(WorkoutEngine.lastStyle(for: "bench-press", in: sessions) == .drop)
        #expect(WorkoutEngine.lastStyle(for: "back-squat", in: sessions) == nil)
    }

    // MARK: Presets

    @MainActor private func makeStore() -> (AppStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        return (AppStore(directory: dir, calendar: Fixtures.utc), dir)
    }

    @MainActor @Test func newInstallHasNoPresets() {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(store.data.splits.isEmpty)
    }

    @MainActor @Test func presetSessionLinesUpThePlan() throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let preset = SplitTemplate(name: "Arms", exerciseIds: ["db-curl", "triceps-pushdown"], sets: 4, reps: 12, style: .straight)
        _ = try store.savePreset(preset).get()
        store.startSession(split: preset, unit: .kg, restTarget: 90, now: Fixtures.wednesday)
        let workout = try #require(store.active)
        #expect(workout.presetName == "Arms")
        #expect(workout.muscles == [.biceps, .triceps])
        #expect(workout.entries.map(\.plannedSets) == [4, 4])
        #expect(workout.entries.map(\.input.reps) == [12, 12])
        #expect(workout.entries.allSatisfy { $0.style == .straight && $0.targetReps == 12 })

        // A lighter rep count on one set doesn't move the lock for the next.
        store.updateInput { $0.reps = 9 }
        store.logSet(now: Fixtures.wednesday.addingTimeInterval(60))
        #expect(store.active?.current?.input.reps == 12)
        #expect(store.active?.current?.logged.first?.style == .straight)
    }

    @MainActor @Test func dropsRunBackToBackAndRestStartsAfterTheLast() throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let preset = SplitTemplate(name: "Arms", exerciseIds: ["db-curl"], sets: 3, reps: 10, style: .drop)
        store.startSession(split: preset, unit: .kg, restTarget: 90, now: Fixtures.wednesday)
        store.updateInput { $0.weight = 20 }
        store.logSet(now: Fixtures.wednesday.addingTimeInterval(60))
        #expect(store.active?.restStartedAtISO == nil)
        #expect(store.active?.current?.input.weight == 15)
        store.logSet(now: Fixtures.wednesday.addingTimeInterval(80))
        #expect(store.active?.restStartedAtISO == nil)
        store.logSet(now: Fixtures.wednesday.addingTimeInterval(100))
        #expect(store.active?.restStartedAtISO != nil)
        #expect(store.active?.current?.logged.map(\.weight) == [20, 15, 12.5])
        #expect(store.active?.current?.logged.allSatisfy { $0.style == .drop } == true)
    }

    @MainActor @Test func styleChangedMidWorkoutIsKeptOnThePreset() throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let preset = SplitTemplate(name: "Arms", exerciseIds: ["db-curl", "triceps-pushdown"], sets: 3, reps: 10, style: .straight)
        _ = try store.savePreset(preset).get()
        store.startSession(split: preset, unit: .kg, restTarget: 90)
        store.setStyle(.failure)
        #expect(store.active?.current?.style == .failure)
        #expect(store.active?.current?.input.rir == .zero)
        let saved = try #require(store.data.splits.first)
        #expect(saved.style(for: "db-curl") == .failure)
        #expect(saved.style(for: "triceps-pushdown") == .straight)
        store.discardSession()

        // Next time the exercise opens in the style it was left in.
        store.startSession(split: saved, unit: .kg, restTarget: 90)
        #expect(store.active?.entries.map(\.style) == [.failure, .straight])
    }

    @MainActor @Test func undoPutsTheSetBackIntoTheInput() throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        store.startSession(split: SplitTemplate(name: "Arms", exerciseIds: ["db-curl"], sets: 3, reps: 10, style: .ramp),
                           unit: .kg, restTarget: 90)
        store.updateInput { $0.weight = 20 }
        store.logSet()
        #expect(store.active?.current?.input.weight == 22.5)
        store.undoLastSet()
        #expect(store.active?.current?.input.weight == 20)
        #expect(store.active?.current?.input.reps == 10)
    }

    @MainActor @Test func savePresetValidatesReplacesAndDeletes() async throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let arms = SplitTemplate(name: "  Arms ", exerciseIds: ["db-curl"], sets: 3, reps: 10, style: .straight)
        #expect(try store.savePreset(arms).get().name == "Arms")
        _ = try store.savePreset(SplitTemplate(name: "Legs", exerciseIds: ["back-squat"], sets: 3, reps: 5, style: .ramp)).get()

        // Same name again overwrites instead of duplicating.
        _ = try store.savePreset(SplitTemplate(name: "Arms", exerciseIds: ["db-curl"], sets: 5, reps: 10, style: .drop)).get()
        #expect(store.data.splits.map(\.name) == ["Arms", "Legs"])
        #expect(store.data.splits.first?.sets == 5)

        // Renaming keeps the place; renaming onto another preset's name is refused.
        _ = try store.savePreset(SplitTemplate(name: "Pull", exerciseIds: ["db-curl"], sets: 3, reps: 10), replacing: "Arms").get()
        #expect(store.data.splits.map(\.name) == ["Pull", "Legs"])
        if case .success = store.savePreset(SplitTemplate(name: "Legs", exerciseIds: ["db-curl"]), replacing: "Pull") {
            Issue.record("duplicate name accepted")
        }
        if case .success = store.savePreset(SplitTemplate(name: "Bad", exerciseIds: ["db-curl"], sets: 0, reps: 10)) {
            Issue.record("zero sets accepted")
        }
        if case .success = store.savePreset(SplitTemplate(name: "Ghost", exerciseIds: ["no-such-exercise"])) {
            Issue.record("unknown exercise accepted")
        }
        #expect(store.data.splits.count == 2)

        store.deletePreset(name: "Pull")
        #expect(store.data.splits.map(\.name) == ["Legs"])
        await store.flush()
        #expect(AppStore(directory: dir, calendar: Fixtures.utc).data.splits.map(\.name) == ["Legs"])
    }

    @Test func documentsFromBeforeSetStylesStillDecode() throws {
        let preset = try JSONDecoder().decode(SplitTemplate.self, from: Data(#"{"name":"push","exerciseIds":["bench-press"]}"#.utf8))
        #expect(preset.sets == nil)
        #expect(preset.style(for: "bench-press") == .straight)
        let entry = try JSONDecoder().decode(DraftEntry.self, from: Data("""
            {"exerciseId":"bench-press","plannedSets":3,"unilateral":false,"logged":[],
             "input":{"weight":60,"reps":8,"repsRight":8,"rir":2}}
            """.utf8))
        #expect(entry.style == nil)
        #expect(entry.targetReps == nil)
    }

    @Test func readyMadeProgrammesOnlyUseLibraryExercises() {
        let known = Set(Seed.exercises.map(\.id))
        let presets = Seed.programs.flatMap(\.presets)
        #expect(presets.allSatisfy { !$0.exerciseIds.isEmpty && $0.exerciseIds.allSatisfy(known.contains) })
        #expect(Set(presets.map(\.name)).count == presets.count)
    }

    // MARK: Modes

    @Test func openingFollowsTheMode() {
        let base = SetInput(weight: 20, reps: 10, repsRight: 10, rir: .one)
        func last(_ reps: Int) -> SetSlot { SetSlot(weight: 20, unit: .kg, reps: reps, repsRight: nil, rir: .one) }

        let normal = WorkoutEngine.opening(mode: .normal, base: base, sets: 4, usualReps: 10, last: last(10), unit: .kg)
        #expect(normal.input == base)
        #expect(normal.sets == 4)

        // One more rep than last time, until that is more than two over the usual: then weight goes up instead.
        let push = WorkoutEngine.opening(mode: .push, base: base, sets: 4, usualReps: 10, last: last(10), unit: .kg)
        #expect(push.input.weight == 20)
        #expect(push.input.reps == 11)
        #expect(push.targetReps == 11)
        let jump = WorkoutEngine.opening(mode: .push, base: base, sets: 4, usualReps: 10, last: last(12), unit: .kg)
        #expect(jump.input.weight == 22.5)
        #expect(jump.input.reps == 10)

        // Nothing to beat yet: push opens as normal.
        let first = WorkoutEngine.opening(mode: .push, base: base, sets: 4, usualReps: 10, last: nil, unit: .kg)
        #expect(first.input == base)

        // Half the sets rounded up, 10% lighter rounded down to the plate step, far from failure.
        let deload = WorkoutEngine.opening(mode: .deload, base: base, sets: 5, usualReps: 10, last: last(10), unit: .kg)
        #expect(deload.sets == 3)
        #expect(deload.input.weight == 17.5)
        #expect(deload.input.reps == 10)
        #expect(deload.input.rir == .threePlus)
        // A placeholder weight with no history is left alone.
        let fresh = WorkoutEngine.opening(mode: .deload, base: base, sets: 1, usualReps: nil, last: nil, unit: .kg)
        #expect(fresh.input.weight == 20)
        #expect(fresh.sets == 1)
    }

    @Test func deloadSessionsAreNotLastTime() {
        var deload = Fixtures.session("d", "2026-12-01T18:00:00Z", [
            LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(80, 8, rir: .threePlus)]),
        ])
        deload.mode = .deload
        deload.exercises[0].sets[0].style = .straight
        var heavy = Fixtures.session("h", "2026-11-24T18:00:00Z", [
            LoggedExercise(exerciseId: "bench-press", sets: [Fixtures.set(90, 8), Fixtures.set(90, 7)]),
        ])
        heavy.exercises[0].sets[0].style = .ramp
        #expect(WorkoutEngine.lastSlots(for: "bench-press", in: [heavy, deload]).map(\.weight) == [90, 90])
        #expect(WorkoutEngine.lastStyle(for: "bench-press", in: [heavy, deload]) == .ramp)
        // Only ever done on a deload: better that than a blank.
        #expect(WorkoutEngine.lastSlots(for: "bench-press", in: [deload]).map(\.weight) == [80])
    }

    /// Runs one preset session start to finish, every planned set as offered.
    @MainActor private func run(_ store: AppStore, _ preset: SplitTemplate, mode: TrainingMode, at start: Date) -> WorkoutSession? {
        store.startSession(split: preset, unit: .kg, restTarget: 90, mode: mode, now: start)
        for index in 0..<(store.active?.entries.count ?? 0) {
            store.selectExercise(index: index)
            for set in 0..<(store.active?.current?.plannedSets ?? 0) {
                store.logSet(now: start.addingTimeInterval(Double(index * 600 + set * 120 + 60)))
            }
        }
        return store.finishSession(now: start.addingTimeInterval(3600))
    }

    @MainActor @Test func pushAddsARepThenWeight() throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let preset = try store.savePreset(SplitTemplate(name: "Arms", exerciseIds: ["db-curl"], sets: 3, reps: 10, style: .straight)).get()
        let week: TimeInterval = 7 * 86_400
        store.startSession(split: preset, unit: .kg, restTarget: 90, now: Fixtures.wednesday.addingTimeInterval(-4 * week))
        store.updateInput { $0.weight = 20 }
        for _ in 0..<3 { store.logSet(now: Fixtures.wednesday.addingTimeInterval(-4 * week + 60)) }
        _ = store.finishSession(now: Fixtures.wednesday.addingTimeInterval(-4 * week + 3600))

        var seen: [[Double]] = []
        for back in [3, 2, 1] {
            let session = try #require(run(store, preset, mode: .push, at: Fixtures.wednesday.addingTimeInterval(Double(-back) * week)))
            #expect(session.mode == .push)
            let sets = session.exercises[0].sets
            #expect(Set(sets.map(\.reps)).count == 1)
            seen.append([sets[0].weight, Double(sets[0].reps), Double(sets.count)])
        }
        #expect(seen == [[20, 11, 3], [20, 12, 3], [22.5, 10, 3]])
    }

    @MainActor @Test func deloadIsLighterShorterAndForgotten() async throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let preset = try store.savePreset(SplitTemplate(name: "Arms", exerciseIds: ["db-curl"], sets: 3, reps: 10, style: .drop)).get()
        let day: TimeInterval = 86_400
        store.startSession(split: preset, unit: .kg, restTarget: 90, now: Fixtures.wednesday.addingTimeInterval(-7 * day))
        store.setStyle(.straight)
        store.updateInput { $0.weight = 20 }
        for _ in 0..<3 { store.logSet(now: Fixtures.wednesday.addingTimeInterval(-7 * day + 60)) }
        _ = store.finishSession(now: Fixtures.wednesday.addingTimeInterval(-7 * day + 3600))
        _ = try store.savePreset(preset).get() // back to drop sets on the preset

        store.startSession(split: preset, unit: .kg, restTarget: 90, mode: .deload, now: Fixtures.wednesday.addingTimeInterval(-3 * day))
        let entry = try #require(store.active?.current)
        #expect(store.active?.mode == .deload)
        #expect(entry.plannedSets == 2)
        #expect(entry.style == .straight)
        #expect(entry.input.weight == 17.5)
        #expect(entry.input.rir == .threePlus)
        // The second set stays light instead of climbing back to last week's weight.
        store.logSet(now: Fixtures.wednesday.addingTimeInterval(-3 * day + 60))
        #expect(store.active?.current?.input.weight == 17.5)
        #expect(store.active?.current?.input.rir == .threePlus)
        store.logSet(now: Fixtures.wednesday.addingTimeInterval(-3 * day + 180))
        let saved = try #require(store.finishSession(now: Fixtures.wednesday.addingTimeInterval(-3 * day + 3600)))
        #expect(saved.mode == .deload)
        await store.flush()
        #expect(AppStore(directory: dir, calendar: Fixtures.utc).data.sessions.last?.mode == .deload)

        // The next normal day picks up from the last real session, in the preset's own style.
        store.startSession(split: preset, unit: .kg, restTarget: 90, now: Fixtures.wednesday)
        #expect(store.active?.mode == .normal)
        #expect(store.active?.current?.input.weight == 20)
        #expect(store.active?.current?.plannedSets == 3)
        #expect(store.active?.current?.style == .drop)
    }

    @MainActor @Test func addToPresetAppendsOnceAndOnlyKnownExercises() async throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        _ = try store.savePreset(SplitTemplate(name: "Arms", exerciseIds: ["db-curl"], sets: 3, reps: 10)).get()
        store.addToPreset(name: "Arms", exerciseId: "triceps-pushdown")
        store.addToPreset(name: "Arms", exerciseId: "triceps-pushdown")
        store.addToPreset(name: "Arms", exerciseId: "no-such-exercise")
        store.addToPreset(name: "Nope", exerciseId: "bench-press")
        #expect(store.data.splits.map(\.exerciseIds) == [["db-curl", "triceps-pushdown"]])
        await store.flush()
        #expect(AppStore(directory: dir, calendar: Fixtures.utc).data.splits.first?.exerciseIds == ["db-curl", "triceps-pushdown"])
    }

    @Test func sessionsFromBeforeModesStillDecode() throws {
        let session = try JSONDecoder().decode(WorkoutSession.self, from: Data("""
            {"id":"s","dateISO":"2026-12-02T12:00:00Z","splitName":"push","durationSec":60,"contextTag":"Normal","exercises":[]}
            """.utf8))
        #expect(session.mode == nil)
    }

    @MainActor @Test func exerciseIsCompleteOnceThePlannedSetsAreLogged() throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        store.startSession(split: SplitTemplate(name: "Arms", exerciseIds: ["db-curl"], sets: 2, reps: 10, style: .straight),
                           unit: .kg, restTarget: 90)
        #expect(store.active?.current?.isComplete == false)
        store.logSet()
        #expect(store.active?.current?.isComplete == false)
        store.logSet()
        #expect(store.active?.current?.isComplete == true)
        // A set past the plan keeps it complete; undoing back under the plan reopens it.
        store.logSet()
        #expect(store.active?.current?.logged.count == 3)
        #expect(store.active?.current?.isComplete == true)
        store.undoLastSet()
        store.undoLastSet()
        #expect(store.active?.current?.isComplete == false)
        // Planning one more set reopens a finished exercise.
        store.logSet()
        store.addPlannedSet()
        #expect(store.active?.current?.isComplete == false)
    }
}
