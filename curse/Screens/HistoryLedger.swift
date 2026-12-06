import SwiftUI
import UniformTypeIdentifiers

/// History: one week at a time. A day strip, the week's totals and its sessions woven as a sadu runner (one length
/// of cloth per session, bare warp above it for what is not trained yet), then six-week cadence and JSON / CSV
/// export and import. The calendar button opens a month sheet for jumping to any past day.
struct HistoryLedger: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @AppStorage("unit") private var unit: WeightUnit = .kg

    @State private var weekOffset = 0
    /// Day key of the day the list is filtered to; nil shows the whole week.
    @State private var selectedDay: String?
    @State private var expanded: Set<String> = []
    @State private var exportDoc: ExportDocument?
    @State private var importing = false
    @State private var message: String?
    @State private var pendingDelete: WorkoutSession?
    @State private var showingCalendar = false
    /// Day picked in the month sheet, applied once the week has changed to the one containing it.
    @State private var pendingDay: String?

    @Environment(\.displayScale) private var displayScale

    private let calendar = Calendar.training
    private let weeklyTarget = 3

    var body: some View {
        let weekDate = WeekStepper.date(offset: weekOffset, calendar: calendar)
        let days = WeekStepper.days(inWeekOf: weekDate, calendar: calendar)
        let weekSessions = Analytics.sessions(store.data.sessions, inWeekContaining: weekDate, calendar: calendar)
        let shown = weekSessions.reversed().filter { session in
            guard let selectedDay, let date = session.date else { return selectedDay == nil }
            return DayKey.string(date, calendar: calendar) == selectedDay
        }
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
                WeekStepper(offset: $weekOffset, calendar: calendar)
                dayStrip(days, sessions: weekSessions).padding(.top, 10)
                weekTotals(weekSessions, weekDate: weekDate).padding(.top, 14)
                HStack(alignment: .top) {
                    BiLabel(.sessions)
                    Spacer()
                    if selectedDay != nil {
                        Button("Whole week") { selectedDay = nil; Haptics.tick() }
                            .buttonStyle(SoftPillStyle(compact: true))
                    }
                }
                .frame(minHeight: 44, alignment: .top)
                .padding(.top, 20)
                .padding(.bottom, 6)
                // This week, unfiltered, is still on the loom: bare warp sits above the cloth woven so far.
                if weekOffset == 0 && selectedDay == nil {
                    loomRow(trainedToday: weekSessions.contains { session in
                        session.date.map { DayKey.string($0, calendar: calendar) } == DayKey.string(Date(), calendar: calendar)
                    })
                }
                ForEach(shown) { session in
                    row(session)
                }
                if shown.isEmpty {
                    Hairline()
                    Text(selectedDay == nil ? "No sessions this week." : "No session on this day.")
                        .font(.system(size: 15)).foregroundStyle(palette.inkMuted.color)
                        .padding(.vertical, 18)
                } else {
                    SaduCloth(piece: .finish)
                        .frame(height: SaduMetrics.height(rows: SaduWeave.finishRows, displayScale: displayScale))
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
        .onChange(of: weekOffset) { _, _ in
            selectedDay = pendingDay
            pendingDay = nil
        }
        .sheet(isPresented: $showingCalendar) {
            MonthCalendar(trainedDays: Set(store.data.sessions.compactMap { $0.date.map { DayKey.string($0, calendar: calendar) } }),
                          calendar: calendar) { day in
                let key = DayKey.string(day, calendar: calendar)
                let offset = WeekStepper.offset(of: day, calendar: calendar)
                if offset == weekOffset {
                    selectedDay = key
                } else {
                    pendingDay = key
                    weekOffset = offset
                }
            }
        }
        .mask { Rectangle().ignoresSafeArea(edges: .bottom) }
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
            store.deleteSession(id: session.id)
        }
    }

    /// Seven day cells: weekday, date and a stitch when trained. Tap a trained or empty day to filter the list.
    private func dayStrip(_ days: [Date], sessions: [WorkoutSession]) -> some View {
        let trained = Set(sessions.compactMap { $0.date.map { DayKey.string($0, calendar: calendar) } })
        let todayKey = DayKey.string(Date(), calendar: calendar)
        return HStack(spacing: 6) {
            ForEach(days, id: \.self) { day in
                let key = DayKey.string(day, calendar: calendar)
                let isSelected = selectedDay == key
                let isTrained = trained.contains(key)
                Button {
                    selectedDay = isSelected ? nil : key
                    Haptics.tick()
                } label: {
                    VStack(spacing: 5) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.inkMuted.color)
                        Text(day.formatted(.dateTime.day()))
                            .font(.display(14, weight: key == todayKey ? .heavy : .semibold).monospacedDigit())
                            .foregroundStyle(palette.inkPrimary.color)
                        // Every stitch worked on a trained day; the rim alone otherwise, gold for today.
                        TatreezStarMark(tone: isTrained ? palette.pigment(at: 0)
                                            : (key == todayKey ? palette.hardware : palette.inkMuted.alpha(0.55)),
                                        filled: isTrained, size: 20)
                    }
                    // Text sits high in its line, so the star takes a little more room below than the weekday above.
                    .padding(.bottom, 3)
                    .frame(maxWidth: .infinity, minHeight: 75)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill((isSelected ? palette.tile : palette.canvas).color)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder((isSelected ? palette.accent : (key == todayKey ? palette.hardware : palette.inkMuted.alpha(0.25))).color,
                                          lineWidth: isSelected ? 1.5 : 1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .accessibilityValue((isTrained ? "trained" : "no session") + (key == todayKey ? ", today" : ""))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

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
        let streak = Analytics.streak(sessions: store.data.sessions, target: weeklyTarget, now: Date(), calendar: calendar)
        return CadenceModule(grid: grid, streakWeeks: streak, trainedDays: grid.joined().filter { $0 }.count)
    }

    /// Gap between the runner and the labels beside it.
    private let runnerGap: CGFloat = 12

    /// Bare warp at the head of the runner. Until today is trained it is long and says so.
    private func loomRow(trainedToday: Bool) -> some View {
        HStack(alignment: .center, spacing: runnerGap) {
            SaduCloth(piece: .warp).frame(height: trainedToday ? 16 : 44)
            if !trainedToday {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TODAY").font(.display(12, weight: .semibold)).tracking(1)
                        .foregroundStyle(palette.accent.color)
                    Text("Not woven yet").font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.inkMuted.color)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// One session: its length of cloth on the left, as long as its sets, and what it was in the margin. Tapping
    /// opens the sets; the cloth lengthens to run beside them.
    private func row(_ session: WorkoutSession) -> some View {
        let isOpen = expanded.contains(session.id)
        let motif = SaduWeave.motif(for: session, exercises: store.data.exercises)
        let woven = SaduMetrics.height(rows: SaduWeave.rows(forSets: session.setCount), displayScale: displayScale)
        return Button {
            if isOpen { expanded.remove(session.id) } else { expanded.insert(session.id) }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(session.date?.formatted(.dateTime.weekday(.abbreviated).day(.twoDigits)) ?? "—")
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                    Spacer(minLength: 4)
                    Text(Fmt.duration(session.durationSec)).font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(palette.inkMuted.color)
                }
                Text(session.splitName).font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.accent.color)
                    .lineLimit(2).minimumScaleFactor(0.75)
                    .multilineTextAlignment(.leading)
                Text(Fmt.count(session.setCount, "set")).font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(palette.inkMuted.color)
                if isOpen {
                    details(session).padding(.top, 8)
                }
            }
            .foregroundStyle(palette.inkPrimary.color)
            .padding(.top, 6)
            .padding(.bottom, 10)
            .padding(.leading, SaduMetrics.width(displayScale: displayScale) + runnerGap)
            .frame(maxWidth: .infinity, minHeight: woven, alignment: .topLeading)
            .background(alignment: .topLeading) { SaduCloth(piece: .session(motif)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(isOpen ? "Collapses details" : "Shows sets")
        .contextMenu {
            Button("Delete session", systemImage: "trash", role: .destructive) { pendingDelete = session }
        }
    }

    private func details(_ session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(session.contextTag.rawValue.uppercased())
                .font(.system(size: 11, weight: .semibold)).tracking(0.8)
                .foregroundStyle(palette.inkMuted.color)
            ForEach(Array(session.exercises.enumerated()), id: \.offset) { _, logged in
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.exercise(logged.exerciseId)?.name ?? logged.exerciseId)
                        .font(.system(size: 14, weight: .semibold))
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
