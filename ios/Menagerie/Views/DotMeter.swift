import SwiftUI

/// A two-row dot meter, filled from the left, as on the Mac.
struct DotMeter: View {
  var fraction: Double
  var color: Color
  var body: some View {
    Canvas { context, size in
      let count = max(1, Int(size.width / 6))
      for column in 0..<count {
        let lit = Double(column) / Double(count) < fraction
        for row in 0..<2 {
          let dot = CGRect(x: CGFloat(column) * 6, y: CGFloat(row) * 6 + 2, width: 3, height: 3)
          context.fill(
            Path(roundedRect: dot, cornerRadius: 0.6), with: .color(lit ? color : Palette.track))
        }
      }
    }
    .frame(height: 14)
    .accessibilityHidden(true)
  }
}
