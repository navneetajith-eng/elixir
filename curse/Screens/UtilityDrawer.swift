import SwiftUI

/// Slide-up utility sheet: plates per side (when an exercise is open), session context tag, end or discard.
struct UtilityDrawer: View {
    /// Show the plate breakdown for the exercise open in the set tracker.
    var showPlates = true

    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDiscard = false

    var body: some View {
        ScrollView {
            if let workout = store.active {
                VStack(alignment: .leading, spacing: 18) {
                    if showPlates, let entry = workout.current {
                        platesSection(weight: entry.input.weight, unit: workout.unit)
                        Hairline()
                    }
                    tagSection(workout.contextTag)
                }
                .padding(20)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let workout = store.active {
                endSection(workout)
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .background(palette.canvas.color)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(palette.canvas.color)
        .presentationCornerRadius(28)
        .confirmSheet("Discard this session?", message: "Logged sets in this session will be deleted.",
                      confirm: "Discard session", isPresented: $confirmDiscard) {
            store.discardSession()
            dismiss()
        }
    }

    private func platesSection(weight: Double, unit: WeightUnit) -> some View {
        let load = WorkoutEngine.plates(total: weight, unit: unit)
        let maxPlate = unit.plates.first ?? 1
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                TileTitle("bar")
                Spacer()
                Text("\(Fmt.weight(weight)) \(unit.rawValue) · bar \(Fmt.weight(unit.barWeight))")
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(palette.inkMuted.color)
            }
            if load.belowBar {
                Text("Below bar weight").font(.system(size: 15)).foregroundStyle(palette.inkMuted.color)
            } else {
                HStack(alignment: .center, spacing: 3) {
                    RoundedRectangle(cornerRadius: 2).fill(palette.secondary.color).frame(width: 28, height: 8)
                    ForEach(Array(load.perSide.enumerated()), id: \.offset) { _, plate in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(palette.inkPrimary.color)
                            .frame(width: plate >= 10 ? 12 : 8, height: 26 + 70 * CGFloat(plate / maxPlate))
                    }
                    RoundedRectangle(cornerRadius: 2).fill(palette.secondary.color).frame(width: 18, height: 8)
                    Spacer()
                }
                .frame(height: 100)
                .accessibilityHidden(true)
                Text(load.perSide.isEmpty ? "Empty bar" : "PER SIDE  " + load.perSide.map(Fmt.weight).joined(separator: " • "))
                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary.color)
                if load.remainder > 0.001 {
                    Text("\(Fmt.weight(load.remainder)) \(unit.rawValue) can't be made with standard plates")
                        .font(.footnote).foregroundStyle(palette.inkMuted.color)
                }
            }
        }
    }

    private func tagSection(_ current: ContextTag) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TileTitle("how it felt")
            FlowRow(spacing: 8) {
                ForEach(ContextTag.allCases) { tag in
                    Button(tag.rawValue) { store.setContextTag(tag); Haptics.tick() }
                        .buttonStyle(SoftPillStyle(selected: tag == current, compact: true))
                        .accessibilityAddTraits(tag == current ? .isSelected : [])
                }
            }
        }
    }

    private func endSection(_ workout: ActiveWorkout) -> some View {
        let sets = workout.entries.reduce(0) { $0 + WorkoutEngine.slots($1.logged).count }
        return VStack(spacing: 6) {
            Button(sets == 0 ? "End without saving" : "End session · \(Fmt.count(sets, "set"))") {
                Haptics.done()
                store.finishSession()
                dismiss()
            }
            .buttonStyle(PrimaryPillStyle())
            .frame(maxWidth: .infinity)
            Button("Discard session") { confirmDiscard = true }
                .buttonStyle(FlatButtonStyle())
        }
    }
}

/// Wrapping row for pills.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
