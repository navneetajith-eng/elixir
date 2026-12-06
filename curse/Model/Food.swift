import Foundation

/// The four parts of a day's eating, in the order they are shown.
enum Meal: String, Codable, CaseIterable, Sendable, Identifiable {
    case breakfast, lunch, snacks, dinner

    var id: String { rawValue }

    var term: Lexicon {
        switch self {
        case .breakfast: .breakfast
        case .lunch: .lunch
        case .snacks: .snacks
        case .dinner: .dinner
        }
    }

    /// The meal a food logged at `hour` (0–23) most likely belongs to.
    static func suggested(forHour hour: Int) -> Meal {
        switch hour {
        case 4..<11: .breakfast
        case 11..<15: .lunch
        case 17..<23: .dinner
        default: .snacks
        }
    }
}

/// How a food found its way into the log. Kept so the log can say where a number came from.
enum FoodSource: String, Codable, CaseIterable, Sendable {
    case manual, barcode, label, search, photo
}

/// One food eaten: its energy and the three macronutrients, in grams.
struct FoodEntry: Codable, Hashable, Sendable, Identifiable {
    static let maxNameLength = 60
    static let maxKcal = 5000
    static let maxGrams = 500.0

    var id: String
    var dateISO: String
    var meal: Meal
    var name: String
    var kcal: Int
    var protein: Double
    var carbs: Double
    var fat: Double
    var source: FoodSource

    var date: Date? { ISODate.parse(dateISO) }
}

/// What the lifter typed or picked, before it is stamped with an id and a time.
struct FoodDraft: Equatable, Sendable {
    var name: String
    var kcal: Int
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var source: FoodSource = .manual

    /// The name with surrounding space removed and runs of space collapsed.
    var cleanName: String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Why the draft can't be logged, or nil when it can.
    var problem: String? {
        let name = cleanName
        if name.isEmpty { return "Give the food a name" }
        if name.count > FoodEntry.maxNameLength { return "Keep the name under \(FoodEntry.maxNameLength) characters" }
        if !(0...FoodEntry.maxKcal).contains(kcal) { return "Calories must be 0–\(FoodEntry.maxKcal)" }
        for grams in [protein, carbs, fat] where !grams.isFinite || grams < 0 || grams > FoodEntry.maxGrams {
            return "Grams must be 0–\(Int(FoodEntry.maxGrams))"
        }
        return nil
    }
}

/// A day's targets. Macros are split from the calorie goal: 30% protein, 40% carbohydrate, 30% fat.
struct NutritionGoal: Equatable, Sendable {
    static let kcalRange = 1000...6000
    static let defaultKcal = 2100

    let kcal: Int

    init(kcal: Int) {
        self.kcal = min(max(kcal, Self.kcalRange.lowerBound), Self.kcalRange.upperBound)
    }

    var protein: Int { Int((Double(kcal) * 0.3 / 4).rounded()) }
    var carbs: Int { Int((Double(kcal) * 0.4 / 4).rounded()) }
    var fat: Int { Int((Double(kcal) * 0.3 / 9).rounded()) }
}

/// Totals for one day of the log.
struct FoodDay: Equatable, Sendable {
    var kcal = 0
    var protein = 0.0
    var carbs = 0.0
    var fat = 0.0
    var byMeal: [Meal: Int] = [:]

    init(entries: [FoodEntry]) {
        for entry in entries {
            kcal += entry.kcal
            protein += entry.protein
            carbs += entry.carbs
            fat += entry.fat
            byMeal[entry.meal, default: 0] += entry.kcal
        }
    }
}

enum FoodMath {
    /// Metabolic equivalent used for resistance training: between "moderate" (3.5) and "vigorous" (6).
    static let trainingMET = 5.0

    /// Energy spent training on `day`: MET × body weight × hours, summed over the day's sessions and rounded to
    /// the nearest 10 kcal. Zero without a body weight on or before the day, because the estimate needs one.
    static func workoutBurn(sessions: [WorkoutSession], bodyEntries: [BodyEntry], on day: Date,
                            calendar: Calendar) -> Int {
        let key = DayKey.string(day, calendar: calendar)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day)) ?? day
        let reading = bodyEntries
            .filter { ($0.date ?? .distantFuture) < endOfDay }
            .max { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
        guard let kg = reading?.weight(in: .kg), kg > 0 else { return 0 }
        let hours = sessions
            .filter { session in session.date.map { DayKey.string($0, calendar: calendar) == key } ?? false }
            .reduce(0.0) { $0 + Double(max(0, $1.durationSec)) / 3600 }
        return Int((trainingMET * kg * hours / 10).rounded()) * 10
    }

    /// How far along the woven band a day's eating reaches, and where its goal sits. The band runs a tenth past
    /// the goal, further when the day has gone over it, so going over still shows.
    static func band(eaten: Int, budget: Int) -> (eaten: Double, goal: Double) {
        let budget = Double(max(budget, 1))
        let length = max(budget * 1.1, Double(eaten) * 1.02)
        return (min(1, Double(max(0, eaten)) / length), budget / length)
    }
}
