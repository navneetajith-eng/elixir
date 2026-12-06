import SwiftUI

/// Month sheet for History: one cell per day with a stitch on trained days. Tapping a day hands it back and closes.
struct MonthCalendar: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    /// Day keys (`DayKey.string`) that have at least one session.
    let trainedDays: Set<String>
    var calendar: Calendar = .training
    let onPick: (Date) -> Void

    /// 0 is the current month; negative values are past months.
    @State private var monthOffset = 0

    var body: some View {
        let now = Date()
        let monthDate = calendar.date(byAdding: .month, value: monthOffset, to: now) ?? now
        let grid = Analytics.monthGrid(containing: monthDate, calendar: calendar)
        let todayKey = DayKey.string(now, calendar: calendar)
        let trainedCount = grid.joined().compactMap { $0 }
            .filter { trainedDays.contains(DayKey.string($0, calendar: calendar)) }.count
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                arrow("chevron.left", label: "Previous month") { monthOffset -= 1 }
                Spacer(minLength: 0)
                VStack(spacing: 2) {
                    Text(monthDate.formatted(.dateTime.month(.wide).year()).uppercased())
                        .font(.display(13, weight: .bold).monospacedDigit()).tracking(1.2)
                        .foregroundStyle(palette.inkPrimary.color)
                    MicroLabel(Fmt.count(trainedCount, "training day").uppercased())
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                arrow("chevron.right", label: "Next month") { monthOffset += 1 }
                    .disabled(monthOffset >= 0)
                    .opacity(monthOffset >= 0 ? 0.3 : 1)
            }
            HStack(spacing: 4) {
                ForEach(Array((grid.first { !$0.contains(nil) } ?? []).enumerated()), id: \.offset) { _, day in
                    Text(day?.formatted(.dateTime.weekday(.narrow)) ?? "")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkMuted.color)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            VStack(spacing: 4) {
                ForEach(Array(grid.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 4) {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                            if let day {
                                cell(day, todayKey: todayKey, isFuture: day > now)
                            } else {
                                Color.clear.frame(maxWidth: .infinity).frame(height: 48)
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .presentationDetents([.height(Self.sheetHeight(weeks: grid.count))])
        .presentationDragIndicator(.visible)
        .presentationBackground(palette.canvas.color)
    }

    /// The sheet is as tall as its month: the header, the weekday row and one 52 pt step for each week.
    private static func sheetHeight(weeks: Int) -> CGFloat { 116 + CGFloat(weeks) * 52 }

    private func cell(_ day: Date, todayKey: String, isFuture: Bool) -> some View {
        let key = DayKey.string(day, calendar: calendar)
        let isTrained = trainedDays.contains(key)
        return Button {
            Haptics.tick()
            onPick(day)
            dismiss()
        } label: {
            VStack(spacing: 3) {
                Text(day.formatted(.dateTime.day()))
                    .font(.display(13, weight: key == todayKey ? .heavy : .semibold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary.color)
                // Every stitch worked on a trained day; the rim alone otherwise, gold for today.
                TatreezStarMark(tone: isTrained ? palette.pigment(at: 0)
                                    : (key == todayKey ? palette.hardware : palette.inkMuted.alpha(0.55)),
                                filled: isTrained, size: 16)
                    // A day still to come has nothing to show yet.
                    .opacity(isFuture ? 0 : 1)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder((key == todayKey ? palette.hardware : palette.inkMuted.alpha(0.2)).color, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .opacity(isFuture ? 0.8 : 1)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue((isTrained ? "trained" : "no session") + (key == todayKey ? ", today" : ""))
        .accessibilityHint("Shows this day in History")
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.tick() } label: {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold))
                .foregroundStyle(palette.inkPrimary.color)
                .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
