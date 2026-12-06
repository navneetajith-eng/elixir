import Foundation

/// Looks a barcode up on Open Food Facts, the free, open food database, or searches it by name. Only the barcode,
/// or the words typed into a search, leave the phone.
struct FoodLookup: Sendable {
    enum Failure: Error, Equatable {
        /// Not a retail barcode, or its check digit is wrong.
        case badBarcode
        /// No connection, or the request timed out.
        case offline
        /// The database answered with an error.
        case server(status: Int)
        /// The answer was not the shape expected.
        case unreadable
    }

    /// Open Food Facts asks apps to name themselves; this names the app, never the person using it.
    static let userAgent = "Elixir/1.0 (iOS; food logging)"
    static let fields = ["product_name", "product_name_en", "brands", "serving_quantity", "serving_size", "nutriments"]

    var session: URLSession = .shared

    /// The food with this barcode, ready for the tray, or nil when the database doesn't know it or lacks its
    /// calories.
    func food(barcode raw: String) async throws(Failure) -> TrayItem? {
        guard let code = Barcode.normalized(raw),
              var url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json") else {
            throw .badBarcode
        }
        url.append(queryItems: [URLQueryItem(name: "fields", value: Self.fields.joined(separator: ","))])
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw .offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // An unknown barcode comes back as 404 with a body saying so.
        if status == 404 { return nil }
        guard (200..<300).contains(status) else { throw .server(status: status) }
        return try Self.food(from: data)
    }

    /// Foods whose name matches `text`, best match first, at most `limit`. Products without calories are left out.
    /// Text under two letters searches nothing.
    func search(_ text: String, limit: Int = 20) async throws(Failure) -> [TrayItem] {
        let query = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard query.count >= 2, var url = URL(string: "https://search.openfoodfacts.org/search") else { return [] }
        url.append(queryItems: [URLQueryItem(name: "q", value: query), URLQueryItem(name: "page_size", value: "\(limit)"),
                                URLQueryItem(name: "fields", value: Self.fields.joined(separator: ","))])
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw .offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw .server(status: status) }
        return try Self.foods(fromSearch: data)
    }

    /// The tray item described by an Open Food Facts product answer; nil when it names no product or no energy.
    static func food(from data: Data) throws(Failure) -> TrayItem? {
        let answer: OpenFoodFactsAnswer
        do {
            answer = try JSONDecoder().decode(OpenFoodFactsAnswer.self, from: data)
        } catch {
            throw .unreadable
        }
        guard answer.status != 0, let product = answer.product else { return nil }
        return item(from: product, source: .barcode)
    }

    /// The tray items in an Open Food Facts search answer, in its order, leaving out products without energy.
    static func foods(fromSearch data: Data) throws(Failure) -> [TrayItem] {
        let answer: OpenFoodFactsSearch
        do {
            answer = try JSONDecoder().decode(OpenFoodFactsSearch.self, from: data)
        } catch {
            throw .unreadable
        }
        return answer.hits.compactMap { item(from: $0, source: .search) }
    }

    private static func item(from product: OpenFoodFactsAnswer.Product, source: FoodSource) -> TrayItem? {
        guard let nutriments = product.nutriments else { return nil }
        let kcal = nutriments.kcal?.value ?? nutriments.kilojoules?.value.map { $0 / NutritionLabel.kilojoulesPerKcal }
        guard let kcal,
              let per100g = Per100g(kcal: kcal, protein: nutriments.protein?.value ?? 0,
                                    carbs: nutriments.carbs?.value ?? 0, fat: nutriments.fat?.value ?? 0) else {
            return nil
        }
        let serving = product.servingQuantity?.value
            .flatMap { $0 > 0 && $0 <= 2000 ? Serving(grams: $0, name: "serving") : nil }
        return TrayItem(name: name(of: product), source: source, per100g: per100g, serving: serving)
    }

    /// The product's name as it should appear in the log: English where given, trimmed to fit, brand after a comma
    /// when the name alone is short.
    private static func name(of product: OpenFoodFactsAnswer.Product) -> String {
        let pick = [product.nameEnglish, product.name]
            .compactMap { $0?.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .first { !$0.isEmpty } ?? "Scanned food"
        let brand = product.brands?.first ?? ""
        let full = brand.isEmpty || pick.localizedCaseInsensitiveContains(brand) ? pick : "\(pick), \(brand)"
        return String((full.count <= FoodEntry.maxNameLength ? full : pick).prefix(FoodEntry.maxNameLength))
    }
}

/// The parts of an Open Food Facts search answer the app reads: the products found, as in a product answer.
struct OpenFoodFactsSearch: Decodable {
    let hits: [OpenFoodFactsAnswer.Product]
}

/// A product's brands. The product answer gives them as one string ("Fage, Total"); the search answer as a list
/// tagged with a language ("xx:Chobani"). Either reads as the first brand, plain.
struct BrandList: Decodable, Sendable {
    let first: String?

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw: String?
        if let text = try? container.decode(String.self) {
            raw = text.split(separator: ",").first.map(String.init)
        } else if let list = try? container.decode([String].self) {
            raw = list.first
        } else {
            raw = nil
        }
        // A language tag is two letters and a colon before the name.
        let plain = raw.map { $0.replacing(/^[a-z]{2}:/, with: "") }
        first = plain.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// The parts of an Open Food Facts product answer the app reads. Numbers there come as numbers or as strings.
struct OpenFoodFactsAnswer: Decodable {
    struct Product: Decodable {
        let name: String?
        let nameEnglish: String?
        let brands: BrandList?
        let servingQuantity: LooseNumber?
        let nutriments: Nutriments?

        enum CodingKeys: String, CodingKey {
            case name = "product_name", nameEnglish = "product_name_en", brands
            case servingQuantity = "serving_quantity", nutriments
        }
    }

    struct Nutriments: Decodable {
        let kcal: LooseNumber?
        let kilojoules: LooseNumber?
        let protein: LooseNumber?
        let carbs: LooseNumber?
        let fat: LooseNumber?

        enum CodingKeys: String, CodingKey {
            case kcal = "energy-kcal_100g", kilojoules = "energy_100g", protein = "proteins_100g"
            case carbs = "carbohydrates_100g", fat = "fat_100g"
        }
    }

    let status: Int?
    let product: Product?
}

/// A number that may arrive as a JSON number or as a string holding one. Anything else reads as no number.
struct LooseNumber: Decodable, Sendable {
    let value: Double?

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            value = number.isFinite ? number : nil
        } else if let text = try? container.decode(String.self) {
            value = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
        } else {
            value = nil
        }
    }
}
