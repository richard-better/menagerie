import FleetKit
import SwiftUI

/// A size set large, its unit small beside it.
struct DiskAmount: View {
  var bytes: UInt64
  var size: CGFloat
  var body: some View {
    let text = bytesText(bytes)
    let split = text.lastIndex(where: \.isWhitespace)
    let number = split.map { String(text[..<$0]) } ?? text
    let unit = split.map { String(text[text.index(after: $0)...]) } ?? ""
    HStack(alignment: .firstTextBaseline, spacing: 4) {
      Text(number).font(.system(size: size, weight: .light)).monospacedDigit()
      Text(unit).font(.system(size: size * 0.42)).foregroundStyle(Palette.muted)
    }
    .lineLimit(1).minimumScaleFactor(0.6)
  }
}
