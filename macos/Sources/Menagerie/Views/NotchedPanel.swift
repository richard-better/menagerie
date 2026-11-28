import SwiftUI

/// The details panel, with a notch on its top edge pointing at the selected
/// machine in the strip above. The notch slides when the selection changes.
@Animatable struct NotchedPanel: Shape {
  var fraction: CGFloat
  func path(in rect: CGRect) -> Path {
    let x = min(rect.maxX - 18, max(18, rect.width * fraction))
    var p = Path()
    p.move(to: CGPoint(x: 0, y: 10))
    p.addLine(to: CGPoint(x: x - 10, y: 10))
    p.addLine(to: CGPoint(x: x, y: 0))
    p.addLine(to: CGPoint(x: x + 10, y: 10))
    p.addLine(to: CGPoint(x: rect.maxX, y: 10))
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
    p.addLine(to: CGPoint(x: 0, y: rect.maxY))
    p.closeSubpath()
    return p
  }
}
