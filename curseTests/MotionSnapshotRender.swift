import SwiftUI
import Testing
@testable import curse

/// Renders frames of the thread moments (Log a set, New best, Cards arrive, Scan) at fixed times to PNG strips,
/// for design review. Runs only when SNAPSHOT_DIR is set.
@Suite("Motion snapshot")
struct MotionSnapshotRender {
    /// A start time that puts a clock `ms` into its work now; nil draws the rest state.
    private func started(_ ms: Double?) -> Date? {
        ms.map { Date().addingTimeInterval(-$0 / 1000) }
    }

    @MainActor private func strip(_ name: String, times: [Double?], width: CGFloat, height: CGFloat,
                                  @ViewBuilder frame: @escaping (Date?) -> some View) throws {
        guard let out = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        for mode in ThemeMode.allCases {
            let palette = mode.palette
            let row = HStack(spacing: 12) {
                ForEach(Array(times.enumerated()), id: \.offset) { _, ms in
                    VStack(spacing: 6) {
                        frame(started(ms)).frame(width: width, height: height)
                        Text(ms.map { "\(Int($0)) ms" } ?? "rest").font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.inkMuted.color)
                    }
                }
            }
            .padding(16)
            .background(palette.canvas.color)
            .environment(\.palette, palette)
            .environment(\.colorScheme, mode.colorScheme)
            let renderer = ImageRenderer(content: row)
            renderer.scale = 3
            let png = try #require(renderer.uiImage?.pngData())
            try png.write(to: URL(filePath: out).appending(path: "motion-\(name)-\(mode.rawValue).png"))
        }
    }

    /// The moment a session is woven, on a third-size stage, for a lifter three weeks into a run.
    @MainActor @Test func renderWovenMoment() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-loom-\(UUID().uuidString)")
        var data = Fixtures.sampleData
        let cal = Calendar.training, today = cal.startOfDay(for: Date())
        let monday = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        func at(_ day: Date, _ offset: Int) -> String {
            ISODate.string(cal.date(byAdding: .hour, value: 8, to: cal.date(byAdding: .day, value: offset, to: day) ?? day) ?? day)
        }
        data.sessions = (1...3).flatMap { week in [0, 2, 4].map { Fixtures.session("w\(week)-\($0)", at(monday, $0 - 7 * week), []) } }
        let sets = (0..<14).map { _ in Fixtures.set(60, 8) }
        var finished = Fixtures.session("today", at(today, 0), [LoggedExercise(exerciseId: "bench-press", sets: sets)])
        finished.durationSec = 52 * 60
        finished.splitName = "Push"
        finished.muscles = [.chest, .triceps]
        data.sessions.append(finished)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try JSONEncoder().encode(data).write(to: dir.appending(path: "data.json"))
        let store = AppStore(directory: dir)
        try strip("loom", times: [500, 1000, 1450, 2300, 2700, 3150, nil], width: 260, height: 563) { start in
            WovenMoment(session: finished, startedAt: start ?? .distantPast, onContinue: {})
                .environment(store)
        }
    }

    @MainActor @Test func renderThreadToTheMark() throws {
        try strip("mark", times: [60, 140, 220, 300, 380, nil], width: 220, height: 200) { start in
            MarkScene(start: start)
        }
    }

    @MainActor @Test func renderPlaitedRibbon() throws {
        try strip("plait", times: [640, 820, 1000, 1180, 1400, nil], width: 300, height: 120) { start in
            PlaitScene(start: start)
        }
    }

    @MainActor @Test func renderWovenHems() throws {
        try strip("hems", times: [300, 500, 700, 900, 1100, nil], width: 330, height: 160) { start in
            HStack(spacing: 12) {
                ArchStatTile(term: .volume, value: "12,480", unit: "kg", tone: .navy, lettering: Lexicon.volume.headWord,
                             weave: start)
                ArchStatTile(term: .streak, value: "12", unit: "Days", tone: .pale, lettering: Lexicon.streak.headWord,
                             weave: start)
            }
        }
    }

    @MainActor @Test func renderSewnCorners() throws {
        try strip("sewn", times: [340, 480, 600, 720, 860, nil], width: 220, height: 160) { start in
            SewScene(start: start)
        }
    }
}

/// Three sets in the check-off list, set 3 just logged, the Log set button below.
private struct MarkScene: View {
    @Environment(\.palette) private var palette
    let start: Date?

    var body: some View {
        let button = CGPoint(x: 72, y: 166), mark = CGPoint(x: 30, y: 124)
        ZStack(alignment: .topLeading) {
            palette.tile.color
            ForEach(1...3, id: \.self) { set in
                HStack(spacing: 12) {
                    StitchedSetMark(done: true, stitching: set == 3 ? start : nil).frame(width: 28, height: 28)
                    MicroLabel("SET \(set)")
                    Spacer()
                    Text("80 kg × 8").font(.display(14, weight: .semibold).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary.color)
                }
                .padding(.horizontal, 16)
                .frame(height: 40)
                .offset(y: CGFloat(set) * 40 - 16)
            }
            HStack(spacing: 8) {
                Image(systemName: "checkmark").font(.system(size: 18, weight: .bold))
                Text("LOG SET 4").font(.display(13, weight: .bold)).tracking(1.4)
            }
            .foregroundStyle(palette.ctaInk.color)
            .frame(width: 188, height: 44)
            .background(RoundedRectangle(cornerRadius: 14).fill(palette.ctaFill.color))
            .offset(x: 16, y: 150)
            if let start { ThreadToMark(from: button, to: mark, start: start) }
        }
    }
}

/// The New best card at its foot: the last record and the plaited ribbon.
private struct PlaitScene: View {
    @Environment(\.palette) private var palette
    let start: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("NEW BEST").font(.display(11, weight: .semibold)).tracking(1.6)
                .foregroundStyle(palette.ctaInk.alpha(0.85).color)
            HStack {
                Text("Bench press").font(.system(size: 16, weight: .semibold))
                Spacer()
                GoldShine(start: start) {
                    Text("102.5 kg × 5").font(.display(15, weight: .bold).monospacedDigit())
                }
            }
            .foregroundStyle(palette.ctaInk.color)
        }
        .padding(.bottom, PlaitedRibbon.height - PlaitedRibbon.headroom)
        .heroCard(palette)
        .overlay(alignment: .bottom) {
            PlaitedRibbon(start: start).padding(.horizontal, 5).padding(.bottom, 7)
        }
    }
}

/// The Corners viewfinder closed on a barcode, sewn in gold.
private struct SewScene: View {
    @Environment(\.palette) private var palette
    let start: Date?

    var body: some View {
        let box = CGRect(x: 50, y: 50, width: 121, height: 56).insetBy(dx: -8, dy: -8)
        ZStack(alignment: .topLeading) {
            palette.deepFill.color
            Rectangle().fill(Color(white: 0.93)).frame(width: 121, height: 56).offset(x: 50, y: 50)
            let marks = CornerMarks(frame: box, length: 16, scale: 3)
            marks.stroke(palette.deepFill.alpha(0.5).color, lineWidth: 1)
            marks.fill((start == nil ? palette.hardware : palette.deepInk).color)
            if let start { SewnCorners(box: box, arm: 16, thickness: 3, start: start) }
        }
        .clipped()
    }
}
