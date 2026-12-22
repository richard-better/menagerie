import SwiftUI

/// An icon in the fleet's capsule, which lights up under the pointer.
struct FleetActionStyle: ButtonStyle {
  @Environment(\.isEnabled) private var enabled
  @State private var hovered = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 15))
      .foregroundStyle(Palette.ink)
      .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
      .frame(width: 32, height: 36)
      .background {
        Circle().fill(Palette.ink.opacity(hovered && enabled ? 0.12 : 0)).padding(2)
      }
      .contentShape(.rect)
      .onHover { hovered = $0 }
  }
}
