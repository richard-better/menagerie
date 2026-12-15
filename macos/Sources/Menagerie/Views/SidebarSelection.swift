import SwiftUI

/// The panel points into the highlighted row, including when it scrolls.
struct SidebarSelection: ViewModifier {
  let selected: Bool
  @State private var hovering = false
  func body(content: Content) -> some View {
    content
      .background {
        if selected || hovering {
          UnevenRoundedRectangle(topLeadingRadius: 11, bottomLeadingRadius: 11)
            .fill(selected ? Palette.selection : Palette.ink.opacity(Metrics.hoverOpacity)).padding(
              .leading, 8)
        }
      }
      .overlay {
        if selected {
          GeometryReader { proxy in
            Notch(y: proxy.size.height / 2).fill(Palette.panel)
          }.allowsHitTesting(false)
        }
      }
      .onHover { hovering = $0 }
      .accessibilityAddTraits(selected ? .isSelected : [])
  }
}
