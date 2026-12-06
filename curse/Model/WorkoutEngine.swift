import Foundation

/// One logical set as the lifter thinks of it. An L+R pair collapses into one slot.
struct SetSlot: Equatable, Sendable {
    var weight: Double
    var unit: WeightUnit
    var reps: Int
    var repsRight: Int?
    var rir: RIR

    var isUnilateral: Bool { repsRight != nil }

    var ghostText: String {
        let reps = repsRight.map { "\(self.reps) | \($0)" } ?? "\(self.reps)"
        return "LAST: \(Fmt.weight(weight)) \(unit.rawValue) × \(reps) @ \(rir.label) RIR"
    }
}

/// What the lifter is about to log.
struct SetInput: Codable, Hashable, Sendable {
    var weight: Double
    var reps: Int
    var repsRight: Int
    var rir: RIR
}

struct DeltaBadge: Equatable, Sendable {
    let text: String
}

struct PlateLoad: Equatable, Sendable {
    /// Plates for one side, heaviest first.
    let perSide: [Double]
    /// Load that couldn't be made with the available plates.
    let remainder: Double
    let belowBar: Bool
}

enum WorkoutEngine {
    static func slots(_ sets: [LoggedSet]) -> [SetSlot] {
        var result: [SetSlot] = []
        var i = 0
        while i < sets.count {
            let s = sets[i]
            if s.side == .left, i + 1 < sets.count, sets[i + 1].side == .right {
                let r = sets[i + 1]
                result.append(SetSlot(weight: s.weight, unit: s.unit, reps: s.reps, repsRight: r.reps, rir: min(s.rir, r.rir)))
                i += 2
            } else {
                result.append(SetSlot(weight: s.weight, unit: s.unit, reps: s.reps,
                                      repsRight: s.side == .left ? s.reps : nil, rir: s.rir))
                i += 1
            }
        }
        return result
    }

    /// Newest first, deload sessions after all the others: a lighter recovery day is only "last time" for an
    /// exercise that has never been done on a normal day.
    private static func reference(_ sessions: [WorkoutSession]) -> [WorkoutSession] {
        let newestFirst = sessions.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        return newestFirst.filter { $0.mode != .deload } + newestFirst.filter { $0.mode == .deload }
    }

    /// The most recent session's slots for an exercise. Deload sessions only count when there is nothing else.
    static func lastSlots(for exerciseId: String, in sessions: [WorkoutSession]) -> [SetSlot] {
        for session in reference(sessions) {
            let sets = session.exercises.filter { $0.exerciseId == exerciseId }.flatMap(\.sets)
            if !sets.isEmpty { return slots(sets) }
        }
        return []
    }

    static func ghost(slotIndex: Int, lastSlots: [SetSlot]) -> SetSlot? {
        guard !lastSlots.isEmpty else { return nil }
        return slotIndex < lastSlots.count ? lastSlots[slotIndex] : lastSlots.last
    }

    /// Prefill: the matching slot from last session, else the set just logged today, else a sane default.
    static func prefill(slotIndex: Int, lastSlots: [SetSlot], loggedToday: [SetSlot], unit: WeightUnit) -> SetInput {
        if slotIndex < lastSlots.count {
            let g = lastSlots[slotIndex]
            return SetInput(weight: convert(g.weight, from: g.unit, to: unit), reps: g.reps, repsRight: g.repsRight ?? g.reps, rir: g.rir)
        }
        if let prev = loggedToday.last ?? lastSlots.last {
            return SetInput(weight: convert(prev.weight, from: prev.unit, to: unit), reps: prev.reps,
                            repsRight: prev.repsRight ?? prev.reps, rir: prev.rir)
        }
        return SetInput(weight: unit.barWeight, reps: 8, repsRight: 8, rir: .two)
    }

    /// The set at `slotIndex` under a set style. Before the first set of the day it is the prefill, with the preset's
    /// reps when there are any; after that each style follows the set just logged.
    static func planned(slotIndex: Int, style: SetStyle, targetReps: Int?, lastSlots: [SetSlot], loggedToday: [SetSlot],
                        unit: WeightUnit) -> SetInput {
        var input = prefill(slotIndex: slotIndex, lastSlots: lastSlots, loggedToday: loggedToday, unit: unit)
        if let targetReps {
            input.reps = clampReps(targetReps)
            input.repsRight = input.reps
        }
        if style == .failure { input.rir = .zero }
        guard let previous = loggedToday.last else { return input }
        let weight = convert(previous.weight, from: previous.unit, to: unit)
        let step = unit.loadStep
        switch style {
        case .straight:
            // Keep what the lifter dialled in if it's heavier than the stale prefill.
            input.weight = max(input.weight, weight)
        case .failure:
            input.weight = weight
        case .drop:
            input.weight = max(0, min((weight * 0.8 / step).rounded() * step, weight - step))
        case .ramp:
            input.weight = clampWeight(max((weight * 1.05 / step).rounded() * step, weight + step), unit: unit)
            input.reps = max(3, previous.reps - 2)
            input.repsRight = max(3, (previous.repsRight ?? previous.reps) - 2)
        }
        return input
    }

    /// How an exercise opens under a session mode. `base` is the normal first set, `last` the first set of the
    /// previous session, `usualReps` the preset's reps.
    /// - push: one more rep than last time; past two over the usual reps, the smallest step goes on the bar and
    ///   reps return to usual. With no history there is nothing to beat, so it opens as normal.
    /// - deload: half the sets (rounded up), 10% lighter rounded down to the plate grid, easy effort.
    static func opening(mode: TrainingMode, base: SetInput, sets: Int, usualReps: Int?, last: SetSlot?,
                        unit: WeightUnit) -> (input: SetInput, sets: Int, targetReps: Int?) {
        var input = base
        switch mode {
        case .normal:
            return (input, sets, usualReps)
        case .push:
            guard let last else { return (input, sets, usualReps) }
            var reps = (last.repsRight.map { min(last.reps, $0) } ?? last.reps) + 1
            if let usualReps, reps > usualReps + 2 {
                input.weight = clampWeight(input.weight + unit.loadStep, unit: unit)
                reps = usualReps
            }
            input.reps = clampReps(reps)
            input.repsRight = input.reps
            return (input, sets, input.reps)
        case .deload:
            // With no history the weight is only a placeholder; there is nothing to take 10% off.
            if last != nil { input.weight = max(0, (input.weight * 0.9 / unit.loadStep).rounded(.down) * unit.loadStep) }
            input.rir = .threePlus
            return (input, max(1, (sets + 1) / 2), usualReps)
        }
    }

    /// The sets from `startIndex` up to `count`, assuming each one is done as planned. The first is `next` itself.
    static func preview(next: SetInput, startIndex: Int, count: Int, style: SetStyle, targetReps: Int?, unilateral: Bool,
                        lastSlots: [SetSlot], loggedToday: [SetSlot], unit: WeightUnit) -> [SetInput] {
        guard startIndex < count else { return [] }
        var today = loggedToday
        var current = next
        var result = [next]
        for index in (startIndex + 1)..<max(count, startIndex + 1) {
            today.append(SetSlot(weight: current.weight, unit: unit, reps: current.reps,
                                 repsRight: unilateral ? current.repsRight : nil, rir: current.rir))
            current = planned(slotIndex: index, style: style, targetReps: targetReps, lastSlots: lastSlots,
                              loggedToday: today, unit: unit)
            result.append(current)
        }
        return result
    }

    /// The style the exercise was last run under; nil with no history or history older than styles.
    static func lastStyle(for exerciseId: String, in sessions: [WorkoutSession]) -> SetStyle? {
        for session in reference(sessions) {
            if let set = session.exercises.first(where: { $0.exerciseId == exerciseId && !$0.sets.isEmpty })?.sets.first {
                return set.style
            }
        }
        return nil
    }

    /// A badge only when the input beats the ghost: more load, or the same load for more reps.
    static func delta(input: SetInput, unilateral: Bool, unit: WeightUnit, ghost: SetSlot?) -> DeltaBadge? {
        guard let ghost else { return nil }
        let ghostWeight = convert(ghost.weight, from: ghost.unit, to: unit)
        let weightDiff = ((input.weight - ghostWeight) * 100).rounded() / 100
        if weightDiff > 0 { return DeltaBadge(text: "+\(Fmt.weight(weightDiff)) \(unit.rawValue)") }
        guard weightDiff == 0 else { return nil }
        let reps = unilateral ? min(input.reps, input.repsRight) : input.reps
        let ghostReps = ghost.repsRight.map { min(ghost.reps, $0) } ?? ghost.reps
        let repDiff = reps - ghostReps
        guard repDiff > 0 else { return nil }
        return DeltaBadge(text: "+\(repDiff) REP" + (repDiff == 1 ? "" : "S"))
    }

    static func makeSets(input: SetInput, unilateral: Bool, unit: WeightUnit, restSec: Int, at date: Date,
                         style: SetStyle? = nil, id: () -> String = { UUID().uuidString }) -> [LoggedSet] {
        let iso = ISODate.string(date)
        if unilateral {
            return [
                LoggedSet(id: id(), weight: input.weight, unit: unit, reps: input.reps, rir: input.rir, side: .left,
                          restSec: restSec, completedAtISO: iso, style: style),
                LoggedSet(id: id(), weight: input.weight, unit: unit, reps: input.repsRight, rir: input.rir, side: .right,
                          restSec: 0, completedAtISO: iso, style: style),
            ]
        }
        return [LoggedSet(id: id(), weight: input.weight, unit: unit, reps: input.reps, rir: input.rir, side: .both,
                          restSec: restSec, completedAtISO: iso, style: style)]
    }

    static func convert(_ weight: Double, from: WeightUnit, to: WeightUnit) -> Double {
        guard from != to else { return weight }
        let raw = from == .kg ? weight * 2.20462 : weight / 2.20462
        let step = to.loadStep / 2
        return (raw / step).rounded() * step
    }

    static func plates(total: Double, unit: WeightUnit) -> PlateLoad {
        let bar = unit.barWeight
        guard total >= bar else { return PlateLoad(perSide: [], remainder: 0, belowBar: true) }
        var remaining = ((total - bar) / 2 * 1000).rounded() / 1000
        var perSide: [Double] = []
        for plate in unit.plates {
            while remaining + 1e-9 >= plate {
                perSide.append(plate)
                remaining = ((remaining - plate) * 1000).rounded() / 1000
            }
        }
        return PlateLoad(perSide: perSide, remainder: remaining * 2, belowBar: false)
    }

    /// Session name from the muscles picked at check-in: up to three names, then "+N". Always within the
    /// 40-character limit the validator puts on session names.
    static func sessionName(muscles: [Muscle]) -> String {
        guard !muscles.isEmpty else { return "open session" }
        let shown = muscles.prefix(muscles.count > 3 ? 2 : 3).map(\.rawValue).joined(separator: " · ")
        return muscles.count > 3 ? "\(shown) +\(muscles.count - 2)" : shown
    }

    /// Primary muscle of the set logged most recently this session; nil before the first set. A muscle group with
    /// sets that isn't this one is treated as finished on the exercise board.
    static func lastLoggedMuscle(entries: [DraftEntry], exercises: [ExerciseDefinition]) -> Muscle? {
        var latest: (date: Date, muscle: Muscle)?
        for entry in entries {
            guard let muscle = exercises.first(where: { $0.id == entry.exerciseId })?.primaryMuscle else { continue }
            for set in entry.logged {
                guard let date = ISODate.parse(set.completedAtISO) else { continue }
                if latest.map({ date >= $0.date }) ?? true { latest = (date, muscle) }
            }
        }
        return latest?.muscle
    }

    static func clampWeight(_ value: Double, unit: WeightUnit) -> Double {
        min(unit.maxLoad, max(0, (value * 100).rounded() / 100))
    }

    static func clampReps(_ value: Int) -> Int { min(DataValidator.maxReps, max(0, value)) }
}
