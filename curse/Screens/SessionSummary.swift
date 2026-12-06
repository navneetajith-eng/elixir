import SwiftUI

/// Finish screen, shown once after a session is saved: totals, any new bests, what was done, and today's
/// bodyweight. Done returns to the tabs.
struct SessionSummary: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("unit") private var unit: WeightUnit = .kg
    let session: WorkoutSession

    @State private var loggingWeight = false
    /// When the New best card was first shown: its records rise in, a gold shine crosses the weights and the ribbon
    /// at its foot is plaited. Nil with Reduce Motion, so the card rests as it is.
    @State private var celebrated: Date?
    @State private var recordsShown = false

    private let calendar = Calendar.training

    var body: some View {
        let records = Analytics.records(in: session, among: store.data.sessions)
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    BiLabel(.session, style: .title, size: 26, alignment: .center)
                    Text("SAVED · \(session.splitName.uppercased())"
                         + (session.mode.map { $0 == .normal ? "" : " · \($0.title.uppercased())" } ?? ""))
                        .font(.display(11, weight: .semibold)).tracking(1.4)
                        .foregroundStyle(palette.inkMuted.color)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                LogoBorder()
                totals
                if !records.isEmpty { recordsTile(records) }
                exercisesTile
                if let preset = store.data.splits.first(where: { $0.name == session.splitName }) {
                    let extras = session.exercises.map(\.exerciseId).filter { !preset.exerciseIds.contains($0) }
                    if !extras.isEmpty { learnTile(preset: preset, extras: extras) }
                }
                StripeBand()
                weightTile
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .background(palette.canvas.color.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                Haptics.tick()
                store.justFinished = nil
            } label: {
                Text("DONE")
                    .font(.display(13, weight: .bold)).tracking(1.2)
                    .foregroundStyle(palette.ctaInk.color)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .raised(RoundedRectangle(cornerRadius: 16, style: .continuous), fill: palette.ctaFill, palette: palette)
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Returns to Home")
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 10)
            .background(palette.canvas.color)
        }
        .sheet(isPresented: $loggingWeight) {
            NumericKeypad(title: "Body weight", unitLabel: unit.rawValue,
                          initial: store.bodyEntriesNewestFirst.first.map { $0.weight(in: unit) } ?? (unit == .kg ? 75 : 165),
                          allowsDecimal: true, range: 20...(BodyEntry.maxWeight[unit] ?? 400)) { value in
                if store.logBodyWeight(value, unit: unit) { Haptics.done() }
            }
        }
    }

    // MARK: Totals

    private var totals: some View {
        let tonnage = Analytics.tonnage(of: session, unit: unit)
        return HStack(spacing: 0) {
            total(Fmt.duration(session.durationSec), "TIME")
            divider
            total("\(session.setCount)", session.setCount == 1 ? "SET" : "SETS")
            divider
            total(Int(tonnage.rounded()).formatted(), "VOLUME · \(unit.rawValue.uppercased())")
        }
        .framedTile(palette, padding: 12)
    }

    private var divider: some View {
        Rectangle().fill(palette.inkMuted.alpha(0.3).color).frame(width: 1, height: 34)
    }

    private func total(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.display(18, weight: .bold).monospacedDigit()).foregroundStyle(palette.inkPrimary.color)
                .lineLimit(1).minimumScaleFactor(0.6)
            MicroLabel(caption)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Records

    private func recordsTile(_ records: [SessionRecord]) -> some View {
        let ink = palette.ctaInk
        // Inside the card's gold rule, 4 pt in from its edge.
        let rule: CGFloat = 5
        return VStack(alignment: .leading, spacing: 10) {
            Text(records.count == 1 ? "NEW BEST" : "\(records.count) NEW BESTS")
                .font(.display(11, weight: .semibold)).tracking(1.6)
                .foregroundStyle(ink.alpha(0.85).color)
                .accessibilityAddTraits(.isHeader)
            ForEach(records) { record in
                HStack(alignment: .firstTextBaseline) {
                    Text(store.exercise(record.exerciseId)?.name ?? "Exercise")
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    GoldShine(start: celebrated) {
                        Text("\(Fmt.weight(record.weight)) \(record.unit.rawValue) × \(record.reps)")
                            .font(.display(15, weight: .bold).monospacedDigit())
                    }
                }
                .foregroundStyle(ink.color)
                .accessibilityElement(children: .combine)
            }
        }
        .opacity(recordsShown ? 1 : 0)
        .offset(y: recordsShown ? 0 : 10)
        // Room for the plaited ribbon, clear of the last record.
        .padding(.bottom, PlaitedRibbon.height - PlaitedRibbon.headroom)
        .heroCard(palette)
        .overlay(alignment: .bottom) {
            PlaitedRibbon(start: celebrated)
                .padding(.horizontal, rule)
                .padding(.bottom, rule + 2)
        }
        .onAppear {
            guard !recordsShown else { return }
            if reduceMotion {
                recordsShown = true
                return
            }
            celebrated = .now
            withAnimation(.timingCurve(0.2, 0.7, 0.1, 1, duration: 0.7)) { recordsShown = true }
        }
        .task {
            // The one moment allowed to celebrate: success as the records settle.
            do {
                try await Task.sleep(for: .milliseconds(700))
            } catch {
                return
            }
            Haptics.done()
        }
    }

    // MARK: Exercises

    private var exercisesTile: some View {
        VStack(alignment: .leading, spacing: 0) {
            BiLabel(.exercises).padding(.bottom, 8)
            ForEach(Array(session.exercises.enumerated()), id: \.offset) { _, logged in
                let slots = WorkoutEngine.slots(logged.sets)
                Hairline()
                HStack {
                    Text(store.exercise(logged.exerciseId)?.name ?? "Exercise")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary.color)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    Text(top(slots))
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(palette.inkMuted.color)
                        .lineLimit(1)
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
            }
        }
        .framedTile(palette, padding: 14)
    }

    /// "3 sets · top 90 kg × 8": the heaviest set, most reps breaking ties.
    private func top(_ slots: [SetSlot]) -> String {
        let count = Fmt.count(slots.count, "set")
        guard let best = slots.max(by: { ($0.weight, $0.reps) < ($1.weight, $1.reps) }) else { return count }
        return "\(count) · top \(Fmt.weight(best.weight)) \(best.unit.rawValue) × \(best.reps)"
    }

    // MARK: Routine

    /// Exercises done today that the preset doesn't have yet, each with a one-tap way to make it part of the day.
    private func learnTile(preset: SplitTemplate, extras: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("ADD TO \(preset.name.uppercased())?")
                .font(.display(13, weight: .bold)).tracking(1.4)
                .foregroundStyle(palette.inkPrimary.color)
                .accessibilityAddTraits(.isHeader)
            Text("You did these today and they aren't in the preset.")
                .font(.system(size: 13)).foregroundStyle(palette.inkMuted.color)
                .padding(.top, 2).padding(.bottom, 8)
            ForEach(extras, id: \.self) { id in
                Hairline()
                HStack {
                    Text(store.exercise(id)?.name ?? "Exercise")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary.color)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    Button { store.addToPreset(name: preset.name, exerciseId: id); Haptics.tick() } label: {
                        Label("Add", systemImage: "plus")
                    }
                    .buttonStyle(SoftPillStyle(compact: true))
                    .accessibilityLabel("Add \(store.exercise(id)?.name ?? "exercise") to \(preset.name)")
                }
                .frame(minHeight: 48)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .framedTile(palette, padding: 14)
    }

    // MARK: Bodyweight

    private var weightTile: some View {
        let todayKey = DayKey.string(Date(), calendar: calendar)
        let today = store.bodyEntriesNewestFirst.first { entry in
            entry.date.map { DayKey.string($0, calendar: calendar) == todayKey } ?? false
        }
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                BiLabel(.bodyWeight)
                if let today {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Fmt.weight(today.weight(in: unit))).font(.display(28, weight: .bold).monospacedDigit())
                        Text(unit.rawValue).font(.display(13, weight: .semibold))
                    }
                    .foregroundStyle(palette.inkPrimary.color)
                    .accessibilityElement(children: .combine)
                } else {
                    Text("Not logged today").font(.system(size: 14)).foregroundStyle(palette.inkMuted.color)
                }
            }
            Spacer(minLength: 8)
            Button { loggingWeight = true } label: {
                Label(today == nil ? "Log" : "Change", systemImage: today == nil ? "plus" : "pencil")
            }
            .buttonStyle(SoftPillStyle(selected: today == nil, compact: true))
            .accessibilityLabel(today == nil ? "Log body weight" : "Change today's body weight")
        }
        .framedTile(palette)
    }
}
