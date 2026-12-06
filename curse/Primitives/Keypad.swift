import SwiftUI

/// Custom numeric keypad sheet for weight or reps.
struct NumericKeypad: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    let title: String
    let unitLabel: String
    let allowsDecimal: Bool
    let range: ClosedRange<Double>
    let onCommit: (Double) -> Void

    @State private var text: String
    @State private var invalid = false
    /// The first key press replaces the prefilled value instead of appending to it.
    @State private var pristine = true

    init(title: String, unitLabel: String, initial: Double, allowsDecimal: Bool, range: ClosedRange<Double>,
         onCommit: @escaping (Double) -> Void) {
        self.title = title
        self.unitLabel = unitLabel
        self.allowsDecimal = allowsDecimal
        self.range = range
        self.onCommit = onCommit
        _text = State(initialValue: allowsDecimal ? Fmt.weight(initial) : String(Int(initial)))
    }

    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "⌫"]

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                MicroLabel(title.uppercased())
                Spacer()
                Text(text.isEmpty ? "0" : text)
                    .font(.system(size: 44, weight: .semibold).monospacedDigit())
                    .foregroundStyle((invalid ? palette.accent : palette.inkPrimary).color)
                    .accessibilityLabel("\(title) \(text) \(unitLabel)")
                Text(unitLabel).font(.system(size: 15, weight: .medium)).foregroundStyle(palette.inkMuted.color)
            }
            .padding(.horizontal, 6)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(keys, id: \.self) { key in
                    Button { press(key) } label: {
                        Group {
                            if key == "⌫" {
                                Image(systemName: "delete.left").accessibilityLabel("Delete")
                            } else {
                                Text(key)
                            }
                        }
                        .font(.system(size: 22, weight: .medium).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary.color)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .raised(RoundedRectangle(cornerRadius: 16, style: .continuous), fill: palette.tile, palette: palette)
                    }
                    .buttonStyle(.plain)
                    .disabled(key == "." && !allowsDecimal)
                    .opacity(key == "." && !allowsDecimal ? 0.3 : 1)
                }
            }
            Button("Set \(title.lowercased())") { commit() }
                .buttonStyle(PrimaryPillStyle())
                .frame(maxWidth: .infinity)
        }
        .padding(18)
        .presentationDetents([.height(430)])
        .presentationBackground(palette.canvas.color)
        .presentationCornerRadius(28)
    }

    private func press(_ key: String) {
        invalid = false
        Haptics.tick()
        if pristine {
            pristine = false
            if key != "⌫" { text = "" }
        }
        switch key {
        case "⌫": if !text.isEmpty { text.removeLast() }
        case ".": if !text.contains(".") { text += text.isEmpty ? "0." : "." }
        default:
            guard text.count < 6 else { return }
            if let dot = text.firstIndex(of: "."), text.distance(from: dot, to: text.endIndex) > 2 { return }
            text = (text == "0") ? key : text + key
        }
    }

    private func commit() {
        guard let value = Double(text.isEmpty ? "0" : text), range.contains(value) else {
            invalid = true
            return
        }
        onCommit(value)
        Haptics.thud()
        dismiss()
    }
}
