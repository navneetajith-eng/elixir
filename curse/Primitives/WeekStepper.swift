import SwiftUI

/// Steps back and forward through calendar weeks. `offset` 0 is the current week; negative values are past weeks.
struct WeekStepper: View {
    @Environment(\.palette) private var palette
    @Binding var offset: Int
    var calendar: Calendar = .training
    /// The furthest week back there is anything to show; nil lets it step back without end.
    var earliest: Int?

    /// A date inside the week `offset` weeks from now.
    static func date(offset: Int, calendar: Calendar = .training, now: Date = Date()) -> Date {
        calendar.date(byAdding: .weekOfYear, value: offset, to: now) ?? now
    }

    /// Weeks from the current week to the week containing `date`: 0 this week, negative for past weeks.
    nonisolated static func offset(of date: Date, calendar: Calendar = .training, now: Date = Date()) -> Int {
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start,
              let thatWeek = calendar.dateInterval(of: .weekOfYear, for: date)?.start,
              let days = calendar.dateComponents([.day], from: thisWeek, to: thatWeek).day else { return 0 }
        return days / 7
    }

    /// The seven days of the week containing `date`, Monday first.
    static func days(inWeekOf date: Date, calendar: Calendar = .training) -> [Date] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
    }

    var body: some View {
        let days = Self.days(inWeekOf: Self.date(offset: offset, calendar: calendar), calendar: calendar)
        let range: String = {
            guard let first = days.first, let last = days.last else { return "" }
            let style = Date.FormatStyle().day().month(.abbreviated)
            return "\(first.formatted(style)) – \(last.formatted(style))".uppercased()
        }()
        HStack(spacing: 4) {
            let atStart = earliest.map { offset <= $0 } ?? false
            arrow("chevron.left", label: "Previous week") { offset -= 1 }
                .disabled(atStart)
                .opacity(atStart ? 0.3 : 1)
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                Text(range).font(.display(13, weight: .bold).monospacedDigit()).tracking(1.2)
                    .foregroundStyle(palette.inkPrimary.color)
                MicroLabel(offset == 0 ? "THIS WEEK" : (offset == -1 ? "LAST WEEK" : "\(-offset) WEEKS AGO"))
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            arrow("chevron.right", label: "Next week") { offset += 1 }
                .disabled(offset >= 0)
                .opacity(offset >= 0 ? 0.3 : 1)
        }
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
