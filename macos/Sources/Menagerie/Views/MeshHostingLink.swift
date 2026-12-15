import SwiftUI

/// A dotted association without an arrow. Leave room for the upper node's caption.
struct MeshHostingLink: Shape {
  var gateway: CGPoint
  var host: CGPoint
  var animatableData: AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData> {
    get { .init(gateway.animatableData, host.animatableData) }
    set {
      gateway.animatableData = newValue.first
      host.animatableData = newValue.second
    }
  }

  func path(in rect: CGRect) -> Path {
    var path = Path()
    let (a, b) = gateway.y < host.y ? (gateway, host) : (host, gateway)
    let caption = a == gateway ? 30.0 : 50.0
    if b.y - a.y > caption + 55 {
      let middle = (a.y + b.y) / 2
      path.move(to: CGPoint(x: a.x, y: a.y + caption))
      path.addCurve(
        to: CGPoint(x: b.x, y: b.y - 55), control1: CGPoint(x: a.x, y: middle),
        control2: CGPoint(x: b.x, y: middle))
    } else {
      let top = min(a.y, b.y) - 48
      path.move(to: CGPoint(x: a.x, y: a.y - 23))
      path.addCurve(
        to: CGPoint(x: b.x, y: b.y - 23), control1: CGPoint(x: a.x, y: top),
        control2: CGPoint(x: b.x, y: top))
    }
    return path
  }
}
