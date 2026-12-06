import AVFoundation
import SwiftUI
import VisionKit

/// The scan flow's live camera: VisionKit's data scanner, reading retail barcodes or the text of a nutrition label.
/// It draws nothing of its own; the scan screen lays its viewfinder over it. Everything stays on the phone.
struct ScanCamera: UIViewControllerRepresentable {
    enum Mode: Equatable { case barcode, label }

    let mode: Mode
    /// False pauses the camera, as while the tray review or a sheet covers it.
    var isActive = true
    /// Where to look, in window coordinates: only codes and text inside it are read. Nil reads the whole view.
    var regionOfInterest: CGRect?
    /// A barcode's digits and where it sits in window coordinates, each time a barcode comes into view. The same
    /// pack held still reports once; taken out of view and shown again, it reports again.
    var onBarcode: (String, CGRect) -> Void = { _, _ in }
    /// Every line of text in view, each time it changes. Label mode only.
    var onText: ([String]) -> Void = { _ in }
    /// The camera stopped or could not start: no permission, or the device is busy.
    var onUnavailable: () -> Void = {}

    /// False on devices without the scanner (older phones, the simulator) and when the camera is restricted.
    static var isAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    /// True when the back camera has a torch.
    static var hasTorch: Bool { AVCaptureDevice.default(for: .video)?.hasTorch ?? false }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner: DataScannerViewController
        switch mode {
        case .barcode:
            // EAN-13 covers UPC-A too, read with a leading zero. UPC-E is left out: its check digit needs the code
            // expanded first, and packs that carry it carry the EAN as well.
            scanner = DataScannerViewController(
                recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8])], qualityLevel: .balanced,
                recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: true,
                isGuidanceEnabled: false, isHighlightingEnabled: false)
        case .label:
            scanner = DataScannerViewController(
                recognizedDataTypes: [.text()], qualityLevel: .accurate, recognizesMultipleItems: true,
                isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: true, isGuidanceEnabled: false,
                isHighlightingEnabled: false)
        }
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.parent = self
        // Only a region inside the scanner's view, once it is laid out in a window; until then, the whole view.
        let region = regionOfInterest.flatMap { rect -> CGRect? in
            guard scanner.view.window != nil else { return nil }
            let inside = scanner.view.convert(rect, from: nil).intersection(scanner.view.bounds)
            return inside.isNull || inside.isEmpty ? nil : inside
        }
        if scanner.regionOfInterest != region { scanner.regionOfInterest = region }
        guard isActive else {
            if scanner.isScanning { scanner.stopScanning() }
            return
        }
        guard !scanner.isScanning else { return }
        do {
            try scanner.startScanning()
        } catch {
            onUnavailable()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    /// Turns the torch on or off. False when the phone has no torch or it can't be set right now.
    @discardableResult
    static func setTorch(_ on: Bool) -> Bool {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch, device.isTorchAvailable else {
            return false
        }
        do {
            try device.lockForConfiguration()
        } catch {
            return false
        }
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
        return true
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: ScanCamera

        init(_ parent: ScanCamera) {
            self.parent = parent
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let digits = barcode.payloadStringValue {
                    let corners = [item.bounds.topLeft, item.bounds.topRight, item.bounds.bottomRight,
                                   item.bounds.bottomLeft]
                    let xs = corners.map(\.x), ys = corners.map(\.y)
                    let local = CGRect(x: xs.min() ?? 0, y: ys.min() ?? 0, width: (xs.max() ?? 0) - (xs.min() ?? 0),
                                       height: (ys.max() ?? 0) - (ys.min() ?? 0))
                    parent.onBarcode(digits, dataScanner.view.convert(local, to: nil))
                }
            }
            reportText(allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            reportText(allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController,
                         becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            parent.onUnavailable()
        }

        /// The text in view, top to bottom, one line each.
        private func reportText(_ items: [RecognizedItem]) {
            guard parent.mode == .label else { return }
            let lines = items.compactMap { item -> (CGFloat, String)? in
                guard case .text(let text) = item else { return nil }
                return (item.bounds.topLeft.y, text.transcript)
            }
            .sorted { $0.0 < $1.0 }
            .flatMap { $0.1.split(whereSeparator: \.isNewline).map(String.init) }
            parent.onText(lines)
        }
    }
}
