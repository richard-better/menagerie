import CoreImage.CIFilterBuiltins
import SwiftUI

/// `text` as a QR code: dark on light in either appearance, as cameras expect,
/// with the quiet border the format asks for.
struct QRCode: View {
  private let image: CGImage?
  init(text: String) {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(text.utf8)
    filter.correctionLevel = "M"
    image = filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
  }
  var body: some View {
    if let image {
      Image(decorative: image, scale: 1).interpolation(.none).resizable().scaledToFit()
        .padding(16).background(.white, in: .rect(cornerRadius: 16))
        .accessibilityElement()
    }
  }
}
