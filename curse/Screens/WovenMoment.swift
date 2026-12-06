import SwiftUI

/// The moment a session is saved, before its summary. Its length of cloth is woven across a navy loom pick by pick,
/// closes with a thud and settles; the week's stars come in with the day's star stitched; and the day streak rolls on.
/// A tap skips to the end, Reduce Motion starts there, and Continue goes on to the summary. Everything is placed on a
/// 390 × 844 stage scaled to the screen; the timing is `LoomChoreography`.
struct WovenMoment: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let session: WorkoutSession
    let onContinue: () -> Void

    @State private var start: Date
    /// True once skipped to the end, or started there.
    @State private var skipped = false
    /// True once everything has come to rest, so the timeline can stop.
    @State private var settled = false

    private typealias Loom = LoomChoreography
    private let calendar = Calendar.training
    private let weeklyTarget = 3

    /// What the moment shows, worked out once.
    private struct Facts {
        let motif: SaduMotif
        let rows: Int
        let summary: String
        /// The session's week, Monday first: whether each day is trained.
        let week: [Bool]
        /// The session's own day in `week`.
        let day: Int
        let letters: [String]
        /// The day streak without this session and with it.
        let before: Int, after: Int

        var rolls: Bool { after != before }
        var days: Int { week.filter { $0 }.count }
    }

    private enum Cue { case tick, thud, done }

    /// - Parameter startedAt: when the moment began; earlier than now picks it up part way through.
    init(session: WorkoutSession, startedAt: Date = Date(), onContinue: @escaping () -> Void) {
        self.session = session
        self.onContinue = onContinue
        _start = State(initialValue: startedAt)
    }

    var body: some View {
        let facts = facts()
        let weekLine = Loom.weekLine(days: facts.days, target: weeklyTarget)
        TimelineView(.animation(paused: settled)) { timeline in
            let t = skipped ? Loom.end : min(Loom.end, timeline.date.timeIntervalSince(start) * 1000)
            ZStack {
                palette.deepFill.color.ignoresSafeArea()
                GeometryReader { geometry in
                    stage(facts, weekLine: weekLine, t: t, size: geometry.size)
                }
                .ignoresSafeArea()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Session woven. \(facts.summary). \(weekLine.lowercased()). \(facts.after) day streak.")
            }
            .overlay(alignment: .bottom) { proceed(t) }
        }
        .contentShape(Rectangle())
        .onTapGesture { if !settled { skipped = true } }
        .statusBarHidden()
        .onAppear { if reduceMotion { skipped = true } }
        .task(id: skipped) { await play(facts) }
    }

    private func facts() -> Facts {
        let sessions = store.data.sessions
        let day = session.date ?? Date()
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
        let offset = calendar.dateComponents([.day], from: weekStart, to: calendar.startOfDay(for: day)).day ?? 0
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let others = sessions.filter { $0.id != session.id }
        return Facts(
            motif: SaduWeave.motif(for: session, exercises: store.data.exercises),
            rows: SaduWeave.rows(forSets: session.setCount),
            summary: [session.splitName, Fmt.count(session.setCount, "set"), Fmt.duration(session.durationSec)]
                .joined(separator: " · "),
            week: Analytics.cadence(sessions: sessions, weeks: 1, endingOn: day, calendar: calendar).first
                ?? Array(repeating: false, count: 7),
            day: min(6, max(0, offset)),
            letters: (0..<7).map { symbols[(calendar.firstWeekday - 1 + $0) % symbols.count] },
            before: Analytics.dayStreak(sessions: others, target: weeklyTarget, now: Date(), calendar: calendar),
            after: Analytics.dayStreak(sessions: sessions, target: weeklyTarget, now: Date(), calendar: calendar))
    }

    /// Feedback in step with the picture: a tick as each repeat of the motif is woven, a thud as the cloth closes, a
    /// tick as the day's star is finished, and success as the streak rolls on. Skipped, it settles at once.
    private func play(_ facts: Facts) async {
        if skipped {
            settled = true
            if facts.rolls { Haptics.done() }
            return
        }
        var cues = Loom.ticks(rows: facts.rows, every: max(facts.motif.period, 10)).map { (at: $0, cue: Cue.tick) }
        cues += [(Loom.weaveEnd, .thud), (Loom.stars + 600, .tick),
                 facts.rolls ? (Loom.landed, Cue.done) : (Loom.streak, Cue.tick)]
        for cue in cues.sorted(by: { $0.at < $1.at }) {
            guard await wait(until: cue.at) else { return }
            switch cue.cue {
            case .tick: Haptics.tick()
            case .thud: Haptics.thud()
            case .done: Haptics.done()
            }
        }
        guard await wait(until: Loom.end) else { return }
        settled = true
    }

    /// Sleeps until `moment` milliseconds from the start. False if cancelled on the way: skipped to the end, which
    /// starts its own run, or gone from the screen.
    private func wait(until moment: Double) async -> Bool {
        let wait = moment - Date().timeIntervalSince(start) * 1000
        guard wait > 0 else { return true }
        do {
            try await Task.sleep(for: .milliseconds(wait))
            return true
        } catch {
            return false
        }
    }

    // MARK: Stage

    private func stage(_ facts: Facts, weekLine: String, t: Double, size: CGSize) -> some View {
        let scale = min(size.width / 390, size.height / 844)
        let origin = CGPoint(x: (size.width - 390 * scale) / 2, y: (size.height - 844 * scale) / 2)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x * scale, y: origin.y + y * scale) }
        let palette = palette
        let starsIn = Loom.progress(t, Loom.stars, Loom.stars + 300)
        let stitched = Loom.progress(t, Loom.stars + 200, Loom.stars + 600)
        let ringIn = Loom.progress(t, Loom.stars + 600, Loom.stars + 850)
        let stitches = Double(TatreezStar.workOrder.count)
        let shown = Loom.progress(t, Loom.streak - 400, Loom.streak - 100)
        let roll = Loom.easeOut(Loom.progress(t, Loom.streak, Loom.landed))
        // Text keeps to 11 points or more on a phone smaller than the stage.
        func type(_ points: CGFloat) -> CGFloat { max(11, points * scale) }
        return ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                context.translateBy(x: origin.x, y: origin.y)
                context.scaleBy(x: scale, y: scale)
                Self.drawLoom(facts, t: t, in: &context, palette: palette)
                Self.drawBurst(facts, t: t, in: &context, palette: palette)
            }
            VStack(spacing: 8 * scale) {
                Text("SESSION WOVEN").font(.display(type(12), weight: .bold)).tracking(2.4 * scale)
                    .foregroundStyle(palette.hardware.color)
                Text(facts.summary).font(.system(size: type(15), weight: .medium))
                    .foregroundStyle(palette.deepInk.alpha(0.8).color)
            }
            .lineLimit(1)
            .opacity(Loom.progress(t, Loom.labels, Loom.labels + 400))
            .position(at(195, 116))
            HStack(spacing: 16 * scale) {
                ForEach(0..<7, id: \.self) { index in
                    let isDay = index == facts.day
                    VStack(spacing: 8 * scale) {
                        if isDay {
                            TatreezStarMark(tone: palette.hardware, size: 24 * scale, heart: palette.deepInk,
                                            worked: { rank in stitched * stitches - Double(rank) })
                                .overlay {
                                    Circle().strokeBorder(palette.hardware.color, lineWidth: 1.5)
                                        .frame(width: 36 * scale, height: 36 * scale)
                                        .opacity(ringIn)
                                }
                        } else {
                            TatreezStarMark(tone: facts.week[index] ? palette.hardware : palette.deepInk.alpha(0.4),
                                            filled: facts.week[index], size: 24 * scale)
                        }
                        Text(facts.letters[index]).font(.system(size: type(12), weight: .semibold))
                            .foregroundStyle((isDay ? palette.hardware : palette.deepInk.alpha(0.75)).color)
                    }
                }
            }
            .opacity(starsIn)
            .position(at(195, 424))
            Text(weekLine).font(.display(type(12), weight: .bold)).tracking(1.1 * scale)
                .foregroundStyle(palette.deepInk.alpha(0.8).color)
                .lineLimit(1).minimumScaleFactor(0.92)
                .opacity(Loom.progress(t, Loom.weekLine, Loom.weekLine + 300))
                .position(at(195, 472))
            // The streak as it stood rolls up and away, and the new one rolls in under it.
            ZStack {
                if facts.rolls {
                    Text("\(facts.before)").opacity(shown * (1 - roll)).offset(y: -roll * 70 * scale)
                }
                Text("\(facts.after)")
                    .opacity(facts.rolls ? roll : shown)
                    .offset(y: facts.rolls ? (1 - roll) * 70 * scale : 0)
            }
            .font(.display(92 * scale, weight: .heavy).monospacedDigit())
            .foregroundStyle(palette.deepInk.color)
            .frame(width: 390 * scale, height: 124 * scale)
            .clipped()
            .position(at(195, 583))
            VStack(spacing: 6 * scale) {
                Text("DAY STREAK").font(.display(type(13), weight: .bold)).tracking(2 * scale)
                    .foregroundStyle(palette.hardware.color)
                Text(Lexicon.streak.arabic).font(.system(size: type(16), weight: .medium))
                    .foregroundStyle(palette.deepInk.alpha(0.75).color)
            }
            .opacity(Loom.progress(t, Loom.streak + 300, Loom.streak + 650))
            .position(at(195, 662))
        }
    }

    /// The loom: bare warp from beam to beam, the cloth woven over it as the shuttle passes, then the cloth alone,
    /// giving a little as it closes and settling to its resting size.
    private nonisolated static func drawLoom(_ facts: Facts, t: Double, in context: inout GraphicsContext,
                                             palette: Palette) {
        let rows = Double(facts.rows), columns = Double(SaduWeave.columns)
        let thread = Loom.threads(rows: facts.rows)
        let length = rows * thread.weaving, height = columns * thread.weaving
        let x0 = (390 - length) / 2, y0 = 180.0
        let weaving = Loom.progress(t, Loom.weaveStart, Loom.weaveEnd)
        let picks = Loom.woven(at: t, rows: facts.rows)
        let woven = Int(picks.rounded(.down)), part = picks - Double(woven)
        let settle = Loom.easeInOut(Loom.progress(t, Loom.thudEnd, Loom.settleEnd))
        let resting = Loom.lerp(thread.weaving, thread.resting, settle)
        let clothX = (390 - rows * resting) / 2, clothY = Loom.lerp(y0, 176, settle)
        if weaving < 1 {
            let warp = Int(((length + 22) / thread.weaving).rounded())
            SaduCloth.draw(.warp, picks: warp, at: CGPoint(x: x0, y: y0), thread: thread.weaving, in: &context,
                           palette: palette, onDark: true)
        }
        var cloth = context
        let give = 1 + 0.035 * sin(.pi * Loom.progress(t, Loom.weaveEnd, Loom.thudEnd))
        let middle = CGPoint(x: clothX + rows * resting / 2, y: clothY + columns * resting / 2)
        cloth.translateBy(x: middle.x, y: middle.y)
        cloth.scaleBy(x: give, y: give)
        cloth.translateBy(x: -middle.x, y: -middle.y)
        SaduCloth.draw(.session(facts.motif), picks: facts.rows, woven: weaving < 1 ? woven : facts.rows,
                       at: CGPoint(x: clothX, y: clothY), thread: resting, in: &cloth, palette: palette,
                       antialiased: false)
        guard weaving < 1 else { return }
        let gold = GraphicsContext.Shading.color(palette.hardware.color)
        context.fill(Path(CGRect(x: x0 - 6, y: y0 - 4, width: 3, height: height + 8)), with: gold)
        guard weaving > 0 else { return }
        // The beater at the fell of the cloth, and the shuttle crossing the warp, one way on one pick and back on the
        // next.
        let fell = x0 + Double(woven) * thread.weaving
        let across = woven.isMultiple(of: 2) ? part : 1 - part
        let shuttle = y0 - 10 + across * (height + 20)
        context.fill(Path(CGRect(x: fell - 1, y: y0 - 6, width: 2, height: height + 12)), with: gold)
        context.fill(Path(ellipseIn: CGRect(x: fell - 5, y: shuttle - 17, width: 10, height: 34)), with: gold)
        context.fill(Path(CGRect(x: fell - 0.75, y: shuttle - 9, width: 1.5, height: 18)),
                     with: .color(palette.ctaFill.color))
    }

    /// Once the new streak has landed: a gold ring opening out from around the number, and cross-stitches thrown
    /// clear of the ring. The ring starts clear of the figures, so nothing crosses them.
    private nonisolated static func drawBurst(_ facts: Facts, t: Double, in context: inout GraphicsContext,
                                              palette: Palette) {
        let burst = Loom.progress(t, Loom.landed, Loom.landed + 400)
        guard facts.rolls, burst > 0, burst < 1 else { return }
        let out = Loom.easeOut(burst), centre = CGPoint(x: 195, y: 583)
        // An ellipse round the figures: their width, and their height of about 66 points at 92.
        let figures = context.resolve(Text("\(facts.after)").font(.display(92, weight: .heavy).monospacedDigit()))
            .measure(in: CGSize(width: 390, height: 200))
        // It opens wide but barely deepens: the figures' foot is at 616 and the streak's label starts at 639.
        let across = figures.width / 2 + 16 + 40 * out, up = 33 + 8 + 10 * out
        context.stroke(Path(ellipseIn: CGRect(x: centre.x - across, y: centre.y - up, width: across * 2, height: up * 2)),
                       with: .color(palette.hardware.alpha(1 - burst).color), lineWidth: 2)
        for index in 0..<8 {
            let angle = Double(index) * .pi / 4 + .pi / 8, reach = 10 + 40 * out
            let point = CGPoint(x: centre.x + cos(angle) * (across + reach),
                                y: centre.y + sin(angle) * min(up + reach, 50))
            var cross = Path()
            cross.move(to: CGPoint(x: point.x - 3, y: point.y - 3))
            cross.addLine(to: CGPoint(x: point.x + 3, y: point.y + 3))
            cross.move(to: CGPoint(x: point.x + 3, y: point.y - 3))
            cross.addLine(to: CGPoint(x: point.x - 3, y: point.y + 3))
            let ink = index.isMultiple(of: 2) ? palette.hardware : palette.deepInk
            context.stroke(cross, with: .color(ink.alpha(1 - burst).color), lineWidth: 1.8)
        }
    }

    private func proceed(_ t: Double) -> some View {
        let shown = Loom.progress(t, Loom.proceed, Loom.proceed + 350)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            Haptics.tick()
            onContinue()
        } label: {
            Text("CONTINUE")
                .font(.display(13, weight: .bold)).tracking(1.4)
                .foregroundStyle(palette.ctaInk.color)
                .frame(maxWidth: .infinity, minHeight: 54)
                .raised(shape, fill: palette.ctaFill, palette: palette)
                .talliTopped(shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows the session summary")
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .opacity(shown)
        .offset(y: (1 - Loom.easeOut(shown)) * 12)
        .allowsHitTesting(shown > 0.5)
        .accessibilityHidden(shown == 0)
    }
}
