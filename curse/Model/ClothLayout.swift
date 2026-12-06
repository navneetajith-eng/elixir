import Foundation

/// The History runner laid out along time, oldest first. Every session is a length of cloth on its own day; a day
/// with no session is a short plain band; a twill seam opens every week after the first; a run of weeks with no
/// session at all is one longer plain band; and bare warp at the end stands for today and what is not woven yet.
/// The cloth starts on the day of the first session, with bare warp leading into it from the beam if the first week
/// is short. Lengths are in picks from the cloth's start, so a screen only has to multiply by its thread.
struct ClothLayout: Sendable, Equatable {
    struct Piece: Sendable, Hashable, Identifiable {
        enum Kind: Sendable, Hashable {
            /// A session's length of cloth, as long as its sets.
            case session(id: String, sets: Int)
            /// A day that has passed with no session.
            case rest
            /// The twill band that opens a week.
            case seam
            /// Weeks in a row with no session, woven as one band.
            case gap(weeks: Int)
            /// Bare warp for today: long while today is still to train, short once it is woven.
            case warp(trainedToday: Bool)
            /// Bare warp leading from the beam into the first week.
            case lead
        }

        let kind: Kind
        /// The session's or rest band's own day; the first day of a seam's, gap's or lead's week; today for the warp.
        let day: Date
        let start: Int
        let length: Int

        var end: Int { start + length }

        var id: String {
            switch kind {
            case .session(let id, _): "session-\(id)"
            case .rest: "rest-\(Int(day.timeIntervalSinceReferenceDate))"
            case .seam: "seam-\(Int(day.timeIntervalSinceReferenceDate))"
            case .gap: "gap-\(Int(day.timeIntervalSinceReferenceDate))"
            case .warp: "warp"
            case .lead: "lead"
            }
        }
    }

    /// A week of the cloth, or a run of empty weeks woven as one gap.
    struct Week: Sendable, Hashable, Identifiable {
        /// The first day of the week, or of the first week of a gap.
        let start: Date
        /// Weeks it stands for: more than one only for a gap.
        let count: Int
        /// The picks it covers, its opening seam included.
        let span: Range<Int>

        var id: Date { start }
    }

    /// Picks of the band woven for a run of empty weeks, long enough to carry its label.
    static let gapPicks = 36
    /// Picks of bare warp while today is still to train, and once it is woven.
    static let openWarpPicks = 35, closedWarpPicks = 12

    let pieces: [Piece]
    let weeks: [Week]

    /// Picks from the cloth's start to its end.
    var length: Int { pieces.last?.end ?? 0 }

    /// - Parameter weeksAtLeast: picks the first and the current week each take up at the least: the warp grows to
    ///   make up the current week, and bare warp leads into a short first week. Sessions with no date are left out;
    ///   sessions dated after today are woven in with today's.
    init(sessions: [WorkoutSession], now: Date, calendar: Calendar, weeksAtLeast: Int = 0) {
        let today = calendar.startOfDay(for: now)
        var byDay: [Date: [WorkoutSession]] = [:]
        for (session, date) in sessions.compactMap({ s in s.date.map { (s, $0) } }).sorted(by: { $0.1 < $1.1 }) {
            byDay[min(calendar.startOfDay(for: date), today), default: []].append(session)
        }
        let firstDay = byDay.keys.min() ?? today
        func weekStart(_ date: Date) -> Date? { calendar.dateInterval(of: .weekOfYear, for: date)?.start }
        guard let thisWeek = weekStart(today), var week = weekStart(firstDay) else {
            pieces = []
            weeks = []
            return
        }
        let trainedWeeks = Set(byDay.keys.compactMap(weekStart))

        var pieces: [Piece] = [], weeks: [Week] = []
        var cursor = 0
        func weave(_ kind: Piece.Kind, on day: Date, picks: Int) {
            pieces.append(Piece(kind: kind, day: day, start: cursor, length: picks))
            cursor += picks
        }
        var emptyRun: (start: Date, count: Int)?
        while week <= thisWeek {
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: week) else { break }
            defer { week = next }
            let isCurrent = week == thisWeek
            if !isCurrent && !trainedWeeks.contains(week) {
                emptyRun = (emptyRun?.start ?? week, (emptyRun?.count ?? 0) + 1)
                continue
            }
            if let run = emptyRun {
                let from = cursor
                weave(.seam, on: run.start, picks: SaduWeave.finishRows)
                weave(.gap(weeks: run.count), on: run.start, picks: Self.gapPicks)
                weeks.append(Week(start: run.start, count: run.count, span: from..<cursor))
                emptyRun = nil
            }
            let from = cursor
            if !pieces.isEmpty { weave(.seam, on: week, picks: SaduWeave.finishRows) }
            var day = max(week, firstDay)
            while day < next && day <= today {
                let daySessions = byDay[day] ?? []
                for session in daySessions {
                    weave(.session(id: session.id, sets: session.setCount), on: day,
                          picks: SaduWeave.rows(forSets: session.setCount))
                }
                if daySessions.isEmpty && day < today { weave(.rest, on: day, picks: SaduWeave.restRows) }
                guard let following = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = calendar.startOfDay(for: following)
            }
            if isCurrent {
                let trained = byDay[today] != nil
                let warp = trained ? Self.closedWarpPicks : Self.openWarpPicks
                weave(.warp(trainedToday: trained), on: today, picks: max(warp, weeksAtLeast - (cursor - from)))
            } else if weeks.isEmpty && cursor < weeksAtLeast {
                let lead = weeksAtLeast - cursor
                pieces = [Piece(kind: .lead, day: week, start: 0, length: lead)]
                    + pieces.map { Piece(kind: $0.kind, day: $0.day, start: $0.start + lead, length: $0.length) }
                cursor += lead
            }
            weeks.append(Week(start: week, count: 1, span: from..<cursor))
        }
        self.pieces = pieces
        self.weeks = weeks
    }

    /// The place in `weeks` of the week containing `date`: a gap if the week is one of its own. Before the cloth's
    /// start this is the first week, and after its end the last.
    func week(containing date: Date, calendar: Calendar) -> Int? {
        guard !weeks.isEmpty, let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return nil }
        return weeks.lastIndex { $0.start <= start } ?? 0
    }

    /// The first piece standing for the day `date` falls on: its first session, its rest band, or the warp for today.
    func piece(on date: Date, calendar: Calendar) -> Piece? {
        let day = calendar.startOfDay(for: date)
        return pieces.first { piece in
            switch piece.kind {
            case .session, .rest, .warp: piece.day == day
            case .seam, .gap, .lead: false
            }
        }
    }
}
