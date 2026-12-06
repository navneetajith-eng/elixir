import UIKit

@MainActor
enum Haptics {
    // One generator of each kind, kept and prepared again after every use: the Taptic Engine stays ready for a
    // few seconds, so the next tick of a drag across detents plays on time instead of after a cold start.
    private static let selection = UISelectionFeedbackGenerator()
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let notification = UINotificationFeedbackGenerator()

    /// A detent: stepping a value, snapping a slider stop.
    static func tick() {
        selection.selectionChanged()
        selection.prepare()
    }

    /// A press that commits something (logging a set, flipping a toggle).
    static func thud() {
        soft.impactOccurred()
        soft.prepare()
    }

    /// Rest target reached.
    static func done() {
        notification.notificationOccurred(.success)
        notification.prepare()
    }
}
