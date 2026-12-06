import Foundation

enum ImportError: Error, Equatable, Sendable, LocalizedError {
    case unreadable(String)
    case unsupportedVersion(Int)
    case invalid([ValidationIssue])

    var errorDescription: String? {
        switch self {
        case .unreadable(let detail): "Couldn't read the file: \(detail)"
        case .unsupportedVersion(let v): "This file uses schema version \(v); Elixir reads up to \(AppData.currentSchemaVersion)."
        case .invalid(let issues):
            "The file failed validation (\(issues.count) issue\(issues.count == 1 ? "" : "s")): "
                + issues.prefix(3).map(\.description).joined(separator: "; ")
        }
    }
}

struct MergeReport: Equatable, Sendable {
    var sessionsAdded = 0
    var sessionsSkipped = 0
    var exercisesAdded = 0
}

/// JSON and CSV encoding/decoding. Everything that comes in is validated before it reaches the store.
enum Interchange {
    // MARK: JSON

    /// Readable for export; `pretty: false` for the app's own file, which is about half the size and quicker to write.
    static func encodeJSON(_ data: AppData, pretty: Bool = true) throws -> Data {
        let encoder = JSONEncoder()
        if pretty { encoder.outputFormatting = [.prettyPrinted, .sortedKeys] }
        return try encoder.encode(data)
    }

    static func decodeJSON(_ bytes: Data) throws(ImportError) -> AppData {
        struct VersionProbe: Decodable { let schemaVersion: Int }
        let decoder = JSONDecoder()
        let probe: VersionProbe
        do { probe = try decoder.decode(VersionProbe.self, from: bytes) } catch {
            throw .unreadable("missing schemaVersion or not JSON")
        }
        guard (1...AppData.currentSchemaVersion).contains(probe.schemaVersion) else {
            throw .unsupportedVersion(probe.schemaVersion)
        }
        let data: AppData
        do { data = try decoder.decode(AppData.self, from: bytes) } catch let error as DecodingError {
            throw .unreadable(describe(error))
        } catch {
            throw .unreadable(error.localizedDescription)
        }
        let issues = DataValidator.validate(data)
        guard issues.isEmpty else { throw .invalid(issues) }
        return data
    }

    private static func describe(_ error: DecodingError) -> String {
        func path(_ ctx: DecodingError.Context) -> String {
            ctx.codingPath.map { $0.intValue.map { "[\($0)]" } ?? ".\($0.stringValue)" }.joined()
        }
        switch error {
        case .typeMismatch(_, let ctx), .valueNotFound(_, let ctx), .dataCorrupted(let ctx):
            return "\(path(ctx)) \(ctx.debugDescription)"
        case .keyNotFound(let key, let ctx):
            return "\(path(ctx)).\(key.stringValue) is missing"
        @unknown default:
            return "malformed document"
        }
    }

    // MARK: CSV

    static let csvHeader = [
        "session_id", "date_iso", "split_name", "duration_sec", "context_tag",
        "exercise_id", "exercise_name", "set_id", "weight", "unit", "reps", "rir", "side", "rest_sec", "completed_at_iso",
    ]

    static func encodeCSV(sessions: [WorkoutSession], exercises: [ExerciseDefinition]) -> Data {
        let names = Dictionary(exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        var lines = [csvHeader.joined(separator: ",")]
        for session in sessions {
            for logged in session.exercises {
                for set in logged.sets {
                    let fields = [
                        session.id, session.dateISO, session.splitName, String(session.durationSec), session.contextTag.rawValue,
                        logged.exerciseId, names[logged.exerciseId] ?? "", set.id, Fmt.weight(set.weight), set.unit.rawValue,
                        String(set.reps), String(set.rir.rawValue), set.side?.rawValue ?? "", String(set.restSec), set.completedAtISO,
                    ]
                    lines.append(fields.map(escape).joined(separator: ","))
                }
            }
        }
        return Data((lines.joined(separator: "\n") + "\n").utf8)
    }

    /// Parses an Elixir CSV export. Exercises must already exist in `knownExercises`.
    static func decodeCSV(_ bytes: Data, knownExercises: [ExerciseDefinition]) throws(ImportError) -> [WorkoutSession] {
        guard let text = String(data: bytes, encoding: .utf8) else { throw .unreadable("not UTF-8 text") }
        let rows = parseCSV(text).filter { !($0.count == 1 && $0[0].isEmpty) }
        guard let header = rows.first, header == csvHeader else {
            throw .unreadable("header doesn't match the Elixir CSV format")
        }
        var issues: [ValidationIssue] = []
        var order: [String] = []
        var sessions: [String: WorkoutSession] = [:]

        for (offset, row) in rows.dropFirst().enumerated() {
            let line = offset + 2
            guard row.count == csvHeader.count else {
                issues.append(ValidationIssue(path: "line \(line)", message: "expected \(csvHeader.count) fields, got \(row.count)"))
                continue
            }
            guard let duration = Int(row[3]), let tag = ContextTag(rawValue: row[4]),
                  let weight = Double(row[8]), let unit = WeightUnit(rawValue: row[9]),
                  let reps = Int(row[10]), let rirValue = Int(row[11]), let rir = RIR(rawValue: rirValue),
                  let rest = Int(row[13])
            else {
                issues.append(ValidationIssue(path: "line \(line)", message: "a field has the wrong type or value"))
                continue
            }
            let side: Side?
            if row[12].isEmpty { side = nil } else if let parsed = Side(rawValue: row[12]) { side = parsed } else {
                issues.append(ValidationIssue(path: "line \(line).side", message: "must be L, R, B or empty"))
                continue
            }
            let set = LoggedSet(id: row[7], weight: weight, unit: unit, reps: reps, rir: rir, side: side,
                                restSec: rest, completedAtISO: row[14])
            let sessionId = row[0]
            var session = sessions[sessionId] ?? {
                order.append(sessionId)
                return WorkoutSession(id: sessionId, dateISO: row[1], splitName: row[2], durationSec: duration,
                                      contextTag: tag, exercises: [])
            }()
            if let idx = session.exercises.lastIndex(where: { $0.exerciseId == row[5] }), idx == session.exercises.count - 1 {
                session.exercises[idx].sets.append(set)
            } else {
                session.exercises.append(LoggedExercise(exerciseId: row[5], sets: [set]))
            }
            sessions[sessionId] = session
        }
        guard issues.isEmpty else { throw .invalid(issues) }

        let result = order.compactMap { sessions[$0] }
        let probe = AppData(schemaVersion: AppData.currentSchemaVersion, exercises: knownExercises,
                            sessions: result, splits: [], checklists: [])
        let validation = DataValidator.validate(probe)
        guard validation.isEmpty else { throw .invalid(validation) }
        return result
    }

    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// RFC 4180-style parser: quoted fields, doubled quotes, CRLF or LF line ends.
    static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var chars = Array(text).makeIterator()
        var pending: Character? = nil

        func next() -> Character? {
            if let p = pending { pending = nil; return p }
            return chars.next()
        }

        while let c = next() {
            if inQuotes {
                if c == "\"" {
                    if let n = next() {
                        if n == "\"" { field.append("\"") } else { inQuotes = false; pending = n }
                    } else { inQuotes = false }
                } else {
                    field.append(c)
                }
                continue
            }
            switch c {
            case "\"": inQuotes = true
            case ",": row.append(field); field = ""
            case "\n", "\r\n":
                row.append(field); field = ""
                rows.append(row); row = []
            case "\r": continue
            default: field.append(c)
            }
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }

    // MARK: Merge

    /// Adds anything new from `incoming` without overwriting existing records.
    static func merge(_ base: AppData, with incoming: AppData) -> (AppData, MergeReport) {
        var result = base
        var report = MergeReport()
        let existingExercises = Set(base.exercises.map(\.id))
        for ex in incoming.exercises where !existingExercises.contains(ex.id) {
            result.exercises.append(ex)
            report.exercisesAdded += 1
        }
        let (sessions, added, skipped) = mergeSessions(base.sessions, incoming.sessions)
        result.sessions = sessions
        report.sessionsAdded = added
        report.sessionsSkipped = skipped
        let splitNames = Set(base.splits.map(\.name))
        result.splits += incoming.splits.filter { !splitNames.contains($0.name) }
        let dayKeys = Set(base.checklists.map(\.dayKey))
        result.checklists += incoming.checklists.filter { !dayKeys.contains($0.dayKey) }
        let bodyIds = Set(base.bodyEntries.map(\.id))
        result.bodyEntries += incoming.bodyEntries.filter { !bodyIds.contains($0.id) }
        result.bodyEntries.sort { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
        let foodIds = Set(base.foodEntries.map(\.id))
        result.foodEntries += incoming.foodEntries.filter { !foodIds.contains($0.id) }
        result.foodEntries.sort { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
        return (result, report)
    }

    static func mergeSessions(_ base: [WorkoutSession], _ incoming: [WorkoutSession]) -> ([WorkoutSession], Int, Int) {
        var ids = Set(base.map(\.id))
        var result = base
        var added = 0
        var skipped = 0
        for session in incoming {
            if ids.insert(session.id).inserted { result.append(session); added += 1 } else { skipped += 1 }
        }
        result.sort { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
        return (result, added, skipped)
    }
}
