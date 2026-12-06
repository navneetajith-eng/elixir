import Foundation

/// The four yarns of the sadu runner.
enum SaduThread: Sendable, Hashable, CaseIterable {
    case dark, red, pale, gold
}

/// The motif a session weaves into the runner's centre panel, chosen by the part of the body it trained most.
enum SaduMotif: Sendable, Hashable, CaseIterable {
    /// Paired diamonds, each around an eye. Pressing days: chest, shoulders, triceps.
    case eye
    /// Triangles meeting at a waist. Pulling days: back, biceps.
    case hourglass
    /// A zigzag mirrored about the panel's centre, so a chain of pale diamonds runs the length of the cloth. Leg days.
    case chevron
    /// A seeded field. Core work, and sessions with no muscle to go by.
    case grain

    /// Picks in one repeat of the motif.
    var period: Int {
        switch self {
        case .eye, .hourglass: 10
        case .chevron: 8
        case .grain: 4
        }
    }

    init(_ muscle: Muscle) {
        switch muscle {
        case .chest, .shoulders, .triceps: self = .eye
        case .back, .biceps: self = .hourglass
        case .quads, .hamstrings, .glutes, .calves: self = .chevron
        case .core: self = .grain
        }
    }
}

/// The history runner as a sadu weaver would set it up: stripes run the length of the cloth, a horse-teeth border and
/// a grain border flank a centre panel, and the panel carries one motif per session. Columns are warp ends counted
/// across the cloth; rows are picks counted along it. Everything here is pure geometry: which yarn shows where.
enum SaduWeave {
    private enum Lane: Sendable {
        case plain(SaduThread), teeth, grain, panel
    }

    /// One warp end: the lane it belongs to and its place in that lane, counted from the cloth's nearer edge.
    private struct End: Sendable {
        let lane: Lane
        let index: Int
    }

    /// Warp ends in the centre panel, its two dark edges included.
    static let panelWidth = 20
    /// Gold picks that close a session's length of panel.
    static let closingRows = 2
    /// Picks in the twill band that finishes a week.
    static let finishRows = 4
    /// Picks in the plain band woven for a day with no session.
    static let restRows = 8
    /// Picks woven for each logged set.
    static let rowsPerSet = 3
    /// Sets a session's length is drawn for, however few or many it logged.
    static let drawnSets = 8...40

    /// The border from the selvedge inward. The far border is the same, mirrored.
    private static let border: [(width: Int, lane: Lane)] = [
        (2, .plain(.dark)), (4, .plain(.red)), (1, .plain(.pale)), (1, .plain(.dark)), (1, .plain(.pale)),
        (5, .teeth), (1, .plain(.gold)), (3, .grain), (1, .plain(.dark)),
    ]

    private static let ends: [End] = {
        let near = border.flatMap { stripe in (0..<stripe.width).map { End(lane: stripe.lane, index: $0) } }
        let panel = (0..<panelWidth).map { End(lane: .panel, index: $0) }
        return near + panel + near.reversed()
    }()

    /// Warp ends across the whole runner.
    static var columns: Int { ends.count }

    /// Picks a session of `sets` sets takes up, closing bar included.
    static func rows(forSets sets: Int) -> Int {
        min(max(sets, drawnSets.lowerBound), drawnSets.upperBound) * rowsPerSet + closingRows
    }

    /// The yarn on the face at `column` (0..<columns) and `row` of a session's length that is `rows` picks long.
    static func thread(column: Int, row: Int, of rows: Int, motif: SaduMotif) -> SaduThread {
        let end = ends[column]
        guard case .panel = end.lane else { return border(end, row: row) }
        return row >= rows - closingRows ? .gold : panel(motif, index: end.index, row: row, of: rows - closingRows)
    }

    /// The yarn at `column` and `row` (0..<restRows) of the band for a day with no session: the borders run on
    /// unbroken, and the panel is left pale but for its dark edges and one small bead at its centre, so rest days in
    /// a row can be counted.
    static func rest(column: Int, row: Int) -> SaduThread {
        let end = ends[column]
        guard case .panel = end.lane else { return border(end, row: row) }
        if end.index == 0 || end.index == panelWidth - 1 { return .dark }
        let across = abs(Double(end.index) - Double(panelWidth - 1) / 2)
        let along = abs(Double(row) - Double(restRows - 1) / 2)
        return across + along <= 2 ? .dark : .pale
    }

    /// The yarn of a border end at `row`. The panel is not a border; it is pale here, and its callers weave it.
    private static func border(_ end: End, row: Int) -> SaduThread {
        switch end.lane {
        case .plain(let thread):
            return thread
        case .teeth:
            let step = row % 6, reach = step < 3 ? step : 5 - step
            return end.index <= reach + 1 ? .dark : .pale
        case .grain:
            return end.index == 1 && row.isMultiple(of: 2) ? .pale : .red
        case .panel:
            return .pale
        }
    }

    /// The colour of the bare warp end at `column`, before any cloth is woven on it.
    static func warp(column: Int) -> SaduThread {
        let end = ends[column]
        switch end.lane {
        case .plain(let thread): return thread
        case .teeth: return .dark
        case .grain: return .red
        case .panel: return min(end.index, panelWidth - 1 - end.index).isMultiple(of: 2) ? .dark : .pale
        }
    }

    /// The ends bare warp is drawn with: each one's yarn, and its centre counted in ends from the near selvedge. Every
    /// other end is drawn, counted from the nearer edge so both halves show the same yarns; the two middle ends, as
    /// far from either edge, share one yarn on the centre line.
    static let bareWarp: [(yarn: SaduThread, centre: Double)] = (0..<columns).compactMap { column in
        let mirror = columns - 1 - column
        guard min(column, mirror).isMultiple(of: 2), column != mirror + 1 else { return nil }
        return (warp(column: column), column + 1 == mirror ? Double(columns) / 2 : Double(column) + 0.5)
    }

    /// The twill band that finishes a week: gold and red stepping one end over on every pick.
    static func finish(column: Int, row: Int) -> SaduThread {
        (column + row) % 4 < 2 ? .gold : .red
    }

    /// The panel of a session `rows` picks long, closing bar excluded. Only whole repeats of the motif are woven,
    /// centred along the length; what is left over at either end stays pale. A length shorter than one repeat shows
    /// the middle of it.
    private static func panel(_ motif: SaduMotif, index: Int, row fullRow: Int, of rows: Int) -> SaduThread {
        if index == 0 || index == panelWidth - 1 { return .dark }
        let repeats = max(rows / motif.period, 1) * motif.period
        // The legs chain takes one pick more where there is room, so it closes on a tip at both ends.
        let woven = motif == .chevron && repeats < rows ? repeats + 1 : repeats
        let row = fullRow - (rows - woven) / 2
        if rows >= woven && !(0..<woven).contains(row) { return .pale }
        // Motifs are drawn on one half of the panel and mirrored, so every one is symmetrical about its centre.
        let fromEdge = min(index, panelWidth - 1 - index)
        let across = abs(fromEdge - 5), along = abs(Double(row % 10) - 4.5)
        switch motif {
        case .eye:
            let reach = Double(across) + along
            return (reach > 2 && reach <= 4) || reach < 1 ? .dark : .pale
        case .hourglass:
            return Double(across) <= along && across <= 4 ? .dark : .pale
        case .chevron:
            // A band two ends wide steps one end out from the middle on every pick and back in again; mirrored, the two
            // bands meet in the middle once a repeat and outline a chain of pale diamonds. A repeat starts where they
            // meet, so the chain starts on a closed tip.
            let step = (row + motif.period / 2) % motif.period, reach = min(step, motif.period - step)
            return (reach + 4...reach + 5).contains(fromEdge) ? .dark : .pale
        case .grain:
            return fromEdge % 3 == 2 && row % 4 == (fromEdge % 6 < 3 ? 0 : 2) ? .dark : .pale
        }
    }

    /// The motif for a session: by the muscles picked at check-in, or, for sessions without them, by the primary
    /// muscle of each logged exercise weighted by its sets.
    static func motif(for session: WorkoutSession, exercises: [ExerciseDefinition]) -> SaduMotif {
        if let picked = session.muscles, !picked.isEmpty {
            return motif(weights: picked.map { (muscle: $0, weight: 1) })
        }
        let primary = Dictionary(exercises.map { ($0.id, $0.primaryMuscle) }, uniquingKeysWith: { first, _ in first })
        return motif(weights: session.exercises.compactMap { logged in
            primary[logged.exerciseId].map { (muscle: $0, weight: logged.sets.count) }
        })
    }

    /// The motif with the most weight behind it. A tie goes to the one that appears first; nothing at all is grain.
    static func motif(weights: [(muscle: Muscle, weight: Int)]) -> SaduMotif {
        var totals: [(motif: SaduMotif, weight: Int)] = []
        for entry in weights {
            let motif = SaduMotif(entry.muscle)
            if let at = totals.firstIndex(where: { $0.motif == motif }) {
                totals[at].weight += entry.weight
            } else {
                totals.append((motif, entry.weight))
            }
        }
        guard var best = totals.first else { return .grain }
        for total in totals.dropFirst() where total.weight > best.weight { best = total }
        return best.motif
    }
}
