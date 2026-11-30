import SwiftUI

/// A section of the fleet or a machine on its own panel.
struct Card: ViewModifier {
  var padding: CGFloat = 16
  func body(content: Content) -> some View {
    content.padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Palette.panel, in: .rect(cornerRadius: 22))
  }
}
extension View {
  func card(padding: CGFloat = 16) -> some View { modifier(Card(padding: padding)) }
}
