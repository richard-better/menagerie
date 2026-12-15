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

  func midpoint(in size: CGSize) -> CGPoint {
    let (a, controlX, b) = curve(in: size)
    return CGPoint(x: (a.x + 6 * controlX + b.x) / 8, y: (a.y + b.y) / 2)
  }

  private func curve(in size: CGSize) -> (CGPoint, CGFloat, CGPoint) {
    let direction: CGFloat = end.x >= start.x ? 1 : -1
    // The icon sits 23 points above the center of the node.
    let a = CGPoint(x: start.x + direction * 34, y: start.y - 23)
    let b = CGPoint(x: end.x - direction * 36, y: end.y - 23)
    // Keep direct routes straight through the space occupied by other gateways.
    let bend = min(abs(b.x - a.x) / 2, size.width / 7) * direction
    return (a, b.x - bend, b)
  }

  func path(in rect: CGRect) -> Path {
    var path = Path()
    let (a, controlX, b) = curve(in: rect.size)
    let direction: CGFloat = end.x >= start.x ? 1 : -1
    path.move(to: a)
    path.addCurve(
      to: b, control1: CGPoint(x: controlX, y: a.y),
      control2: CGPoint(x: controlX, y: b.y))
    path.move(to: CGPoint(x: b.x - direction * 6, y: b.y - 4))
    path.addLine(to: b)
    path.addLine(to: CGPoint(x: b.x - direction * 6, y: b.y + 4))
    return path
  }
}
