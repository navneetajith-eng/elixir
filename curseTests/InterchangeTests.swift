import Foundation
import Testing
@testable import curse

@Suite("Import / export")
struct InterchangeTests {
    @Test func jsonRoundTrip() throws {
        let data = Fixtures.sampleData
        let decoded = try Interchange.decodeJSON(try Interchange.encodeJSON(data))
        #expect(decoded == data)
    }

    @Test func csvRoundTrip() throws {
        let data = Fixtures.sampleData
        let csv = Interchange.encodeCSV(sessions: data.sessions, exercises: data.exercises)
        let sessions = try Interchange.decodeCSV(csv, knownExercises: data.exercises)
        #expect(sessions == data.sessions)
    }

    @Test func csvEscapesQuotesAndCommas() {
        #expect(Interchange.escape("legs, heavy \"top\" day") == "\"legs, heavy \"\"top\"\" day\"")
        let rows = Interchange.parseCSV("a,\"b,c\",\"d \"\"e\"\"\"\r\nf,g,h\n")
        #expect(rows == [["a", "b,c", "d \"e\""], ["f", "g", "h"]])
    }

    @Test func rejectsOutOfRangeRIR() throws {
        var text = String(decoding: try Interchange.encodeJSON(Fixtures.sampleData), as: UTF8.self)
        text = text.replacingOccurrences(of: "\"rir\" : 0", with: "\"rir\" : 7")
        #expect(throws: ImportError.self) { try Interchange.decodeJSON(Data(text.utf8)) }
    }

    @Test func rejectsUnknownExerciseReference() throws {
        var data = Fixtures.sampleData
        data.sessions[0].exercises[0].exerciseId = "nope"
        let bytes = try Interchange.encodeJSON(data)
        do {
            _ = try Interchange.decodeJSON(bytes)
            Issue.record("expected a validation failure")
        } catch {
            guard case .invalid(let issues) = error else { Issue.record("wrong error \(error)"); return }
            #expect(issues.contains { $0.message.contains("unknown exercise nope") })
        }
    }

    @Test func rejectsFutureSchemaVersion() throws {
        var data = Fixtures.sampleData
        data.schemaVersion = 99
        #expect(throws: ImportError.unsupportedVersion(99)) { try Interchange.decodeJSON(try Interchange.encodeJSON(data)) }
    }

    @Test func rejectsNegativeWeightInCSV() throws {
        var data = Fixtures.sampleData
        data.sessions[0].exercises[0].sets[0].weight = -5
        let csv = Interchange.encodeCSV(sessions: data.sessions, exercises: data.exercises)
        #expect(throws: ImportError.self) { try Interchange.decodeCSV(csv, knownExercises: data.exercises) }
    }

    @Test func rejectsForeignCSVHeader() {
        #expect(throws: ImportError.self) {
            try Interchange.decodeCSV(Data("date,weight\n2026-01-01,100\n".utf8), knownExercises: Seed.exercises)
        }
    }

    @Test func mergeSkipsDuplicatesAndKeepsExisting() {
        let base = Fixtures.sampleData
        var incoming = Fixtures.sampleData
        incoming.sessions[0].splitName = "changed"
        incoming.sessions.append(Fixtures.session("s3", "2026-12-03T18:00:00Z", [
            LoggedExercise(exerciseId: "db-curl", sets: [Fixtures.set(14, 10)]),
        ]))
        let (merged, report) = Interchange.merge(base, with: incoming)
        #expect(report == MergeReport(sessionsAdded: 1, sessionsSkipped: 2, exercisesAdded: 0))
        #expect(merged.sessions.first { $0.id == "s1" }?.splitName == "push")
        #expect(merged.sessions.map(\.id) == ["s1", "s2", "s3"])
    }

    @MainActor @Test func storeImportRoundTripThroughDisk() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = AppStore(directory: dir.appending(path: "a"), calendar: Fixtures.utc)
        _ = try source.importFile(try Interchange.encodeJSON(Fixtures.sampleData), isCSV: false)
        let json = try source.exportJSON()
        let csv = source.exportCSV()

        let target = AppStore(directory: dir.appending(path: "b"), calendar: Fixtures.utc)
        let report = try target.importFile(json, isCSV: false)
        #expect(report.sessionsAdded == 2)
        #expect(target.data.sessions == source.data.sessions)
        let again = try target.importFile(csv, isCSV: true)
        #expect(again.sessionsAdded == 0 && again.sessionsSkipped == 2)

        let reopened = AppStore(directory: dir.appending(path: "b"), calendar: Fixtures.utc)
        #expect(reopened.data == target.data)
    }
}
