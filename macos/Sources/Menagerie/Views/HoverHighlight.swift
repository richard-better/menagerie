import SwiftUI

/// The quiet fill a clickable row or tile shows under the pointer, as in Control
/// Center and the menu bar.
struct HoverHighlight: ViewModifier {
  var cornerRadius: CGFloat = Metrics.cornerRadius
  var selected = false
  @State private var hovering = false
  func body(content: Content) -> some View {
    content
      .background(
        Palette.ink.opacity(selected ? 0.1 : hovering ? Metrics.hoverOpacity : 0),
        in: .rect(cornerRadius: cornerRadius)
      )
      .onHover { hovering = $0 }
      .animation(.easeOut(duration: 0.12), value: hovering)
  }
}
extension View {
  func hoverHighlight(cornerRadius: CGFloat = Metrics.cornerRadius, selected: Bool = false)
    -> some View
  {
    modifier(HoverHighlight(cornerRadius: cornerRadius, selected: selected))
  }
}
