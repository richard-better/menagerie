import SwiftUI

struct PanelButtonStyle: ButtonStyle {
  var primary = false
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    let fill = primary && enabled ? Palette.accent : Palette.raised
    configuration.label
      .foregroundStyle(enabled ? (primary ? Palette.background : Palette.ink) : Palette.muted)
      .padding(.horizontal, 12).padding(.vertical, 6)
      .background(fill, in: .rect(cornerRadius: 8))
      .glassEffect(.regular.tint(fill).interactive(), in: .rect(cornerRadius: 8))
      .opacity(configuration.isPressed ? 0.8 : 1)
  }
}
