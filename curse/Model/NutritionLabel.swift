import Foundation

/// Reads a nutrition table from the lines of text the camera recognised on a pack. It finds energy, fat,
/// carbohydrate and protein, and whether the figures are per 100 g or per serving. Where a table has two columns
/// (per 100 g, per serving), the first figure on a row is the one read.
enum NutritionLabel {
    struct Reading: Equatable, Sendable {
        let per100g: Per100g
        /// One serving in grams, when the label states it.
        let servingGrams: Double?
    }

    /// kJ in one kcal.
    static let kilojoulesPerKcal = 4.184

    /// The label's figures, or nil when it has no energy or its numbers don't add up to a food.
    static func read(_ lines: [String]) -> Reading? {
        let rows = lines.map(normalize).filter { !$0.isEmpty }
        guard let kcal = energy(in: rows) else { return nil }
        let fat = figure(in: rows, keys: ["fat"], skipping: ["saturate", "trans", "mono", "poly", "from fat", "of which"])
        let carbs = figure(in: rows, keys: ["carbohydrate", "carbs"], skipping: ["of which", "fibre", "fiber", "sugar"])
        let protein = figure(in: rows, keys: ["protein"], skipping: [])
        let serving = servingGrams(in: rows)
        let per100 = rows.contains { $0.contains("100g") || $0.contains("100ml") || $0.contains("per 100") }

        let values = (kcal, protein ?? 0, carbs ?? 0, fat ?? 0)
        let reading: Per100g?
        if !per100, let serving {
            reading = Per100g(kcal: values.0, protein: values.1, carbs: values.2, fat: values.3, perGrams: serving)
        } else {
            // Labels outside the US give figures per 100 g; one that names neither basis is read that way too.
            reading = Per100g(kcal: values.0, protein: values.1, carbs: values.2, fat: values.3)
        }
        return reading.map { Reading(per100g: $0, servingGrams: serving) }
    }

    // MARK: Rows

    /// Lower case, thousands commas dropped ("1,046" is 1046), decimal commas as points ("4,7" is 4.7), "100 g"
    /// closed up to "100g", single spaces.
    private static func normalize(_ line: String) -> String {
        var text = line.lowercased()
        text = text.replacing(/(\d),(\d{3})(?!\d)/) { "\($0.output.1)\($0.output.2)" }
        text = text.replacing(/(\d),(\d)/) { "\($0.output.1).\($0.output.2)" }
        text = text.replacing(/(\d)\s+(kcal|kj|g|ml|mg)\b/) { "\($0.output.1)\($0.output.2)" }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private struct Amount {
        let value: Double
        let unit: Substring?
    }

    /// Every number in `row` with the unit written after it, if any.
    private static func amounts(in row: Substring) -> [Amount] {
        row.matches(of: /(\d+(?:\.\d+)?)(kcal|kj|mg|ml|g|%)?/).compactMap { match in
            Double(match.output.1).map { Amount(value: $0, unit: match.output.2) }
        }
    }

    /// Energy in kcal: a figure marked kcal anywhere, else the figure on a Calories row, else kJ converted.
    private static func energy(in rows: [String]) -> Double? {
        for row in rows {
            if let kcal = amounts(in: row[...]).first(where: { $0.unit == "kcal" }) { return kcal.value }
        }
        for row in rows where row.contains("calories") && !row.contains("from fat") {
            if let value = amounts(in: row[...]).first(where: { $0.unit == nil || $0.unit == "kcal" }) { return value.value }
        }
        for row in rows {
            if let kj = amounts(in: row[...]).first(where: { $0.unit == "kj" }) { return kj.value / kilojoulesPerKcal }
        }
        return nil
    }

    /// The first gram figure after one of `keys`, on a row that names none of `skipping`.
    private static func figure(in rows: [String], keys: [String], skipping: [String]) -> Double? {
        for row in rows where !skipping.contains(where: { row.contains($0) }) {
            guard let key = keys.lazy.compactMap({ row.range(of: $0) }).first else { continue }
            let rest = row[key.upperBound...]
            if let amount = amounts(in: rest).first(where: { $0.unit == nil || $0.unit == "g" }) { return amount.value }
        }
        return nil
    }

    /// Grams in one serving: on a "serving size" or "portion" row, or the second column of the per-100 g header.
    private static func servingGrams(in rows: [String]) -> Double? {
        let grams = { (row: String) in amounts(in: row[...]).filter { $0.unit == "g" && $0.value > 0 }.map(\.value) }
        for row in rows where row.contains("serving size") || row.contains("portion") || row.contains("per serving") {
            if let value = grams(row).first(where: { $0 != 100 }) { return value }
        }
        for row in rows where row.contains("100g") && row.contains("per") {
            if let value = grams(row).first(where: { $0 != 100 }) { return value }
        }
        return nil
    }
}
