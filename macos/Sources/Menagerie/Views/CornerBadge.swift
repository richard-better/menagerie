import SwiftUI

/// A badge in the bottom-right corner, cut out of the view it sits on so it
/// reads on any surface, as on device and service icons. The cut is a mask, so
/// it removes only the view and never what is behind it, such as sidebar
/// material.
struct CornerBadge<Badge: View>: ViewModifier {
  var size: CGFloat
  @ViewBuilder var badge: Badge
  func body(content: Content) -> some View {
    let offset = size / 3
    content
      .mask {
        Rectangle()
          .overlay(alignment: .bottomTrailing) {
            Circle().frame(width: size + 4, height: size + 4)
              .offset(x: offset + 2, y: offset + 2).blendMode(.destinationOut)
          }
          .compositingGroup()
      }
      .overlay(alignment: .bottomTrailing) {
        badge.frame(width: size, height: size).offset(x: offset, y: offset)
      }
  }
}
extension View {
  /// Cuts `badge` into the view's bottom-right corner; nil leaves the view whole.
  @ViewBuilder func cornerBadge(size: CGFloat, @ViewBuilder _ badge: () -> (some View)?)
    -> some View
  {
    if let badge = badge() {
      modifier(CornerBadge(size: size) { badge })
    } else {
      self
    }
  }
}
