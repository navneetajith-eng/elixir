import Foundation
import Testing
@testable import curse

@Suite("Dates")
struct DateTests {
    private func styleParse(_ string: String) -> Date? {
        if let date = try? Date.ISO8601FormatStyle().parse(string) { return date }
        return try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string)
    }

    @Test func ownFormReadsTheSameAsTheFormatStyle() {
        // Every 7 h 13 min 17 s from 1900 to 2101, so times of day, month ends and leap days all come round.
        var date = ISODate.parse("1900-01-01T00:00:00Z")!
        let end = ISODate.parse("2101-01-01T00:00:00Z")!
        var checked = 0
        while date < end {
            let text = ISODate.string(date)
            #expect(ISODate.parse(text) == styleParse(text), "\(text)")
            #expect(ISODate.parse(text) == date, "\(text)")
            date.addTimeInterval(7 * 3_600 + 13 * 60 + 17)
            checked += 1
        }
        #expect(checked > 240_000)
        for text in ["2000-02-29T12:00:00Z", "2024-02-29T23:59:59Z", "1900-02-28T00:00:00Z", "2100-03-01T00:00:00Z",
                     "1970-01-01T00:00:00Z", "9999-12-31T23:59:59Z", "2026-12-31T23:59:59Z"] {
            #expect(ISODate.parse(text) != nil && ISODate.parse(text) == styleParse(text), "\(text)")
        }
    }

    @Test func otherFormsStillGoToTheFormatStyle() {
        let base = ISODate.parse("2026-12-06T22:03:00Z")!
        #expect(ISODate.parse("2026-12-06T22:03:00.250Z") == base.addingTimeInterval(0.25))
        #expect(ISODate.parse("2026-12-07T02:03:00+04:00") == base)
        // Out-of-range or malformed text reads however the format style reads it.
        for text in ["2026-02-30T00:00:00Z", "2026-13-06T22:03:00Z", "2026-12-06T24:00:00Z", "1899-12-31T00:00:00Z",
                     "2026-12-06", "2026-12-06T22:03:00", "2026-12-06 22:03:00Z", "２０２６-12-06T22:03:00Z", "", "soon"] {
            #expect(ISODate.parse(text) == styleParse(text), "\(text)")
        }
    }

    @Test func sortingByDateMatchesComparingDates() {
        let stamps = ["2026-12-03T08:00:00Z", "bad", "2026-12-01T08:00:00Z", "2026-12-03T08:00:00Z", "2026-12-02T08:00:00Z"]
        let entries = stamps.enumerated().map { BodyEntry(id: "w\($0.offset)", dateISO: $0.element, weight: 80, unit: .kg) }
        let oldest = entries.sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
        let newest = entries.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        #expect(entries.sorted(byDate: \.date).map(\.id) == oldest.map(\.id))
        #expect(entries.sorted(byDate: \.date, newestFirst: true).map(\.id) == newest.map(\.id))
        #expect(entries.sorted(byDate: \.date).map(\.id) == ["w1", "w2", "w4", "w0", "w3"])
    }
}
