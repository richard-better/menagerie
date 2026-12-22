import SwiftUI

/// The amber panel of a notice that needs attention.
struct Attention: ViewModifier {
  func body(content: Content) -> some View {
    content
      .background(Palette.amber.opacity(0.14), in: .rect(cornerRadius: Metrics.cornerRadius))
      .overlay {
        RoundedRectangle(cornerRadius: Metrics.cornerRadius)
          .strokeBorder(Palette.amber.opacity(0.35), lineWidth: 1)
      }
  }
}
extension View {
  func attention() -> some View { modifier(Attention()) }
}
