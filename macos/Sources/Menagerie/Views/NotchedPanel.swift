import SwiftUI

/// The details panel, with a notch on its leading edge pointing at the
/// selected machine in the column beside it. The notch slides when the
/// selection changes.
@Animatable struct NotchedPanel: Shape {
  /// The notch's distance from the panel's top.
  var notch: CGFloat
  /// How far the notch reaches out of the panel's body.
  static let depth: CGFloat = 10
  /// False while there is no machine to point at, or no column beside it.
  @AnimatableIgnored var pointing = true
  func path(in rect: CGRect) -> Path {
    // Without a machine to point at, the panel is plain and fills its frame.
    guard pointing else { return Path(rect) }
    let y = min(rect.maxY - 18, max(18, notch))
    var p = Path()
    p.move(to: CGPoint(x: Self.depth, y: 0))
    p.addLine(to: CGPoint(x: rect.maxX, y: 0))
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
    p.addLine(to: CGPoint(x: Self.depth, y: rect.maxY))
    p.addLine(to: CGPoint(x: Self.depth, y: y + 10))
    p.addLine(to: CGPoint(x: 0, y: y))
    p.addLine(to: CGPoint(x: Self.depth, y: y - 10))
    p.closeSubpath()
    return p
  }
}
