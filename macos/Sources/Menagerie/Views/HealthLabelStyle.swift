import SwiftUI

/// Health with a small leading mark: a green dot when up, an amber warning when down.
struct HealthLabelStyle: LabelStyle {
  var down: Bool
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: 6) {
      configuration.icon.font(.system(size: down ? 11 : 6))
        .foregroundStyle(down ? Palette.amber : Palette.green)
      configuration.title.monospacedDigit().foregroundStyle(down ? Palette.amber : Palette.muted)
    }
  }
}
