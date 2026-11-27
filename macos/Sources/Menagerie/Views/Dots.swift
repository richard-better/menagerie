import SwiftUI

/// A two-row dot meter, filled from the left.
struct Dots: View {
  var fraction: Double
  var color: Color
  var body: some View {
    DotDrawing(content: .meter(fraction, color)).frame(height: 14)
      .accessibilityHidden(true)
  }
}
