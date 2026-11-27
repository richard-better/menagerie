import SwiftUI

struct Dots: View {
  var fraction: Double
  var color: Color
  var body: some View {
    DotDrawing(content: .meter(fraction, color)).frame(height: 14).accessibilityLabel(
      "\(Int(fraction * 100)) percent")
  }
}
