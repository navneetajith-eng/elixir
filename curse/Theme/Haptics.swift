import UIKit

@MainActor
enum Haptics {
    /// A detent: stepping a value, snapping a slider stop.
    static func tick() { UISelectionFeedbackGenerator().selectionChanged() }

    /// A press that commits something (logging a set, flipping a toggle).
    static func thud() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }

    /// Rest target reached.
    static func done() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
