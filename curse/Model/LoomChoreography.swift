import Foundation

/// The timing of the moment a finished session is woven, in milliseconds from its start, and the pure parts of it.
/// The shuttle weaves the session's cloth pick by pick, the cloth closes with a thud and settles, the week's stars
/// come in with the day's star stitched, and the day streak rolls on. Continue comes last.
enum LoomChoreography {
    static let weaveStart = 150.0, weaveEnd = 1350.0
    /// The cloth gives a small thud as it closes, then settles to its resting size.
    static let thudEnd = 1550.0, settleEnd = 2050.0
    static let labels = 1500.0, stars = 1850.0, weekLine = 2200.0, streak = 2550.0, proceed = 3100.0
    /// The new streak has rolled into place.
    static let landed = streak + 450
    /// Everything has come to rest.
    static let end = 3450.0
    /// Thread width while weaving and at rest, at most.
    static let weavingThread = 5.2, restingThread = 3.4
    /// The longest the cloth may run across the stage, which is 390 points wide.
    static let longest = 330.0

    /// How far `t` is through the span from `a` to `b`, from 0 to 1.
    static func progress(_ t: Double, _ a: Double, _ b: Double) -> Double {
        min(1, max(0, (t - a) / (b - a)))
    }

    static func easeInOut(_ p: Double) -> Double {
        p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
    }

    static func easeOut(_ p: Double) -> Double {
        1 - pow(1 - p, 3)
    }

    static func lerp(_ a: Double, _ b: Double, _ p: Double) -> Double {
        a + (b - a) * p
    }

    /// Picks woven by `t`, of `rows`.
    static func woven(at t: Double, rows: Int) -> Double {
        Double(rows) * easeInOut(progress(t, weaveStart, weaveEnd))
    }

    /// The thread while weaving and at rest for a session `rows` picks long: long sessions take a finer thread so
    /// the cloth still fits the stage.
    static func threads(rows: Int) -> (weaving: Double, resting: Double) {
        let fit = longest / Double(max(rows, 1))
        let weaving = min(weavingThread, fit)
        return (weaving, min(restingThread, weaving))
    }

    /// When the shuttle finishes each `every` picks of the cloth, for a tick of feedback; a tick closer than `gap`
    /// to the one before is left out, so the fast middle of the weave doesn't buzz.
    static func ticks(rows: Int, every picks: Int, gap: Double = 70) -> [Double] {
        guard picks > 0 else { return [] }
        var ticks: [Double] = []
        for pick in stride(from: picks, to: rows, by: picks) {
            var low = weaveStart, high = weaveEnd
            for _ in 0..<32 {
                let middle = (low + high) / 2
                if woven(at: middle, rows: rows) < Double(pick) { low = middle } else { high = middle }
            }
            if ticks.last.map({ high - $0 >= gap }) ?? true { ticks.append(high) }
        }
        return ticks
    }

    /// The line under the week's stars.
    static func weekLine(days: Int, target: Int) -> String {
        days >= target ? "\(days) DAYS THIS WEEK · STREAK SAFE" : "\(days) OF \(target) DAYS THIS WEEK"
    }
}
