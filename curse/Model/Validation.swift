import Foundation

struct ValidationIssue: Error, Equatable, Sendable, CustomStringConvertible {
    let path: String
    let message: String
    var description: String { "\(path): \(message)" }
}

/// Semantic checks that Codable alone cannot express. Run on every document that crosses the import boundary
/// and on the persisted file at launch.
enum DataValidator {
    static let maxNameLength = 60
    static let maxSpecsLength = 120
    static let maxReps = 500
    static let maxSeconds = 86_400

    static func validate(_ data: AppData) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        func fail(_ path: String, _ message: String) { issues.append(ValidationIssue(path: path, message: message)) }

        if data.schemaVersion < 1 || data.schemaVersion > AppData.currentSchemaVersion {
            fail("schemaVersion", "unsupported version \(data.schemaVersion)")
        }

        var exerciseIds = Set<String>()
        for (i, ex) in data.exercises.enumerated() {
            let path = "exercises[\(i)]"
            let name = ex.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if ex.id.isEmpty { fail(path + ".id", "empty") }
            if !exerciseIds.insert(ex.id).inserted { fail(path + ".id", "duplicate \(ex.id)") }
            if name.isEmpty || name.count > maxNameLength { fail(path + ".name", "must be 1–\(maxNameLength) characters") }
            if ex.setupSpecs.count > maxSpecsLength { fail(path + ".setupSpecs", "longer than \(maxSpecsLength)") }
            if ex.secondaryMuscles.contains(ex.primaryMuscle) { fail(path + ".secondaryMuscles", "repeats the primary muscle") }
            if Set(ex.secondaryMuscles).count != ex.secondaryMuscles.count { fail(path + ".secondaryMuscles", "duplicates") }
        }

        var sessionIds = Set<String>()
        for (i, session) in data.sessions.enumerated() {
            let path = "sessions[\(i)]"
            if session.id.isEmpty { fail(path + ".id", "empty") }
            if !sessionIds.insert(session.id).inserted { fail(path + ".id", "duplicate \(session.id)") }
            if session.date == nil { fail(path + ".dateISO", "not an ISO-8601 date") }
            let split = session.splitName.trimmingCharacters(in: .whitespacesAndNewlines)
            if split.isEmpty || split.count > 40 { fail(path + ".splitName", "must be 1–40 characters") }
            if !(0...maxSeconds).contains(session.durationSec) { fail(path + ".durationSec", "out of range") }
            if let muscles = session.muscles, Set(muscles).count != muscles.count { fail(path + ".muscles", "duplicates") }
            for (j, logged) in session.exercises.enumerated() {
                let epath = "\(path).exercises[\(j)]"
                if !exerciseIds.contains(logged.exerciseId) { fail(epath + ".exerciseId", "unknown exercise \(logged.exerciseId)") }
                for (k, set) in logged.sets.enumerated() {
                    let spath = "\(epath).sets[\(k)]"
                    if set.id.isEmpty { fail(spath + ".id", "empty") }
                    if !set.weight.isFinite || set.weight < 0 || set.weight > set.unit.maxLoad { fail(spath + ".weight", "out of range") }
                    if !(0...maxReps).contains(set.reps) { fail(spath + ".reps", "out of range") }
                    if !(0...maxSeconds).contains(set.restSec) { fail(spath + ".restSec", "out of range") }
                    if ISODate.parse(set.completedAtISO) == nil { fail(spath + ".completedAtISO", "not an ISO-8601 date") }
                }
            }
        }

        var splitNames = Set<String>()
        for (i, split) in data.splits.enumerated() {
            let path = "splits[\(i)]"
            if split.name.isEmpty || !splitNames.insert(split.name).inserted { fail(path + ".name", "empty or duplicate") }
            if split.name.count > SplitTemplate.maxNameLength { fail(path + ".name", "must be 1–\(SplitTemplate.maxNameLength) characters") }
            if let sets = split.sets, !SplitTemplate.setsRange.contains(sets) { fail(path + ".sets", "out of range") }
            if let reps = split.reps, !SplitTemplate.repsRange.contains(reps) { fail(path + ".reps", "out of range") }
            for id in split.exerciseIds where !exerciseIds.contains(id) { fail(path + ".exerciseIds", "unknown exercise \(id)") }
        }

        var dayKeys = Set<String>()
        for (i, list) in data.checklists.enumerated() {
            if !DayKey.isValid(list.dayKey) || !dayKeys.insert(list.dayKey).inserted {
                fail("checklists[\(i)].dayKey", "invalid or duplicate")
            }
            if list.done.contains(where: { $0.isEmpty || $0.count > maxNameLength }) {
                fail("checklists[\(i)].done", "names must be 1–\(maxNameLength) characters")
            }
        }

        if data.checklistItems.count > ChecklistRules.maxItems {
            fail("checklistItems", "at most \(ChecklistRules.maxItems) items")
        }
        for (i, item) in data.checklistItems.enumerated() {
            if ChecklistRules.problem(adding: item, to: Array(data.checklistItems.prefix(i))) != nil
                || item != ChecklistRules.clean(item) {
                fail("checklistItems[\(i)]", "empty, too long, untrimmed or duplicate")
            }
        }

        var bodyIds = Set<String>()
        for (i, entry) in data.bodyEntries.enumerated() {
            let path = "bodyEntries[\(i)]"
            if entry.id.isEmpty || !bodyIds.insert(entry.id).inserted { fail(path + ".id", "empty or duplicate") }
            if entry.date == nil { fail(path + ".dateISO", "not an ISO-8601 date") }
            let limit = BodyEntry.maxWeight[entry.unit] ?? 0
            if !entry.weight.isFinite || entry.weight <= 0 || entry.weight > limit { fail(path + ".weight", "out of range") }
        }

        var foodIds = Set<String>()
        for (i, entry) in data.foodEntries.enumerated() {
            let path = "foodEntries[\(i)]"
            if entry.id.isEmpty || !foodIds.insert(entry.id).inserted { fail(path + ".id", "empty or duplicate") }
            if entry.date == nil { fail(path + ".dateISO", "not an ISO-8601 date") }
            let draft = FoodDraft(name: entry.name, kcal: entry.kcal)
            if draft.cleanName != entry.name || draft.cleanName.isEmpty || entry.name.count > FoodEntry.maxNameLength {
                fail(path + ".name", "empty, too long or untrimmed")
            }
            if !(0...FoodEntry.maxKcal).contains(entry.kcal) { fail(path + ".kcal", "out of range") }
            for (key, grams) in [("protein", entry.protein), ("carbs", entry.carbs), ("fat", entry.fat)]
            where !grams.isFinite || grams < 0 || grams > FoodEntry.maxGrams {
                fail(path + "." + key, "out of range")
            }
        }
        return issues
    }
}
