import SwiftUI

/// The app's own "are you sure?": a short bottom sheet with the question, what will happen, one action and a way
/// out. Used in place of the system confirmation popover, which ignores the theme and points at an arbitrary spot.
/// Without a cancel button it is a notice: something to read and acknowledge.
struct ConfirmSheet: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let title: String
    let message: String?
    let confirmLabel: String
    var showsCancel = true
    let onConfirm: () -> Void
    @State private var height: CGFloat = 220

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased())
                .font(.display(18, weight: .bold)).tracking(1)
                .foregroundStyle(palette.inkPrimary.color)
                .accessibilityLabel(title)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Text(message)
                    .font(.system(size: 15))
                    .foregroundStyle(palette.inkMuted.color)
                    .padding(.top, 8)
            }
            Button {
                onConfirm()
                dismiss()
            } label: {
                Text(confirmLabel.uppercased())
                    .font(.display(13, weight: .bold)).tracking(1.2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 16)
                    .foregroundStyle(palette.ctaInk.color)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .raised(RoundedRectangle(cornerRadius: 16, style: .continuous), fill: palette.ctaFill, palette: palette)
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(confirmLabel)
            .padding(.top, 20)
            if showsCancel {
                Button("Cancel") { dismiss() }
                    .buttonStyle(FlatButtonStyle())
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 30)
        .padding(.bottom, showsCancel ? 8 : 16)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationBackground(palette.canvas.color)
        .presentationCornerRadius(28)
    }
}

private struct ConfirmFlag: Identifiable {
    let id = 0
}

private struct Notice: Identifiable {
    let text: String
    var id: String { text }
}

private struct ConfirmSheetModifier<Item: Identifiable>: ViewModifier {
    @Binding var item: Item?
    let title: String
    let message: String?
    let confirmLabel: (Item) -> String
    let action: (Item) -> Void
    /// Set by the confirm button. The action runs once the sheet has gone, so it never swaps the screen out from
    /// under a sheet that is still on its way down.
    @State private var confirmed: Item?

    func body(content: Content) -> some View {
        content.sheet(item: $item, onDismiss: {
            guard let confirmed else { return }
            self.confirmed = nil
            action(confirmed)
        }) { item in
            ConfirmSheet(title: title, message: message, confirmLabel: confirmLabel(item)) { confirmed = item }
        }
    }
}

extension View {
    /// Asks before acting on `item`; the sheet shows while it is non-nil.
    func confirmSheet<Item: Identifiable>(_ title: String, message: String? = nil, item: Binding<Item?>,
                                          confirm: @escaping (Item) -> String,
                                          action: @escaping (Item) -> Void) -> some View {
        modifier(ConfirmSheetModifier(item: item, title: title, message: message, confirmLabel: confirm, action: action))
    }

    /// Shows `message` until it is acknowledged, then clears it. In place of a system alert.
    func noticeSheet(_ title: String, message: Binding<String?>) -> some View {
        sheet(item: Binding<Notice?>(get: { message.wrappedValue.map(Notice.init) },
                                     set: { if $0 == nil { message.wrappedValue = nil } })) { notice in
            ConfirmSheet(title: title, message: notice.text, confirmLabel: "OK", showsCancel: false) {}
        }
    }

    func confirmSheet(_ title: String, message: String? = nil, confirm: String, isPresented: Binding<Bool>,
                      action: @escaping () -> Void) -> some View {
        confirmSheet(title, message: message,
                     item: Binding<ConfirmFlag?>(get: { isPresented.wrappedValue ? ConfirmFlag() : nil },
                                                 set: { if $0 == nil { isPresented.wrappedValue = false } }),
                     confirm: { _ in confirm }, action: { _ in action() })
    }
}
