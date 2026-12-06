import SwiftUI
import UniformTypeIdentifiers

/// History: every session woven into one sadu runner that lies along the screen and scrolls sideways through time,
/// oldest first: a length of cloth per session, a plain band for each day without one, a twill seam between weeks and
/// bare warp for today (see `ClothLayout`). It opens on this week. The week stepper and totals follow the week in the
/// middle of the cloth, and stepping scrolls it. Tapping a session opens its sets under the cloth. Then six-week
/// cadence and JSON / CSV export and import. The calendar button opens a month sheet for jumping to any past day.
struct HistoryLedger: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale
    @AppStorage("unit") private var unit: WeightUnit = .kg

    /// First day of the week (or gap) in the middle of the cloth; nil until the cloth is scrolled, which is this week.
    @State private var centredWeek: Date?
    /// Width of the window onto the cloth. The first and current weeks are woven at least half as long, so either can
    /// be brought to its middle.
    @State private var viewport: CGFloat = 0
    /// The session whose sets are open under the cloth.
    @State private var openSession: String?
    @State private var exportDoc: ExportDocument?
    @State private var importing = false
    @State private var message: String?
    @State private var pendingDelete: WorkoutSession?
    @State private var showingCalendar = false

    private let calendar = Calendar.training
    private let weeklyTarget = 3
    /// Room before the cloth's start and after its end.
    private let inset: CGFloat = 16

    var body: some View {
        let thread = SaduMetrics.thread(displayScale: displayScale)
        // The middle of the window lies half its width in; the inset and a few picks to spare make up the rest.
        let half = Int(((viewport / 2 - inset) / thread).rounded(.up)) + 3
        let cloth = ClothLayout(sessions: store.data.sessions, now: Date(), calendar: calendar, weeksAtLeast: half)
        let shown = cloth.week(containing: centredWeek ?? Date(), calendar: calendar).map { cloth.weeks[$0] }
        let week = shown?.start ?? Date()
        let weekSessions = Analytics.sessions(store.data.sessions, inWeekContaining: week, calendar: calendar)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BiLabel(.history, style: .title, size: 26, alignment: .center)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topTrailing) {
                        Button { showingCalendar = true; Haptics.tick() } label: {
                            Image(systemName: "calendar").font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(palette.inkPrimary.color)
                                .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Month calendar")
                        .accessibilityHint("Jump to any past day")
                    }
                ScriptDivider().padding(.vertical, 14)
                WeekStepper(offset: Binding(get: { WeekStepper.offset(of: week, calendar: calendar) },
                                            set: { step(to: $0, from: shown, in: cloth) }),
                            calendar: calendar,
                            earliest: cloth.weeks.first.map { WeekStepper.offset(of: $0.start, calendar: calendar) })
                weekTotals(weekSessions, weekDate: week).padding(.top, 10)
                BiLabel(.sessions).padding(.top, 20).padding(.bottom, 8)
                runner(cloth, thread: thread)
                    .padding(.horizontal, -16)
                if let id = openSession, let session = store.data.sessions.first(where: { $0.id == id }) {
                    details(session).padding(.top, 6)
                } else if store.data.sessions.isEmpty {
                    Text("Every session you finish is woven in here.")
                        .font(.system(size: 15)).foregroundStyle(palette.inkMuted.color)
                        .padding(.top, 2)
                }
                ScriptDivider().padding(.top, 24)
                cadenceTile.padding(.top, 24)
                HStack(spacing: 8) {
                    Button("Export JSON") { export(json: true) }.buttonStyle(SoftPillStyle(compact: true))
                    Button("Export CSV") { export(json: false) }.buttonStyle(SoftPillStyle(compact: true))
                    Spacer()
                    Button("Import") { importing = true }.buttonStyle(SoftPillStyle(compact: true))
                }
                .padding(.top, 24)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showingCalendar) {
            MonthCalendar(trainedDays: Set(store.data.sessions.compactMap { $0.date.map { DayKey.string($0, calendar: calendar) } }),
                          calendar: calendar) { day in
                jump(to: day, in: cloth)
            }
        }
        .background(palette.canvas.color.ignoresSafeArea())
        .fileExporter(isPresented: Binding(get: { exportDoc != nil }, set: { if !$0 { exportDoc = nil } }),
                      document: exportDoc, contentType: exportDoc?.contentType ?? .json,
                      defaultFilename: exportDoc?.filename) { result in
            if case .failure(let error) = result { message = "Export failed: \(error.localizedDescription)" }
            exportDoc = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .commaSeparatedText]) { result in
            handleImport(result)
        }
        .noticeSheet("History", message: $message)
        .confirmSheet("Delete this session?", message: "This can't be undone. Export first if you want a copy.",
                      item: $pendingDelete, confirm: { _ in "Delete session" }) { session in
            if openSession == session.id { openSession = nil }
            store.deleteSession(id: session.id)
        }
    }

    // MARK: The cloth

    /// The runner, a week to each stop of the scroll. It opens at its end, on today.
    private func runner(_ cloth: ClothLayout, thread: CGFloat) -> some View {
        let sessions = Dictionary(store.data.sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(cloth.weeks) { week in
                    VStack(alignment: .leading, spacing: 6) {
                        weekLabel(week, length: CGFloat(week.span.count) * thread)
                        HStack(alignment: .top, spacing: 0) {
                            ForEach(cloth.pieces.filter { week.span.contains($0.start) }) { piece in
                                self.piece(piece, session: sessionID(piece).flatMap { sessions[$0] }, thread: thread)
                            }
                        }
                    }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, inset)
        }
        .scrollIndicators(.hidden)
        .scrollPosition(id: $centredWeek, anchor: .center)
        .defaultScrollAnchor(.trailing, for: .initialOffset)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewport = $0 }
    }

    private func sessionID(_ piece: ClothLayout.Piece) -> String? {
        if case .session(let id, _) = piece.kind { id } else { nil }
    }

    /// The week's dates over its cloth, or how long a gap lasted. The label holds to the leading edge while its week
    /// runs on past it, and leaves with the week's end.
    private func weekLabel(_ week: ClothLayout.Week, length: CGFloat) -> some View {
        let text: String = {
            guard week.count == 1 else { return "\(week.count) WEEKS OFF" }
            let last = calendar.date(byAdding: .day, value: 6, to: week.start) ?? week.start
            return (week.start..<last).formatted(Date.IntervalFormatStyle().day().month(.abbreviated)).uppercased()
        }()
        let inset = inset
        return Text(text)
            .font(.display(11, weight: .bold).monospacedDigit()).tracking(0.8)
            .foregroundStyle(palette.inkMuted.color)
            .lineLimit(1)
            .fixedSize()
            .visualEffect { content, proxy in
                let minX = proxy.frame(in: .scrollView(axis: .horizontal)).minX
                return content.offset(x: min(max(0, inset - minX), max(0, length - proxy.size.width - 8)))
            }
            .padding(.leading, 2)
            .frame(width: length, alignment: .leading)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func piece(_ piece: ClothLayout.Piece, session: WorkoutSession?, thread: CGFloat) -> some View {
        let length = CGFloat(piece.length) * thread
        switch piece.kind {
        case .session:
            if let session {
                sessionPiece(session, length: length)
            } else {
                // A session whose record can't be found keeps its length of cloth, woven in grain as one with no
                // muscles to go by.
                SaduCloth(piece: .session(.grain)).frame(width: length)
            }
        case .rest:
            SaduCloth(piece: .rest).frame(width: length)
        case .gap:
            SaduCloth(piece: .gap).frame(width: length)
        case .seam:
            SaduCloth(piece: .finish).frame(width: length)
        case .lead:
            SaduCloth(piece: .lead).frame(width: length)
        case .warp(let trainedToday):
            VStack(alignment: .leading, spacing: 0) {
                SaduCloth(piece: .warp).frame(width: length)
                if !trainedToday {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("TODAY").font(.display(11, weight: .bold)).tracking(0.6)
                            .foregroundStyle(palette.accent.color)
                        Text("Not woven yet").font(.system(size: 13, weight: .medium))
                            .foregroundStyle(palette.inkMuted.color)
                    }
                    .padding(.top, 8)
                    .padding(.leading, 2)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// One session: its length of cloth, as long as its sets, and what it was under it. Tapping opens its sets under
    /// the cloth.
    private func sessionPiece(_ session: WorkoutSession, length: CGFloat) -> some View {
        let isOpen = openSession == session.id
        let day = session.date?.formatted(.dateTime.weekday(.abbreviated).day(.twoDigits)).uppercased() ?? "—"
        return Button {
            withAnimation(.snappy(duration: 0.25)) { openSession = isOpen ? nil : session.id }
            Haptics.tick()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                SaduCloth(piece: .session(SaduWeave.motif(for: session, exercises: store.data.exercises)))
                    .frame(width: length)
                // The open session is underlined, so it is plain which cloth the sets below belong to.
                Rectangle().fill((isOpen ? palette.accent : palette.accent.alpha(0)).color)
                    .frame(width: length, height: 3)
                // Like the week's label, the caption holds to the leading edge while its cloth runs on past it.
                let inset = inset
                VStack(alignment: .leading, spacing: 1) {
                    Text(day).font(.display(11, weight: .bold).monospacedDigit()).tracking(0.6)
                        .foregroundStyle(palette.inkMuted.color)
                    Text(session.splitName).font(.system(size: 14, weight: isOpen ? .bold : .semibold))
                        .foregroundStyle(palette.accent.color)
                    Text(Fmt.count(session.setCount, "set")).font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(palette.inkMuted.color)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .visualEffect { content, proxy in
                    let minX = proxy.frame(in: .scrollView(axis: .horizontal)).minX
                    return content.offset(x: min(max(0, inset - minX), max(0, length - proxy.size.width - 8)))
                }
                .padding(.top, 5)
                .padding(.leading, 2)
                .frame(width: max(0, length - 6), alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([session.date?.formatted(.dateTime.weekday(.wide).day().month(.wide)) ?? "Undated",
                             session.splitName, Fmt.count(session.setCount, "set")].joined(separator: ", "))
        .accessibilityHint(isOpen ? "Hides its sets" : "Shows its sets")
        .accessibilityAddTraits(isOpen ? .isSelected : [])
        .contextMenu {
            Button("Delete session", systemImage: "trash", role: .destructive) { pendingDelete = session }
        }
    }

    /// Steps to the week the stepper asks for. A gap is one step, however many weeks it holds.
    private func step(to offset: Int, from shown: ClothLayout.Week?, in cloth: ClothLayout) {
        let date = WeekStepper.date(offset: offset, calendar: calendar)
        guard var index = cloth.week(containing: date, calendar: calendar) else { return }
        if let shown, cloth.weeks[index] == shown, let current = cloth.weeks.firstIndex(of: shown) {
            index = min(max(0, current + (date < shown.start ? -1 : 1)), cloth.weeks.count - 1)
        }
        withAnimation(.smooth(duration: 0.45)) { centredWeek = cloth.weeks[index].start }
    }

    /// Brings the week of a day picked in the month sheet to the middle, with its first session open.
    private func jump(to day: Date, in cloth: ClothLayout) {
        guard let index = cloth.week(containing: day, calendar: calendar) else { return }
        let piece = cloth.piece(on: day, calendar: calendar)
        withAnimation(.smooth(duration: 0.45)) {
            centredWeek = cloth.weeks[index].start
            openSession = piece.flatMap(sessionID)
        }
    }

    // MARK: Week and session details

    private func weekTotals(_ sessions: [WorkoutSession], weekDate: Date) -> some View {
        let sets = sessions.reduce(0) { $0 + $1.setCount }
        let tonnage = Analytics.weeklyTonnage(sessions: sessions, weekContaining: weekDate, unit: unit, calendar: calendar)
        return HStack(spacing: 0) {
            total("\(sessions.count)", sessions.count == 1 ? "SESSION" : "SESSIONS")
            Rectangle().fill(palette.deepInk.alpha(0.25).color).frame(width: 1, height: 34)
            total("\(sets)", sets == 1 ? "SET" : "SETS")
            Rectangle().fill(palette.deepInk.alpha(0.25).color).frame(width: 1, height: 34)
            total(Int(tonnage.rounded()).formatted(), "VOLUME · \(unit.rawValue.uppercased())")
        }
        .netHemmedDeepCard(palette, padding: 12)
    }

    private func total(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.display(18, weight: .bold).monospacedDigit()).foregroundStyle(palette.deepInk.color)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(caption).font(.display(11, weight: .semibold)).tracking(0.9)
                .foregroundStyle(palette.hardware.color)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var cadenceTile: some View {
        let grid = Analytics.cadence(sessions: store.data.sessions, weeks: 6, endingOn: Date(), calendar: calendar)
        let streak = Analytics.dayStreak(sessions: store.data.sessions, target: weeklyTarget, now: Date(), calendar: calendar)
        return CadenceModule(grid: grid, streakDays: streak, trainedDays: grid.joined().filter { $0 }.count)
    }

    /// The open session's sets, under the cloth.
    private func details(_ session: WorkoutSession) -> some View {
        let when = session.date?.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) ?? "Undated"
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    MicroLabel([when, Fmt.duration(session.durationSec), session.contextTag.rawValue]
                        .joined(separator: " · ").uppercased())
                    Text(session.splitName).font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(palette.accent.color)
                        .lineLimit(2).minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                Button {
                    withAnimation(.snappy(duration: 0.25)) { openSession = nil }
                    Haptics.tick()
                } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.inkMuted.color)
                        .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, -12)
                .padding(.trailing, -12)
                .accessibilityLabel("Close")
            }
            ForEach(Array(session.exercises.enumerated()), id: \.offset) { _, logged in
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.exercise(logged.exerciseId)?.name ?? logged.exerciseId)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary.color)
                    Text(WorkoutEngine.slots(logged.sets).map { slot in
                        let reps = slot.repsRight.map { "\(slot.reps)|\($0)" } ?? "\(slot.reps)"
                        return "\(Fmt.weight(slot.weight))×\(reps)"
                    }.joined(separator: "  ·  "))
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(palette.inkMuted.color)
                    .multilineTextAlignment(.leading)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .hemmedTile(palette, accent: .teeth)
        .contextMenu {
            Button("Delete session", systemImage: "trash", role: .destructive) { pendingDelete = session }
        }
    }

    private func export(json: Bool) {
        let stamp = DayKey.string(Date(), calendar: .training)
        if json {
            do {
                exportDoc = ExportDocument(data: try store.exportJSON(), contentType: .json, filename: "elixir-\(stamp).json")
            } catch {
                message = "Export failed: \(error.localizedDescription)"
            }
        } else {
            exportDoc = ExportDocument(data: store.exportCSV(), contentType: .commaSeparatedText, filename: "elixir-\(stamp).csv")
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            message = "Import failed: \(error.localizedDescription)"
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let bytes: Data
            do { bytes = try Data(contentsOf: url) } catch {
                message = "Import failed: \(error.localizedDescription)"
                return
            }
            let isCSV = UTType(filenameExtension: url.pathExtension)?.conforms(to: .commaSeparatedText) ?? false
            do {
                let report = try store.importFile(bytes, isCSV: isCSV)
                message = "Imported \(report.sessionsAdded) session\(report.sessionsAdded == 1 ? "" : "s")"
                    + (report.exercisesAdded > 0 ? " and \(report.exercisesAdded) exercise\(report.exercisesAdded == 1 ? "" : "s")" : "")
                    + (report.sessionsSkipped > 0 ? ". Skipped \(report.sessionsSkipped) already in the ledger." : ".")
            } catch {
                message = error.errorDescription ?? "Import failed."
            }
        }
    }
}

struct ExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json, .commaSeparatedText]
    let data: Data
    let contentType: UTType
    let filename: String

    init(data: Data, contentType: UTType, filename: String) {
        self.data = data
        self.contentType = contentType
        self.filename = filename
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
        contentType = configuration.contentType
        filename = "elixir"
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
