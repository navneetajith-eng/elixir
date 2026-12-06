import Foundation

struct MuscleVolume: Equatable, Sendable, Identifiable {
    let muscle: Muscle
    let sets: Double
    var id: Muscle { muscle }
}

struct TrainingWave: Equatable, Sendable {
    /// Oldest first, one value per day.
    let load: [Double]
    /// 0–100, oldest first.
    let readiness: [Double]
    /// Trailing 7-day mean of `load`.
    let average: [Double]
}

/// How hard a muscle was hit in a week, from its fractional set count.
enum LoadLevel: Int, CaseIterable, Sendable, Comparable {
    case untrained, low, moderate, high

    static func < (lhs: LoadLevel, rhs: LoadLevel) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Weekly sets at which a muscle counts as moderately / highly trained.
    static let moderateFrom = 5.0
    static let highFrom = 10.0

    init(weeklySets: Double) {
        switch weeklySets {
        case ..<0.25: self = .untrained
        case ..<Self.moderateFrom: self = .low
        case ..<Self.highFrom: self = .moderate
        default: self = .high
        }
    }
}

/// Pure functions over the session log. No UI, no persistence.
enum Analytics {
    /// Sessions in the calendar week containing `date`, oldest first.
    static func sessions(_ sessions: [WorkoutSession], inWeekContaining date: Date, calendar: Calendar) -> [WorkoutSession] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        return sessions.filter { s in s.date.map { week.contains($0) } ?? false }
            .sorted(byDate: \.date)
    }

    /// Whole days since each muscle was last trained as a primary mover. Muscles never trained are absent.
    static func daysSinceTrained(sessions: [WorkoutSession], exercises: [ExerciseDefinition], now: Date,
                                 calendar: Calendar) -> [Muscle: Int] {
        let defs = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let today = calendar.startOfDay(for: now)
        var result: [Muscle: Int] = [:]
        for session in sessions {
            guard let d = session.date,
                  let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: d), to: today).day,
                  days >= 0 else { continue }
            for logged in session.exercises where !logged.sets.isEmpty {
                guard let muscle = defs[logged.exerciseId]?.primaryMuscle else { continue }
                result[muscle] = min(result[muscle] ?? days, days)
            }
        }
        return result
    }

    /// Fractional weekly sets: 1.0 to the primary mover, 0.5 to each secondary.
    /// An L+R pair counts once (the R half is skipped).
    static func weeklyVolume(
        sessions: [WorkoutSession], exercises: [ExerciseDefinition], weekContaining date: Date, calendar: Calendar
    ) -> [MuscleVolume] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        let defs = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var totals: [Muscle: Double] = [:]
        for session in sessions {
            guard let d = session.date, week.contains(d) else { continue }
            for logged in session.exercises {
                guard let def = defs[logged.exerciseId] else { continue }
                let count = Double(logged.sets.filter { $0.side != .right }.count)
                totals[def.primaryMuscle, default: 0] += count
                for m in def.secondaryMuscles { totals[m, default: 0] += count * 0.5 }
            }
        }
        return totals
            .map { MuscleVolume(muscle: $0.key, sets: $0.value) }
            .sorted { $0.sets != $1.sets ? $0.sets > $1.sets : $0.muscle.rawValue < $1.muscle.rawValue }
    }

    /// Sessions logged in the calendar week containing `date`.
    static func sessionsInWeek(sessions: [WorkoutSession], containing date: Date, calendar: Calendar) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        return sessions.filter { s in s.date.map { week.contains($0) } ?? false }.count
    }

    /// The seven days of the calendar week containing `date`, first weekday first, each marked when at least
    /// one session was logged on it.
    static func weekDays(sessions: [WorkoutSession], containing date: Date, calendar: Calendar) -> [WeekDay] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return [] }
        let trained = Set(sessions.compactMap { $0.date.map { DayKey.string($0, calendar: calendar) } })
        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: start).map {
                WeekDay(date: $0, trained: trained.contains(DayKey.string($0, calendar: calendar)))
            }
        }
    }

    /// Tonnage (weight × reps, every side counted) for the week containing `date`, in `unit`.
    static func weeklyTonnage(sessions: [WorkoutSession], weekContaining date: Date, unit: WeightUnit,
                              calendar: Calendar) -> Double {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        var total = 0.0
        for session in sessions {
            guard let d = session.date, week.contains(d) else { continue }
            for set in session.exercises.flatMap(\.sets) {
                let w = set.unit == unit ? set.weight : (set.unit == .kg ? set.weight * 2.20462 : set.weight / 2.20462)
                total += w * Double(set.reps)
            }
        }
        return total
    }

    /// Daily load = effort-weighted hard sets, for `days` days ending on `endDay` (inclusive).
    static func dailyLoad(sessions: [WorkoutSession], days: Int, endingOn endDay: Date, calendar: Calendar) -> [Double] {
        let end = calendar.startOfDay(for: endDay)
        var load = Array(repeating: 0.0, count: days)
        for session in sessions {
            guard let d = session.date else { continue }
            let day = calendar.startOfDay(for: d)
            guard let diff = calendar.dateComponents([.day], from: day, to: end).day, diff >= 0, diff < days else { continue }
            let value = session.allSets.filter { $0.side != .right }.reduce(0) { $0 + $1.rir.effortWeight }
            load[days - 1 - diff] += value
        }
        return load
    }

    /// Readiness going into each day: 100·e^(−fatigue/45), where fatigue is an exponentially decaying
    /// (~3-day time constant) sum of prior load, shifted by that day's context tag.
    static func readiness(load: [Double], tags: [ContextTag?]) -> [Double] {
        let decay = exp(-1.0 / 3.0)
        var fatigue = 0.0
        var result: [Double] = []
        for (i, todayLoad) in load.enumerated() {
            let carried = fatigue * decay
            let shift = i < tags.count ? (tags[i]?.readinessShift ?? 0) : 0
            result.append(min(100, max(0, 100 * exp(-carried / 45) + shift)))
            fatigue = carried + todayLoad
        }
        return result
    }

    static func trailingAverage(_ values: [Double], window: Int) -> [Double] {
        values.indices.map { i in
            let lo = max(0, i - window + 1)
            let slice = values[lo...i]
            return slice.reduce(0, +) / Double(slice.count)
        }
    }

    static func wave(sessions: [WorkoutSession], days: Int, endingOn endDay: Date, calendar: Calendar) -> TrainingWave {
        // Warm up fatigue with 14 extra days so day one isn't artificially fresh.
        let warmup = 14
        let load = dailyLoad(sessions: sessions, days: days + warmup, endingOn: endDay, calendar: calendar)
        let end = calendar.startOfDay(for: endDay)
        var tags = [ContextTag?](repeating: nil, count: days + warmup)
        for session in sessions {
            guard let d = session.date,
                  let diff = calendar.dateComponents([.day], from: calendar.startOfDay(for: d), to: end).day,
                  diff >= 0, diff < days + warmup else { continue }
            tags[days + warmup - 1 - diff] = session.contextTag
        }
        let ready = readiness(load: load, tags: tags)
        let avg = trailingAverage(load, window: 7)
        return TrainingWave(
            load: Array(load.suffix(days)), readiness: Array(ready.suffix(days)), average: Array(avg.suffix(days)))
    }

    /// Rows are weeks (oldest first), columns are days (Monday first). True = trained that day.
    static func cadence(sessions: [WorkoutSession], weeks: Int, endingOn date: Date, calendar: Calendar) -> [[Bool]] {
        cadenceSplits(sessions: sessions, weeks: weeks, endingOn: date, calendar: calendar, splitOrder: [])
            .map { week in week.map { $0 != nil } }
    }

    /// Same grid as `cadence`, but each trained day holds the index of its split in `splitOrder`
    /// (`splitOrder.count` for a split not in the list). With several sessions on one day, the latest wins.
    static func cadenceSplits(sessions: [WorkoutSession], weeks: Int, endingOn date: Date, calendar: Calendar,
                              splitOrder: [String]) -> [[Int?]] {
        guard weeks > 0, let current = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        var grid: [[Int?]] = Array(repeating: Array(repeating: nil, count: 7), count: weeks)
        let ordered = sessions.compactMap { s in s.date.map { (s, $0) } }.sorted { $0.1 < $1.1 }
        for (session, d) in ordered {
            let day = calendar.startOfDay(for: d)
            guard let dayOffset = calendar.dateComponents([.day], from: current.start, to: day).day else { continue }
            let weekIndex = weeks - 1 + Int((Double(dayOffset) / 7).rounded(.down))
            let col = ((dayOffset % 7) + 7) % 7
            guard weekIndex >= 0, weekIndex < weeks else { continue }
            grid[weekIndex][col] = splitOrder.firstIndex(of: session.splitName) ?? splitOrder.count
        }
        return grid
    }

    /// Consecutive weeks with at least `target` training days. The current week counts only once it meets the
    /// target; an unfinished current week never breaks the streak.
    static func streak(sessions: [WorkoutSession], target: Int, now: Date, calendar: Calendar) -> Int {
        let lookback = 104
        let grid = cadence(sessions: sessions, weeks: lookback, endingOn: now, calendar: calendar)
        let counts = grid.map { $0.filter { $0 }.count }
        var streak = counts.last.map { $0 >= target ? 1 : 0 } ?? 0
        for count in counts.dropLast().reversed() {
            guard count >= target else { break }
            streak += 1
        }
        return streak
    }

    /// Training days in the current run: every day trained this week, and every day trained in each week before it,
    /// back to the first week that fell short of `target` days. Rest days never break the run; a week that ended
    /// short does. An unfinished current week never breaks it, and several sessions on one day count as one day.
    static func dayStreak(sessions: [WorkoutSession], target: Int, now: Date, calendar: Calendar) -> Int {
        let lookback = 104
        let counts = cadence(sessions: sessions, weeks: lookback, endingOn: now, calendar: calendar)
            .map { $0.filter { $0 }.count }
        guard var days = counts.last else { return 0 }
        for count in counts.dropLast().reversed() {
            guard count >= target else { break }
            days += count
        }
        return days
    }

    // MARK: Routine

    /// Straight training weeks before a lighter one is suggested.
    static let deloadAfterWeeks = 6

    /// Training weeks in a row, newest first, with no deload session and no week off. An empty current week is
    /// not counted and does not break the run.
    static func weeksWithoutBreak(sessions: [WorkoutSession], now: Date, calendar: Calendar) -> Int {
        var count = 0
        for back in 0..<104 {
            guard let day = calendar.date(byAdding: .weekOfYear, value: -back, to: now) else { break }
            let week = self.sessions(sessions, inWeekContaining: day, calendar: calendar)
            if week.isEmpty && back == 0 { continue }
            if week.isEmpty || week.contains(where: { $0.mode == .deload }) { break }
            count += 1
        }
        return count
    }

    /// A nudge toward a deload after `deloadAfterWeeks` straight weeks; nil when a normal day is fine.
    static func suggestedMode(sessions: [WorkoutSession], now: Date, calendar: Calendar) -> ModeSuggestion? {
        let weeks = weeksWithoutBreak(sessions: sessions, now: now, calendar: calendar)
        guard weeks >= deloadAfterWeeks else { return nil }
        return ModeSuggestion(mode: .deload, reason: "\(weeks) weeks of training without a lighter week.")
    }

    /// The preset the lifter most likely wants today, learned from the last six weeks: the one usually done on
    /// this weekday (twice or more), else the one in the rotation that has waited longest. Nil until there is
    /// enough history to tell.
    static func suggestedPreset(presets: [SplitTemplate], sessions: [WorkoutSession], now: Date,
                                calendar: Calendar) -> PresetSuggestion? {
        let names = Set(presets.map(\.name))
        guard let cutoff = calendar.date(byAdding: .day, value: -42, to: now) else { return nil }
        let recent = sessions.compactMap { session in session.date.map { (name: session.splitName, date: $0) } }
            .filter { names.contains($0.name) && $0.date >= cutoff && $0.date <= now }
        let weekday = calendar.component(.weekday, from: now)
        // Counted in days, so two sessions on one day are not a habit.
        var daysOnThisDay: [String: Set<String>] = [:]
        var latest: [String: Date] = [:]
        for entry in recent {
            if calendar.component(.weekday, from: entry.date) == weekday {
                daysOnThisDay[entry.name, default: []].insert(DayKey.string(entry.date, calendar: calendar))
            }
            latest[entry.name] = max(latest[entry.name] ?? .distantPast, entry.date)
        }
        // Ties go to the preset listed first, so the answer never depends on dictionary order.
        let order = presets.map(\.name)
        let onThisDay = daysOnThisDay.mapValues(\.count)
        if let usual = order.filter({ (onThisDay[$0] ?? 0) >= 2 }).max(by: { (onThisDay[$0] ?? 0) < (onThisDay[$1] ?? 0) }) {
            return PresetSuggestion(name: usual, reason: "Usual \(now.formatted(Date.FormatStyle(timeZone: calendar.timeZone).weekday(.wide)))")
        }
        let used = order.filter { latest[$0] != nil }
        guard used.count >= 2, let next = used.min(by: { (latest[$0] ?? .distantPast) < (latest[$1] ?? .distantPast) })
        else { return nil }
        return PresetSuggestion(name: next, reason: "Next in your rotation")
    }

    // MARK: Exercise board

    /// Number of sessions each exercise has at least one set in.
    static func usageCounts(sessions: [WorkoutSession]) -> [String: Int] {
        var counts: [String: Int] = [:]
        for session in sessions {
            for id in Set(session.exercises.filter { !$0.sets.isEmpty }.map(\.exerciseId)) {
                counts[id, default: 0] += 1
            }
        }
        return counts
    }

    /// Exercises most-used first, library order breaking ties. A non-empty query keeps only names that contain
    /// every typed word, ignoring case and accents.
    static func rank(_ exercises: [ExerciseDefinition], usage: [String: Int], query: String = "") -> [ExerciseDefinition] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return exercises.enumerated()
            .filter { _, ex in
                words.allSatisfy { ex.name.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            }
            .sorted { a, b in
                let ua = usage[a.element.id] ?? 0, ub = usage[b.element.id] ?? 0
                return ua != ub ? ua > ub : a.offset < b.offset
            }
            .map(\.element)
    }

    // MARK: Session summary

    /// Tonnage (weight × reps, every side counted) for one session, in `unit`.
    static func tonnage(of session: WorkoutSession, unit: WeightUnit) -> Double {
        session.allSets.reduce(0) { total, set in
            let w = set.unit == unit ? set.weight : (set.unit == .kg ? set.weight * 2.20462 : set.weight / 2.20462)
            return total + w * Double(set.reps)
        }
    }

    /// Estimated one-rep max in kg (Epley). Zero for a set with no load or no reps.
    static func estimatedMax(_ set: LoggedSet) -> Double {
        guard set.weight > 0, set.reps > 0 else { return 0 }
        let kg = set.unit == .kg ? set.weight : set.weight / 2.20462
        return kg * (1 + Double(set.reps) / 30)
    }

    /// The session's best set per exercise where it beats every earlier session's best estimated max for that
    /// exercise. An exercise with no earlier history is not a record.
    static func records(in session: WorkoutSession, among sessions: [WorkoutSession]) -> [SessionRecord] {
        let cutoff = session.date ?? .distantFuture
        let earlier = sessions.filter { $0.id != session.id && ($0.date ?? .distantPast) < cutoff }
        var result: [SessionRecord] = []
        for logged in session.exercises {
            guard let best = logged.sets.max(by: { estimatedMax($0) < estimatedMax($1) }) else { continue }
            let history = earlier.flatMap(\.exercises).filter { $0.exerciseId == logged.exerciseId }.flatMap(\.sets)
            guard let previous = history.map(estimatedMax).max(), estimatedMax(best) > previous + 0.001 else { continue }
            result.append(SessionRecord(exerciseId: logged.exerciseId, weight: best.weight, unit: best.unit, reps: best.reps))
        }
        return result
    }

    // MARK: Calendar

    /// The weeks of the month containing `date`, each seven cells starting on the calendar's first weekday. Cells
    /// outside the month are nil.
    static func monthGrid(containing date: Date, calendar: Calendar) -> [[Date?]] {
        guard let month = calendar.dateInterval(of: .month, for: date),
              let dayCount = calendar.range(of: .day, in: .month, for: date)?.count else { return [] }
        let leading = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        var cells = [Date?](repeating: nil, count: leading)
        cells += (0..<dayCount).map { calendar.date(byAdding: .day, value: $0, to: month.start) }
        cells += [Date?](repeating: nil, count: (7 - cells.count % 7) % 7)
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    // MARK: Progress

    /// One point per session the exercise was logged in, oldest first: that session's best set by estimated max,
    /// with the estimate in `unit`. Sessions where no set had both load and reps are skipped.
    static func strengthSeries(exerciseId: String, sessions: [WorkoutSession], unit: WeightUnit) -> [StrengthPoint] {
        sessions.compactMap { session -> StrengthPoint? in
            guard let date = session.date else { return nil }
            let sets = session.exercises.filter { $0.exerciseId == exerciseId }.flatMap(\.sets)
            guard let best = sets.max(by: { estimatedMax($0) < estimatedMax($1) }), estimatedMax(best) > 0 else { return nil }
            let kg = estimatedMax(best)
            return StrengthPoint(date: date, estimatedMax: unit == .kg ? kg : kg * 2.20462, weight: best.weight,
                                 unit: best.unit, reps: best.reps)
        }
        .sorted { $0.date < $1.date }
    }

    /// Fractional weekly sets for one muscle over `weeks` calendar weeks ending with the week containing `date`,
    /// oldest first.
    static func weeklySets(for muscle: Muscle, sessions: [WorkoutSession], exercises: [ExerciseDefinition], weeks: Int,
                           endingOn date: Date, calendar: Calendar) -> [Double] {
        guard weeks > 0 else { return [] }
        return (0..<weeks).map { i in
            guard let day = calendar.date(byAdding: .weekOfYear, value: i - (weeks - 1), to: date) else { return 0 }
            return weeklyVolume(sessions: sessions, exercises: exercises, weekContaining: day, calendar: calendar)
                .first { $0.muscle == muscle }?.sets ?? 0
        }
    }
}

/// The best set of one session for an exercise.
/// One day of the Home week row.
struct WeekDay: Equatable, Sendable {
    let date: Date
    let trained: Bool
}

struct ModeSuggestion: Equatable, Sendable {
    let mode: TrainingMode
    let reason: String
}

struct PresetSuggestion: Equatable, Sendable {
    let name: String
    let reason: String
}

struct StrengthPoint: Equatable, Sendable {
    let date: Date
    /// Estimated one-rep max, in the unit the series was asked for.
    let estimatedMax: Double
    let weight: Double
    let unit: WeightUnit
    let reps: Int
}

/// A set that beat the lifter's previous best for its exercise.
struct SessionRecord: Equatable, Sendable, Identifiable {
    let exerciseId: String
    let weight: Double
    let unit: WeightUnit
    let reps: Int
    var id: String { exerciseId }
}
