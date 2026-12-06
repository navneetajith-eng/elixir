import SwiftUI

enum DotState: Equatable {
    case empty, filled, active
}

/// A recessed well; filled wells hold a raised dot, the active well carries a ring.
struct MicroDot: View {
    @Environment(\.palette) private var palette
    let state: DotState
    var size: CGFloat = 14

    var body: some View {
        ZStack {
            Circle().fill(palette.recessed.alpha(0).color).recessed(Circle(), palette: palette)
            switch state {
            case .filled:
                Circle().fill(palette.recessed.alpha(0).color)
                    .padding(size * 0.14)
                    .raised(Circle(), fill: palette.dotFilled, palette: palette, shadow: false)
                    .padding(size * 0.14)
            case .active:
                Circle().strokeBorder(palette.dotFilled.color, lineWidth: max(1.5, size * 0.08))
                    .padding(size * 0.1)
            case .empty:
                EmptyView()
            }
        }
        .frame(width: size, height: size)
    }
}

/// Weekly cadence: rows are weeks (oldest on top), columns Monday → Sunday.
struct CadenceMatrix: View {
    @Environment(\.palette) private var palette
    let grid: [[Bool]]
    var dot: CGFloat = 13
    var gap: CGFloat = 5

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            HStack(spacing: gap) {
                ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, d in
                    Text(d).font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkMuted.color)
                        .frame(width: dot)
                }
            }
            ForEach(Array(grid.enumerated()), id: \.offset) { _, week in
                HStack(spacing: gap) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, trained in
                        MicroDot(state: trained ? .filled : .empty, size: dot)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weekly cadence")
        .accessibilityValue(grid.map { "\($0.filter { $0 }.count) days" }.joined(separator: ", "))
    }
}
