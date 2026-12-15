import SwiftUI

struct InspectorRowStyle: ButtonStyle {
  var selected = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .padding(.horizontal, 9)
      .frame(minHeight: 32)
      .contentShape(.rect)
      .background {
        RoundedRectangle(cornerRadius: Metrics.cornerRadius)
          .fill(selected ? Palette.selection : Color.clear)
      }
      .overlay {
        RoundedRectangle(cornerRadius: Metrics.cornerRadius)
          .fill(Palette.ink.opacity(configuration.isPressed ? 0.12 : 0))
          .allowsHitTesting(false)
      }
      .hoverHighlight()
  }
}
