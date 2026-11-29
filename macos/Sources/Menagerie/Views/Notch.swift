import SwiftUI

/// The point of the panel reaching into the column at the selected machine,
/// drawn on the column's trailing edge in the panel's colour so the two read
/// as one. It slides when the selection changes.
@Animatable struct Notch: Shape {
  /// The middle of the notch, from the top of the shape.
  var y: CGFloat
  /// How far the notch reaches into the column.
  static let depth: CGFloat = 10
  func path(in rect: CGRect) -> Path {
    var p = Path()
    p.move(to: CGPoint(x: rect.maxX, y: y - Self.depth))
    p.addLine(to: CGPoint(x: rect.maxX - Self.depth, y: y))
    p.addLine(to: CGPoint(x: rect.maxX, y: y + Self.depth))
    p.closeSubpath()
    return p
  }
}
