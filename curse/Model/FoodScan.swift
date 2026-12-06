import Foundation

// The scan flow's model: foods found by barcode or read off a label, gathered on a tray and logged together.
// Pure values; the camera and the network sit outside.

/// Energy and macronutrients in 100 g of a food, as a label or a food database gives them.
struct Per100g: Equatable, Sendable {
    /// Pure fat is about 900 kcal per 100 g; nothing eaten is more.
    static let maxKcal = 900.0

    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double

    /// Nil when the numbers can't be right for 100 g of food: negative, not a number, over 900 kcal, or macros that
    /// weigh more than the food.
    init?(kcal: Double, protein: Double, carbs: Double, fat: Double) {
        let grams = [protein, carbs, fat]
        guard kcal.isFinite, (0...Self.maxKcal).contains(kcal),
              grams.allSatisfy({ $0.isFinite && $0 >= 0 }), grams.reduce(0, +) <= 100.5 else { return nil }
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }

    /// The same food given per `grams` (a serving), scaled to 100 g.
    init?(kcal: Double, protein: Double, carbs: Double, fat: Double, perGrams grams: Double) {
        guard grams.isFinite, grams > 0 else { return nil }
        let scale = 100 / grams
        self.init(kcal: kcal * scale, protein: protein * scale, carbs: carbs * scale, fat: fat * scale)
    }
}

/// One serving of a food, when its pack or label names one: a pot, a bar, a date.
struct Serving: Equatable, Sendable {
    let grams: Double
    /// What one serving is called, singular: "pot", "serving".
    let name: String
}

/// A food on the tray: what it is, where it came from, and how much of it.
struct TrayItem: Identifiable, Equatable, Sendable {
    /// Grams added or taken away by one step, for food weighed loose.
    static let gramStep = 10.0

    let id: UUID
    var name: String
    let source: FoodSource
    let per100g: Per100g
    let serving: Serving?
    /// Servings when the food has a serving, otherwise grams.
    private(set) var count: Double

    init(id: UUID = UUID(), name: String, source: FoodSource, per100g: Per100g, serving: Serving?, count: Double? = nil) {
        self.id = id
        self.name = name
        self.source = source
        self.per100g = per100g
        self.serving = serving
        self.count = max(count ?? (serving == nil ? 100 : 1), Self.minimum(serving))
    }

    /// The least a step can leave: one serving, or one step of grams.
    private static func minimum(_ serving: Serving?) -> Double { serving == nil ? gramStep : 1 }

    var grams: Double { serving.map { $0.grams * count } ?? count }

    /// False at the minimum, where taking one away means taking the food off the tray.
    var canStepDown: Bool { count > Self.minimum(serving) }

    /// One step more or less: a serving, or ten grams. Never below the minimum; take the item off the tray instead.
    mutating func step(up: Bool) {
        let step = serving == nil ? Self.gramStep : 1
        count = max(count + (up ? step : -step), Self.minimum(serving))
    }

    /// What gets logged: the amount on the tray, worked out from its figures per 100 g.
    var draft: FoodDraft {
        let share = grams / 100
        return FoodDraft(name: name, kcal: Int((per100g.kcal * share).rounded()), protein: per100g.protein * share,
                         carbs: per100g.carbs * share, fat: per100g.fat * share, source: source)
    }
}

/// The foods scanned for one meal, before they are logged together.
struct FoodTray: Equatable, Sendable {
    static let maxItems = 20

    private(set) var items: [TrayItem] = []

    var isEmpty: Bool { items.isEmpty }
    var isFull: Bool { items.count >= Self.maxItems }

    /// Puts a food on the tray. The same food scanned again adds a serving to the one already there.
    /// Returns false when the tray is full.
    @discardableResult
    mutating func add(_ item: TrayItem) -> Bool {
        if let index = items.firstIndex(where: { $0.matches(item) }) {
            items[index].step(up: true)
            return true
        }
        guard !isFull else { return false }
        items.append(item)
        return true
    }

    mutating func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    mutating func step(id: UUID, up: Bool) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].step(up: up)
    }

    mutating func rename(id: UUID, to name: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].name = name
    }

    var drafts: [FoodDraft] { items.map(\.draft) }
    var kcal: Int { drafts.reduce(0) { $0 + $1.kcal } }
    var protein: Double { drafts.reduce(0) { $0 + $1.protein } }
    var carbs: Double { drafts.reduce(0) { $0 + $1.carbs } }
    var fat: Double { drafts.reduce(0) { $0 + $1.fat } }
}

extension TrayItem {
    /// A food read off its nutrition label. The label names no food, so it arrives unnamed for the review to name.
    init(label: NutritionLabel.Reading) {
        self.init(name: "", source: .label, per100g: label.per100g,
                  serving: label.servingGrams.map { Serving(grams: $0, name: "serving") })
    }
}

/// Lets each barcode through once per showing. The camera can lose a code for a frame and find it again while the
/// pack is held still; that comes back within moments and is not a second pack.
struct ScanGate: Equatable, Sendable {
    /// How long the same code is ignored after it was let through.
    static let interval: TimeInterval = 2

    private var last: String?
    private var lastAt: Date?

    /// True when `code` counts as a new scan at `time`, and records it.
    mutating func admits(_ code: String, at time: Date) -> Bool {
        if code == last, let lastAt, time.timeIntervalSince(lastAt) < Self.interval { return false }
        last = code
        lastAt = time
        return true
    }
}

/// What the scan screen says after something happens, as a short toast: a lead in ink, the rest muted.
enum ScanNote: Equatable, Sendable {
    case added(String)
    case oneMore(String)
    case labelAdded
    case notFound
    case offline
    case failed
    case trayFull
    case photoLater

    var lead: String {
        switch self {
        case .added(let name), .oneMore(let name): name.isEmpty ? "Unnamed food" : name
        case .labelAdded: "Label added"
        case .notFound: "Not in the food database"
        case .offline: "No connection"
        case .failed: "Lookup failed"
        case .trayFull: "The tray is full"
        case .photoLater: "Photo logging"
        }
    }

    var rest: String {
        switch self {
        case .added: "added"
        case .oneMore: "one more"
        case .labelAdded: "name it in review"
        case .notFound, .offline: "read the label"
        case .failed: "try again"
        case .trayFull: "review it first"
        case .photoLater: "coming later"
        }
    }

    /// True when something went onto the tray.
    var isGood: Bool {
        switch self {
        case .added, .oneMore, .labelAdded: true
        case .notFound, .offline, .failed, .trayFull, .photoLater: false
        }
    }
}

private extension TrayItem {
    /// The same food from the same place, so a second scan counts as one more of it.
    func matches(_ other: TrayItem) -> Bool {
        source == other.source && per100g == other.per100g && serving == other.serving
            && name.caseInsensitiveCompare(other.name) == .orderedSame
    }
}

/// Retail barcodes as printed on food: EAN-8, UPC-A, EAN-13 and GTIN-14.
enum Barcode {
    /// The barcode's digits when it is one of those formats and its check digit is right, else nil.
    static func normalized(_ raw: String) -> String? {
        let digits = raw.filter { !$0.isWhitespace }
        guard [8, 12, 13, 14].contains(digits.count) else { return nil }
        let values = digits.compactMap { $0.isASCII ? $0.wholeNumberValue : nil }
        guard values.count == digits.count, let check = values.last else { return nil }
        // From the right, leaving out the check digit, digits are weighted 3, 1, 3, 1...
        let sum = values.dropLast().reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset.isMultiple(of: 2) ? 3 : 1) }
        return (10 - sum % 10) % 10 == check ? digits : nil
    }
}
