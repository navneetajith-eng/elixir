import Foundation

// MARK: - Enumerations

enum Muscle: String, Codable, CaseIterable, Sendable, Identifiable {
    case chest, back, shoulders, biceps, triceps, quads, hamstrings, glutes, calves, core
    var id: String { rawValue }
}

enum PulleyRatio: String, Codable, CaseIterable, Sendable {
    case oneToOne = "1:1"
    case twoToOne = "2:1"

    /// Divisor applied to the stack weight to get the load felt at the handle.
    var divisor: Double {
        switch self {
        case .oneToOne: 1
        case .twoToOne: 2
        }
    }
}

enum WeightUnit: String, Codable, CaseIterable, Sendable {
    case kg, lb

    var loadStep: Double {
        switch self {
        case .kg: 2.5
        case .lb: 5
        }
    }

    var barWeight: Double {
        switch self {
        case .kg: 20
        case .lb: 45
        }
    }

    /// Plates available per side, heaviest first.
    var plates: [Double] {
        switch self {
        case .kg: [25, 20, 15, 10, 5, 2.5, 1.25]
        case .lb: [45, 35, 25, 10, 5, 2.5]
        }
    }

    var maxLoad: Double {
        switch self {
        case .kg: 700
        case .lb: 1500
        }
    }
}

enum Side: String, Codable, Sendable {
    case left = "L"
    case right = "R"
    case both = "B"
}

enum RIR: Int, Codable, CaseIterable, Sendable, Identifiable, Comparable {
    case zero = 0, one = 1, two = 2, threePlus = 3
    var id: Int { rawValue }
    static func < (lhs: RIR, rhs: RIR) -> Bool { lhs.rawValue < rhs.rawValue }
    var label: String { self == .threePlus ? "3+" : String(rawValue) }

    /// How much one set at this proximity to failure counts toward training load.
    var effortWeight: Double {
        switch self {
        case .zero, .one: 1.0
        case .two: 0.85
        case .threePlus: 0.7
        }
    }
}

/// How the sets of one exercise are laid out before the first rep.
enum SetStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Same weight and reps every set.
    case straight
    /// Same reps, lighter each set, no rest in between.
    case drop
    /// Heavier each set, fewer reps.
    case ramp
    /// Same weight, as many reps as possible.
    case failure

    var id: String { rawValue }

    var title: String {
        switch self {
        case .straight: "Straight"
        case .drop: "Drop set"
        case .ramp: "Ramp"
        case .failure: "Failure"
        }
    }

    var blurb: String {
        switch self {
        case .straight: "Same weight and reps every set."
        case .drop: "Same reps, about 20% lighter each set, no rest in between."
        case .ramp: "Heavier each set, fewer reps."
        case .failure: "Same weight, as many reps as you can. You enter the reps."
        }
    }
}

/// How hard the whole session is meant to be, picked at clock-in.
enum TrainingMode: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Repeat last time.
    case normal
    /// Beat last time: one more rep, then more weight.
    case push
    /// Recovery: half the sets, lighter, nowhere near failure.
    case deload

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var blurb: String {
        switch self {
        case .normal: "Same weights and reps as last time."
        case .push: "One more rep than last time. Past two over your usual, the weight goes up instead."
        case .deload: "Recovery day: half the sets, about 10% lighter, straight sets."
        }
    }
}

enum ContextTag: String, Codable, CaseIterable, Sendable, Identifiable {
    case sharp = "Sharp"
    case normal = "Normal"
    case flat = "Flat"
    case underSlept = "Under-slept"
    case jointTight = "Joint-tight"
    var id: String { rawValue }

    /// Same-day readiness shift in points.
    var readinessShift: Double {
        switch self {
        case .sharp: 6
        case .normal: 0
        case .flat: -6
        case .underSlept: -12
        case .jointTight: -8
        }
    }
}

// MARK: - Records

struct ExerciseDefinition: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    var primaryMuscle: Muscle
    var secondaryMuscles: [Muscle]
    var setupSpecs: String
    var isUnilateralDefault: Bool
    var pulleyRatio: PulleyRatio?
}

struct LoggedSet: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var weight: Double
    var unit: WeightUnit
    var reps: Int
    var rir: RIR
    var side: Side?
    var restSec: Int
    var completedAtISO: String
    /// The set style the exercise was run under. Absent on sets logged before styles existed.
    var style: SetStyle?
}

struct LoggedExercise: Codable, Hashable, Sendable {
    var exerciseId: String
    var sets: [LoggedSet]
}

struct WorkoutSession: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var dateISO: String
    var splitName: String
    var durationSec: Int
    var contextTag: ContextTag
    var exercises: [LoggedExercise]
    /// Muscle groups picked at check-in. Absent on sessions logged before check-in existed.
    var muscles: [Muscle]?
    /// Absent on sessions logged before modes existed; read as normal.
    var mode: TrainingMode?
}

/// One bodyweight reading. At most one per calendar day is kept.
struct BodyEntry: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var dateISO: String
    var weight: Double
    var unit: WeightUnit

    var date: Date? { ISODate.parse(dateISO) }

    static let maxWeight: [WeightUnit: Double] = [.kg: 400, .lb: 900]
}

/// A saved preset: the exercises of one training day and the usual plan for them. The plan fields are absent
/// on presets saved before plans existed.
struct SplitTemplate: Codable, Hashable, Sendable, Identifiable {
    static let setsRange = 1...8
    static let repsRange = 1...30
    static let maxNameLength = 40

    var name: String
    var exerciseIds: [String]
    /// Sets planned for every exercise.
    var sets: Int?
    /// Reps planned for every set.
    var reps: Int?
    var style: SetStyle?
    /// Styles picked for single exercises during a workout; they win over `style`.
    var exerciseStyles: [String: SetStyle]?
    var id: String { name }

    func style(for exerciseId: String) -> SetStyle { exerciseStyles?[exerciseId] ?? style ?? .straight }
}

/// The ticks for one calendar day: the names of the checklist items done that day.
struct DailyChecklist: Hashable, Sendable {
    var dayKey: String
    var done: [String]

    static func empty(_ dayKey: String) -> DailyChecklist {
        DailyChecklist(dayKey: dayKey, done: [])
    }
}

extension DailyChecklist: Codable {
    private enum CodingKeys: String, CodingKey {
        case dayKey, done, creatine, hydration, mobility
    }

    /// Reads the current shape, or the fixed creatine / hydration / mobility flags saved before the list was editable.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dayKey = try c.decode(String.self, forKey: .dayKey)
        if let done = try c.decodeIfPresent([String].self, forKey: .done) {
            self.done = done
            return
        }
        let legacy: [(key: CodingKeys, name: String)] = [(.creatine, "Creatine"), (.hydration, "Hydration"), (.mobility, "Mobility")]
        done = try legacy.filter { try c.decodeIfPresent(Bool.self, forKey: $0.key) ?? false }.map(\.name)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(dayKey, forKey: .dayKey)
        try c.encode(done, forKey: .done)
    }
}

/// Rules for the lifter's own daily checklist: what a name may be, how many items there can be, and how many
/// sit beside the Home greeting before the rest fold into the full list.
enum ChecklistRules {
    static let defaultItems = ["Creatine"]
    static let maxItems = 8
    static let maxNameLength = 20
    /// Rows beside the greeting. Two full-height tap targets are what the greeting's own height holds.
    static let inlineRows = 2

    /// Trimmed, with runs of whitespace collapsed to one space.
    static func clean(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Why `name` cannot join `items`; nil when it can.
    static func problem(adding name: String, to items: [String]) -> String? {
        let name = clean(name)
        if name.isEmpty { return "Give it a name." }
        if name.count > maxNameLength { return "Keep it to \(maxNameLength) characters." }
        if items.contains(where: { $0.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            return "That one is already on the list."
        }
        if items.count >= maxItems { return "The list holds \(maxItems) items. Remove one first." }
        return nil
    }

    /// The items shown beside the greeting: all of them when they fit, otherwise the first ones with the last
    /// row left for the button that opens the whole list.
    static func inline(_ items: [String]) -> [String] {
        items.count <= inlineRows ? items : Array(items.prefix(inlineRows - 1))
    }
}

/// The versioned, exportable document. Everything the user owns lives here.
struct AppData: Codable, Hashable, Sendable {
    /// 2 added `bodyEntries` and per-session `muscles`; 3 added `foodEntries`. Older documents are upgraded on read.
    static let currentSchemaVersion = 3

    var schemaVersion: Int
    var exercises: [ExerciseDefinition]
    var sessions: [WorkoutSession]
    var splits: [SplitTemplate]
    var checklists: [DailyChecklist]
    var bodyEntries: [BodyEntry] = []
    /// What the lifter ticks off each day, in their order. Absent on documents saved before the list was editable.
    var checklistItems: [String] = ChecklistRules.defaultItems
    var foodEntries: [FoodEntry] = []

    enum CodingKeys: String, CodingKey {
        case schemaVersion, exercises, sessions, splits, checklists, bodyEntries, checklistItems, foodEntries
    }

    static var empty: AppData {
        AppData(schemaVersion: currentSchemaVersion, exercises: [], sessions: [], splits: [], checklists: [])
    }
}

extension AppData {
    /// Reads any supported version. Fields added after version 1 default to empty and the document is stamped current.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let version = try c.decode(Int.self, forKey: .schemaVersion)
        schemaVersion = (1..<Self.currentSchemaVersion).contains(version) ? Self.currentSchemaVersion : version
        exercises = try c.decode([ExerciseDefinition].self, forKey: .exercises)
        sessions = try c.decode([WorkoutSession].self, forKey: .sessions)
        splits = try c.decode([SplitTemplate].self, forKey: .splits)
        checklists = try c.decode([DailyChecklist].self, forKey: .checklists)
        bodyEntries = try c.decodeIfPresent([BodyEntry].self, forKey: .bodyEntries) ?? []
        checklistItems = try c.decodeIfPresent([String].self, forKey: .checklistItems) ?? ChecklistRules.defaultItems
        foodEntries = try c.decodeIfPresent([FoodEntry].self, forKey: .foodEntries) ?? []
    }
}

// MARK: - Derived helpers

extension WorkoutSession {
    var date: Date? { ISODate.parse(dateISO) }

    var allSets: [LoggedSet] { exercises.flatMap(\.sets) }

    /// Working sets, counting an L+R pair as one set.
    var setCount: Int { allSets.filter { $0.side != .right }.count }
}

enum ISODate {
    static func string(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle())
    }

    static func parse(_ string: String) -> Date? {
        if let date = parseOwnForm(string) { return date }
        if let date = try? Date.ISO8601FormatStyle().parse(string) { return date }
        return try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string)
    }

    /// The form `string(_:)` writes, `2026-12-06T22:03:00Z`, read by hand. The format styles take about 2 µs a
    /// call, which charts and sorts over hundreds of sessions pay many times a frame. Anything else (an offset,
    /// fractional seconds, a day past the month's end, a year outside 1900–9999) is left to them.
    private static func parseOwnForm(_ string: String) -> Date? {
        guard string.utf8.count == 20 else { return nil }
        var text = string
        // The string's own UTF-8 bytes, read in place rather than copied out.
        guard let (year, month, day, hour, minute, second) = text.withUTF8({ b -> (Int, Int, Int, Int, Int, Int)? in
            guard b[4] == UInt8(ascii: "-"), b[7] == UInt8(ascii: "-"), b[10] == UInt8(ascii: "T"),
                  b[13] == UInt8(ascii: ":"), b[16] == UInt8(ascii: ":"), b[19] == UInt8(ascii: "Z") else { return nil }
            func number(_ digits: Range<Int>) -> Int? {
                var value = 0
                for i in digits {
                    guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(b[i]) else { return nil }
                    value = value * 10 + Int(b[i] - UInt8(ascii: "0"))
                }
                return value
            }
            guard let year = number(0..<4), let month = number(5..<7), let day = number(8..<10),
                  let hour = number(11..<13), let minute = number(14..<16), let second = number(17..<19)
            else { return nil }
            return (year, month, day, hour, minute, second)
        }), (1900...9999).contains(year), (1...12).contains(month), hour < 24, minute < 60, second < 60
        else { return nil }
        let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        let monthDays = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
        guard (1...monthDays).contains(day) else { return nil }
        // Days from 1970-01-01, counting years from March so the leap day falls last (Hinnant's days_from_civil).
        let y = month <= 2 ? year - 1 : year
        let era = y / 400, yearOfEra = y % 400
        let dayOfYear = (153 * ((month + 9) % 12) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        let days = era * 146_097 + dayOfEra - 719_468
        return Date(timeIntervalSince1970: TimeInterval(days * 86_400 + hour * 3_600 + minute * 60 + second))
    }
}

extension Sequence {
    /// Sorted by a date read once per element rather than twice per comparison, since reading it is most of a
    /// sort's cost. Undated elements count as the distant past.
    func sorted(byDate date: (Element) -> Date?, newestFirst: Bool = false) -> [Element] {
        map { (date($0) ?? .distantPast, $0) }
            .sorted { newestFirst ? $0.0 > $1.0 : $0.0 < $1.0 }
            .map(\.1)
    }
}

enum DayKey {
    static func string(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func isValid(_ key: String) -> Bool {
        let parts = key.split(separator: "-")
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 else { return false }
        guard let m = Int(parts[1]), let d = Int(parts[2]), Int(parts[0]) != nil else { return false }
        return (1...12).contains(m) && (1...31).contains(d)
    }
}

extension Calendar {
    /// Gregorian, Monday-first, in the device time zone.
    static var training: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        cal.timeZone = .current
        return cal
    }
}

enum Fmt {
    /// Deterministic weight text: 90 → "90", 92.5 → "92.5", 1.25 → "1.25".
    static func weight(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var text = String(format: "%.2f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        return text
    }

    static func sets(_ value: Double) -> String {
        let rounded = (value * 2).rounded() / 2
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(format: "%.1f", rounded)
    }

    static func count(_ n: Int, _ noun: String) -> String {
        "\(n) \(noun)\(n == 1 ? "" : "s")"
    }

    /// "No sessions", "1 session", "3 sessions".
    static func sessions(_ n: Int) -> String {
        n == 0 ? "No sessions" : count(n, "session")
    }

    static func clock(_ seconds: Int) -> String {
        let s = abs(seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static func duration(_ seconds: Int) -> String {
        let minutes = seconds / 60
        return minutes >= 60 ? String(format: "%dh %02dm", minutes / 60, minutes % 60) : "\(minutes)m"
    }
}
