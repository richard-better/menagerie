import SwiftUI

/// A compact icon-and-title label for badges.
struct BadgeLabelStyle: LabelStyle {
  var iconOnly = false
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: 3) {
      configuration.icon.imageScale(.small)
      if !iconOnly { configuration.title }
    }
  }
}
