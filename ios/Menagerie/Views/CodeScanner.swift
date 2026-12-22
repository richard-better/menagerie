import FleetKit
import SwiftUI
import VisionKit

/// The camera, looking for a Mac's pairing code.
struct CodeScanner: UIViewControllerRepresentable {
  var found: (PairingInvitation) -> Void
  func makeUIViewController(context: Context) -> DataScannerViewController {
    let scanner = DataScannerViewController(
      recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
    scanner.delegate = context.coordinator
    try? scanner.startScanning()
    return scanner
  }
  func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
    context.coordinator.found = found
  }
  static func dismantleUIViewController(
    _ scanner: DataScannerViewController, coordinator: Coordinator
  ) { scanner.stopScanning() }
  func makeCoordinator() -> Coordinator { Coordinator(found: found) }

  final class Coordinator: NSObject, DataScannerViewControllerDelegate {
    var found: (PairingInvitation) -> Void
    init(found: @escaping (PairingInvitation) -> Void) { self.found = found }
    func dataScanner(
      _ scanner: DataScannerViewController, didAdd items: [RecognizedItem],
      allItems: [RecognizedItem]
    ) {
      for case .barcode(let code) in items {
        guard let url = code.payloadStringValue.flatMap(URL.init(string:)),
          let invitation = PairingInvitation(url)
        else { continue }
        scanner.stopScanning()
        found(invitation)
        return
      }
    }
  }
}
