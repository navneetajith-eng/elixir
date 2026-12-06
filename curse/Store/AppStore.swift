import Foundation
import Observation

/// Per-exercise state for the session in progress.
struct DraftEntry: Codable, Hashable, Sendable {
    var exerciseId: String
    var plannedSets: Int
    var unilateral: Bool
    var logged: [LoggedSet]
    var input: SetInput
    /// Absent on drafts saved before set styles existed; read as straight.
    var style: SetStyle?
    /// Reps the preset locks every set to. Absent outside a preset.
    var targetReps: Int?

    /// Every planned set is logged. Extra sets keep it complete; undoing below the plan reopens it.
    var isComplete: Bool {
        let done = WorkoutEngine.slots(logged).count
        return done > 0 && done >= plannedSets
    }
}

/// The session in progress. Persisted separately from `AppData` so a crash or kill never loses logged sets.
struct ActiveWorkout: Codable, Hashable, Sendable {
    var id: String
    var startedAtISO: String
    var splitName: String
    var unit: WeightUnit
    var entries: [DraftEntry]
    var currentIndex: Int
    var restStartedAtISO: String?
    var restTargetSec: Int
    var contextTag: ContextTag
    /// Muscle groups picked at check-in, or the primary muscles of the preset's exercises.
    var muscles: [Muscle]?
    /// The preset the session was started from. Absent on quick custom sessions.
    var presetName: String?
    /// Absent on drafts saved before modes existed; read as normal.
    var mode: TrainingMode?

    var current: DraftEntry? { entries.indices.contains(currentIndex) ? entries[currentIndex] : nil }
}

@MainActor
@Observable
final class AppStore {
    private(set) var data: AppData
    var active: ActiveWorkout?
    /// Surfaced once in the UI, then cleared.
    var notice: String?
    /// The session that was just saved, while its summary is on screen.
    var justFinished: WorkoutSession?

    @ObservationIgnored private let directory: URL
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let file: DataFile
    /// Counts saves, so the file only ever moves forward to a newer snapshot.
    @ObservationIgnored private var saveCount = 0
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    private var activeURL: URL { directory.appending(path: "active.json") }

    init(directory: URL? = nil, calendar: Calendar = .training, seedDemo: Bool = false) {
        let dir = directory ?? URL.applicationSupportDirectory.appending(path: "curse", directoryHint: .isDirectory)
        self.directory = dir
        self.calendar = calendar
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var loadNotice: String?
        var loaded = Seed.initialData
        let dataURL = dir.appending(path: "data.json")
        self.file = DataFile(url: dataURL)
        if let bytes = try? Data(contentsOf: dataURL) {
            do {
                loaded = try Interchange.decodeJSON(bytes)
            } catch {
                // Keep the unreadable file next to the new one instead of overwriting it.
                let stamp = Int(Date().timeIntervalSince1970)
                try? FileManager.default.moveItem(at: dataURL, to: dir.appending(path: "data.unreadable-\(stamp).json"))
                loadNotice = "Saved data couldn't be read and was set aside. \(error.localizedDescription)"
            }
        }
        #if DEBUG
        if seedDemo && loaded.sessions.isEmpty {
            loaded.sessions = Seed.demoSessions(endingOn: Date(), calendar: calendar)
        }
        #endif
        self.data = loaded
        self.notice = loadNotice
        if let bytes = try? Data(contentsOf: dir.appending(path: "active.json")),
           let draft = try? JSONDecoder().decode(ActiveWorkout.self, from: bytes),
           !loaded.sessions.contains(where: { $0.id == draft.id }) {
            // A draft whose id is already in the log was finished before a crash; don't resurrect it.
            self.active = draft
        }
        save()
    }

    // MARK: Persistence

    /// How long a save waits for more changes, so a run of taps is written once.
    static let saveDelay = Duration.milliseconds(250)

    /// Saves the data shortly, off the main thread: encoding and writing the whole file takes long enough to drop
    /// frames once there's a year of history. `flush()` writes at once.
    func save() {
        saveCount += 1
        pendingSave?.cancel()
        let snapshot = data, count = saveCount, file = file
        pendingSave = Task { [weak self] in
            do {
                try await Task.sleep(for: Self.saveDelay)
                try await file.write(snapshot, count: count)
            } catch is CancellationError {
                // A newer save took this one's place.
            } catch {
                self?.notice = "Couldn't save: \(error.localizedDescription)"
            }
        }
    }

    /// Writes the latest data now, waiting for any write already under way. For leaving the foreground, and for
    /// reopening the file straight after a change.
    func flush() async {
        pendingSave?.cancel()
        pendingSave = nil
        do {
            try await file.write(data, count: saveCount)
        } catch {
            notice = "Couldn't save: \(error.localizedDescription)"
        }
    }

    func saveActive() {
        do {
            if let active {
                try JSONEncoder().encode(active).write(to: activeURL, options: [.atomic, .completeFileProtection])
            } else if FileManager.default.fileExists(atPath: activeURL.path(percentEncoded: false)) {
                try FileManager.default.removeItem(at: activeURL)
            }
        } catch {
            notice = "Couldn't save the session in progress: \(error.localizedDescription)"
        }
    }

    // MARK: Queries

    func exercise(_ id: String) -> ExerciseDefinition? { data.exercises.first { $0.id == id } }

    var sessionsNewestFirst: [WorkoutSession] {
        data.sessions.sorted(byDate: \.date, newestFirst: true)
    }

    func checklist(for day: Date) -> DailyChecklist {
        let key = DayKey.string(day, calendar: calendar)
        return data.checklists.first { $0.dayKey == key } ?? .empty(key)
    }

    func lastSlots(for exerciseId: String) -> [SetSlot] {
        WorkoutEngine.lastSlots(for: exerciseId, in: data.sessions)
    }

    /// Last time's sets as the plan for today's later sets. A deload has none: its sets follow the lighter
    /// first set instead of climbing back to last time's weights.
    func planSlots(for exerciseId: String) -> [SetSlot] {
        active?.mode == .deload ? [] : lastSlots(for: exerciseId)
    }

    // MARK: Library

    /// Ticks or unticks one of the lifter's checklist items for `day`. Names not on the list are ignored.
    func toggle(_ item: String, on day: Date) {
        guard data.checklistItems.contains(item) else { return }
        var list = checklist(for: day)
        if let index = list.done.firstIndex(of: item) { list.done.remove(at: index) } else { list.done.append(item) }
        if let idx = data.checklists.firstIndex(where: { $0.dayKey == list.dayKey }) {
            data.checklists[idx] = list
        } else {
            data.checklists.append(list)
        }
        save()
    }

    /// Adds an item to the daily checklist. Returns why it was refused, or nil once it is saved.
    @discardableResult
    func addChecklistItem(_ name: String) -> String? {
        if let problem = ChecklistRules.problem(adding: name, to: data.checklistItems) { return problem }
        data.checklistItems.append(ChecklistRules.clean(name))
        save()
        return nil
    }

    /// Takes an item off the list. Days it was ticked on keep their record.
    func removeChecklistItem(_ name: String) {
        guard let index = data.checklistItems.firstIndex(of: name) else { return }
        data.checklistItems.remove(at: index)
        save()
    }

    /// Moves an item one place toward the top; the top items are the ones shown beside the greeting.
    func raiseChecklistItem(_ name: String) {
        guard let index = data.checklistItems.firstIndex(of: name), index > 0 else { return }
        data.checklistItems.swapAt(index, index - 1)
        save()
    }

    @discardableResult
    func addExercise(name: String, primary: Muscle, secondary: [Muscle], setupSpecs: String, unilateral: Bool,
                     pulley: PulleyRatio?) -> Result<ExerciseDefinition, ValidationIssue> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let def = ExerciseDefinition(
            id: "custom-" + UUID().uuidString.lowercased(), name: trimmed, primaryMuscle: primary,
            secondaryMuscles: secondary.filter { $0 != primary }, setupSpecs: setupSpecs.trimmingCharacters(in: .whitespaces),
            isUnilateralDefault: unilateral, pulleyRatio: pulley)
        var candidate = data
        candidate.exercises.append(def)
        if let issue = DataValidator.validate(candidate).first { return .failure(issue) }
        data = candidate
        save()
        return .success(def)
    }

    func updateSetup(exerciseId: String, specs: String) {
        guard let idx = data.exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        data.exercises[idx].setupSpecs = String(specs.trimmingCharacters(in: .whitespacesAndNewlines).prefix(DataValidator.maxSpecsLength))
        save()
    }

    func setPulley(exerciseId: String, ratio: PulleyRatio?) {
        guard let idx = data.exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        data.exercises[idx].pulleyRatio = ratio
        save()
    }

    // MARK: Presets

    /// Saves a preset. `replacing` names the preset being edited, which keeps its place in the list; without it
    /// a preset with the same name is overwritten.
    @discardableResult
    func savePreset(_ preset: SplitTemplate, replacing original: String? = nil) -> Result<SplitTemplate, ValidationIssue> {
        var saved = preset
        saved.name = preset.name.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.exerciseStyles = preset.exerciseStyles?.filter { saved.exerciseIds.contains($0.key) }
        var candidate = data
        if let index = candidate.splits.firstIndex(where: { $0.name == (original ?? saved.name) }) {
            candidate.splits[index] = saved
        } else {
            candidate.splits.append(saved)
        }
        if let issue = DataValidator.validate(candidate).first { return .failure(issue) }
        data = candidate
        save()
        return .success(saved)
    }

    /// Adds an exercise the lifter keeps doing on that day to the preset.
    func addToPreset(name: String, exerciseId: String) {
        guard let index = data.splits.firstIndex(where: { $0.name == name }), exercise(exerciseId) != nil,
              !data.splits[index].exerciseIds.contains(exerciseId) else { return }
        data.splits[index].exerciseIds.append(exerciseId)
        save()
    }

    func deletePreset(name: String) {
        data.splits.removeAll { $0.name == name }
        save()
    }

    func deleteSession(id: String) {
        data.sessions.removeAll { $0.id == id }
        save()
    }

    // MARK: Session lifecycle

    /// Starts a session from a preset: its exercises are lined up with the preset's sets, reps and style.
    func startSession(split: SplitTemplate, unit: WeightUnit, restTarget: Int, mode: TrainingMode = .normal,
                      now: Date = Date()) {
        guard active == nil else { return }
        let defs = split.exerciseIds.compactMap(exercise)
        let primaries = Set(defs.map(\.primaryMuscle))
        active = ActiveWorkout(id: UUID().uuidString, startedAtISO: ISODate.string(now), splitName: split.name, unit: unit,
                               entries: defs.map { makeEntry(for: $0, unit: unit, mode: mode, preset: split) },
                               currentIndex: 0, restStartedAtISO: nil, restTargetSec: restTarget, contextTag: .normal,
                               muscles: Muscle.allCases.filter(primaries.contains), presetName: split.name, mode: mode)
        saveActive()
    }

    /// Clock in: starts an empty session focused on `muscles`. Exercises are added as the lifter picks them.
    func checkIn(muscles: [Muscle], unit: WeightUnit, restTarget: Int, mode: TrainingMode = .normal, now: Date = Date()) {
        let ordered = Muscle.allCases.filter { muscles.contains($0) }
        guard active == nil, !ordered.isEmpty else { return }
        active = ActiveWorkout(id: UUID().uuidString, startedAtISO: ISODate.string(now),
                               splitName: WorkoutEngine.sessionName(muscles: ordered), unit: unit, entries: [],
                               currentIndex: 0, restStartedAtISO: nil, restTargetSec: restTarget, contextTag: .normal,
                               muscles: ordered, mode: mode)
        saveActive()
    }

    /// Opens an exercise for logging: jumps to it if it is already in the session, otherwise adds it.
    func openExercise(_ id: String) {
        guard let workout = active else { return }
        if let index = workout.entries.firstIndex(where: { $0.exerciseId == id }) {
            selectExercise(index: index)
        } else {
            addExerciseToSession(id)
        }
    }

    /// An exercise in a preset takes the preset's plan; any other one repeats the style it was last run under.
    /// The session mode then shifts the opening set. A deload always runs straight sets.
    private func makeEntry(for def: ExerciseDefinition, unit: WeightUnit, mode: TrainingMode,
                           preset: SplitTemplate? = nil) -> DraftEntry {
        let last = lastSlots(for: def.id)
        let unilateral = last.first?.isUnilateral ?? def.isUnilateralDefault
        let style = mode == .deload ? .straight
            : preset?.style(for: def.id) ?? WorkoutEngine.lastStyle(for: def.id, in: data.sessions) ?? .straight
        let base = WorkoutEngine.planned(slotIndex: 0, style: style, targetReps: preset?.reps, lastSlots: last,
                                         loggedToday: [], unit: unit)
        let opening = WorkoutEngine.opening(mode: mode, base: base, sets: preset?.sets ?? max(3, last.count),
                                            usualReps: preset?.reps, last: last.first, unit: unit)
        return DraftEntry(exerciseId: def.id, plannedSets: opening.sets, unilateral: unilateral, logged: [],
                          input: opening.input, style: style, targetReps: opening.targetReps)
    }

    func addExerciseToSession(_ id: String) {
        guard var workout = active, let def = exercise(id) else { return }
        workout.entries.append(makeEntry(for: def, unit: workout.unit, mode: workout.mode ?? .normal))
        workout.currentIndex = workout.entries.count - 1
        active = workout
        saveActive()
    }

    func selectExercise(index: Int) {
        guard var workout = active, workout.entries.indices.contains(index) else { return }
        workout.currentIndex = index
        active = workout
        saveActive()
    }

    func updateInput(_ change: (inout SetInput) -> Void) {
        guard var workout = active, workout.current != nil else { return }
        let unit = workout.unit
        change(&workout.entries[workout.currentIndex].input)
        var input = workout.entries[workout.currentIndex].input
        input.weight = WorkoutEngine.clampWeight(input.weight, unit: unit)
        input.reps = WorkoutEngine.clampReps(input.reps)
        input.repsRight = WorkoutEngine.clampReps(input.repsRight)
        workout.entries[workout.currentIndex].input = input
        active = workout
    }

    func setUnilateral(_ on: Bool) {
        guard var workout = active, workout.current != nil else { return }
        workout.entries[workout.currentIndex].unilateral = on
        active = workout
        saveActive()
    }

    func addPlannedSet() {
        guard var workout = active, workout.current != nil else { return }
        workout.entries[workout.currentIndex].plannedSets = min(12, workout.entries[workout.currentIndex].plannedSets + 1)
        active = workout
        saveActive()
    }

    /// Changes how the current exercise's remaining sets are laid out. In a preset session the choice is kept
    /// on the preset for that exercise.
    func setStyle(_ style: SetStyle) {
        guard var workout = active, var entry = workout.current else { return }
        entry.style = style
        let today = WorkoutEngine.slots(entry.logged)
        if today.isEmpty {
            // Nothing logged yet: the opening set stands as dialled in (or as the session mode set it).
            if style == .failure { entry.input.rir = .zero }
        } else {
            entry.input = WorkoutEngine.planned(slotIndex: today.count, style: style, targetReps: entry.targetReps,
                                                lastSlots: planSlots(for: entry.exerciseId), loggedToday: today,
                                                unit: workout.unit)
        }
        workout.entries[workout.currentIndex] = entry
        active = workout
        saveActive()
        if let name = workout.presetName, let index = data.splits.firstIndex(where: { $0.name == name }),
           data.splits[index].exerciseIds.contains(entry.exerciseId) {
            data.splits[index].exerciseStyles = (data.splits[index].exerciseStyles ?? [:])
                .merging([entry.exerciseId: style]) { _, new in new }
            save()
        }
    }

    /// Logs the current input as the next set, lines up the following one and starts rest. Drops run back to
    /// back: rest starts after the last planned one.
    func logSet(now: Date = Date()) {
        guard var workout = active, let entry = workout.current else { return }
        let style = entry.style ?? .straight
        let previous = workout.entries.flatMap(\.logged).compactMap { ISODate.parse($0.completedAtISO) }.max()
        let rest = previous.map { max(0, min(DataValidator.maxSeconds, Int(now.timeIntervalSince($0)))) } ?? 0
        let sets = WorkoutEngine.makeSets(input: entry.input, unilateral: entry.unilateral, unit: workout.unit,
                                          restSec: rest, at: now, style: entry.style)
        var updated = entry
        updated.logged += sets
        let today = WorkoutEngine.slots(updated.logged)
        updated.input = WorkoutEngine.planned(slotIndex: today.count, style: style, targetReps: entry.targetReps,
                                              lastSlots: planSlots(for: entry.exerciseId), loggedToday: today,
                                              unit: workout.unit)
        workout.entries[workout.currentIndex] = updated
        workout.restStartedAtISO = style == .drop && today.count < updated.plannedSets ? nil : ISODate.string(now)
        active = workout
        saveActive()
    }

    func undoLastSet() {
        guard var workout = active, let entry = workout.current, let last = entry.logged.last else { return }
        var updated = entry
        let removeCount = (last.side == .right && updated.logged.count >= 2) ? 2 : 1
        // The undone set goes back into the input, so it can be corrected and logged again.
        if let first = updated.logged.suffix(removeCount).first {
            updated.input = SetInput(weight: first.weight, reps: first.reps, repsRight: last.reps, rir: first.rir)
        }
        updated.logged.removeLast(removeCount)
        workout.entries[workout.currentIndex] = updated
        active = workout
        saveActive()
    }

    func setRestTarget(_ seconds: Int) {
        guard var workout = active else { return }
        workout.restTargetSec = min(600, max(15, seconds))
        active = workout
    }

    func toggleRest(now: Date = Date()) {
        guard var workout = active else { return }
        workout.restStartedAtISO = workout.restStartedAtISO == nil ? ISODate.string(now) : nil
        active = workout
        saveActive()
    }

    func setContextTag(_ tag: ContextTag) {
        guard var workout = active else { return }
        workout.contextTag = tag
        active = workout
        saveActive()
    }

    /// Saves the session to the log. Exercises with no sets are dropped; a session with no sets isn't saved.
    @discardableResult
    func finishSession(now: Date = Date()) -> WorkoutSession? {
        guard let workout = active else { return nil }
        let start = ISODate.parse(workout.startedAtISO) ?? now
        let exercises = workout.entries.filter { !$0.logged.isEmpty }.map { LoggedExercise(exerciseId: $0.exerciseId, sets: $0.logged) }
        active = nil
        saveActive()
        guard !exercises.isEmpty else { return nil }
        let session = WorkoutSession(
            id: workout.id, dateISO: workout.startedAtISO, splitName: workout.splitName,
            durationSec: max(0, min(DataValidator.maxSeconds, Int(now.timeIntervalSince(start)))),
            contextTag: workout.contextTag, exercises: exercises, muscles: workout.muscles, mode: workout.mode)
        data.sessions.removeAll { $0.id == session.id }
        data.sessions.append(session)
        save()
        justFinished = session
        return session
    }

    func discardSession() {
        active = nil
        saveActive()
    }

    // MARK: Bodyweight

    var bodyEntriesNewestFirst: [BodyEntry] {
        data.bodyEntries.sorted(byDate: \.date, newestFirst: true)
    }

    /// Records a bodyweight reading. A second reading on the same day replaces the first.
    @discardableResult
    func logBodyWeight(_ weight: Double, unit: WeightUnit, on date: Date = Date()) -> Bool {
        guard weight.isFinite, weight > 0, weight <= (BodyEntry.maxWeight[unit] ?? 0) else { return false }
        let day = DayKey.string(date, calendar: calendar)
        data.bodyEntries.removeAll { entry in entry.date.map { DayKey.string($0, calendar: calendar) == day } ?? false }
        data.bodyEntries.append(BodyEntry(id: UUID().uuidString, dateISO: ISODate.string(date),
                                          weight: (weight * 10).rounded() / 10, unit: unit))
        data.bodyEntries = data.bodyEntries.sorted(byDate: \.date)
        save()
        return true
    }

    func deleteBodyEntry(id: String) {
        data.bodyEntries.removeAll { $0.id == id }
        save()
    }

    // MARK: Food

    /// The foods logged on `day`, earliest first.
    func foodEntries(on day: Date) -> [FoodEntry] {
        let key = DayKey.string(day, calendar: calendar)
        return data.foodEntries
            .filter { entry in entry.date.map { DayKey.string($0, calendar: calendar) == key } ?? false }
            .sorted(byDate: \.date)
    }

    /// Foods logged before, newest first, one per name: what the Recent list offers to log again.
    func recentFoods(limit: Int = 12) -> [FoodEntry] {
        var seen = Set<String>()
        return data.foodEntries
            .sorted(byDate: \.date, newestFirst: true)
            .filter { seen.insert($0.name.lowercased()).inserted }
            .prefix(limit)
            .map { $0 }
    }

    /// Logs a food to `meal` on `day`: now, when the day is today, otherwise noon of that day.
    @discardableResult
    func logFood(_ draft: FoodDraft, meal: Meal, on day: Date, now: Date = Date()) -> Bool {
        guard draft.problem == nil else { return false }
        let sameDay = calendar.isDate(day, inSameDayAs: now)
        let stamp = sameDay ? now : (calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day)
        let round = { (grams: Double) in (grams * 10).rounded() / 10 }
        data.foodEntries.append(FoodEntry(id: UUID().uuidString, dateISO: ISODate.string(stamp), meal: meal,
                                          name: draft.cleanName, kcal: draft.kcal, protein: round(draft.protein),
                                          carbs: round(draft.carbs), fat: round(draft.fat), source: draft.source))
        data.foodEntries = data.foodEntries.sorted(byDate: \.date)
        save()
        return true
    }

    /// Logs every food on the tray to `meal` on `day`, or nothing when any of them can't be logged (one still
    /// unnamed, say).
    @discardableResult
    func logTray(_ tray: FoodTray, meal: Meal, on day: Date, now: Date = Date()) -> Bool {
        let drafts = tray.drafts
        guard !drafts.isEmpty, drafts.allSatisfy({ $0.problem == nil }) else { return false }
        for draft in drafts { logFood(draft, meal: meal, on: day, now: now) }
        return true
    }

    func deleteFood(id: String) {
        data.foodEntries.removeAll { $0.id == id }
        save()
    }

    /// Estimated energy spent training on `day`; see `FoodMath.workoutBurn`.
    func workoutBurn(on day: Date) -> Int {
        FoodMath.workoutBurn(sessions: data.sessions, bodyEntries: data.bodyEntries, on: day, calendar: calendar)
    }

    // MARK: Import / export

    func exportJSON() throws -> Data { try Interchange.encodeJSON(data) }

    func exportCSV() -> Data { Interchange.encodeCSV(sessions: data.sessions, exercises: data.exercises) }

    func importFile(_ bytes: Data, isCSV: Bool) throws(ImportError) -> MergeReport {
        let incoming: AppData
        if isCSV {
            let sessions = try Interchange.decodeCSV(bytes, knownExercises: data.exercises)
            incoming = AppData(schemaVersion: AppData.currentSchemaVersion, exercises: [], sessions: sessions, splits: [], checklists: [])
        } else {
            incoming = try Interchange.decodeJSON(bytes)
        }
        let (merged, report) = Interchange.merge(data, with: incoming)
        let issues = DataValidator.validate(merged)
        guard issues.isEmpty else { throw .invalid(issues) }
        data = merged
        save()
        return report
    }
}

/// The store's file, written off the main thread one save at a time. A save older than the last one written is
/// skipped, so a slow write can never put back older data over newer.
private actor DataFile {
    let url: URL
    private var written = 0

    init(url: URL) {
        self.url = url
    }

    /// Writes `data` unless a newer save (higher `count`) is already on disk.
    func write(_ data: AppData, count: Int) throws {
        guard count > written else { return }
        try Interchange.encodeJSON(data, pretty: false).write(to: url, options: [.atomic, .completeFileProtection])
        written = count
    }
}
