import SwiftUI

/// A service's name in a small bubble over its icon, for the popover, where the
/// system's tooltips do not show.
struct ServiceTooltip: View {
  var name: String
  var body: some View {
    Text(name).font(.callout).lineLimit(1).fixedSize()
      .padding(.horizontal, 8).padding(.vertical, 4)
      .background(.regularMaterial, in: .rect(cornerRadius: 6))
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator, lineWidth: 0.5))
      .shadow(color: .black.opacity(0.15), radius: 4, y: 1)
      .allowsHitTesting(false)
      // The icon already carries the name for VoiceOver.
      .accessibilityHidden(true)
  }
}
