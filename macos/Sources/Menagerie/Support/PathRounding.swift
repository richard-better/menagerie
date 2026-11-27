import SwiftUI

extension Path {
  /// The same path with each sideways line segment drawn as a curve that leaves
  /// and arrives vertically, so graph lines bend instead of kinking.
  func roundingDiagonals() -> Path {
    var result = Path()
    var current = CGPoint.zero
    forEach { element in
      switch element {
      case .move(let to):
        result.move(to: to)
        current = to
      case .line(let to):
        if abs(to.x - current.x) > 0.5 {
          let bend = (to.y - current.y) / 2
          result.addCurve(
            to: to, control1: CGPoint(x: current.x, y: current.y + bend),
            control2: CGPoint(x: to.x, y: to.y - bend))
        } else {
          result.addLine(to: to)
        }
        current = to
      case .quadCurve(let to, let control):
        result.addQuadCurve(to: to, control: control)
        current = to
      case .curve(let to, let control1, let control2):
        result.addCurve(to: to, control1: control1, control2: control2)
        current = to
      case .closeSubpath:
        result.closeSubpath()
      }
    }
    return result
  }
}
