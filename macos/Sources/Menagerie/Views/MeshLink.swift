import SwiftUI

struct MeshLink: Shape {
  var start: CGPoint
  var end: CGPoint
  var animatableData: AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData> {
    get { .init(start.animatableData, end.animatableData) }
    set {
      start.animatableData = newValue.first
      end.animatableData = newValue.second
    }
  }

  func path(in rect: CGRect) -> Path {
    var path = Path()
    let direction: CGFloat = end.x >= start.x ? 1 : -1
    let a = CGPoint(x: start.x + direction * 34, y: start.y)
    let b = CGPoint(x: end.x - direction * 36, y: end.y)
    // Keep direct routes straight through the space occupied by other gateways.
    let bend = min(abs(b.x - a.x) / 2, rect.width / 7) * direction
    path.move(to: a)
    path.addCurve(
      to: b, control1: CGPoint(x: b.x - bend, y: a.y),
      control2: CGPoint(x: b.x - bend, y: b.y))
    path.move(to: CGPoint(x: b.x - direction * 6, y: b.y - 4))
    path.addLine(to: b)
    path.addLine(to: CGPoint(x: b.x - direction * 6, y: b.y + 4))
    return path
  }
}
