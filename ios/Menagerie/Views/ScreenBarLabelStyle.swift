import ScreenKit
import SwiftUI

/// An icon the size of the library's menu button beside it.
struct ScreenBarLabelStyle: LabelStyle {
  var style: VNCHUDButtonStyle
  func makeBody(configuration: Configuration) -> some View {
    configuration.icon
      .font(.system(size: style.symbolPointSize, weight: .medium))
      .frame(width: style.size.width, height: style.size.height)
      .contentShape(.rect)
  }
}
